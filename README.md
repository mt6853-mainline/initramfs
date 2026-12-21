# PECM30 initramfs

Minimal rescue and bring-up initramfs for the OPPO PECM30 (MediaTek MT6853)
on mainline Linux. It combines a static BusyBox userland, a static TCP shell,
USB gadget setup (ACM and ECM), WLAN/Bluetooth inspection tools, a kexec helper,
and optional externally supplied firmware.

No firmware, calibration data, NV data, or prebuilt binaries are stored in
this repository.

## Contents

- `init`: main initramfs init script. It mounts pseudo-filesystems, creates a
  USB ACM+ECM gadget with the serial from the kernel command line or
  devicetree, configures `usb0` as `192.168.42.1/24`, starts `tcpshell 23`,
  and reports USB/WLAN/Bluetooth diagnostics.
- `configs/busybox.config`: BusyBox 1.38.0 static configuration with the
  applets used by the init script and rescue environment.
- `tools/tcpshell`: PTY-backed TCP shell for `192.168.42.1:23`.
- `tools/pecm30-wlan`: small nl80211 client for WLAN bring-up checks.
- `tools/pecm30-kexec`: `kexec_file_load` front end for the arm64 `Image`.
- `tools/pecm30-i2c-scan.c`, `tools/pecm30-spi-read.c`, and
  `tools/pecm30-vibrate.c`: diagnostic utilities built into `/bin`.
- `scripts/pecm30-busybox-usb-init`: alternate diagnostic `/init` that only
  sets up a BusyBox ACM gadget.
- `scripts/pecm30-ncsh.py`: host-side runner for the USB ECM TCP shell.
- `scripts/build*.sh`: source builds for BusyBox 1.38.0, BlueZ 5.79
  (`hcitool`/`hciconfig`), and the local tools.

## Build

Requirements: an AArch64 cross toolchain, `make`, `curl`, `tar`, `gzip`,
`cpio`, `sha256sum`, and a source archive cache (downloaded automatically by
default).

```sh
./scripts/build.sh
```

Outputs:

- `build/rootfs/`: staged initramfs tree
- `initramfs.cpio.gz`: compressed newc initramfs

Useful overrides:

```sh
CROSS_COMPILE=/opt/aarch64/bin/aarch64-linux-gnu- \
OUTPUT=out/pecm30-initramfs.cpio.gz \
./scripts/build.sh

FIRMWARE_DIR=/path/to/firmware \
OUTPUT=out/pecm30-initramfs-firmware.cpio.gz \
./scripts/build.sh
```

`BUSYBOX_TARBALL` and `BLUEZ_TARBALL` can point at pre-downloaded official
archives. `BUSYBOX_SOURCE` and `BLUEZ_SOURCE` can point at extracted upstream
source trees. Archives are checked against their pinned SHA-256 digests.

The default build downloads:

- BusyBox 1.38.0 from `https://busybox.net/downloads/`
- BlueZ 5.79 from `https://www.kernel.org/pub/linux/bluetooth/`

Firmware injection is described in `docs/firmware.md`.

## Test tcpshell on the host

```sh
cc -O2 -Wall -Wextra -Werror tools/tcpshell/tcpshell.c -o build/tcpshell
python3 tests/test-tcpshell.py build/tcpshell
```

## Runtime access

Once the gadget is enumerated, the host sees an ECM network interface and the
initramfs listens on `192.168.42.1:23`. The helper script provides command
execution and file transfer over that shell:

```sh
python3 scripts/pecm30-ncsh.py --cmd 'uname -r; cat /proc/cmdline'
```

The alternative diagnostic init can be used by installing
`scripts/pecm30-busybox-usb-init` as `/init` in a minimal BusyBox-only image.

## Identity and firmware handling

The USB gadget serial is derived from the runtime devicetree or kernel command
line. If no serial is available, `init` falls back to a temporary per-boot
identity. The initramfs does not contain a hardcoded handset serial.

The repository intentionally excludes all vendor firmware and calibration
files. Use `FIRMWARE_DIR` for local testing and do not commit generated images.

## License

GPL-2.0. See `LICENSE`.
