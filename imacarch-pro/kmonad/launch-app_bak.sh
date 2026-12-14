#!/bin/sh
# Focus a workspace, launching the app there first if it isn't running.
# Usage: launch-app.sh <workspace> <window-class> <command...>
#
# kmonad runs as a root system service, so it has no Hyprland session env.
# Re-exec as the desktop user and locate the live Hyprland instance ourselves.

USER_NAME=jledesma44

if [ "$(id -u)" = 0 ]; then
  exec runuser -u "$USER_NAME" -- "$0" "$@"
fi

ws=$1
class=$2
shift 2

export XDG_RUNTIME_DIR="/run/user/$(id -u)"
sig=$(ls -1t "$XDG_RUNTIME_DIR/hypr" 2>/dev/null | head -n 1)
[ -n "$sig" ] || exit 1
export HYPRLAND_INSTANCE_SIGNATURE="$sig"

# Hyprland 0.56 (Omarchy Quattro) takes Lua-eval dispatchers:
#   hyprctl dispatch "hl.dsp.<fn>(...)"
if ! hyprctl clients | grep -qE "^[[:space:]]*class: ${class}\$"; then
  hyprctl dispatch "hl.dsp.exec_cmd([[[workspace $ws silent] $*]])"
fi
hyprctl dispatch "hl.dsp.focus({workspace = $ws})"
