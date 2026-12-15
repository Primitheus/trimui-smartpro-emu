# TrimUI Smart Pro emulator

This Linux desktop port targets the original **TG5040**. It runs stock ARM64
userspace on QEMU virt with a patched Linux 6.6.60 kernel, four Cortex-A53
cores, 1 GiB of RAM and a 1280 × 720 display.

**Status — pre-boot development.** The local 1.1.1 firmware was unpacked
and inspected. The kernel and guest tools still need a Linux build and the
stock menu still needs a boot test. See [bring-up notes](docs/TG5040.md).

## First boot

Follow [BUILD.md](BUILD.md) for Linux dependencies. In the source folder run

```bash
./smartpro setup
./smartpro run --no-sd --display gtk --gpu soft --no-net
```

Setup accepts a local ZIP or AWIMG as its last argument. Without one, a
fresh setup downloads [TrimUI v1.1.1](https://github.com/trimui/firmware_smartpro/releases/tag/v1.1.1).
The emulator checks the firmware digest before unpacking. The first build
requires network access even with a local firmware file.

Try the arrows for directions, X for A, Z for B, Enter for Start, Backspace
for Select, M for Menu and P for power. These mappings await guest testing.
Use `./smartpro shell` in a second terminal. Shut down with `sync; poweroff`
inside the guest and wait for QEMU to exit before touching any disk.

## Storage and Debian development

- `out/emmc.img` is writable internal storage. Setup keeps an existing image.
  With the guest stopped, `./smartpro update` rebuilds components and replaces
  the root partition. `./smartpro reset` replaces the entire eMMC, losing settings.
- `out/brick-emu.img` is the read-only guest tools disk mounted at `/brick-emu`.
- `./smartpro run path/to/card.img` attaches a writable raw SD image.
  Use a disposable copy. Without an explicit path, the default is
  `out/sdcard.img` if present. Use `--no-sd` to force an empty slot.

The eventual target is the Debian SD system built by TrimUICFW. QEMU
currently boots the emulator kernel with the stock eMMC root. Attaching
an SD image alone does not execute the vendor bootloader or TrimUICFW's
initramfs. The Debian handoff, hardware service compatibility and native
shell tests follow stock acceptance. Do not include device keys or SSH
profiles in test images.

The inherited Brick skin, manager and RPM files are development references.
Use the source launcher. Custom firmware downloads are disabled.
Audio, Wi-Fi, sleep, power, controller events, settings persistence, virgl
and SD workflows are unverified.

## License

GPL-2.0-only. See [LICENSE](LICENSE), [third-party sources](THIRD_PARTY.md)
and [modification history](CHANGELOG.md). Firmware belongs to its publishers.
This is an independent project with no affiliation to TrimUI.

<sub>Inspired by <a href="https://github.com/imrmnabil/trimui-brick-emu">trimui-brick-emu</a>.</sub>
