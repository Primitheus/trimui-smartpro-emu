#!/bin/bash
# Direct boot of a disposable Debian root with its own persistent test UDISK.
set -euo pipefail
cd "$(dirname "$0")/.."
cfw=${SMARTPRO_CFW:?Set SMARTPRO_CFW to the TrimUICFW checkout}
d="$PWD/build/cfw"
run="$PWD/out/cfw"
mkdir -p "$d" "$run"
exec 9>"$run/lock"
flock -n 9 || { echo "TrimUICFW is already running" >&2; exit 1; }
base="$cfw/work/trimui-initramfs-rootfsprobe.img"
shell="$cfw/work/native/trimui-shell"
[ ! -f "$d/trimui-shell" ] || shell="$d/trimui-shell"
echo "Using dashboard $shell"
stock="$cfw/work/stock-rootfs-inspect/usr/trimui/bin"
for path in "$base" "$shell" "$stock/trimui_inputd" out/Image build/emu-root/bin/smartpro-uart; do
  [ -f "$path" ] || { echo "Missing $path" >&2; exit 1; }
done
if [ ! -f "$d/debian.ext4" ] || [ "$base" -nt "$d/debian.ext4" ]; then
  # Partition 5 of the project image. Check its name and bounds before copying.
  LC_ALL=C sgdisk -p "$base" | awk '$1==5 && $2==82944 && $3==5325823 && $NF=="rootfs" { ok=1 } END {exit !ok}' ||
    { echo "Unexpected TrimUICFW base layout" >&2; exit 1; }
  dd if="$base" of="$d/root.part" bs=1M skip=41472K count=2560M iflag=skip_bytes,count_bytes conv=sparse status=progress
  e2fsck -fn "$d/root.part"
  mv "$d/root.part" "$d/debian.ext4"
fi
if [ ! -f "$d/root.img" ] || ! cmp -s guest/cfw-init "$d/init.installed" || [ "$d/debian.ext4" -nt "$d/root.img" ]; then
  cp --sparse=always "$d/debian.ext4" "$d/root.part"
  debugfs -w -R "write guest/cfw-init /smartpro-init" "$d/root.part"
  debugfs -w -R "sif /smartpro-init mode 0100755" "$d/root.part"
  debugfs -R "cat /smartpro-init" "$d/root.part" | cmp - guest/cfw-init
  mv "$d/root.part" "$d/root.img"
  cp guest/cfw-init "$d/init.installed"
fi
mkdir -p "$d/helpers/bin"
cp "$shell" "$stock/trimui_inputd" build/emu-root/bin/{setsid,smartpro-uart,evtest} "$d/helpers/bin/"
chmod +x "$d/helpers/bin/"*
mke2fs -q -F -t ext4 -d "$d/helpers" "$d/helpers.img" 32M
if [ ! -e "$run/udisk.img" ]; then
  mkdir -p "$d/overlay"
  tar -C "$cfw/firmware/udisk-overlay" --exclude=__pycache__ -cf - . | tar -C "$d/overlay" -xf -
  touch "$d/overlay/System/use-native-shell"
  mke2fs -q -F -t ext4 -L UDISK -d "$d/overlay" "$run/udisk.part" 512M
  mv "$run/udisk.part" "$run/udisk.img"
fi
display=gtk,zoom-to-fit=on,show-tabs=off,show-menubar=off
if [ "${1:-}" = --headless ]; then display=none; fi
exec "${SMARTPRO_QEMU:-qemu-system-aarch64}" -name "TrimUICFW Debian" \
  -M virt -cpu cortex-a53 -smp 4 -m 1024 -accel tcg,thread=multi,tb-size=512 \
  -kernel out/Image -append "console=ttyAMA0 root=/dev/vda rw rootwait init=/smartpro-init loglevel=3 gpio_mockup.gpio_mockup_ranges=0,384 video=Virtual-1:1280x720" \
  -drive "if=virtio,file=$d/root.img,format=raw,snapshot=on" \
  -drive "if=virtio,file=$d/helpers.img,format=raw,readonly=on" \
  -drive "if=virtio,file=$run/udisk.img,format=raw" \
  -nic none -device virtio-keyboard-pci -device virtio-gpu-pci,xres=1280,yres=720 -display "$display" \
  -serial "file:$run/serial.log" -monitor "unix:$run/mon.sock,server=on,wait=off" \
  -device virtio-serial-pci,id=vser -chardev null,id=con0 -device virtconsole,chardev=con0,bus=vser.0,nr=0 \
  -chardev "socket,id=shell0,path=$run/shell.sock,server=on,wait=off" -device virtconsole,chardev=shell0,bus=vser.0,nr=1
