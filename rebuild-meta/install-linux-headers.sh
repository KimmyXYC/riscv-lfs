#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=/home/kimmy/mylinux/rebuild-meta/toolchain-common.sh
source "$SCRIPT_DIR/toolchain-common.sh"

if [[ ${1:-} == "-h" || ${1:-} == "--help" ]]; then
  cat <<'EOF'
Usage: install-linux-headers.sh

安装 RISC-V Linux 内核头文件到 ${CLFS}/usr/include。
这一步应在 GCC pass 1 之后、glibc 之前执行。
EOF
  print_common_help
  exit 0
fi

require_commands make tar xz rsync
ensure_layout
prepare_source_tree "$LINUX_SRC" "$SOURCES/linux-$LINUX_VERSION.tar.xz"

build_dir=$(fresh_build_dir linux-headers)
headers_root=$build_dir/headers
check_stage_header "installing linux headers"

rm -rf "$headers_root"
mkdir -p "$headers_root"

cd "$LINUX_SRC"
make ARCH=riscv mrproper
make ARCH=riscv headers_install INSTALL_HDR_PATH="$headers_root"
rsync -a "$headers_root/include/" "$CLFS/usr/include/"

test -f "$CLFS/usr/include/linux/version.h"
test -f "$CLFS/usr/include/asm/unistd.h"
printf 'linux headers installed into %s\n' "$CLFS/usr/include"
