#!/bin/bash
# Run from the Windows project directory, keeping large sparse disks in WSL.
set -euo pipefail
if [[ ${1:-} == cfw* ]] && [ -n "${CFW_WINDOWS:-}" ]; then export SMARTPRO_CFW="$(wslpath -u "$CFW_WINDOWS")"; fi
work="$HOME/trimui-smartpro-emu"
for tool in docker python3 sgdisk mke2fs debugfs e2fsck; do
  command -v "$tool" >/dev/null || { echo "Missing WSL dependency: $tool" >&2; exit 1; }
done
docker info --format '{{.ServerVersion}}' >/dev/null
mkdir -p "$work"
if [ "$PWD" != "$work" ]; then
  # Sync only emulator source. Preserve firmware, disks, logs and build caches.
  tar --exclude=__pycache__ -cf - smartpro scripts docker kernel guest tools tests |
    tar -xf - --no-same-owner -C "$work"
fi
cd "$work"
chmod +x smartpro scripts/*.sh tools/test-boot.sh guest/files/init guest/files/bin/wifi-ap
export SMARTPRO_AUDIO="${SMARTPRO_AUDIO:-none}"
export SMARTPRO_QEMU="$work/scripts/qemu-wsl.sh"
if [ "${1:-}" = setup ]; then
  docker build -t smartpro-emu-qemu -f docker/Dockerfile.qemu docker
fi
case "${1:-}" in
  cfw-build) exec scripts/build-cfw.sh ;;
  cfw-shell) exec python3 -I tools/shell.py out/cfw/shell.sock ;;
  cfw) shift; exec scripts/run-cfw.sh "$@" ;;
  poweroff|cfw-poweroff)
    # Send the same command as an interactive shell and wait for QEMU to exit.
    exec python3 -I -c '
import socket, sys
cfw = sys.argv[1] == "cfw-poweroff"
with socket.socket(socket.AF_UNIX) as sock:
    sock.settimeout(45)
    try:
        sock.connect("out/cfw/shell.sock" if cfw else "out/run/shell.sock")
        sock.sendall(b"\nsync; kill -USR1 1\n" if cfw else b"\nsync; poweroff\n")
        while sock.recv(4096):
            pass
    except OSError as error:
        raise SystemExit(f"Could not confirm guest shutdown ({error})")
print("Guest disconnected. Check the emulator window has closed.")' "$1"
    ;;
  test) shift; exec ./tools/test-boot.sh "$@" ;;
  run) shift; exec ./smartpro run --display gtk --gpu soft --no-net "$@" ;;
  *) exec ./smartpro "$@" ;;
esac
