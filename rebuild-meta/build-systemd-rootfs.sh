#!/usr/bin/env bash
set -euo pipefail

ROOT=/home/kimmy/mylinux
CLFS=$ROOT/clfs-riscv64
TARGET=riscv64-unknown-linux-gnu
JOBS=${JOBS:-$(nproc)}
QEMU=$CLFS/usr/bin/qemu-riscv64-static
PKGCONF_WRAPPER=$ROOT/rebuild-meta/pkgconf-riscv64.sh
CROSS_FILE=$ROOT/systemd-riscv64.cross

export PATH="$CLFS/cross-tools/bin:/usr/bin:/bin:/usr/sbin:/sbin"

run_target() {
  LD_LIBRARY_PATH="$CLFS/usr/lib:$CLFS/lib64/lp64d:$CLFS/lib" \
    "$QEMU" -L "$CLFS" "$@"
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

build_openssl() {
  rm -rf "$ROOT/build-openssl-final"
  mkdir -p "$ROOT/build-openssl-final"
  cd "$ROOT/build-openssl-final"
  CC="$TARGET-gcc" \
  AR="$TARGET-ar" \
  RANLIB="$TARGET-ranlib" \
  "$CLFS/sources/openssl-3.3.2/Configure" \
    linux64-riscv64 \
    --prefix=/usr \
    --openssldir=/etc/ssl \
    shared
  make CC="$TARGET-gcc" AR="$TARGET-ar" RANLIB="$TARGET-ranlib" -j"$JOBS"
  make DESTDIR="$CLFS" install_sw
}

build_kmod() {
  rm -rf "$ROOT/build-kmod-final"
  mkdir -p "$ROOT/build-kmod-final"
  cd "$ROOT/build-kmod-final"
  PKG_CONFIG="$PKGCONF_WRAPPER" \
    PKG_CONFIG_LIBDIR="$CLFS/usr/lib/pkgconfig" \
    PKG_CONFIG_PATH="$CLFS/usr/lib/pkgconfig" \
    "$CLFS/sources/kmod-33/configure" \
      --host="$TARGET" \
      --prefix=/usr \
      --disable-static \
      --disable-manpages
  make -j"$JOBS"
  make DESTDIR="$CLFS" install
}

cat > "$CROSS_FILE" <<EOF
[binaries]
c = '$CLFS/cross-tools/bin/$TARGET-gcc'
cpp = '$CLFS/cross-tools/bin/$TARGET-g++'
ar = '$CLFS/cross-tools/bin/$TARGET-ar'
strip = '$CLFS/cross-tools/bin/$TARGET-strip'
pkgconfig = '$PKGCONF_WRAPPER'

[host_machine]
system = 'linux'
cpu_family = 'riscv64'
cpu = 'riscv64'
endian = 'little'

[properties]
sys_root = '$CLFS'
pkg_config_libdir = '$CLFS/usr/lib/pkgconfig'
needs_exe_wrapper = true
EOF

if [[ "${SKIP_CORE_BUILD:-0}" != 1 ]]; then
  build_cfg pkgconf-final "$CLFS/sources/pkgconf-2.3.0" \
    --host="$TARGET" \
    --prefix=/usr \
    --disable-static

  build_cfg libffi-final "$CLFS/sources/libffi-3.4.6" \
    --host="$TARGET" \
    --prefix=/usr \
    --disable-static

  build_openssl

  build_kmod

  run_target "$CLFS/usr/bin/pkgconf" --version
  run_target "$CLFS/usr/bin/openssl" version
  run_target "$CLFS/usr/bin/kmod" --version | head -n 1

  if rg -q '^assert_cc\(__NR_' "$CLFS/sources/systemd-256.7/src/basic/missing_syscall_def.h"; then
    cp -n \
      "$CLFS/sources/systemd-256.7/src/basic/missing_syscall_def.h" \
      "$CLFS/sources/systemd-256.7/src/basic/missing_syscall_def.h.bak"
    sed -i \
      '/^assert_cc(__NR_/ s/^/\/\* /; /^\/\* assert_cc(__NR_/ s/$/ \*\//' \
      "$CLFS/sources/systemd-256.7/src/basic/missing_syscall_def.h"
  fi

  rm -rf "$ROOT/build-systemd-final"
  LDFLAGS="-Wl,-rpath-link,$CLFS/lib -Wl,-rpath-link,$CLFS/usr/lib -Wl,-rpath-link,$CLFS/lib64/lp64d -Wl,-rpath-link,$CLFS/usr/lib64/lp64d" \
  meson setup "$ROOT/build-systemd-final" "$CLFS/sources/systemd-256.7" \
    --cross-file "$CROSS_FILE" \
    --prefix=/usr \
    -Drootprefix=/usr \
    -Dsysconfdir=/etc \
    -Dlocalstatedir=/var \
    -Dmode=release \
    -Dman=disabled \
    -Dtests=false \
    -Dfirstboot=false \
    -Dhibernate=false \
    -Dmachined=false \
    -Drepart=disabled \
    -Dsysext=false \
    -Dukify=disabled

  ninja -C "$ROOT/build-systemd-final"
  DESTDIR="$CLFS" ninja -C "$ROOT/build-systemd-final" install

  run_target "$CLFS/usr/lib/systemd/systemd" --version | head -n 1
fi

mkdir -p \
  "$CLFS/bin" \
  "$CLFS/etc" \
  "$CLFS/etc/default" \
  "$CLFS/etc/systemd/system" \
  "$CLFS/etc/systemd/system/getty.target.wants" \
  "$CLFS/etc/systemd/system/sockets.target.wants" \
  "$CLFS/root" \
  "$CLFS/sbin" \
  "$CLFS/var/lib/dbus"

cat > "$CLFS/etc/fstab" <<'EOF'
proc            /proc        proc     nosuid,noexec,nodev        0 0
sysfs           /sys         sysfs    nosuid,noexec,nodev        0 0
devtmpfs        /dev         devtmpfs mode=0755,nosuid           0 0
tmpfs           /run         tmpfs    nosuid,nodev,mode=0755     0 0
tmpfs           /tmp         tmpfs    mode=1777,strictatime,nodev,nosuid 0 0
EOF

printf '%s\n' 'riscv-lfs' > "$CLFS/etc/hostname"

cat > "$CLFS/etc/hosts" <<'EOF'
127.0.0.1 localhost
127.0.1.1 riscv-lfs
::1 localhost ip6-localhost ip6-loopback
EOF

cat > "$CLFS/etc/os-release" <<'EOF'
NAME="RISC-V LFS"
VERSION="0.1"
ID=rvlfs
PRETTY_NAME="RISC-V LFS"
VERSION_ID="0.1"
HOME_URL="https://linuxfromscratch.org/"
EOF

cat > "$CLFS/etc/passwd" <<'EOF'
root:x:0:0:root:/root:/bin/bash
messagebus:x:18:18:D-Bus Message Daemon User:/run/dbus:/usr/bin/false
nobody:x:65534:65534:Unprivileged User:/:/usr/bin/false
EOF

cat > "$CLFS/etc/group" <<'EOF'
root:x:0:
tty:x:5:
messagebus:x:18:
users:x:999:
nogroup:x:65534:
EOF

: > "$CLFS/etc/machine-id"

rm -f \
  "$CLFS/bin/login" \
  "$CLFS/usr/bin/login"

"$ROOT/rebuild-meta/build-orthodox-addons.sh"

cat > "$CLFS/etc/shadow" <<'EOF'
root:$6$riscvlfs$Iyd7KjRZPByPGVWB9DRELXwvKbSC7NzrHzY8LrO2qHqHjKeMX2HmIOS5sNpsUeWyZyGKwx1zwHoGGHcOfmIOr.:20166:0:99999:7:::
messagebus:!:20166::::::
nobody:!:20166::::::
EOF

cat > "$CLFS/etc/gshadow" <<'EOF'
root:::root
tty:::
messagebus:::
users:::
nogroup:::
EOF

cat > "$CLFS/etc/nsswitch.conf" <<'EOF'
passwd: files
group: files
shadow: files
hosts: files dns
networks: files
protocols: files
services: files
ethers: files
rpc: files
EOF

cat > "$CLFS/etc/securetty" <<'EOF'
console
tty1
tty2
tty3
tty4
tty5
tty6
ttyS0
EOF

cat > "$CLFS/etc/vconsole.conf" <<'EOF'
KEYMAP=us
EOF

chmod 600 "$CLFS/etc/shadow" "$CLFS/etc/gshadow"

ln -sf ../usr/lib/systemd/systemd "$CLFS/sbin/init"
ln -sf ../usr/sbin/agetty "$CLFS/sbin/agetty"
ln -sf ../usr/bin/bash "$CLFS/bin/bash"
ln -sf bash "$CLFS/bin/sh"
ln -sf ../../bin/login "$CLFS/usr/bin/login"
ln -sf /usr/lib/systemd/system/serial-getty@.service \
  "$CLFS/etc/systemd/system/getty.target.wants/serial-getty@ttyS0.service"
ln -sf /etc/machine-id "$CLFS/var/lib/dbus/machine-id"
ln -sf /usr/lib/systemd/system/dbus.socket \
  "$CLFS/etc/systemd/system/sockets.target.wants/dbus.socket"
rm -f \
  "$CLFS/etc/systemd/system/systemd-logind.service" \
  "$CLFS/etc/systemd/system/systemd-vconsole-setup.service"

"$ROOT/rebuild-meta/build-fastfetch.sh"

run_target "$CLFS/bin/sh" -lc 'echo shell-ok'
ls -l \
  "$CLFS/usr/lib/systemd/systemd" \
  "$CLFS/sbin/init" \
  "$CLFS/sbin/agetty" \
  "$CLFS/bin/login" \
  "$CLFS/usr/bin/login" \
  "$CLFS/usr/bin/passwd" \
  "$CLFS/usr/bin/dbus-daemon" \
  "$CLFS/usr/bin/setfont" \
  "$CLFS/etc/systemd/system/getty.target.wants/serial-getty@ttyS0.service"
