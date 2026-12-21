# Firmware injection

The repository does not ship firmware extracted from a handset. Build an
image with the optional `FIRMWARE_DIR` environment variable:

```sh
FIRMWARE_DIR=/path/to/firmware ./scripts/build.sh
```

The directory is copied into `/lib/firmware` in the initramfs. Keep the layout
expected by the kernel drivers, for example:

```text
FIRMWARE_DIR/
  mediatek/mt6853/
    WIFI
    BT_Addr
    soc2_0_ram_wifi_3c_1_hdr.bin
    soc2_0_ram_wifi_3d_1_hdr.bin
  txpowerctrl.cfg
  tp/20041/FW_NF_NT36672C_BOE.img
```

The main init script also tries to read `APCFG/APRDEB/WIFI` from any read-only
mounted block partition and copies it to `/lib/firmware/mediatek/mt6853/WIFI`
at boot. Firmware and calibration data are device-specific and must not be
committed to this repository.
