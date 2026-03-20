set(CMAKE_SYSTEM_NAME Linux)
set(CMAKE_SYSTEM_PROCESSOR riscv64)
set(CMAKE_TRY_COMPILE_TARGET_TYPE STATIC_LIBRARY)

set(CMAKE_SYSROOT "/home/kimmy/mylinux/clfs-riscv64")
set(CMAKE_C_COMPILER "/home/kimmy/mylinux/clfs-riscv64/cross-tools/bin/riscv64-unknown-linux-gnu-gcc")
set(CMAKE_FIND_ROOT_PATH "/home/kimmy/mylinux/clfs-riscv64")

set(CMAKE_C_FLAGS_INIT "--sysroot=/home/kimmy/mylinux/clfs-riscv64")
set(CMAKE_EXE_LINKER_FLAGS_INIT "-Wl,-rpath-link,/home/kimmy/mylinux/clfs-riscv64/lib -Wl,-rpath-link,/home/kimmy/mylinux/clfs-riscv64/usr/lib -Wl,-rpath-link,/home/kimmy/mylinux/clfs-riscv64/lib64/lp64d")

set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE ONLY)

set(PKG_CONFIG_EXECUTABLE "/home/kimmy/mylinux/rebuild-meta/pkgconf-riscv64.sh")
