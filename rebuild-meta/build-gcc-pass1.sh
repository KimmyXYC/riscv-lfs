#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=/home/kimmy/mylinux/rebuild-meta/toolchain-common.sh
source "$SCRIPT_DIR/toolchain-common.sh"

if [[ ${1:-} == "-h" || ${1:-} == "--help" ]]; then
  cat <<'EOF'
Usage: build-gcc-pass1.sh

构建教程前半段的 GCC pass 1，只启用 C 语言且不依赖 libc。
产物安装到 ${CLFS}/cross-tools。
EOF
  print_common_help
  exit 0
fi

require_commands gcc g++ make tar xz bison flex
ensure_layout
require_cross_tool as
require_cross_tool ld
prepare_source_tree "$GCC_SRC" "$SOURCES/gcc-$GCC_VERSION.tar.xz"
prepare_source_tree "$GMP_SRC" "$SOURCES/gmp-$GMP_VERSION.tar.xz"
prepare_source_tree "$MPFR_SRC" "$SOURCES/mpfr-$MPFR_VERSION.tar.xz"
prepare_source_tree "$MPC_SRC" "$SOURCES/mpc-$MPC_VERSION.tar.gz"
prepare_gcc_prereqs

build_dir=$(fresh_build_dir gcc-pass1)
check_stage_header "building gcc pass 1"

cd "$build_dir"
"$GCC_SRC/configure" \
  --prefix="$CROSS_TOOLS" \
  --build="$BUILD" \
  --host="$BUILD" \
  --target="$TARGET" \
  --with-sysroot="$CLFS" \
  --with-newlib \
  --without-headers \
  --with-arch=rv64gc \
  --with-abi=lp64d \
  --enable-languages=c \
  --disable-nls \
  --disable-shared \
  --disable-threads \
  --disable-multilib \
  --disable-libatomic \
  --disable-libgomp \
  --disable-libquadmath \
  --disable-libsanitizer \
  --disable-libssp \
  --disable-libvtv
make -j"$JOBS" all-gcc
make -j"$JOBS" all-target-libgcc
make install-gcc
make install-target-libgcc

"$CROSS_TOOLS/bin/$TARGET-gcc" -v 2>&1 | tail -n 1
