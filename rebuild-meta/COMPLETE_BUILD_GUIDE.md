# RISC-V LFS 完整构建总文档

## 1. 文档目标

本文档按实际构建顺序重新组织成一条完整链路：

1. 宿主机准备
2. 工作区初始化
3. 源码缓存同步
4. 教程前半段 `toolchain / glibc` 主线
5. 最小用户态与分流选择
6. `systemd` 根文件系统收尾
7. 内核、镜像、rootfs 打包与 QEMU 验证

适用场景：

- 你要在当前工作区从头复现一套可交付的 `glibc + systemd` RISC-V 系统
- 你已经完成一部分教程，但希望用一篇文档把剩余链路串起来
- 你要理解这套工作区里各个脚本之间到底是什么关系

## 2. 交付目标

最终系统需要达到这些验收点：

- 能用 `qemu-system-riscv64` 正常启动
- `PID 1` 是 `systemd`
- 串口出现 `riscv-lfs login:`
- 可以用真实 `shadow` 登录链路登录
- `dbus`、`kbd` 已补齐
- `systemd-logind` 和 `systemd-vconsole-setup` 不再被 mask
- 进入系统后可以直接执行 `fastfetch`
- 可以导出 `Image`、`riscv-lfs.img` 和 `rootfs.tar.zst`

## 3. 技术基线与目录布局

### 3.1 技术基线

当前工作区默认使用并已经验证过的版本：

- QEMU: `>= 8.0`
- Binutils: `2.42`
- GCC: `13.2.0`
- glibc: `2.40`
- Linux headers / kernel source: `6.6.21`
- Init: `systemd`
- 用户态主线: `bash + coreutils + util-linux`
- 目标三元组: `riscv64-unknown-linux-gnu`
- ISA / ABI: `rv64gc` + `lp64d`
- 页大小约束: `4KB`

### 3.2 当前工作区目录

```text
/home/kimmy/mylinux
├── clfs-riscv64/                    # 目标 sysroot / 最终 rootfs 源目录
├── source-cache/                    # 源码归档缓存
├── build-toolchain/                 # 前半段 toolchain/glibc 构建目录
├── build-*/                         # 其他包的构建目录
├── rebuild-meta/                    # 文档、脚本、配置
├── Image                            # 最终内核镜像
├── riscv-lfs.img                    # ext4 根盘镜像
└── rootfs-riscv64-lfs-*.tar.zst     # 发布版 rootfs
```

关键点：

- `clfs-riscv64/` 既是 sysroot，也是最终 rootfs 的源目录
- `clfs-riscv64/cross-tools/` 放宿主机可执行的交叉工具链
- `clfs-riscv64/tools/` 预留给更原始的 CLFS 临时系统路线
- `clfs-riscv64/sources/` 放源码和已解压源码树

### 3.3 初建与重建共用的前置操作

这一节不是某一次“重建特例”，而是第一次从零开始构建和后续重建都应该先完成的共通准备。把这部分做扎实，后面的 `toolchain -> glibc -> userspace -> systemd -> kernel -> image` 主线才不容易在中途被宿主污染、目录混用或错误判断拖垮。

#### 3.3.1 先锁定“不变量”

在真正运行脚本之前，先把这些关键信息定死，不要在中途随意变动：

- 目标三元组：`riscv64-unknown-linux-gnu`
- ISA / ABI：`rv64gc` + `lp64d`
- C 库：`glibc`
- init：`systemd`
- 内核版本、GCC 版本、Binutils 版本、glibc 版本
- 最终交付物形式：`Image`、`riscv-lfs.img`、`rootfs.tar.zst`
- 验证方式：`qemu-system-riscv64` + 串口输出 + `systemd` 成为 `PID 1`

为什么要先锁定这些“不变量”：

- 交叉工具链、动态链接器、ABI、库路径是一条链，任何一环中途切换，前面产物都可能一起失效
- 初建时如果边做边改目标，最后很难判断是“脚本错了”还是“目标已经变了”
- 重建时如果不先和最初的目标对齐，就会把“修现状”误当成“复现实验”

#### 3.3.2 把宿主机运行条件看成构建输入的一部分

这套系统虽然目标是 `riscv64`，但绝大多数构建动作实际发生在宿主机上，所以宿主机状态本身就是构建输入。初建和重建都建议先确认：

- 有足够磁盘空间
- 有足够内存和 swap
- 有 `sudo` / 挂载 loop 镜像的权限
- 网络可用，至少能从缓存缺失时补齐源码
- 宿主机时间正常，否则日志时间线和增量构建判断会混乱

如果你在 WSL 里操作，额外建议：

- 工作区尽量放在 Linux 文件系统里，例如 `/home/kimmy/mylinux`
- 不要把主工作区直接放在 `/mnt/c/...` 这类 NTFS 挂载路径上
- 软链接、权限位、时间戳和大小写行为最好都在 ext4 语义下完成

最小检查可以先跑：

```bash
df -h
free -h
uname -a
command -v qemu-system-riscv64
command -v qemu-riscv64-static
command -v meson
command -v ninja
```

#### 3.3.3 明确“什么属于最终系统，什么只是构建现场”

这是初建时最容易忽略、重建时最容易付出代价的一点。必须从一开始就把下面几类目录分开看：

- 最终系统的一部分：`${CLFS}/bin`、`${CLFS}/sbin`、`${CLFS}/lib*`、`${CLFS}/usr`、`${CLFS}/etc`、`${CLFS}/var`
- 构建中间产物：`${ROOT}/build-*`
- 目标源码树：`${CLFS}/sources`
- 宿主交叉工具链：`${CLFS}/cross-tools`
- 过渡性 CLFS 路线目录：`${CLFS}/tools`

这条边界决定了很多后续行为：

- 打 `initramfs` 或导出 `rootfs.tar.zst` 时，不能把 `sources/`、`cross-tools/`、`tools/` 无脑打进去
- 判断“系统是否已安装完整”时，要看标准目录，不要被 `build-*` 里的临时产物误导
- 修运行时问题时，优先检查最终 rootfs 里的文件，而不是先相信构建目录里的文件

一句话概括：`编出来了` 和 `装进最终系统了` 不是一回事。

#### 3.3.4 开工前先建立统一环境变量和日志出口

不管是第一次构建还是后面重建，建议先统一这几个变量：

```bash
export ROOT=/home/kimmy/mylinux
export CLFS=${ROOT}/clfs-riscv64
export TARGET=riscv64-unknown-linux-gnu
export PATH="${CLFS}/cross-tools/bin:/usr/bin:/bin:/usr/sbin:/sbin"
```

同时建议预先创建这些目录：

```bash
mkdir -p "${ROOT}/logs"
mkdir -p "${ROOT}/backups"
mkdir -p "${ROOT}/source-cache"
```

原因很直接：

- 统一变量可以减少手工命令和脚本之间的路径偏差
- `logs/` 让失败日志可以长期保留，便于对比初建与重建差异
- `backups/` 让关键配置文件或补丁前版本有地方落盘
- `source-cache/` 可以把“下载成功过一次”变成可复用资产

如果你手工执行关键步骤，建议至少这样留痕：

```bash
some-command 2>&1 | tee "${ROOT}/logs/some-command.log"
```

#### 3.3.5 初建和重建都要先做一次“输入资产盘点”

这里的输入资产包括：

- 宿主依赖是否齐全
- 工作区目录是否存在
- `qemu-riscv64-static` 是否已复制/可复制
- `binfmt` 是否能启用
- 源码缓存是否已经存在
- 关键 tarball 是否齐全
- 当前是否有旧的构建目录、旧镜像、旧 rootfs 包残留

建议先按顺序做：

1. 跑宿主依赖检查脚本
2. 跑工作区初始化脚本
3. 跑源码缓存同步脚本
4. 再进入 `toolchain/glibc` 主线

也就是说，哪怕你是“从零开始”的第一次构建，也不要跳过这三个阶段：

- `install-host-deps.sh`
- `prepare-workspace.sh`
- `prepare-sources.sh`

它们不是“重建专用脚本”，而是把整个工程从手工状态拉回可重复状态的公共入口。

#### 3.3.6 先区分宿主依赖、目标依赖、运行时依赖

很多最费时间的误判，都来自把这三类依赖混在一起：

- 宿主依赖：为了让编译系统能运行，例如 `meson`、`ninja`、`pkg-config`、`qemu-riscv64-static`
- 目标依赖：编译到 RISC-V rootfs 里的库和程序，例如 `glibc`、`util-linux`、`shadow`
- 运行时依赖：系统真正启动时要能被 loader 找到的东西，例如动态链接器、`libc.so.6`、`libsystemd-core-256.so`

初建时要建立这种分类意识，重建时才能快速判断：

- 当前报错是宿主没装工具
- 还是 target sysroot 少了库
- 还是 rootfs 里安装位置/软链接不对

这会直接决定你应该：

- 安装宿主包
- 重跑某个目标包构建
- 还是修最终 rootfs 的文件布局

#### 3.3.7 不要把“补丁”和“手改”留在空气里

初建时最容易做的坏习惯，是直接进源码树手改一行然后继续；重建时最痛苦的事情，就是忘了当初改过什么。

共同建议：

- 能脚本化就脚本化
- 能形成 patch 就形成 patch
- 至少把手工修改记录到 `rebuild-meta/` 里
- 对于影响最终行为的修改，记录“为什么改”和“改完验证了什么”

尤其是下面这些改动，必须可追溯：

- `systemd` 源码 patch
- 内核配置改动
- rootfs 里的关键符号链接修正
- `/sbin/init`、`machine-id`、`fstab`、`os-release` 这类启动链路关键文件

#### 3.3.8 在进入主线前先定义“通过标准”

初建和重建的共同问题是：很多时候大家会一路做下去，但没有阶段性验收点，直到最后启动失败才回头。更稳的做法是提前定义每一段的通过标准：

- 宿主阶段通过：依赖检查脚本通过，QEMU 和基础构建工具都存在
- 工作区阶段通过：`${CLFS}` 目录结构完整，`qemu-riscv64-static` 就位，`binfmt` 可用
- 源码阶段通过：关键 tarball 已落到 `${CLFS}/sources`
- toolchain 阶段通过：`${TARGET}-gcc`、`${TARGET}-ld`、headers、glibc 都在预期位置
- userspace 阶段通过：核心命令、共享库、`shadow` 链路完整
- boot 阶段通过：`systemd` 成为 `PID 1`，串口 getty 正常，能登录

只有先定义这些检查点，后面出现错误时才能知道“失败在第几层”，而不是把所有问题都归到最后的 QEMU 启动上。

#### 3.3.9 一个推荐的“真正开工前”最小清单

第一次构建和后续重建，都建议在进入第 5 节前至少完成下面这个清单：

```bash
export ROOT=/home/kimmy/mylinux
export CLFS=${ROOT}/clfs-riscv64
export TARGET=riscv64-unknown-linux-gnu
export PATH="${CLFS}/cross-tools/bin:/usr/bin:/bin:/usr/sbin:/sbin"

"${ROOT}/rebuild-meta/install-host-deps.sh" --check
"${ROOT}/rebuild-meta/prepare-workspace.sh" --enable-binfmt
"${ROOT}/rebuild-meta/prepare-sources.sh"

test -d "${CLFS}"
test -d "${CLFS}/sources"
test -x "${CLFS}/usr/bin/qemu-riscv64-static"
test -f "${CLFS}/sources/binutils-2.42.tar.xz"
test -f "${CLFS}/sources/gcc-13.2.0.tar.xz"
test -f "${CLFS}/sources/glibc-2.40.tar.xz"
test -f "${CLFS}/sources/linux-6.6.21.tar.xz"
```

如果这一组检查还没通过，就先不要着急进入 `toolchain / glibc` 主线。因为那时你遇到的大多数问题，往往并不是“编译本身太难”，而是更早的输入条件还没收紧。

## 4. 自动化边界

### 4.1 已脚本化的部分

- 宿主机依赖安装建议
- 工作区初始化
- `qemu-riscv64-static` 复制
- `binfmt` 启用
- 源码缓存同步
- `binutils` pass 1
- `gcc` pass 1
- Linux headers
- `glibc`
- 完整版 GCC
- 最小 `systemd` 根文件系统收尾
- `shadow` / `dbus` / `kbd` 补齐
- 上游 `fastfetch` 构建
- 内核 `Image` 构建
- ext4 镜像生成
- `rootfs` 打包
- QEMU 启动验证

### 4.2 仍建议按教程主线理解后再执行的部分

- `${CLFS}/tools` 临时系统的完整维护
- chroot 后更原始的基础包主线
- `systemd` 更深度的功能取舍与裁剪
- 网络、包管理器、图形、多媒体等题目目标外能力

原因很简单：这些步骤不是不能自动化，而是当前工作区已经有一条更稳、更贴合本题目标的收尾链路。强行把所有路线揉成一种，会让排障反而更难。

## 5. 第一阶段：宿主机准备

脚本：

```bash
/home/kimmy/mylinux/rebuild-meta/install-host-deps.sh
```

常用命令：

```bash
/home/kimmy/mylinux/rebuild-meta/install-host-deps.sh --check
/home/kimmy/mylinux/rebuild-meta/install-host-deps.sh --print
/home/kimmy/mylinux/rebuild-meta/install-host-deps.sh --install
```

这一步要解决的是宿主机依赖，而不是目标系统依赖。重点包括：

- 编译工具：`gcc`、`g++`、`make`
- 构建工具：`cmake`、`meson`、`ninja`
- 辅助工具：`curl`、`rsync`、`zstd`、`tar`
- QEMU：`qemu-system-riscv64`、`qemu-riscv64-static`
- 镜像工具：`mkfs.ext4`、`mount`、`umount`

如果你在 Ubuntu / Debian 上复刻，建议至少先执行一次：

```bash
/home/kimmy/mylinux/rebuild-meta/install-host-deps.sh --check
/home/kimmy/mylinux/rebuild-meta/install-host-deps.sh --print
```

## 6. 第二阶段：初始化工作区

脚本：

```bash
/home/kimmy/mylinux/rebuild-meta/prepare-workspace.sh
```

推荐用法：

```bash
/home/kimmy/mylinux/rebuild-meta/prepare-workspace.sh --enable-binfmt
```

它会自动完成：

- 创建 `clfs-riscv64/` 基础目录
- 创建 `source-cache/`
- 创建 `backups/`
- 把宿主机的 `qemu-riscv64-static` 复制到 `${CLFS}/usr/bin/`
- 尝试启用 `qemu-riscv64` 的 `binfmt`

常见变体：

```bash
/home/kimmy/mylinux/rebuild-meta/prepare-workspace.sh
/home/kimmy/mylinux/rebuild-meta/prepare-workspace.sh --no-copy-qemu
```

## 7. 第三阶段：准备源码缓存

脚本：

```bash
/home/kimmy/mylinux/rebuild-meta/prepare-sources.sh
```

源码清单：

```text
/home/kimmy/mylinux/rebuild-meta/source-manifest.tsv
```

推荐用法：

```bash
/home/kimmy/mylinux/rebuild-meta/prepare-sources.sh
```

工作逻辑：

1. 先看 `${CLFS}/sources` 里是否已经有归档
2. 没有就复用 `source-cache/`
3. 缓存也没有才按 manifest 下载

只允许使用本地缓存时：

```bash
/home/kimmy/mylinux/rebuild-meta/prepare-sources.sh --no-download
```

## 8. 第四阶段：进入前半段 `toolchain / glibc` 主线

这一步对应 `RISC-V-From-Scratch` 前半段最关键的交叉工具链和 C 库阶段。

相关脚本：

- `/home/kimmy/mylinux/rebuild-meta/build-binutils-pass1.sh`
- `/home/kimmy/mylinux/rebuild-meta/build-gcc-pass1.sh`
- `/home/kimmy/mylinux/rebuild-meta/install-linux-headers.sh`
- `/home/kimmy/mylinux/rebuild-meta/build-glibc-mainline.sh`
- `/home/kimmy/mylinux/rebuild-meta/build-gcc-final.sh`
- `/home/kimmy/mylinux/rebuild-meta/build-toolchain-mainline.sh`

### 8.1 先做的检查

```bash
export ROOT=/home/kimmy/mylinux
export CLFS=${ROOT}/clfs-riscv64
export PATH="${CLFS}/cross-tools/bin:/usr/bin:/bin:/usr/sbin:/sbin"

test -d "${CLFS}/sources"
test -x "${CLFS}/usr/bin/qemu-riscv64-static"
test -f "${CLFS}/sources/binutils-2.42.tar.xz"
test -f "${CLFS}/sources/gcc-13.2.0.tar.xz"
test -f "${CLFS}/sources/glibc-2.40.tar.xz"
test -f "${CLFS}/sources/linux-6.6.21.tar.xz"
```

### 8.2 最推荐的执行方式

如果你只想按当前工作区默认版本一口气打通前半段，直接执行：

```bash
/home/kimmy/mylinux/rebuild-meta/build-toolchain-mainline.sh
```

如果你只想重跑单个阶段：

```bash
/home/kimmy/mylinux/rebuild-meta/build-binutils-pass1.sh
/home/kimmy/mylinux/rebuild-meta/build-gcc-pass1.sh
/home/kimmy/mylinux/rebuild-meta/install-linux-headers.sh
/home/kimmy/mylinux/rebuild-meta/build-glibc-mainline.sh
/home/kimmy/mylinux/rebuild-meta/build-gcc-final.sh
```

构建目录默认在：

```text
/home/kimmy/mylinux/build-toolchain/
```

源码目录默认不会被删除，这样更利于保留 patch、`config.log` 和调试现场。

### 8.3 手动执行时统一的环境变量

下面所有手动命令默认都先带上：

```bash
export ROOT=/home/kimmy/mylinux
export CLFS=${ROOT}/clfs-riscv64
export TARGET=riscv64-unknown-linux-gnu
export PATH="${CLFS}/cross-tools/bin:/usr/bin:/bin:/usr/sbin:/sbin"
```

### 8.4 `binutils` pass 1

脚本：

```bash
/home/kimmy/mylinux/rebuild-meta/build-binutils-pass1.sh
```

手动命令：

```bash
mkdir -p "${ROOT}/build-toolchain/binutils-pass1-manual"
cd "${ROOT}/build-toolchain/binutils-pass1-manual"

"${CLFS}/sources/binutils-2.42/configure" \
  --prefix="${CLFS}/cross-tools" \
  --target="${TARGET}" \
  --with-sysroot="${CLFS}" \
  --disable-nls \
  --disable-werror

make -j"$(nproc)"
make install
```

目的：

- 先把 `as`、`ld`、`objdump`、`readelf` 这批最基础的目标工具放进 `${CLFS}/cross-tools/bin`
- 它们运行在宿主机上，但处理的是 `riscv64` 目标文件
- `--with-sysroot=${CLFS}` 决定了后面整个工具链的目标根目录视角

验收：

```bash
ls "${CLFS}/cross-tools/bin/${TARGET}-ld"
ls "${CLFS}/cross-tools/bin/${TARGET}-as"
```

### 8.5 GCC pass 1

脚本：

```bash
/home/kimmy/mylinux/rebuild-meta/build-gcc-pass1.sh
```

手动命令：

```bash
cd "${CLFS}/sources/gcc-13.2.0"
ln -sfn ../gmp-6.3.0 gmp
ln -sfn ../mpfr-4.2.1 mpfr
ln -sfn ../mpc-1.3.1 mpc

mkdir -p "${ROOT}/build-toolchain/gcc-pass1-manual"
cd "${ROOT}/build-toolchain/gcc-pass1-manual"

"${CLFS}/sources/gcc-13.2.0/configure" \
  --prefix="${CLFS}/cross-tools" \
  --build="$(gcc -dumpmachine)" \
  --host="$(gcc -dumpmachine)" \
  --target="${TARGET}" \
  --with-sysroot="${CLFS}" \
  --with-newlib \
  --without-headers \
  --with-arch=rv64gc \
  --with-abi=lp64d \
  --enable-languages=c \
  --disable-nls \
  --disable-shared \
  --disable-threads \
  --disable-multilib \
  --disable-libatomic \
  --disable-libgomp \
  --disable-libquadmath \
  --disable-libsanitizer \
  --disable-libssp \
  --disable-libvtv

make -j"$(nproc)" all-gcc
make -j"$(nproc)" all-target-libgcc
make install-gcc
make install-target-libgcc
```

目的：

- 先得到一个不依赖 `glibc` 的最小 C 交叉编译器
- 它足够拿来编 Linux headers 之后的 `glibc`
- `rv64gc + lp64d` 固定了主线所需的 ISA / ABI 约束

验收：

```bash
"${CLFS}/cross-tools/bin/${TARGET}-gcc" -v
```

### 8.6 Linux headers

脚本：

```bash
/home/kimmy/mylinux/rebuild-meta/install-linux-headers.sh
```

手动命令：

```bash
mkdir -p "${ROOT}/build-toolchain/linux-headers-manual/headers"
cd "${CLFS}/sources/linux-6.6.21"

make ARCH=riscv mrproper
make ARCH=riscv headers_install \
  INSTALL_HDR_PATH="${ROOT}/build-toolchain/linux-headers-manual/headers"

rsync -a \
  "${ROOT}/build-toolchain/linux-headers-manual/headers/include/" \
  "${CLFS}/usr/include/"
```

目的：

- 把用户态需要的 UAPI 头文件装进 `${CLFS}/usr/include`
- `glibc` 依赖这些头文件来获取系统调用号和结构体接口

验收：

```bash
test -f "${CLFS}/usr/include/linux/version.h"
test -f "${CLFS}/usr/include/asm/unistd.h"
```

### 8.7 `glibc`

脚本：

```bash
/home/kimmy/mylinux/rebuild-meta/build-glibc-mainline.sh
```

手动命令：

```bash
mkdir -p "${ROOT}/build-toolchain/glibc-manual"
cd "${ROOT}/build-toolchain/glibc-manual"

CC="${TARGET}-gcc" \
AR="${TARGET}-ar" \
RANLIB="${TARGET}-ranlib" \
"${CLFS}/sources/glibc-2.40/configure" \
  --build="$(gcc -dumpmachine)" \
  --host="${TARGET}" \
  --prefix=/usr \
  --disable-werror \
  --enable-kernel=4.15 \
  --with-headers="${CLFS}/usr/include" \
  libc_cv_slibdir=/lib64/lp64d \
  libc_cv_rtlddir=/lib \
  libc_cv_forced_unwind=yes \
  libc_cv_c_cleanup=yes \
  libc_cv_pagesize=4096

make -j"$(nproc)"
make install_root="${CLFS}" install
```

关键点：

- `libc_cv_pagesize=4096` 是 RISC-V 主线里必须锁死的约束
- `libc_cv_slibdir=/lib64/lp64d` 与 `libc_cv_rtlddir=/lib` 对应当前工作区已验证的 `glibc` 布局
- 这一步结束后，sysroot 第一次具备了真正可用的动态链接基础

验收：

```bash
test -e "${CLFS}/lib/ld-linux-riscv64-lp64d.so.1"
test -e "${CLFS}/lib64/lp64d/libc.so.6"
test -f "${CLFS}/usr/include/gnu/stubs.h"
"${CLFS}/cross-tools/bin/${TARGET}-readelf" -l \
  "${CLFS}/lib64/lp64d/libc.so.6" | grep interpreter
```

### 8.8 完整版 GCC

脚本：

```bash
/home/kimmy/mylinux/rebuild-meta/build-gcc-final.sh
```

手动命令：

```bash
cd "${CLFS}/sources/gcc-13.2.0"
ln -sfn ../gmp-6.3.0 gmp
ln -sfn ../mpfr-4.2.1 mpfr
ln -sfn ../mpc-1.3.1 mpc

mkdir -p "${ROOT}/build-toolchain/gcc-final-manual"
cd "${ROOT}/build-toolchain/gcc-final-manual"

"${CLFS}/sources/gcc-13.2.0/configure" \
  --prefix="${CLFS}/cross-tools" \
  --build="$(gcc -dumpmachine)" \
  --host="$(gcc -dumpmachine)" \
  --target="${TARGET}" \
  --with-sysroot="${CLFS}" \
  --with-build-sysroot="${CLFS}" \
  --with-arch=rv64gc \
  --with-abi=lp64d \
  --enable-languages=c,c++ \
  --enable-shared \
  --enable-threads=posix \
  --enable-initfini-array \
  --disable-multilib \
  --disable-bootstrap \
  --disable-nls \
  --disable-libsanitizer

make -j"$(nproc)"
make install
```

目的：

- 把 pass 1 的“能引导 glibc”工具链升级成真正可长期使用的交叉编译器
- 共享库、线程和 `libstdc++` 在这一步回归

验收：

```bash
"${CLFS}/cross-tools/bin/${TARGET}-gcc" -v
"${CLFS}/cross-tools/bin/${TARGET}-g++" -v
```

## 9. 第五阶段：前半段完成后的分流

到这里为止，教程前半段的 `toolchain / glibc` 主线就算打通了。接下来有两条路线。

### 9.1 路线 A：继续按教程最原始的 `/tools` 主线

适合你想完整体验 CLFS 三段式构建的人。建议动作：

1. 用完整交叉工具链把 `bash`、`coreutils`、`util-linux` 等最小用户态装进 `${CLFS}/tools`
2. 把 `qemu-riscv64-static` 复制到 `${CLFS}/usr/bin`
3. 启用宿主机 `binfmt`
4. 按教程方式进入 chroot

```bash
sudo chroot "${CLFS}" /usr/bin/env -i \
  HOME=/root TERM="${TERM}" PS1='(riscv64) \u:\w\$ ' \
  PATH=/tools/bin:/bin:/usr/bin \
  /tools/bin/bash --login
```

这条路最接近教程原意，但你需要自己维护 `${CLFS}/tools` 那一套临时系统。

### 9.2 路线 B：对接当前工作区的收尾脚本链

适合你要尽快回到这套工作区已经验证过的 `glibc + systemd` 成果。当前收尾链对目标环境的最低要求是：

- `${CLFS}/cross-tools/bin/${TARGET}-gcc` 可用
- `${CLFS}/lib/ld-linux-riscv64-lp64d.so.1` 已存在
- `${CLFS}/usr/bin/bash` 已存在

也就是说，你可以先手动把最小 final userland 装进 `${CLFS}/usr`，然后再切到后半段收尾链。

## 10. 第六阶段：对接收尾链时的最小用户态

下面这一节默认沿用第 8.3 节已经导出的 `ROOT`、`CLFS`、`TARGET` 和 `PATH`。

### 10.1 安装 `bash`

```bash
mkdir -p "${ROOT}/build-toolchain/bash-minimal"
cd "${ROOT}/build-toolchain/bash-minimal"

"${CLFS}/sources/bash-5.2.37/configure" \
  --host="${TARGET}" \
  --prefix=/usr \
  --without-bash-malloc

make -j"$(nproc)"
make DESTDIR="${CLFS}" install

ln -sf ../usr/bin/bash "${CLFS}/bin/bash"
ln -sf bash "${CLFS}/bin/sh"
```

说明：

- `bash` 是后面进入目标环境、也是收尾脚本做运行时验证的最低前提
- 不必先追求完整 shell 体验，先保证可执行、可脚本化即可

### 10.2 安装 `coreutils`

```bash
mkdir -p "${ROOT}/build-toolchain/coreutils-minimal"
cd "${ROOT}/build-toolchain/coreutils-minimal"

"${CLFS}/sources/coreutils-9.5/configure" \
  --host="${TARGET}" \
  --prefix=/usr \
  --enable-install-program=hostname \
  --disable-nls

make -j"$(nproc)"
make DESTDIR="${CLFS}" install

for cmd in cat chmod chown cp date dd df echo false ln ls mkdir mv pwd rm rmdir sync true uname; do
  if [ -e "${CLFS}/usr/bin/${cmd}" ]; then
    ln -sf ../usr/bin/"${cmd}" "${CLFS}/bin/${cmd}"
  fi
done
```

说明：

- 这一步的目标不是完整 GNU 用户空间，而是先把基础命令补齐
- 后续脚本大量默认这些命令已经存在

### 10.3 安装 `util-linux`

```bash
mkdir -p "${ROOT}/build-toolchain/util-linux-minimal"
cd "${ROOT}/build-toolchain/util-linux-minimal"

"${CLFS}/sources/util-linux-2.40.2/configure" \
  --host="${TARGET}" \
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

make -j"$(nproc)"
make DESTDIR="${CLFS}" install
```

说明：

- 重点是先把 `mount`、`umount`、`agetty`、`blkid` 这类基建补进去
- 如果你的目标是直接切到后半段收尾，这一步非常值得先做

### 10.4 切到后半段收尾链前的检查点

```bash
test -x "${CLFS}/cross-tools/bin/${TARGET}-gcc"
test -e "${CLFS}/lib/ld-linux-riscv64-lp64d.so.1"
test -x "${CLFS}/usr/bin/bash"
test -x "${CLFS}/usr/bin/ls"
test -x "${CLFS}/usr/bin/mount"
```

## 11. 第七阶段：修复运行时基础环境

脚本：

```bash
/home/kimmy/mylinux/rebuild-meta/build-runtime.sh
```

这一步解决的是旧镜像最关键的问题：运行时链路不再可信。

具体表现为：

- `glibc` 的 `libc.so` / `libc.so.6` / 动态链接器链路被污染
- 程序虽然“文件存在”，但不等于真的能运行
- `systemd` 和 `init` 的用户态入口会因此崩掉

`build-runtime.sh` 的动作包括：

- 重新构建并安装 `libxcrypt`、`attr`、`acl`、`libcap`、`coreutils`、`util-linux`
- 恢复关键 `glibc` 布局
  - `/lib/ld-linux-riscv64-lp64d.so.1`
  - `/lib64/lp64d/libc.so.6`
  - `/lib/libc.so.6`
  - `/usr/lib/libc.so.6`
  - `/usr/lib/libc.so`
- 为常用工具建立 `/bin` 兼容链接

为什么这一步关键：

- 动态加载器路径错了，`/sbin/init` 就可能直接失败
- `libc.so.6` 错位了，最早期用户态程序就无法稳定运行
- `/usr/lib/libc.so` 错了，后续链接行为也会继续污染

## 12. 第八阶段：构建 `systemd` 根文件系统

脚本：

```bash
/home/kimmy/mylinux/rebuild-meta/build-systemd-rootfs.sh
```

这是整个后半段流程里最关键的一步。它既负责编译 `systemd` 所需依赖，也负责把 rootfs 的启动链路接起来。

### 12.1 核心依赖

如果没有设置 `SKIP_CORE_BUILD=1`，会先构建：

- `pkgconf`
- `libffi`
- `openssl`
- `kmod`
- `systemd`

### 12.2 关键构建处理

- 自动生成 Meson cross file
- 通过 `pkgconf-riscv64.sh` 避免误读宿主机 `.pc`
- 对 `systemd` 源码中的兼容性问题做补丁处理
- 显式传入 `rpath-link`，让链接器优先从 sysroot 找库

### 12.3 自动写入的 rootfs 基础配置

脚本会直接写入这些关键文件：

- `/etc/fstab`
- `/etc/hostname`
- `/etc/hosts`
- `/etc/os-release`
- `/etc/passwd`
- `/etc/group`
- `/etc/machine-id`
- `/etc/nsswitch.conf`
- `/etc/securetty`
- `/etc/vconsole.conf`

### 12.4 自动建立的关键链接

- `/sbin/init -> /usr/lib/systemd/systemd`
- `/sbin/agetty -> /usr/sbin/agetty`
- `/bin/bash -> /usr/bin/bash`
- `/bin/sh -> bash`
- `/usr/bin/login -> ../../bin/login`
- `serial-getty@ttyS0.service` 启用链接
- `dbus.socket` 启用链接
- `/var/lib/dbus/machine-id -> /etc/machine-id`

### 12.5 当前 root 账户策略

当前导出的 rootfs 预置：

- 用户名：`root`
- 密码：`root`

这不是发行版安全默认值，而是为了课程验收和自动化验证。

## 13. 第九阶段：补齐更接近“原教旨 LFS”的用户态链路

脚本：

```bash
/home/kimmy/mylinux/rebuild-meta/build-orthodox-addons.sh
```

这一步负责把“为了先跑起来而临时绕过”的部分补全。

构建的包：

- `expat`
- `libmd`
- `libbsd`
- `shadow`
- `kbd`
- `dbus`

为什么要补：

- `shadow`
  - 提供真实 `/bin/login`
  - 提供 `passwd`
  - 让串口登录走正式认证链路
- `kbd`
  - 提供 `loadkeys`、`setfont`
  - 让 `systemd-vconsole-setup.service` 有真实工具可调
- `dbus`
  - 提供 `dbus-daemon`
  - 让 `systemd-logind` 走标准消息总线链路

这里踩过的关键坑：

- `shadow` 需要 `libbsd`
- `libbsd` 又会通过 `libmd` 提供兼容接口
- `libbsd.la` 容易把依赖写成宿主机的 `/usr/lib/libmd.la`
- 交叉构建时这会指向宿主机而不是 sysroot

当前处理办法：

1. 安装后把 `.la` 文件里的宿主路径改写到 sysroot
2. 相关包装完以后，把 `.la` 从最终 rootfs 中删掉

另一个关键点：

- `shadow` 安装出来的真实 `login` 在 `/bin/login`
- rootfs 中额外创建 `/usr/bin/login -> ../../bin/login`
- 不能反过来用一个坏链接覆盖真正的 `/bin/login`

## 14. 第十阶段：构建真正上游的 `fastfetch`

脚本：

```bash
/home/kimmy/mylinux/rebuild-meta/build-fastfetch.sh
```

当前使用：

- `fastfetch 2.60.0`

源码位置：

```text
clfs-riscv64/sources/fastfetch-2.60.0.tar.gz
```

构建方式：

- CMake + Ninja
- 工具链文件：
  - `/home/kimmy/mylinux/rebuild-meta/fastfetch-riscv64-toolchain.cmake`

为什么关闭大量可选功能：

- 目标是“在最小 `glibc + systemd` 系统里稳定运行 `fastfetch`”
- 不是去拉完整桌面发行版依赖树

因此关闭了很多当前题目无关模块，例如：

- Wayland
- XRandR
- DRM
- GIO
- DConf
- SQLite
- RPM
- OpenCL
- PulseAudio
- ImageMagick

## 15. 第十一阶段：构建内核

脚本：

```bash
/home/kimmy/mylinux/rebuild-meta/build-kernel-image.sh
```

关键输入：

- 内核源码：`clfs-riscv64/sources/linux-6.6.21`
- 预置配置：`rebuild-meta/linux-6.6.21.prev.config`

实际动作：

- `mrproper`
- 复制预置 `.config`
- `olddefconfig`
- 打开系统当前更需要的几个选项
- 构建 `arch/riscv/boot/Image`

输出：

```text
/home/kimmy/mylinux/Image
```

## 16. 第十二阶段：生成 ext4 根盘镜像

脚本：

```bash
/home/kimmy/mylinux/rebuild-meta/create-rootfs-image.sh
```

它会：

- 创建默认 `2G` 的 raw 镜像
- 格式化为 ext4
- loop 挂载
- 用 `rsync` 把 `clfs-riscv64/` 灌进去
- 排除不应进入交付物的内容
  - `sources/`
  - `cross-tools/`
  - `tools/`
  - `proc/`
  - `sys/`
  - `dev/`
  - `run/`
  - `usr/bin/qemu-riscv64-static`
- 执行 `e2fsck`

输出：

```text
/home/kimmy/mylinux/riscv-lfs.img
```

## 17. 第十三阶段：打包发布版 rootfs

脚本：

```bash
/home/kimmy/mylinux/rebuild-meta/package-rootfs.sh
```

输出：

```text
/home/kimmy/mylinux/rootfs-riscv64-lfs-your_github_id.tar.zst
/home/kimmy/mylinux/rootfs-riscv64-lfs-your_github_id.tar.zst.sha256
```

这里已经处理过一个容易踩到的小坑：

- 原先在 `set -euo pipefail` 下直接用 `tar ... | head -20`
- `head` 提前退出会让整个脚本误以为失败并返回 `141`

现在 listing preview 阶段临时关闭了 `pipefail`，打包成功会干净返回 `0`。

## 18. 第十四阶段：QEMU 启动验证

脚本：

```bash
/home/kimmy/mylinux/rebuild-meta/run-qemu.sh
```

默认启动参数等价于：

```bash
qemu-system-riscv64 \
  -machine virt \
  -m 1024 \
  -smp 2 \
  -bios default \
  -kernel /home/kimmy/mylinux/Image \
  -append "root=/dev/vda rw console=ttyS0 loglevel=4 systemd.show_status=true" \
  -drive file=/home/kimmy/mylinux/riscv-lfs.img,format=raw,id=hd0,if=none \
  -device virtio-blk-device,drive=hd0 \
  -nographic
```

登录信息：

- 用户名：`root`
- 密码：`root`

进入系统后的验收命令：

```bash
cat /proc/1/comm
systemctl --failed --no-pager --plain
systemctl is-active systemd-logind.service
systemctl show -p ActiveState -p SubState -p Result systemd-vconsole-setup.service
command -v login passwd dbus-daemon loadkeys setfont fastfetch
fastfetch
```

期望结果：

- `cat /proc/1/comm` 输出 `systemd`
- `systemctl --failed` 显示 `0 loaded units listed.`
- `systemd-logind.service` 为 `active`
- `systemd-vconsole-setup.service` 显示 `Result=success`
- `fastfetch` 成功输出系统信息

关机命令：

```bash
systemctl poweroff
```

## 19. 推荐执行顺序

### 19.1 新机器从准备阶段一路做到交付

```bash
cd /home/kimmy/mylinux

/home/kimmy/mylinux/rebuild-meta/install-host-deps.sh --check
/home/kimmy/mylinux/rebuild-meta/install-host-deps.sh --print
/home/kimmy/mylinux/rebuild-meta/prepare-workspace.sh --enable-binfmt
/home/kimmy/mylinux/rebuild-meta/prepare-sources.sh
/home/kimmy/mylinux/rebuild-meta/build-toolchain-mainline.sh
```

然后二选一：

1. 继续按教程走 `/tools` / chroot 主线
2. 先按第 10 节补最小用户态，再继续下面这条后半段收尾链

```bash
/home/kimmy/mylinux/rebuild-meta/build-runtime.sh
/home/kimmy/mylinux/rebuild-meta/build-systemd-rootfs.sh
/home/kimmy/mylinux/rebuild-meta/build-orthodox-addons.sh
/home/kimmy/mylinux/rebuild-meta/build-fastfetch.sh
/home/kimmy/mylinux/rebuild-meta/build-kernel-image.sh
/home/kimmy/mylinux/rebuild-meta/create-rootfs-image.sh
/home/kimmy/mylinux/rebuild-meta/package-rootfs.sh
/home/kimmy/mylinux/rebuild-meta/run-qemu.sh
```

### 19.2 已经有前半段基线，只做后半段收尾

如果你已经具备：

- `${CLFS}/cross-tools/bin/riscv64-unknown-linux-gnu-gcc`
- `${CLFS}/usr/bin/bash`
- `${CLFS}/usr/bin/qemu-riscv64-static`
- `${CLFS}/sources`

那么可以直接进入后半段：

```bash
/home/kimmy/mylinux/rebuild-meta/build-runtime.sh
/home/kimmy/mylinux/rebuild-meta/build-systemd-rootfs.sh
/home/kimmy/mylinux/rebuild-meta/build-orthodox-addons.sh
/home/kimmy/mylinux/rebuild-meta/build-fastfetch.sh
/home/kimmy/mylinux/rebuild-meta/build-kernel-image.sh
/home/kimmy/mylinux/rebuild-meta/create-rootfs-image.sh
/home/kimmy/mylinux/rebuild-meta/package-rootfs.sh
/home/kimmy/mylinux/rebuild-meta/run-qemu.sh
```

### 19.3 只改了 rootfs 配置或 `fastfetch`，不想重复编核心依赖

```bash
SKIP_CORE_BUILD=1 /home/kimmy/mylinux/rebuild-meta/build-systemd-rootfs.sh
/home/kimmy/mylinux/rebuild-meta/create-rootfs-image.sh
/home/kimmy/mylinux/rebuild-meta/package-rootfs.sh
```

## 20. 当前交付物

当前主要交付物：

- 内核镜像：
  - `/home/kimmy/mylinux/Image`
- ext4 根盘镜像：
  - `/home/kimmy/mylinux/riscv-lfs.img`
- rootfs 压缩包：
  - `/home/kimmy/mylinux/rootfs-riscv64-lfs-your_github_id.tar.zst`
- 提交报告：
  - `/home/kimmy/mylinux/RISC-V-From-Scratch/submissions/your_github_id.md`
- 学习总结：
  - `/home/kimmy/mylinux/rebuild-meta/LEARNINGS.md`

已验证的哈希：

```text
Image  SHA256: a8765bfdf2111c607440e6a00cb362072ab81338715aaaea423aa3edbe38e098
rootfs SHA256: 5d44a9e4908078d561b03c92c33a7275b7b7a791df62e39b689fbbb2cdd708d6
```

## 21. 这套流程相对于最初失败状态，真正修复了什么

最开始失败时，不是“少一个配置”，而是几条链同时有问题：

- `glibc` 运行时链路不可信
- `init` 入口无法稳定进入用户态
- 登录链依赖的是临时包装脚本，而不是真实 `shadow`
- `dbus` 和 `kbd` 缺失，导致 `logind` / `vconsole` 只能被 mask
- `fastfetch` 虽然已经有了，但系统整体还没有回到更标准的 `glibc + systemd` 形态

现在最终状态是：

- 动态链接器链恢复
- `systemd` 正常启动
- 真实 `shadow` 登录可用
- `dbus` 正常启动
- `kbd` 工具存在，`vconsole` 正常成功
- `fastfetch` 是真正上游二进制
- 可以稳定导出 `Image` 和 `rootfs`

## 22. 总结

这套流程真正重要的，不是“把某几个包编过”，而是把下面几条链闭合：

- 交叉工具链链路
- `glibc` 运行时链路
- `systemd` 启动链路
- 登录认证链路
- `dbus` / `kbd` 配套链路
- rootfs 打包链路
- QEMU 验证链路

只有这些链都闭合，`Image` 和 `rootfs` 才是能交付、能复现、能验证的结果，而不是“某个目录里看起来差不多”的半成品。
