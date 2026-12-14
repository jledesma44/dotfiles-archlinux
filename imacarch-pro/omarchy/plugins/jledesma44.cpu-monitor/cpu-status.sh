#!/usr/bin/env bash
# Backend for the jledesma44.cpu-monitor bar widget.
#
# Emits one snapshot to stdout as tab-separated key lines that Panel.qml
# parses:
#
#   avgtemp:<celsius>          mean of the CPU core temperatures
#   core:<label>\t<celsius>    one line per detected core sensor
#   mem:<key>\t<bytes>         key in total|used|available|cached|free
#   proc:<cpu%>\t<name>        top processes by CPU, most first
#
# Self-contained: reads /sys and /proc only, no sleeps, no extra packages.

set -euo pipefail

# ---------------------------------------------------------------- temperature
core_sum=0
core_count=0
pkg_mc=""      # package sensor, millicelsius (fallback only)

for hw in /sys/class/hwmon/hwmon*; do
  [[ -r "$hw/name" ]] || continue
  [[ "$(<"$hw/name")" == "coretemp" || "$(<"$hw/name")" == "k10temp" || "$(<"$hw/name")" == "zenpower" ]] || continue

  for input in "$hw"/temp*_input; do
    [[ -r "$input" ]] || continue
    label_file="${input%_input}_label"
    label="CPU"
    [[ -r "$label_file" ]] && label="$(<"$label_file")"
    mc="$(<"$input")"

    case "$label" in
      Core*|"CCD"*|"Tccd"*|"Tdie")
        printf 'core:%s\t%s\n' "$label" "$(awk -v m="$mc" 'BEGIN{printf "%.0f", m/1000}')"
        core_sum=$(( core_sum + mc ))
        core_count=$(( core_count + 1 ))
        ;;
      "Package id 0"|"Tctl"|"Tccd1")
        pkg_mc="$mc"
        ;;
    esac
  done
done

avg_mc=""
if (( core_count > 0 )); then
  avg_mc=$(( core_sum / core_count ))
elif [[ -n "$pkg_mc" ]]; then
  avg_mc="$pkg_mc"
else
  # Last resort: the kernel package thermal zone, then anything acpi.
  for z in /sys/class/thermal/thermal_zone*; do
    [[ -r "$z/type" && -r "$z/temp" ]] || continue
    if [[ "$(<"$z/type")" == "x86_pkg_temp" ]]; then avg_mc="$(<"$z/temp")"; break; fi
  done
  if [[ -z "$avg_mc" ]]; then
    for z in /sys/class/thermal/thermal_zone*; do
      [[ -r "$z/type" && -r "$z/temp" ]] || continue
      if [[ "$(<"$z/type")" == acpitz* ]]; then avg_mc="$(<"$z/temp")"; break; fi
    done
  fi
fi

if [[ -n "$avg_mc" ]]; then
  awk -v m="$avg_mc" 'BEGIN{printf "avgtemp:%.1f\n", m/1000}'
fi

# --------------------------------------------------------------------- memory
awk '
  /^MemTotal:/       { total=$2 }
  /^MemFree:/        { free=$2 }
  /^MemAvailable:/   { avail=$2 }
  /^Cached:/         { cached=$2 }
  /^SReclaimable:/   { sreclaim=$2 }
  END {
    k=1024
    cache_total = cached + sreclaim
    used = total - avail
    printf "mem:total\t%d\n",     total * k
    printf "mem:used\t%d\n",      used  * k
    printf "mem:available\t%d\n", avail * k
    printf "mem:cached\t%d\n",    cache_total * k
    printf "mem:free\t%d\n",      free  * k
  }
' /proc/meminfo

# ------------------------------------------------------------- top processes
ps -eo pcpu=,comm= --sort=-pcpu 2>/dev/null \
  | awk 'NF && $1+0 > 0 && $2 != "ps" { printf "proc:%.1f\t%s\n", $1, $2; n++ } n>=5 { exit }'
