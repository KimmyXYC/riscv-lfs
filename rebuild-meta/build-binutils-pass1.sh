#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=/home/kimmy/mylinux/rebuild-meta/toolchain-common.sh
source "$SCRIPT_DIR/toolchain-common.sh"

if [[ ${1:-} == "-h" || ${1:-} == "--help" ]]; then
  cat <<'EOF'
Usage: build-binutils-pass1.sh

构建教程前半段的 binutils pass 1，安装到 ${CLFS}/cross-tools。
默认使用 toolchain-common.sh 里的路径和版本设置。
EOF
  print_common_help
  exit 0
fi

require_commands gcc g++ make tar xz
ensure_layout
prepare_source_tree "$BINUTILS_SRC" "$SOURCES/binutils-$BINUTILS_VERSION.tar.xz"

build_dir=$(fresh_build_dir binutils-pass1)
check_stage_header "building binutils pass 1"

cd "$build_dir"
"$BINUTILS_SRC/configure" \
  --prefix="$CROSS_TOOLS" \
  --target="$TARGET" \
  --with-sysroot="$CLFS" \
  --disable-nls \
  --disable-werror
make -j"$JOBS"
make install

"$CROSS_TOOLS/bin/$TARGET-ld" --version | head -n 1
