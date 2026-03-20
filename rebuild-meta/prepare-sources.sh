#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
ROOT=${ROOT:-$(cd "$SCRIPT_DIR/.." && pwd)}
CLFS=${CLFS:-$ROOT/clfs-riscv64}
SOURCE_CACHE=${SOURCE_CACHE:-$ROOT/source-cache}
MANIFEST=${MANIFEST:-$SCRIPT_DIR/source-manifest.tsv}
DOWNLOAD_MISSING=1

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
    --manifest)
      MANIFEST=$2
      shift
      ;;
    --no-download)
      DOWNLOAD_MISSING=0
      ;;
    -h|--help)
      cat <<'EOF'
Usage: prepare-sources.sh [--root PATH] [--clfs PATH] [--source-cache PATH] [--manifest FILE] [--no-download]

Synchronize source archives into ${CLFS}/sources. The script first reuses
archives from source-cache and only downloads missing ones if allowed.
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

mkdir -p "$SOURCE_CACHE" "$CLFS/sources"

copy_into_sources() {
  local archive=$1
  if ln -f "$SOURCE_CACHE/$archive" "$CLFS/sources/$archive" 2>/dev/null; then
    return
  fi
  cp -af "$SOURCE_CACHE/$archive" "$CLFS/sources/$archive"
}

copied=0
downloaded=0
skipped=0

while IFS=$'\t' read -r archive url; do
  [[ -z "$archive" ]] && continue
  [[ "$archive" =~ ^# ]] && continue

  if [[ -f "$CLFS/sources/$archive" ]]; then
    printf '[skip] %s already exists in sources\n' "$archive"
    skipped=$((skipped + 1))
    continue
  fi

  if [[ -f "$SOURCE_CACHE/$archive" ]]; then
    copy_into_sources "$archive"
    printf '[copy] %s\n' "$archive"
    copied=$((copied + 1))
    continue
  fi

  if [[ "$DOWNLOAD_MISSING" -ne 1 ]]; then
    printf '[missing] %s\n' "$archive" >&2
    exit 1
  fi

  printf '[download] %s\n' "$archive"
  curl -L "$url" -o "$SOURCE_CACHE/$archive"
  copy_into_sources "$archive"
  downloaded=$((downloaded + 1))
done < "$MANIFEST"

printf 'copied=%d downloaded=%d skipped=%d\n' "$copied" "$downloaded" "$skipped"
