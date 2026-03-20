#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=/home/kimmy/mylinux/rebuild-meta/toolchain-common.sh
source "$SCRIPT_DIR/toolchain-common.sh"

if [[ ${1:-} == "-h" || ${1:-} == "--help" ]]; then
  cat <<'EOF'
Usage: build-gcc-final.sh

构建教程前半段的完整版 GCC，启用共享库、POSIX 线程和 C/C++。
产物覆盖安装到 ${CLFS}/cross-tools。
EOF
  print_common_help
  exit 0
fi

require_commands gcc g++ make tar xz bison flex
ensure_layout
require_cross_tool gcc
require_cross_tool ld
require_file "$CLFS/usr/include/gnu/stubs.h"
require_file "$CLFS/lib/ld-linux-riscv64-lp64d.so.1"
prepare_source_tree "$GCC_SRC" "$SOURCES/gcc-$GCC_VERSION.tar.xz"
prepare_source_tree "$GMP_SRC" "$SOURCES/gmp-$GMP_VERSION.tar.xz"
prepare_source_tree "$MPFR_SRC" "$SOURCES/mpfr-$MPFR_VERSION.tar.xz"
prepare_source_tree "$MPC_SRC" "$SOURCES/mpc-$MPC_VERSION.tar.gz"
prepare_gcc_prereqs

build_dir=$(fresh_build_dir gcc-final)
check_stage_header "building final gcc"

cd "$build_dir"
"$GCC_SRC/configure" \
  --prefix="$CROSS_TOOLS" \
  --build="$BUILD" \
  --host="$BUILD" \
  --target="$TARGET" \
  --with-sysroot="$CLFS" \
  --with-build-sysroot="$CLFS" \
  --with-arch=rv64gc \
  --with-abi=lp64d \
  --enable-languages=c,c++ \
  --enable-shared \
  --enable-threads=posix \
  --enable-initfini-array \
  --disable-multilib \
  --disable-bootstrap \
  --disable-nls \
  --disable-libsanitizer
make -j"$JOBS"
make install

"$CROSS_TOOLS/bin/$TARGET-gcc" -v 2>&1 | tail -n 1
"$CROSS_TOOLS/bin/$TARGET-g++" -v 2>&1 | tail -n 1
