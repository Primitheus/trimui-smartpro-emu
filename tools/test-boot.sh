#!/bin/bash
# Test harness: boot headless; console logged to build/test/serial.log,
# root shell (hvc1) driven through build/test/ctl.sock (see tools/gsh.py).
#   test-boot.sh [SD.img] [run.sh options]     |   test-boot.sh --stop
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; T="$ROOT/build/test"; mkdir -p "$T"
# A PID can be reused after a reboot. Only signal this harness's sockets.
owned() {
  local pid=$1
  [[ $pid =~ ^[0-9]+$ ]] && [ "$(readlink "/proc/$pid/cwd")" = "$ROOT" ] &&
    grep -aqE 'build/test/(ser|shell|mon)\.sock' "/proc/$pid/cmdline"
}
for p in qemu broker conlog; do
  [ -f "$T/$p.pid" ] || continue
  pid=$(cat "$T/$p.pid")
  if owned "$pid"; then
    if [ "${1:-}" != --stop ]; then
      echo "A test is running. Power off the guest before starting another." >&2
      exit 1
    fi
    kill "$pid" 2>/dev/null
  fi
  rm -f "$T/$p.pid"
done
[ "${1:-}" = --stop ] && exit 0
rm -f "$T"/menu.ppm "$T"/guest.txt "$T"/serial.log "$T"/shell.log "$T"/*.sock
cd "$ROOT"
./scripts/run.sh "${1:---no-sd}" --headless --monitor build/test/mon.sock \
   --serial-sock build/test/ser.sock --shell-sock build/test/shell.sock --agent-sock build/test/agent.sock "${@:2}" > build/test/qemu.log 2>&1 &
echo $! > "$T/qemu.pid"
for i in $(seq 50); do [ -S "$T/ser.sock" ] && [ -S "$T/shell.sock" ] && break; sleep 0.2; done
python3 -I tools/serial-broker.py build/test/ser.sock build/test/ctl-con.sock build/test/serial.log >/dev/null 2>&1 &
echo $! > "$T/conlog.pid"
python3 -I tools/serial-broker.py build/test/shell.sock build/test/ctl.sock build/test/shell.log >/dev/null 2>&1 &
echo $! > "$T/broker.pid"
# A console prompt alone does not demonstrate that the stock UI started.
for i in $(seq 80); do
  kill -0 "$(cat "$T/qemu.pid")" 2>/dev/null || { tail -40 "$T/qemu.log"; exit 1; }
  if [ -S "$T/ctl.sock" ] && python3 tools/gsh.py "$T/ctl.sock" 'pidof MainUI' 2 | grep -Eq '^[0-9 ]+$'; then
    python3 tools/gsh.py "$T/ctl.sock" 'cat /proc/cpuinfo /proc/partitions /proc/mounts /proc/bus/input/devices; ps' > "$T/guest.txt"
    # MainUI starts well before the loading splash disappears. Sample pixels
    # across the frame until a substantial portion is lit, then save the result.
    python3 tools/qmon.py "$T/mon.sock" "screendump build/test/menu.ppm"
    if ! python3 -c 'from pathlib import Path
f = Path("build/test/menu.ppm")
if not f.exists():
    raise SystemExit(1)
with f.open("rb") as stream:
    if stream.readline().strip()!=b"P6" or stream.readline().split()!=[b"1280",b"720"]:
        raise SystemExit("Expected a 1280x720 PPM")
    stream.readline()
    pixels=stream.read()
    sample=pixels[1::291]
    if len(pixels)!=1280*720*3 or len(set(sample))<4 or sum(c>16 for c in sample)<len(sample)//10:
        raise SystemExit(1)'; then
      sleep 3
      continue
    fi
    if ! grep -q "TRIMUI Player1" "$T/guest.txt"; then
      echo "Stock controller missing. Inspect build/test/guest.txt" >&2
      exit 1
    fi
    echo "MainUI running. Inspect build/test/menu.ppm and verify navigation."
    if [ -n "${WSL_DISTRO_NAME:-}" ]; then
      echo "Keeping the WSL session open until guest shutdown."
      wait "$(cat "$T/qemu.pid")"
    fi
    exit 0
  fi
  sleep 2
done
echo "Timed out waiting for MainUI and a rendered menu. Inspect build/test/{serial,shell,qemu}.log" >&2
exit 1
