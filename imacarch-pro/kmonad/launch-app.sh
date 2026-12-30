#!/bin/sh
# Focus an app's window on whatever workspace it's on, or launch it on the
# current workspace if it isn't running.
# Usage: launch-app.sh [-w <workspace>] [-t <title-regex>] <window-class> <command...>
#   <window-class> can list several names separated by commas, for apps whose
#   class differs between versions.
#   -w N  launch on workspace N (1-10) instead of the current one.
#         If the app is already running, its window is focused wherever it is.
#   -t R  only match windows whose title matches regex R (for apps whose
#         windows share one class, e.g. virt-manager manager vs VM console).
#
# If kmonad runs as a root system service it has no Hyprland session env,
# so re-exec as the desktop user and locate the live Hyprland instance ourselves.

USER_NAME=jledesma44

if [ "$(id -u)" = 0 ]; then
  exec runuser -u "$USER_NAME" -- "$0" "$@"
fi

workspace=""
title=""
while :; do
  case "$1" in
    -w) workspace=$2; shift 2 ;;
    -t) title=$2; shift 2 ;;
    *) break ;;
  esac
done

class=$1
shift

export XDG_RUNTIME_DIR="/run/user/$(id -u)"
if [ -z "$HYPRLAND_INSTANCE_SIGNATURE" ]; then
  sig=$(ls -1t "$XDG_RUNTIME_DIR/hypr" 2>/dev/null | head -n 1)
  [ -n "$sig" ] || exit 1
  export HYPRLAND_INSTANCE_SIGNATURE="$sig"
fi

# Most recently focused window with a matching class (case-insensitive).
addr=$(hyprctl clients -j | jq -r --arg c "$class" --arg t "$title" '
  [.[] | select(.class | ascii_downcase | IN($c | ascii_downcase | split(",")[]))
       | select($t == "" or (.title | test($t)))]
  | sort_by(.focusHistoryID) | .[0].address // empty')

# Hyprland won't focus another window while a Mighty Mouse mode is open.
mode_open() { hyprctl layers | grep -q jledesma44-mighty-mouse; }
if mode_open; then
  hyprctl dispatch 'hl.dsp.exec_cmd("omarchy-shell shell hide jledesma44.mighty-mouse")' >/dev/null
  tries=0
  while mode_open && [ $tries -lt 20 ]; do sleep 0.05; tries=$((tries + 1)); done
fi

# Hyprland 0.56 (Omarchy Quattro) takes Lua-eval dispatchers:
#   hyprctl dispatch "hl.dsp.<fn>(...)"
# Focusing a window also switches to the workspace it's on.
if [ -n "$addr" ]; then
  hyprctl dispatch "hl.dsp.focus({ window = \"address:$addr\" })"
  hyprctl dispatch "hl.dsp.window.alter_zorder({ mode = \"top\", window = \"address:$addr\" })" >/dev/null
else
  # Switch to the target workspace first (o.workspaces.focus handles
  # multi-monitor workspace blocks), then launch there.
  [ -n "$workspace" ] && hyprctl dispatch "o.workspaces.focus($workspace)" >/dev/null
  hyprctl dispatch "hl.dsp.exec_cmd([[$*]])"
fi
