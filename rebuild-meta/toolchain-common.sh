#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
ROOT=${ROOT:-$(cd "$SCRIPT_DIR/.." && pwd)}
CLFS=${CLFS:-$ROOT/clfs-riscv64}
TARGET=${TARGET:-riscv64-unknown-linux-gnu}
BUILD=${BUILD:-$(gcc -dumpmachine)}
JOBS=${JOBS:-$(nproc)}
SOURCES=${SOURCES:-$CLFS/sources}
CROSS_TOOLS=${CROSS_TOOLS:-$CLFS/cross-tools}
BUILD_ROOT=${BUILD_ROOT:-$ROOT/build-toolchain}

BINUTILS_VERSION=${BINUTILS_VERSION:-2.42}
GCC_VERSION=${GCC_VERSION:-13.2.0}
GMP_VERSION=${GMP_VERSION:-6.3.0}
MPFR_VERSION=${MPFR_VERSION:-4.2.1}
MPC_VERSION=${MPC_VERSION:-1.3.1}
GLIBC_VERSION=${GLIBC_VERSION:-2.40}
LINUX_VERSION=${LINUX_VERSION:-6.6.21}

BINUTILS_SRC=$SOURCES/binutils-$BINUTILS_VERSION
GCC_SRC=$SOURCES/gcc-$GCC_VERSION
GMP_SRC=$SOURCES/gmp-$GMP_VERSION
MPFR_SRC=$SOURCES/mpfr-$MPFR_VERSION
MPC_SRC=$SOURCES/mpc-$MPC_VERSION
GLIBC_SRC=$SOURCES/glibc-$GLIBC_VERSION
LINUX_SRC=$SOURCES/linux-$LINUX_VERSION

export LC_ALL=POSIX
export PATH="$CROSS_TOOLS/bin:/usr/bin:/bin:/usr/sbin:/sbin"

log() {
  printf '[toolchain] %s\n' "$*"
}

die() {
  printf 'error: %s\n' "$*" >&2
  exit 1
}

print_common_context() {
  cat <<EOF
ROOT=$ROOT
CLFS=$CLFS
TARGET=$TARGET
BUILD=$BUILD
JOBS=$JOBS
SOURCES=$SOURCES
CROSS_TOOLS=$CROSS_TOOLS
BUILD_ROOT=$BUILD_ROOT
EOF
}

print_common_help() {
  cat <<'EOF'
可通过环境变量覆盖默认路径和版本，例如：

  ROOT=/path/to/workspace
  CLFS=/path/to/clfs-riscv64
  TARGET=riscv64-unknown-linux-gnu
  JOBS=8

脚本默认读取：
  - 源码目录: ${CLFS}/sources
  - 交叉工具前缀: ${CLFS}/cross-tools
  - 构建目录根: ${ROOT}/build-toolchain
EOF
}

ensure_layout() {
  mkdir -p \
    "$CLFS" \
    "$CLFS/bin" \
    "$CLFS/lib" \
    "$CLFS/lib64/lp64d" \
    "$CLFS/usr" \
    "$CLFS/usr/bin" \
    "$CLFS/usr/include" \
    "$CLFS/usr/lib" \
    "$CLFS/cross-tools" \
    "$SOURCES" \
    "$BUILD_ROOT"
}

require_commands() {
  local cmd
  for cmd in "$@"; do
    command -v "$cmd" >/dev/null 2>&1 || die "missing host command: $cmd"
  done
}

require_dir() {
  [[ -d "$1" ]] || die "missing directory: $1"
}

require_file() {
  [[ -e "$1" ]] || die "missing file: $1"
}

require_cross_tool() {
  [[ -x "$CROSS_TOOLS/bin/$TARGET-$1" ]] || die "missing cross tool: $CROSS_TOOLS/bin/$TARGET-$1"
}

prepare_source_tree() {
  local dir=$1
  local archive=${2:-}
  if [[ -d "$dir" ]]; then
    return
  fi
  [[ -n "$archive" ]] || die "source tree $dir does not exist and no archive was provided"
  require_file "$archive"
  tar -xf "$archive" -C "$SOURCES"
}

fresh_build_dir() {
  local name=$1
  local dir=$BUILD_ROOT/$name
  rm -rf "$dir"
  mkdir -p "$dir"
  printf '%s\n' "$dir"
}

prepare_gcc_prereqs() {
  local link_name
  for link_name in gmp mpfr mpc; do
    if [[ -d "$GCC_SRC/$link_name" && ! -L "$GCC_SRC/$link_name" ]]; then
      continue
    fi
    rm -rf "$GCC_SRC/$link_name"
  done

  [[ -e "$GCC_SRC/gmp" ]] || ln -s "../$(basename "$GMP_SRC")" "$GCC_SRC/gmp"
  [[ -e "$GCC_SRC/mpfr" ]] || ln -s "../$(basename "$MPFR_SRC")" "$GCC_SRC/mpfr"
  [[ -e "$GCC_SRC/mpc" ]] || ln -s "../$(basename "$MPC_SRC")" "$GCC_SRC/mpc"
}

check_stage_header() {
  log "$1"
  print_common_context
}
