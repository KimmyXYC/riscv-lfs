#!/usr/bin/env bash
set -euo pipefail

ROOT=/home/kimmy/mylinux
CLFS=$ROOT/clfs-riscv64
VERSION=2.60.0
ARCHIVE=$CLFS/sources/fastfetch-$VERSION.tar.gz
SRC=$CLFS/sources/fastfetch-$VERSION
BUILD=$ROOT/build-fastfetch-upstream
TOOLCHAIN=$ROOT/rebuild-meta/fastfetch-riscv64-toolchain.cmake
QEMU=$CLFS/usr/bin/qemu-riscv64-static

export PATH="$CLFS/cross-tools/bin:/usr/bin:/bin:/usr/sbin:/sbin"

run_target() {
  LD_LIBRARY_PATH="$CLFS/usr/lib:$CLFS/lib64/lp64d:$CLFS/lib" \
    "$QEMU" -L "$CLFS" "$@"
}

if [ ! -f "$ARCHIVE" ]; then
  curl -L "https://github.com/fastfetch-cli/fastfetch/archive/refs/tags/$VERSION.tar.gz" \
    -o "$ARCHIVE"
fi

if [ ! -d "$SRC" ]; then
  tar -xf "$ARCHIVE" -C "$CLFS/sources"
fi

rm -rf "$BUILD"

cmake -S "$SRC" -B "$BUILD" -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="$TOOLCHAIN" \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_INSTALL_PREFIX=/usr \
  -DBUILD_FLASHFETCH=OFF \
  -DBUILD_TESTS=OFF \
  -DSET_TWEAK=OFF \
  -DENABLE_LTO=OFF \
  -DENABLE_WAYLAND=OFF \
  -DENABLE_XCB_RANDR=OFF \
  -DENABLE_XRANDR=OFF \
  -DENABLE_DRM=OFF \
  -DENABLE_DRM_AMDGPU=OFF \
  -DENABLE_GIO=OFF \
  -DENABLE_DCONF=OFF \
  -DENABLE_DBUS=OFF \
  -DENABLE_SQLITE3=OFF \
  -DENABLE_RPM=OFF \
  -DENABLE_IMAGEMAGICK7=OFF \
  -DENABLE_IMAGEMAGICK6=OFF \
  -DENABLE_CHAFA=OFF \
  -DENABLE_EGL=OFF \
  -DENABLE_GLX=OFF \
  -DENABLE_OPENCL=OFF \
  -DENABLE_PULSE=OFF \
  -DENABLE_DDCUTIL=OFF \
  -DENABLE_DIRECTX_HEADERS=OFF \
  -DENABLE_ELF=OFF \
  -DENABLE_LIBZFS=OFF

ninja -C "$BUILD"
DESTDIR="$CLFS" cmake --install "$BUILD"

run_target "$CLFS/usr/bin/fastfetch" --version
