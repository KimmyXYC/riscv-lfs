#!/usr/bin/env bash
set -euo pipefail

ROOT=/home/kimmy/mylinux
CLFS=${CLFS:-$ROOT/clfs-riscv64}
GITHUB_ID=${GITHUB_ID:-your_github_id}
OUT=${OUT:-$ROOT/rootfs-riscv64-lfs-${GITHUB_ID}.tar.zst}

if [[ ! -d "$CLFS" ]]; then
  echo "missing rootfs tree: $CLFS" >&2
  exit 1
fi

rm -f "$OUT" "$OUT.sha256"

tar --zstd -cpf "$OUT" \
  --exclude='./sources' \
  --exclude='./cross-tools' \
  --exclude='./tools' \
  --exclude='./etc/ssh' \
  --exclude='./etc/ssh/*' \
  --exclude='./proc/*' \
  --exclude='./sys/*' \
  --exclude='./dev/*' \
  --exclude='./run/*' \
  --exclude='./tmp/*' \
  --exclude='./usr/bin/qemu-riscv64-static' \
  -C "$CLFS" .

sha256sum "$OUT" | tee "$OUT.sha256"
echo
echo "archive: $OUT"
echo "listing preview:"
set +o pipefail
tar --zstd -tf "$OUT" | head -20
set -o pipefail
