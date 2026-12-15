# TrimUI Smart Pro emulator handoff

Build a Linux desktop emulator for the **original TrimUI Smart Pro (TG5040)**. Start from [trimui-brick-emu at d2fb3b8](https://github.com/imrmnabil/trimui-brick-emu/tree/d2fb3b8) in a separate checkout. Suggested project name is `trimui-smartpro-emu`, with `./smartpro` as the source launcher. This is a porting plan. No Smart Pro image has been unpacked or booted for this handoff.

**First milestone** — A fresh setup downloads the official TG5040 firmware, boots to a usable stock menu without a custom SD card, accepts directional input and confirm/back, and retains a changed setting across a clean reboot. Capture a 1280 × 720 screenshot and serial log before working on the skin or custom firmware.

## Keep the architecture

Follow [BUILD.md](../BUILD.md) for the Linux host dependencies. Use the existing Docker cross-build, QEMU arm64 `virt` machine with four Cortex-A53 cores and 1 GiB RAM, and patched Linux 6.6 kernel as the starting configuration. QEMU loads the replacement kernel directly. The stock firmware supplies the userspace and apps. There is no need to boot the vendor bootloader to reach the first milestone.

Keep three storage roles separate. The writable eMMC holds the stock system and settings, an optional SD image holds user content and custom firmware, and a read-only virtio disk supplies Mesa, the EGL shim and guest helpers. The GTK window receives pixels via local VNC. The manager uses separate serial, shell and agent channels.

## 1. Establish the firmware and storage contract

1. In [tools/fetch.py](../tools/fetch.py), set `FW_REPO = 'trimui/firmware_smartpro'` and start with [TrimUI firmware 1.1.1 dated 2025-11-28](https://github.com/trimui/firmware_smartpro/releases/tag/v1.1.1). The **tag is `v1.1.1`**. The date belongs to the release title. Select the regular firmware archive, exclude SD recovery media, and record its exact filename and SHA-256. Fail clearly on ambiguous assets or a wrong model. Use a fresh extraction directory.
2. Check the archive format before relying on the current ZIP → `.awimg` → [awimg_unpack.py](../tools/awimg_unpack.py) flow. Inventory the extracted files. Record the partition names, start sectors, sizes, filesystem types and image sources from the target GPT or equivalent metadata. Check that each payload fits. Keep the original download untouched.
3. Update [make-emmc.sh](../scripts/make-emmc.sh) and [run.sh](../scripts/run.sh) together. The Brick assumes an 8 GiB sparse disk, rootfs at sector 101376 on `mmcblk0p5`, and ten named partitions. Derive the creation offsets, data formatting, `--update-rootfs` offset, `root=` and `partitions=` from the same verified layout. Refuse an update if the existing disk layout differs. Verify the result with `sgdisk -v` and `sgdisk -p`.
4. Inspect the rootfs for the init sequence, library paths and ELF architecture. The current builder uses `debugfs` on a copy to install [85_brick_emu](../guest/rootfs-overlay/lib/preinit/85_brick_emu) and redirect EGL/GLES symlinks. Confirm those edits actually landed. Check that the preinit hook mounts `/dev/vda` read-only and runs [guest/files/init](../guest/files/init). Keep the internal `/brick-emu` mount name during bring-up so library links and service paths still agree.

## 2. Get a usable stock display and input

| Area | Work and verification |
| --- | --- |
| Device identity | [patch-tree.py](../kernel/patch-tree.py) injects a TG3040 `hwserial` into `/proc/cpuinfo`. Verify the TG5040 format against a device or firmware detection logic. Use a synthetic serial. Rebuild from a clean kernel tree and check the running guest reports the intended model. |
| Display | Use the [TG5040 panel dimensions](https://ae-pic-a1.aliexpress-media.com/kf/S0197b356b81d40a385fb2392ef0a262fC.pdf) of 1280 × 720. Change `video=Virtual-1` and both virtio GPU branches in `scripts/run.sh`, the width and height ioctls in [brick-hw.c](../kernel/brick-hw/brick-hw.c), the native window fallback in [egl_fbdev_shim.c](../guest/egl-shim/egl_fbdev_shim.c), and the window and stripe math in [gltest.c](../guest/tools/gltest.c). Check corners, aspect ratio and full-width color bars in software mode first, then virgl. Leave RAM and disk units alone. |
| Digital controls | Trace the target input daemon and compare its expected GPIO banks, pins and polarity with the driver's button table. On Brick, virtio keys change emulated PIO bits and `trimui_inputd` creates `TRIMUI Player1`. Confirm the TG5040 path with `/proc/bus/input/devices` and the bundled evtest helper. Verify each press and release once, including shoulders, menu, volume, power and the function switch. Remove Brick F1/F2 assumptions. |
| Hardware services | Check the battery, charging, speaker, LED, motor, sleep and display interfaces against stock startup logs. Preserve compatible stubs. Test sleep and wake with the power key, then verify clean shutdown. Document any state-only LED or rumble support. |

### Give both sticks an independent input path

The Brick driver thresholds `ABS_X/Y` into D-pad bits and maps thumb clicks to F1/F2. The window sends discrete VNC keys. Neither path currently carries four independent analog values.

* Capture the expected axes, ranges, center, inversion and calibration behavior from TG5040 input events or the stock daemon. Determine whether it consumes a separate device, register values or another interface before implementing the guest endpoint.
* Keep the D-pad independent. Normalize physical pad values using the advertised axis ranges. For the skin, send both sticks' coordinates over a dedicated local channel, for example a virtio-serial port with a guest helper feeding the same input endpoint. Keep ordinary buttons on VNC. Avoid creating a second player if the stock daemon already publishes one.
* Test half travel, diagonals, simultaneous opposing stick movements, recentering on release, focus loss and controller disconnect. Check raw events as well as an analog-aware app. Firmware 1.1.1 has a joystick navigation setting, so menu movement alone is inconclusive.

## 3. Restore the desktop experience

* Redraw [brick-window.py](../tools/brick-window.py) as a landscape handheld with a 16:9 viewport, draggable sticks, a latching function switch and clickable buttons. Derive drawing and hit testing from the same geometry. Retain keyboard shortcuts, held combos, zoom and color selection. Test at two scales.
* Keep [brick-manager.py](../tools/brick-manager.py) and the [launcher](../brick) aligned on setup, run, shell, SD creation, downloads, update and reset. Isolate the installed data under `~/.local/share/trimui-smartpro-emu`. Audit `BRICK_*` overrides, image caches, sockets, desktop IDs and RPM paths. A Smart Pro reset must leave Brick data and user SD images untouched.
* Verify offline SD edits with mtools and live transfers through the guest agent. Never write directly to a guest-mounted filesystem. Test audio, screenshots, console, shell, Wi-Fi association, disconnect and router-off behavior.
* Treat NextUI and spruceOS as candidates. Verify each release's TG5040 support and archive layout before enabling its download in the manager. Test a fresh card, installer, second boot, device detection, analog input and settings persistence for each advertised version. Keep stock boot independent of these downloads.

## 4. Run and record acceptance tests

These are proposed commands for the port after the firmware and disk changes. Run in a disposable Linux checkout with no default SD image for the first test. Keep the existing test helper filenames until bring-up is complete.

```bash
./smartpro setup
./tools/test-boot.sh out/absent.img --gpu soft --no-net
python3 tools/gsh.py build/test/ctl.sock 'cat /proc/cpuinfo /proc/partitions /proc/mounts /proc/bus/input/devices'
python3 tools/gsh.py build/test/ctl.sock 'ps'
python3 tools/gsh.py build/test/ctl.sock 'sync; poweroff'
# Wait for QEMU to exit before cleaning up test processes.
./tools/test-boot.sh --stop
./smartpro run --display gtk --gpu soft
```

The [headless harness](../tools/test-boot.sh) currently waits for “Please press Enter”. Adapt the marker if the target console differs. A prompt proves only that the console started. Confirm the UI process, screen contents and interactive navigation separately. Inspect `build/test/serial.log` and `build/test/qemu.log` on failure.

Before release, repeat setup from a clean package install, compare software and virgl output, and test update and reset on disposable disks with a known file on the SD card. Record host distro, QEMU version, firmware tag and digest, CFW versions, screenshots, input traces and pass/fail results. Replace Brick screenshots and instructions in the new README. List untested features explicitly.

## Distribution and README credit

For a code-based port, preserve the upstream GPL-2.0-only [LICENSE](../LICENSE), copyright notices and modification history. Update [THIRD_PARTY.md](../THIRD_PARTY.md) and include corresponding source for distributed GPL binaries. Keep stock and custom firmware out of release packages. Download them from their publishers on request.

End the **Smart Pro README** with this single line, below the license and affiliation notes.

```markdown
<sub>Inspired by <a href="https://github.com/imrmnabil/trimui-brick-emu">trimui-brick-emu</a>.</sub>
```
