#!/usr/bin/env bash
set -euo pipefail

ROOT=/home/kimmy/mylinux
CLFS=$ROOT/clfs-riscv64
IMG=${IMG:-$ROOT/riscv-lfs.img}
MNT=$ROOT/mnt-riscv-img
SIZE=${SIZE:-2G}

if mountpoint -q "$MNT" 2>/dev/null; then
  umount "$MNT"
fi

rm -f "$IMG"
mkdir -p "$MNT"
truncate -s "$SIZE" "$IMG"
mkfs.ext4 -F "$IMG"
mount -o loop "$IMG" "$MNT"

cleanup() {
  if mountpoint -q "$MNT" 2>/dev/null; then
    sync
    umount "$MNT"
  fi
}
trap cleanup EXIT

rsync -aHAX --delete \
  --exclude='/sources' \
  --exclude='/cross-tools' \
  --exclude='/tools' \
  --exclude='/proc/*' \
  --exclude='/sys/*' \
  --exclude='/dev/*' \
  --exclude='/run/*' \
  --exclude='/tmp-hello' \
  --exclude='/usr/bin/qemu-riscv64-static' \
  "$CLFS/" "$MNT/"

mkdir -p "$MNT"/{dev,proc,sys,run,tmp}
chmod 1777 "$MNT/tmp"
sync
umount "$MNT"
trap - EXIT

e2fsck -fy "$IMG" >/dev/null || true
ls -lh "$IMG"
