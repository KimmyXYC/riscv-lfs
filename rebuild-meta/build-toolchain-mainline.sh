#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

if [[ ${1:-} == "-h" || ${1:-} == "--help" ]]; then
  cat <<'EOF'
Usage: build-toolchain-mainline.sh

按教程前半段主线顺序依次执行：
  1. binutils pass 1
  2. gcc pass 1
  3. linux headers
  4. glibc
  5. final gcc

需要调整路径时，请通过环境变量 ROOT / CLFS / TARGET / JOBS 覆盖默认值。
EOF
  exit 0
fi

"$SCRIPT_DIR/build-binutils-pass1.sh"
"$SCRIPT_DIR/build-gcc-pass1.sh"
"$SCRIPT_DIR/install-linux-headers.sh"
"$SCRIPT_DIR/build-glibc-mainline.sh"
"$SCRIPT_DIR/build-gcc-final.sh"
