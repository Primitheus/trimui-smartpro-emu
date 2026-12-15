# Linux source build

Use a Linux filesystem with about 15 GiB free, Docker accessible to your
user, Python 3.10+ and a desktop for interactive use. On Windows, extract
the source archive inside a WSL2 Linux home directory with WSLg and Docker
integration enabled. Native Windows can import firmware and run the Python
tests. Building and running the guest require Linux.

On Debian 12 or Ubuntu 24.04, install the following packages. Skip docker.io
when using an existing Docker engine such as Docker Desktop integration.

```bash
sudo apt update
sudo apt install docker.io python3 gdisk e2fsprogs dosfstools mtools p7zip-full qemu-system-arm qemu-system-gui
docker info
qemu-system-aarch64 --version
```

For an extracted Linux archive, change to the trimui-smartpro-emu folder.
If copying the Windows working folder directly, restore executable bits first.

```bash
chmod +x smartpro scripts/*.sh tools/test-boot.sh guest/files/init guest/files/bin/wifi-ap
./smartpro setup
./smartpro run --no-sd --gpu soft --display gtk --no-net
```

For this workspace the already downloaded image can be used instead of
the plain setup command.

```bash
./smartpro setup /mnt/c/Users/Primitheus/Desktop/Projects/TrimUI/Firmware/trimui_tg5040.awimg
```

Source builds keep the kernel and helpers under out/. SMARTPRO_DATA can
point at a separate directory for firmware, eMMC, SD and sockets. Use
SMARTPRO_QEMU to select a QEMU binary. The default is the distribution
binary, with a Docker-built fallback. Build on a clean kernel tree when
switching models. See [acceptance steps](docs/TG5040.md).
