#!/usr/bin/env bash
# Bake every shader in modules/bar/shaders and restart the shell.
#
# Qt 6 cannot compile GLSL at runtime: ShaderEffect loads a .qsb package, so
# edits to a .frag do nothing until it is re-baked. qsb ships with
# qt6-shadertools but is not on PATH on Arch.
#
# A QML reload is not enough either: the ShaderEffect keeps the shader it
# already loaded, so a restart is the only reliable way to see a new bake.
set -euo pipefail
config="$HOME/.config/quickshell/niri-bar"
cd "$config/modules/bar"

for src in shaders/*.frag; do
  /usr/lib/qt6/bin/qsb --qt6 -o "${src}.qsb" "$src"
  echo "baked $src.qsb"
done

if pgrep -x quickshell >/dev/null; then
  pkill -x quickshell
  sleep 1
  setsid nohup quickshell -c "$config" >/dev/null 2>&1 &
  echo "restarted quickshell"
fi
