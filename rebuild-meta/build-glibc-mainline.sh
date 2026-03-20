#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=/home/kimmy/mylinux/rebuild-meta/toolchain-common.sh
source "$SCRIPT_DIR/toolchain-common.sh"

if [[ ${1:-} == "-h" || ${1:-} == "--help" ]]; then
  cat <<'EOF'
Usage: build-glibc-mainline.sh

使用 pass 1 GCC 构建并安装 glibc 到 ${CLFS}。
脚本默认按当前工作区已验证过的 RISC-V 布局安装：
  - shared libc: /lib64/lp64d
  - dynamic loader: /lib/ld-linux-riscv64-lp64d.so.1
EOF
  print_common_help
  exit 0
fi

require_commands gcc g++ make tar xz bison gawk sed
ensure_layout
require_cross_tool gcc
require_cross_tool ld
require_cross_tool readelf
prepare_source_tree "$GLIBC_SRC" "$SOURCES/glibc-$GLIBC_VERSION.tar.xz"
require_file "$CLFS/usr/include/linux/version.h"

build_dir=$(fresh_build_dir glibc-mainline)
check_stage_header "building glibc"

cd "$build_dir"
CC="$TARGET-gcc" \
AR="$TARGET-ar" \
RANLIB="$TARGET-ranlib" \
"$GLIBC_SRC/configure" \
  --build="$BUILD" \
  --host="$TARGET" \
  --prefix=/usr \
  --disable-werror \
  --enable-kernel=4.15 \
  --with-headers="$CLFS/usr/include" \
  libc_cv_slibdir=/lib64/lp64d \
  libc_cv_rtlddir=/lib \
  libc_cv_forced_unwind=yes \
  libc_cv_c_cleanup=yes \
  libc_cv_pagesize=4096
make -j"$JOBS"
make install_root="$CLFS" install

test -e "$CLFS/lib/ld-linux-riscv64-lp64d.so.1"
test -e "$CLFS/lib64/lp64d/libc.so.6"
test -f "$CLFS/usr/include/gnu/stubs.h"
"$CROSS_TOOLS/bin/$TARGET-readelf" -l "$CLFS/lib64/lp64d/libc.so.6" | grep -F '/lib/ld-linux-riscv64-lp64d.so.1'
