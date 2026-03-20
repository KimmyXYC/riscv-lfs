#!/usr/bin/env bash
set -euo pipefail

ROOT=/home/kimmy/mylinux
KERNEL=${KERNEL:-$ROOT/Image}
IMG=${IMG:-$ROOT/riscv-lfs.img}
MEM=${MEM:-1024}
SMP=${SMP:-2}
APPEND=${APPEND:-root=/dev/vda rw console=ttyS0 loglevel=4 systemd.show_status=true}

exec qemu-system-riscv64 \
  -machine virt \
  -m "$MEM" \
  -smp "$SMP" \
  -bios default \
  -kernel "$KERNEL" \
  -append "$APPEND" \
  -drive file="$IMG",format=raw,id=hd0,if=none \
  -device virtio-blk-device,drive=hd0 \
  -nographic
