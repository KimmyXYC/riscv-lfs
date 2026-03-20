#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
ROOT=${ROOT:-$(cd "$SCRIPT_DIR/.." && pwd)}
CLFS=${CLFS:-$ROOT/clfs-riscv64}
SOURCE_CACHE=${SOURCE_CACHE:-$ROOT/source-cache}
COPY_QEMU=1
ENABLE_BINFMT=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --root)
      ROOT=$2
      shift
      ;;
    --clfs)
      CLFS=$2
      shift
      ;;
    --source-cache)
      SOURCE_CACHE=$2
      shift
      ;;
    --no-copy-qemu)
      COPY_QEMU=0
      ;;
    --enable-binfmt)
      ENABLE_BINFMT=1
      ;;
    -h|--help)
      cat <<'EOF'
Usage: prepare-workspace.sh [--root PATH] [--clfs PATH] [--source-cache PATH] [--no-copy-qemu] [--enable-binfmt]

Prepare directory layout, copy qemu-riscv64-static into the target rootfs,
and optionally enable the binfmt registration on the host.
EOF
      exit 0
      ;;
    *)
      echo "unknown argument: $1" >&2
      exit 1
      ;;
  esac
  shift
done

run_as_root() {
  if [[ $(id -u) -eq 0 ]]; then
    "$@"
  else
    sudo "$@"
  fi
}

mkdir -p \
  "$ROOT/backups" \
  "$SOURCE_CACHE" \
  "$CLFS" \
  "$CLFS/bin" \
  "$CLFS/etc" \
  "$CLFS/lib" \
  "$CLFS/sbin" \
  "$CLFS/sources" \
  "$CLFS/tools" \
  "$CLFS/cross-tools" \
  "$CLFS/usr/bin" \
  "$CLFS/usr/lib" \
  "$CLFS/var"

if [[ "$COPY_QEMU" -eq 1 ]]; then
  if command -v qemu-riscv64-static >/dev/null 2>&1; then
    install -Dm755 "$(command -v qemu-riscv64-static)" "$CLFS/usr/bin/qemu-riscv64-static"
  else
    echo "warning: qemu-riscv64-static not found on host, skipped copy" >&2
  fi
fi

if [[ "$ENABLE_BINFMT" -eq 1 ]]; then
  if command -v update-binfmts >/dev/null 2>&1; then
    run_as_root update-binfmts --enable qemu-riscv64
  elif command -v systemctl >/dev/null 2>&1; then
    run_as_root systemctl restart systemd-binfmt
  else
    echo "warning: neither update-binfmts nor systemctl is available; register binfmt manually" >&2
  fi
fi

printf 'ROOT=%s\n' "$ROOT"
printf 'CLFS=%s\n' "$CLFS"
printf 'SOURCE_CACHE=%s\n' "$SOURCE_CACHE"
printf 'qemu=%s\n' "${CLFS}/usr/bin/qemu-riscv64-static"
printf 'sources=%s\n' "${CLFS}/sources"
