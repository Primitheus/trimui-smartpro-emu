#!/bin/bash
# Build the emulated 8GB eMMC from the stock firmware partitions.
# Usage: make-emmc.sh [--update-rootfs] [out/emmc.img]
#   --update-rootfs  only rewrite the rootfs partition of an existing image
#                    (keeps settings/overlay in rootfs_data and UDISK)
set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"   # disk tools (not on a user PATH on Debian)
UPDATE=0; [ "${1:-}" = --update-rootfs ] && { UPDATE=1; shift; }
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DATA="${SMARTPRO_DATA:-$ROOT}"
FW="$DATA/firmware/unpacked"
OUT=${1:-"$DATA/out/emmc.img"}
PY="${SMARTPRO_PYTHON:-python3}"
layout() { "$PY" -I "$ROOT/tools/layout.py" "$@"; }
rows=$(layout firmware "$FW")
if [ "$UPDATE" = 1 ]; then
  layout disk "$OUT" >/dev/null
  sgdisk -v "$OUT"
fi
WORK="$DATA/build/emmc"; mkdir -p "$WORK" "$(dirname "$OUT")"

# --- rootfs: stock image + emulator hooks
cp "$FW/rootfs.fex" "$WORK/rootfs.img"
DBG="$WORK/debugfs.cmd"
{
  echo "mkdir /brick-emu"
  echo "write \"$ROOT/guest/rootfs-overlay/lib/preinit/85_brick_emu\" /lib/preinit/85_brick_emu"
  echo "sif /lib/preinit/85_brick_emu mode 0100644"
  echo "sif /lib/preinit/85_brick_emu uid 0"
  echo "sif /lib/preinit/85_brick_emu gid 0"
  # PowerVR GLES userspace -> emulator EGL shim + Mesa
  for l in libEGL.so libEGL.so.1; do echo "rm /usr/lib/$l"; echo "symlink /usr/lib/$l /brick-emu/libEGL.so.1"; done
  for l in libGLESv2.so libGLESv2.so.2; do echo "rm /usr/lib/$l"; echo "symlink /usr/lib/$l /brick-emu/mesa/libGLESv2.so.2"; done
  for l in libGLES_CM.so libGLES_CM.so.1 libGLESv1_CM.so libGLESv1_CM.so.1; do echo "rm /usr/lib/$l"; echo "symlink /usr/lib/$l /brick-emu/mesa/libGLESv1_CM.so.1"; done
} > "$DBG"
trap 'rm -f "$WORK/rootfs.img"' EXIT
debugfs -w -f "$DBG" "$WORK/rootfs.img" > "$WORK/debugfs.log" 2>&1
e2fsck -fy "$WORK/rootfs.img" || [ "$?" = 1 ]
debugfs -R 'cat /lib/preinit/85_brick_emu' "$WORK/rootfs.img" |
  cmp - "$ROOT/guest/rootfs-overlay/lib/preinit/85_brick_emu"
while read -r op link target; do
  [ "$op" = symlink ] || continue
  debugfs -R "stat $link" "$WORK/rootfs.img" | grep -F "Fast link dest: \"$target\"" >/dev/null
done < "$DBG"

put() {
  local flags=notrunc,sparse
  # Sparse writes would retain stale blocks on an existing partition.
  if [ "$UPDATE" = 1 ]; then flags=notrunc; fi
  dd if="$2" of="$OUT" bs=1M oflag=seek_bytes seek=$((512 * $1)) conv="$flags" status=none
}
args=()
while read -r n label start end source; do
  args+=(-n "$n:$start:$end" -c "$n:$label")
  if [ "$label" = rootfs ]; then root_start=$start; fi
done <<< "$rows"
if [ "$UPDATE" = 1 ]; then
  put "$root_start" "$WORK/rootfs.img"
  exit 0
fi
final=$OUT
OUT=$(mktemp "$final.XXXXXX")
trap 'rm -f "$WORK/rootfs.img" "$OUT"' EXIT
truncate -s 8G "$OUT"
sgdisk -a 1 "${args[@]}" "$OUT"
layout disk "$OUT" >/dev/null

# Pre-format the data partitions like the firmware's first boot would
# (QEMU's SD model implements discard by writing zeros, which makes the
# stock mkfs.ext4 take ages).  Features limited to what e2fsprogs 1.42 knows.
mkpart() {  # start end label
  local f="$WORK/$3.img"; rm -f "$f"
  truncate -s $(( ($2 - $1 + 1) * 512 )) "$f"
  # explicit feature list: independent of the host's /etc/mke2fs.conf (a
  # bundled/older mke2fs may not know features newer distros enable)
  MKE2FS_CONFIG=/dev/null mke2fs -q -b 4096 -I 256 -m 0 \
    -O none,has_journal,ext_attr,resize_inode,dir_index,filetype,extent,flex_bg,sparse_super,large_file,huge_file,dir_nlink,extra_isize \
    -E root_owner=0:0 -L "$3" "$f"
  put "$1" "$f"; rm -f "$f"
}
while read -r n label start end source; do
  case "$source" in
    ext4) mkpart "$start" "$end" "$label" ;;
    -) ;;
    rootfs.fex) put "$start" "$WORK/rootfs.img" ;;
    *) put "$start" "$FW/$source" ;;
  esac
done <<< "$rows"
sgdisk -v "$OUT"
sgdisk -p "$OUT"
layout disk "$OUT" >/dev/null
mv -T "$OUT" "$final"
echo "eMMC image: $final"
