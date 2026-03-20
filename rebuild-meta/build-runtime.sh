#!/usr/bin/env bash
set -euo pipefail

ROOT=/home/kimmy/mylinux
CLFS=$ROOT/clfs-riscv64
TARGET=riscv64-unknown-linux-gnu
JOBS=${JOBS:-$(nproc)}
QEMU=$CLFS/usr/bin/qemu-riscv64-static

export PATH="$CLFS/cross-tools/bin:/usr/bin:/bin:/usr/sbin:/sbin"

run_target() {
  LD_LIBRARY_PATH="$CLFS/lib:$CLFS/lib64/lp64d:$CLFS/usr/lib" \
    "$QEMU" -L "$CLFS" "$@"
}

restore_glibc_linker_scripts() {
  local glibc_build="$CLFS/sources/build/glibc-root"
  local script='/* GNU ld script
   Use the shared library, but some functions are only in
   the static library, so try that secondarily.  */
OUTPUT_FORMAT(elf64-littleriscv)
GROUP ( /lib64/lp64d/libc.so.6 /usr/lib/libc_nonshared.a AS_NEEDED ( /lib/ld-linux-riscv64-lp64d.so.1 ) )'

  install -Dm755 "$glibc_build/libc.so" "$CLFS/lib64/lp64d/libc.so.6"
  install -Dm755 "$glibc_build/elf/ld.so" "$CLFS/lib/ld-linux-riscv64-lp64d.so.1"
  ln -sf ../lib64/lp64d/libc.so.6 "$CLFS/lib/libc.so.6"
  ln -sf ../lib64/lp64d/libc.so.6 "$CLFS/usr/lib/libc.so.6"
  rm -f "$CLFS/lib64/lp64d/libc.so" "$CLFS/lib/libc.so" "$CLFS/usr/lib/libc.so"
  printf '%s\n' "$script" > "$CLFS/usr/lib/libc.so"
}

build_cfg() {
  local name=$1
  local src=$2
  shift 2
  rm -rf "$ROOT/build-$name"
  mkdir -p "$ROOT/build-$name"
  cd "$ROOT/build-$name"
  "$src/configure" "$@"
  make -j"$JOBS"
  make DESTDIR="$CLFS" install
}

build_cfg libxcrypt-final "$CLFS/sources/libxcrypt-4.4.38" \
  --host="$TARGET" \
  --prefix=/usr \
  --disable-static

build_cfg attr-final "$CLFS/sources/attr-2.5.2" \
  --host="$TARGET" \
  --prefix=/usr \
  --disable-static

build_cfg acl-final "$CLFS/sources/acl-2.3.2" \
  --host="$TARGET" \
  --prefix=/usr \
  --disable-static

cd "$CLFS/sources/libcap-2.73"
make clean || true
cd libcap
rm -f _makenames cap_names.h cap_names.list.h
grep -E '^#define[[:space:]]+CAP_([^[:space:]]+)[[:space:]]+[0-9]+[[:space:]]*$' \
  ../libcap/include/uapi/linux/capability.h \
  | sed \
      -e 's/^#define[[:space:]]\+/{"/' \
      -e 's/[[:space:]]*$/},/' \
      -e 's/[[:space:]]\+/",/' \
      -e 'y/ABCDEFGHIJKLMNOPQRSTUVWXYZ/abcdefghijklmnopqrstuvwxyz/' \
  > cap_names.list.h
"$TARGET-gcc" \
  -O2 -Dlinux \
  -Wall -Wwrite-strings -Wpointer-arith -Wcast-qual -Wcast-align \
  -Wstrict-prototypes -Wmissing-prototypes -Wnested-externs \
  -Winline -Wshadow -Wunreachable-code \
  -D_LARGEFILE64_SOURCE -D_FILE_OFFSET_BITS=64 \
  -I../libcap/include/uapi -I../libcap/include \
  _makenames.c -o _makenames
run_target ./_makenames > cap_names.h
cd ..
make \
  CC="$TARGET-gcc" \
  AR="$TARGET-ar" \
  RANLIB="$TARGET-ranlib" \
  OBJCOPY="$TARGET-objcopy" \
  prefix=/usr \
  lib=lib
make \
  prefix=/usr \
  lib=lib \
  DESTDIR="$CLFS" \
  install

restore_glibc_linker_scripts

build_cfg coreutils-final "$CLFS/sources/coreutils-9.5" \
  --host="$TARGET" \
  --prefix=/usr \
  --enable-install-program=hostname \
  --disable-nls

mkdir -p "$CLFS/bin"
for x in cat chmod chown cp date dd df echo false ln ls mkdir mknod mktemp mv pwd rm rmdir stty sync true uname; do
  if [ -e "$CLFS/usr/bin/$x" ]; then
    ln -sf ../usr/bin/"$x" "$CLFS/bin/$x"
  fi
done

build_cfg util-linux-final "$CLFS/sources/util-linux-2.40.2" \
  --host="$TARGET" \
  --prefix=/usr \
  --bindir=/usr/bin \
  --sbindir=/usr/sbin \
  --libdir=/usr/lib \
  --without-python \
  --without-ncurses \
  --without-readline \
  --disable-nls \
  --disable-liblastlog2 \
  --disable-makeinstall-chown \
  --disable-makeinstall-setuid

run_target "$CLFS/usr/bin/bash" --version | head -n 1
run_target "$CLFS/usr/bin/ls" --version | head -n 1
run_target "$CLFS/usr/bin/mount" --version | head -n 1

ls -l \
  "$CLFS/usr/lib/libcrypt.so"* \
  "$CLFS/usr/lib/libattr.so"* \
  "$CLFS/usr/lib/libacl.so"* \
  "$CLFS/usr/lib/libcap.so"* \
  "$CLFS/usr/lib/libmount.so"* \
  "$CLFS/usr/lib/libblkid.so"* \
  "$CLFS/usr/lib/libuuid.so"*
