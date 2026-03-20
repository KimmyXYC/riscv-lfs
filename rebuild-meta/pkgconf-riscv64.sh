#!/usr/bin/env bash
set -euo pipefail

ROOT=/home/kimmy/mylinux
CLFS=$ROOT/clfs-riscv64
QEMU=$CLFS/usr/bin/qemu-riscv64-static

export LD_LIBRARY_PATH="$CLFS/usr/lib:$CLFS/lib64/lp64d:$CLFS/lib"
export PKG_CONFIG_SYSROOT_DIR="$CLFS"
export PKG_CONFIG_LIBDIR="$CLFS/usr/lib/pkgconfig:$CLFS/usr/share/pkgconfig"
export PKG_CONFIG_PATH="${PKG_CONFIG_PATH:-}"

exec "$QEMU" -L "$CLFS" "$CLFS/usr/bin/pkgconf" "$@"
