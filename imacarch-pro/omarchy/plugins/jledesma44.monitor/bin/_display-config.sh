# shellcheck shell=bash
# Shared helpers for rotate-display / scale-display.
# Manages a per-monitor block in ~/.config/hypr/monitors.lua between the markers
# below, applies changes live via hyprctl, and reloads.

MON_LUA="${MON_LUA:-$HOME/.config/hypr/monitors.lua}"
BEGIN_MARK='-- >>> display-config (managed) >>>'
END_MARK='-- <<< display-config (managed) <<<'

die() { printf '%s: %s\n' "${0##*/}" "$*" >&2; exit 1; }

laptop_name() { omarchy-hyprland-monitor-laptop 2>/dev/null || true; }

resolve_target() {
  case "${1:-focused}" in
    internal | laptop | built-in) laptop_name ;;
    external)
      hyprctl monitors -j | jq -r --arg lap "$(laptop_name)" \
        '[.[] | select(.name != $lap) | .name][0] // empty' ;;
    focused | "")
      hyprctl monitors -j | jq -r '[.[] | select(.focused) | .name][0] // empty' ;;
    *) printf '%s' "$1" ;;
  esac
}

is_laptop() { [[ "$1" == "$(laptop_name)" ]]; }

mon_field() {
  hyprctl monitors -j | jq -r --arg n "$1" --arg f "$2" \
    '[.[] | select(.name == $n) | .[$f]][0] // empty'
}

# default_scale: the scale on the catch-all `output = ""` line
default_scale() {
  grep -oP 'output = "", mode = "preferred", position = "auto", scale = \K[0-9.]+' \
    "$MON_LUA" 2>/dev/null | head -1 || true
}

# managed_field <output> <scale|transform> — value from the managed block, else empty
managed_field() {
  awk -v target="$1" -v field="$2" -v b="$BEGIN_MARK" -v e="$END_MARK" '
    $0==b { inb=1; next } $0==e { inb=0 }
    inb && match($0, /output = "([A-Za-z0-9._-]+)"/, mo) && mo[1]==target {
      if (field=="scale"     && match($0, /scale = ([0-9.]+)/,     m)) print m[1]
      if (field=="transform" && match($0, /transform = ([0-9]+)/,  m)) print m[1]
    }
  ' "$MON_LUA" 2>/dev/null | head -1
}

# Hyprland only accepts scales that divide the mode into whole logical pixels
# (1/120 steps). Round the request up to the nearest clean value. (from Omarchy)
clean_scale() {
  awk -v scale="$1" -v width="$2" -v height="$3" '
    function gcd(a, b, t) { while (b) { t = a % b; a = b; b = t } return a }
    BEGIN {
      g = gcd(width * 120, height * 120)
      k = int(scale * 120 + 0.5)
      if (k > g) k = g
      while (g % k != 0) k++
      printf "%g\n", k / 120
    }'
}

# apply_runtime <output> <scale> <transform> — live change, keeps current mode
apply_runtime() {
  local out="$1" scale="$2" tf="$3" w h r mode
  w="$(mon_field "$out" width)"; h="$(mon_field "$out" height)"; r="$(mon_field "$out" refreshRate)"
  mode="preferred"
  [[ -n $w && -n $h && -n $r ]] && mode="${w}x${h}@${r}"
  # `hyprctl keyword monitor ...` silently no-ops here ("keyword can't work
  # with non-legacy parsers. Use eval.") - this config is Omarchy's Lua
  # parser (hl.monitor(...) in monitors.lua), not the legacy .conf syntax.
  # Confirmed 2026-10-03: the old keyword call returned exit 0 printing that
  # message to stdout, which was being redirected away, so every runtime
  # rotation/scale change silently failed while reporting success. hl.monitor
  # via eval is the same call Omarchy's own Lua config makes at load time.
  hyprctl eval "hl.monitor({ output = \"$out\", mode = \"$mode\", position = \"auto\", scale = $scale, transform = $tf })" >/dev/null
  sync_touch_transform "$out" "$tf"
}

# sync_touch_transform <output> <transform> — a touchscreen's own coordinate
# frame has to be rotated to match whatever output it's bound to (otherwise
# taps land in the wrong place - confirmed 2026-10-04 after fixing
# apply_runtime above: once rotation actually started working, every rotate
# away from the touchdevice's static transform immediately misplaced touch,
# dragging bar widgets around). Only the touchscreen's own bound output
# needs this, so it's a no-op for every other monitor.
sync_touch_transform() {
  local out="$1" tf="$2" touch_out
  touch_out="$(hyprctl getoption input:touchdevice:output 2>/dev/null | awk -F': ' '/^str:/ {print $2}')"
  [[ -n $touch_out && $touch_out == "$out" ]] || return 0
  hyprctl eval "hl.config({ input = { touchdevice = { transform = $tf } } })" >/dev/null 2>&1 || true
}

# runtime_mode <output> — the mode the output runs right now ("3840x2160@60"),
# else "preferred"
runtime_mode() {
  local w h r
  w="$(mon_field "$1" width)"; h="$(mon_field "$1" height)"; r="$(mon_field "$1" refreshRate)"
  if [[ -n $w && -n $h && -n $r ]]; then
    printf '%sx%s@%.0f' "$w" "$h" "$r"
  else
    printf 'preferred'
  fi
}

# upsert_managed <output> <scale|keep> <transform|keep>
# "keep" preserves the existing value (defaults for a brand-new output).
# Each output keeps the mode already saved for it, or for a brand-new output
# the mode it runs now. Writing "preferred" instead broke the iMac Pro 5K
# panel, whose preferred mode is one 2560x2880 half stretched across the screen.
upsert_managed() {
  local out="$1" sc="$2" tf="$3" def curmode
  def="$(default_scale)"; [[ -n $def ]] || def=1
  curmode="$(runtime_mode "$out")"
  [[ -f $MON_LUA ]] || die "missing $MON_LUA"
  cp -p "$MON_LUA" "$MON_LUA.bak.$(date +%s)"
  # keep only the 5 most recent backups (names sort by epoch)
  local old
  old=$(printf '%s\n' "$MON_LUA".bak.* | sort -r | tail -n +6)
  [[ -n $old ]] && printf '%s\n' "$old" | xargs -r rm -f
  awk -v target="$out" -v sc="$sc" -v tf="$tf" -v defscale="$def" -v curmode="$curmode" \
      -v begin="$BEGIN_MARK" -v end="$END_MARK" '
    { lines[NR] = $0 }
    $0 == begin { bstart = NR }
    $0 == end   { bend = NR }
    END {
      n = 0
      if (bstart && bend) {
        for (i = bstart + 1; i < bend; i++) {
          if (match(lines[i], /output = "([A-Za-z0-9._-]+)"/, mo)) {
            name = mo[1]
            if (!(name in seen)) { order[++n] = name; seen[name] = 1 }
            if (match(lines[i], /scale = ([0-9.]+)/, ms))    scv[name] = ms[1]
            if (match(lines[i], /transform = ([0-9]+)/, mt)) tfv[name] = mt[1]
            if (match(lines[i], /mode = "([^"]+)"/, mm))     mdv[name] = mm[1]
          }
        }
      }
      if (!(target in seen)) { order[++n] = target; seen[target] = 1 }
      if (sc != "keep") scv[target] = sc
      if (tf != "keep") tfv[target] = tf
      if (mdv[target] == "") mdv[target] = curmode

      body = ""
      for (i = 1; i <= n; i++) {
        k = order[i]
        s = (scv[k] == "" ? defscale : scv[k])
        t = (tfv[k] == "" ? 0 : tfv[k])
        md = (mdv[k] == "" ? "preferred" : mdv[k])
        body = body "hl.monitor({ output = \"" k "\", mode = \"" md "\", position = \"auto\", scale = " s ", transform = " t " })\n"
      }

      if (!bstart || !bend) {
        for (i = 1; i <= NR; i++) print lines[i]
        print ""; print begin; printf "%s", body; print end
      } else {
        for (i = 1; i <= NR; i++) {
          if (i == bstart) { print lines[i]; printf "%s", body; i = bend - 1; continue }
          print lines[i]
        }
      }
    }
  ' "$MON_LUA" > "$MON_LUA.tmp" && mv "$MON_LUA.tmp" "$MON_LUA"
}

# set_gdk_scale <int> — GDK_SCALE is a single global env; tie it to the built-in panel
set_gdk_scale() {
  sed -i -E "s|^local omarchy_gdk_scale = .*|local omarchy_gdk_scale = ${1}|" "$MON_LUA"
}

reload_hypr() { hyprctl reload >/dev/null; }

# ---- orientation (rotation, mount-offset aware) ----------------------------
#
# Some panels are physically mounted rotated (convertible laptops): their
# native scanout is portrait but "landscape" needs a transform. The mount
# offset is the transform that yields an upright landscape image.
#   offset override:  ~/.config/hypr/display-transform.conf  ->  OUTPUT=N
#   auto default:      laptop panel whose native mode is portrait -> 3, else 0
#
# orientation name -> transform = (offset + k) % 4
#   landscape 0 | portrait 1 | flipped 2 | portrait-flipped 3

BASE_CONF="${BASE_CONF:-$HOME/.config/hypr/display-transform.conf}"

base_transform() {
  local out="$1" v w h
  if [[ -f $BASE_CONF ]]; then
    v="$(grep -E "^${out}=[0-3]$" "$BASE_CONF" 2>/dev/null | tail -1 | cut -d= -f2)"
    [[ -n $v ]] && { echo "$v"; return; }
  fi
  if [[ "$out" == "$(laptop_name)" ]]; then
    w="$(mon_field "$out" width)"; h="$(mon_field "$out" height)"
    [[ -n $w && -n $h ]] && (( h > w )) && { echo 3; return; }
  fi
  echo 0
}

orientation_transform() {
  local base; base="$(base_transform "$1")"
  case "$2" in
    landscape | normal)        echo $(( base % 4 )) ;;
    portrait)                  echo $(( (base + 1) % 4 )) ;;
    flipped | inverted | 180)  echo $(( (base + 2) % 4 )) ;;
    portrait-flipped | 270)    echo $(( (base + 3) % 4 )) ;;
    0 | 1 | 2 | 3)             echo "$2" ;;
    *) die "unknown orientation: $2" ;;
  esac
}

transform_orientation() {
  local base rel; base="$(base_transform "$1")"
  rel=$(( ( ${2:-0} - base + 4 ) % 4 ))
  case "$rel" in
    0) echo landscape ;;
    1) echo portrait ;;
    2) echo flipped ;;
    3) echo portrait-flipped ;;
  esac
}
