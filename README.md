## Rootfs 资产

- 文件名: rootfs-riscv64-lfs-kimmyxyc.tar.zst
- SHA256: 5d44a9e4908078d561b03c92c33a7275b7b7a791df62e39b689fbbb2cdd708d6
- 大小: 106M
- Image 文件名: Image
- Image SHA256: a8765bfdf2111c607440e6a00cb362072ab81338715aaaea423aa3edbe38e098

## 如何从 rootfs 运行起来

> 目标：从“下载 rootfs”到“进入环境并跑起 fastfetch”的最短步骤。验收底线：任何人下载你的 Release 资产后，按本节步骤执行，必须能跑起来。

运行前置条件：

- 宿主机为 Linux (测试环境为 WSL Ubuntu 24.04 LTS (Noble Numbat) x86_64)
- 已安装 `qemu-system-riscv64`、`zstd`、`rsync`、`e2fsprogs`、`mount`、`sudo`
- 宿主机支持 loop 挂载 ext4 镜像

### 方式 1

1. 下载 rootfs 和 Image：

```
wget https://github.com/KimmyXYC/riscv-lfs/releases/download/v1.1.0/rootfs-riscv64-lfs-your_github_id.tar.zst
wget https://github.com/KimmyXYC/riscv-lfs/releases/download/v1.1.0/Image
```

2. 解压 rootfs 并写入 ext4 磁盘镜像：

```
mkdir -p rootfs
tar --zstd -xf rootfs-riscv64-lfs-your_github_id.tar.zst -C rootfs

truncate -s 2G lfs-riscv64.img
mkfs.ext4 -F lfs-riscv64.img

sudo mkdir -p /mnt/riscv-lfs
sudo mount -o loop lfs-riscv64.img /mnt/riscv-lfs
sudo rsync -aHAX rootfs/ /mnt/riscv-lfs/
sync
sudo umount /mnt/riscv-lfs
```

3. 启动 QEMU：

```
qemu-system-riscv64 \
  -machine virt \
  -cpu rv64 \
  -smp 2 \
  -m 1G \
  -bios default \
  -kernel Image \
  -append "root=/dev/vda rw console=ttyS0 loglevel=4 systemd.show_status=true" \
  -drive file=lfs-riscv64.img,format=raw,id=hd0,if=none \
  -device virtio-blk-device,drive=hd0 \
  -nographic
```

4. 登录与验收：

- 出现 `riscv-lfs login:` 后输入用户名 `root`
- 密码输入 `root`
- 执行 `fastfetch`
- 关机 `poweroff`
