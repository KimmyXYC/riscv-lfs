#!/usr/bin/env bash
set -euo pipefail

ROOT=/home/kimmy/mylinux
CLFS=$ROOT/clfs-riscv64
TARGET=riscv64-unknown-linux-gnu
JOBS=${JOBS:-$(nproc)}
PKGCONF_WRAPPER=$ROOT/rebuild-meta/pkgconf-riscv64.sh
CROSS_FILE=$ROOT/systemd-riscv64.cross

export PATH="$CLFS/cross-tools/bin:/usr/bin:/bin:/usr/sbin:/sbin"

rewrite_la_for_sysroot() {
  local la
  shopt -s nullglob
  for la in "$CLFS"/usr/lib/*.la; do
    sed -i \
      -e "s| /usr/lib/| $CLFS/usr/lib/|g" \
      -e "s|^libdir='/usr/lib'|libdir='$CLFS/usr/lib'|" \
      "$la"
  done
  shopt -u nullglob
}

prune_la_archives() {
  find "$CLFS/usr/lib" "$CLFS/lib" -maxdepth 1 -type f -name '*.la' -delete
}

fetch_unpack() {
  local archive=$1
  local url=$2
  local srcdir=$3

  if [[ ! -f "$CLFS/sources/$archive" ]]; then
    curl -L "$url" -o "$CLFS/sources/$archive"
  fi

  if [[ ! -d "$CLFS/sources/$srcdir" ]]; then
    tar -xf "$CLFS/sources/$archive" -C "$CLFS/sources"
  fi
}

build_cfg() {
  local name=$1
  local src=$2
  shift 2
  rm -rf "$ROOT/build-$name"
  mkdir -p "$ROOT/build-$name"
  cd "$ROOT/build-$name"
  PKG_CONFIG="$PKGCONF_WRAPPER" \
    PKG_CONFIG_LIBDIR="$CLFS/usr/lib/pkgconfig:$CLFS/usr/share/pkgconfig" \
    PKG_CONFIG_PATH="$CLFS/usr/lib/pkgconfig:$CLFS/usr/share/pkgconfig" \
    "$src/configure" "$@"
  make -j"$JOBS"
  make DESTDIR="$CLFS" install
}

build_dbus() {
  rm -rf "$ROOT/build-dbus-final"
  meson setup "$ROOT/build-dbus-final" "$CLFS/sources/dbus-1.16.2" \
    --cross-file "$CROSS_FILE" \
    --prefix=/usr \
    --buildtype=release \
    --wrap-mode=nofallback \
    -Dapparmor=disabled \
    -Ddoxygen_docs=disabled \
    -Dducktype_docs=disabled \
    -Dlaunchd=disabled \
    -Dlibaudit=disabled \
    -Dmodular_tests=disabled \
    -Dqt_help=disabled \
    -Dselinux=disabled \
    -Dsystemd=enabled \
    -Dsystemd_system_unitdir=/usr/lib/systemd/system \
    -Dsystemd_user_unitdir=/usr/lib/systemd/user \
    -Dx11_autolaunch=disabled \
    -Dxml_docs=disabled
  ninja -C "$ROOT/build-dbus-final"
  DESTDIR="$CLFS" ninja -C "$ROOT/build-dbus-final" install
}

fetch_unpack shadow-4.18.0.tar.xz \
  https://github.com/shadow-maint/shadow/releases/download/4.18.0/shadow-4.18.0.tar.xz \
  shadow-4.18.0

fetch_unpack dbus-1.16.2.tar.xz \
  https://dbus.freedesktop.org/releases/dbus/dbus-1.16.2.tar.xz \
  dbus-1.16.2

fetch_unpack kbd-2.8.0.tar.xz \
  https://www.kernel.org/pub/linux/utils/kbd/kbd-2.8.0.tar.xz \
  kbd-2.8.0

fetch_unpack expat-2.7.1.tar.xz \
  https://github.com/libexpat/libexpat/releases/download/R_2_7_1/expat-2.7.1.tar.xz \
  expat-2.7.1

fetch_unpack libbsd-0.12.2.tar.xz \
  https://libbsd.freedesktop.org/releases/libbsd-0.12.2.tar.xz \
  libbsd-0.12.2

fetch_unpack libmd-1.1.0.tar.xz \
  https://ftp.debian.org/debian/pool/main/libm/libmd/libmd_1.1.0.orig.tar.xz \
  libmd-1.1.0

build_cfg expat-final "$CLFS/sources/expat-2.7.1" \
  --host="$TARGET" \
  --prefix=/usr \
  --disable-static \
  --without-docbook \
  --without-examples \
  --without-tests

build_cfg libmd-final "$CLFS/sources/libmd-1.1.0" \
  --host="$TARGET" \
  --prefix=/usr \
  --disable-static
rewrite_la_for_sysroot

build_cfg libbsd-final "$CLFS/sources/libbsd-0.12.2" \
  --host="$TARGET" \
  --prefix=/usr \
  --disable-static
rewrite_la_for_sysroot

build_cfg shadow-final "$CLFS/sources/shadow-4.18.0" \
  --host="$TARGET" \
  --prefix=/usr \
  --sysconfdir=/etc \
  --disable-static \
  --with-group-name-max-length=32 \
  --with-libpam=no
rewrite_la_for_sysroot

build_cfg kbd-final "$CLFS/sources/kbd-2.8.0" \
  --host="$TARGET" \
  --prefix=/usr \
  --disable-nls \
  --disable-tests \
  --disable-vlock
rewrite_la_for_sysroot

build_dbus
prune_la_archives

ls -l \
  "$CLFS/bin/login" \
  "$CLFS/usr/bin/passwd" \
  "$CLFS/usr/bin/dbus-daemon" \
  "$CLFS/usr/bin/loadkeys" \
  "$CLFS/usr/bin/setfont"
