#!/usr/bin/env bash
set -euo pipefail

MODE=print

while [[ $# -gt 0 ]]; do
  case "$1" in
    --print)
      MODE=print
      ;;
    --install)
      MODE=install
      ;;
    --check)
      MODE=check
      ;;
    -h|--help)
      cat <<'EOF'
Usage: install-host-deps.sh [--print|--install|--check]

  --print    Print the package list and install command. Default.
  --install  Install packages on the host.
  --check    Check whether required host commands already exist.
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

APT_PACKAGES=(
  build-essential
  git
  curl
  wget
  rsync
  zstd
  xz-utils
  bzip2
  file
  gawk
  bison
  flex
  texinfo
  bc
  python3
  python3-pip
  cmake
  ninja-build
  meson
  pkg-config
  qemu-system-misc
  qemu-user-static
  binfmt-support
  e2fsprogs
  sudo
  util-linux
  libelf-dev
  libssl-dev
)

DNF_PACKAGES=(
  gcc
  gcc-c++
  make
  git
  curl
  wget
  rsync
  zstd
  xz
  bzip2
  file
  gawk
  bison
  flex
  texinfo
  bc
  python3
  cmake
  ninja-build
  meson
  pkgconf-pkg-config
  qemu-system-riscv
  qemu-user-static
  qemu-user-binfmt
  e2fsprogs
  sudo
  util-linux
  elfutils-libelf-devel
  openssl-devel
)

PACMAN_PACKAGES=(
  base-devel
  git
  curl
  wget
  rsync
  zstd
  xz
  bzip2
  file
  gawk
  bison
  flex
  texinfo
  bc
  python
  cmake
  ninja
  meson
  pkgconf
  qemu-system-riscv
  qemu-user-static
  e2fsprogs
  sudo
  util-linux
  openssl
  libelf
)

REQUIRED_COMMANDS=(
  bash
  gcc
  g++
  make
  git
  curl
  rsync
  zstd
  python3
  cmake
  meson
  ninja
  qemu-system-riscv64
  qemu-riscv64-static
  mkfs.ext4
  mount
  umount
)

detect_pm() {
  if command -v apt-get >/dev/null 2>&1; then
    echo apt
    return
  fi
  if command -v dnf >/dev/null 2>&1; then
    echo dnf
    return
  fi
  if command -v pacman >/dev/null 2>&1; then
    echo pacman
    return
  fi
  echo unknown
}

run_as_root() {
  if [[ $(id -u) -eq 0 ]]; then
    "$@"
  else
    sudo "$@"
  fi
}

print_install_command() {
  local pm=$1
  case "$pm" in
    apt)
      printf 'sudo apt-get update && sudo apt-get install -y'
      printf ' %q' "${APT_PACKAGES[@]}"
      printf '\n'
      ;;
    dnf)
      printf 'sudo dnf install -y'
      printf ' %q' "${DNF_PACKAGES[@]}"
      printf '\n'
      ;;
    pacman)
      printf 'sudo pacman -S --needed'
      printf ' %q' "${PACMAN_PACKAGES[@]}"
      printf '\n'
      ;;
    *)
      echo "unsupported package manager; install the tools listed in REQUIRED_COMMANDS manually" >&2
      return 1
      ;;
  esac
}

install_packages() {
  local pm=$1
  case "$pm" in
    apt)
      run_as_root apt-get update
      run_as_root apt-get install -y "${APT_PACKAGES[@]}"
      ;;
    dnf)
      run_as_root dnf install -y "${DNF_PACKAGES[@]}"
      ;;
    pacman)
      run_as_root pacman -S --needed "${PACMAN_PACKAGES[@]}"
      ;;
    *)
      echo "unsupported package manager" >&2
      return 1
      ;;
  esac
}

check_commands() {
  local missing=0
  local cmd
  for cmd in "${REQUIRED_COMMANDS[@]}"; do
    if command -v "$cmd" >/dev/null 2>&1; then
      printf '[ok] %s\n' "$cmd"
    else
      printf '[missing] %s\n' "$cmd"
      missing=1
    fi
  done

  if command -v update-binfmts >/dev/null 2>&1; then
    printf '[ok] %s\n' update-binfmts
  else
    printf '[warn] %s\n' "update-binfmts not found; binfmt may need manual registration"
  fi

  return "$missing"
}

PM=$(detect_pm)

case "$MODE" in
  print)
    echo "detected package manager: $PM"
    print_install_command "$PM"
    ;;
  install)
    echo "detected package manager: $PM"
    install_packages "$PM"
    ;;
  check)
    check_commands
    ;;
esac
