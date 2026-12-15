#!/bin/bash
# Docker Desktop fallback for an Arch WSL host without native QEMU.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
opts=(--rm -i -e XDG_RUNTIME_DIR=/tmp --user "$(id -u):$(id -g)" -w "$root" -v "$root:$root")
if [ "${1:-}" != --version ]; then
  if [[ " $* " == *" -display gtk"* ]]; then
    opts+=(-e DISPLAY -e GDK_BACKEND=x11 -v /mnt/wslg/.X11-unix:/tmp/.X11-unix:ro)
  fi
  if [[ " $* " == *" -audiodev pa,"* && -S /mnt/wslg/PulseServer ]]; then
    opts+=(-e PULSE_SERVER=unix:/tmp/PulseServer -v /mnt/wslg/PulseServer:/tmp/PulseServer)
  fi
  if [[ " $* " != *" -netdev "* ]]; then opts+=(--network none); fi
fi
exec docker run "${opts[@]}" smartpro-emu-qemu "$@"
