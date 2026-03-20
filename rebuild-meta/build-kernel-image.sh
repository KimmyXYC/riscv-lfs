#!/usr/bin/env bash
set -euo pipefail

ROOT=/home/kimmy/mylinux
CLFS=$ROOT/clfs-riscv64
TARGET=riscv64-unknown-linux-gnu
JOBS=${JOBS:-$(nproc)}
KERNEL_SRC=$CLFS/sources/linux-6.6.21
KERNEL_BUILD=$ROOT/build-linux-6.6.21
KERNEL_IMAGE=$ROOT/Image
PREV_CONFIG=$ROOT/rebuild-meta/linux-6.6.21.prev.config

export PATH="$CLFS/cross-tools/bin:/usr/bin:/bin:/usr/sbin:/sbin"
export ARCH=riscv
export CROSS_COMPILE="$TARGET-"

rm -rf "$KERNEL_BUILD"
make -C "$KERNEL_SRC" mrproper
mkdir -p "$KERNEL_BUILD"
cp "$PREV_CONFIG" "$KERNEL_BUILD/.config"

make -C "$KERNEL_SRC" O="$KERNEL_BUILD" olddefconfig
"$KERNEL_SRC/scripts/config" --file "$KERNEL_BUILD/.config" \
  -e FANOTIFY \
  -e BPF_JIT \
  -e BLK_CGROUP \
  -e PSI
make -C "$KERNEL_SRC" O="$KERNEL_BUILD" olddefconfig
make -C "$KERNEL_SRC" O="$KERNEL_BUILD" -j"$JOBS" Image

install -Dm644 "$KERNEL_BUILD/arch/riscv/boot/Image" "$KERNEL_IMAGE"
file "$KERNEL_IMAGE"
