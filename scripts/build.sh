#!/bin/sh
set -eu

root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
build_dir=${BUILD_DIR:-"$root/build"}
staging=${STAGING_DIR:-"$build_dir/rootfs"}
output=${OUTPUT:-"$root/initramfs.cpio.gz"}

mkdir -p "$build_dir"
if [ -d "$staging" ]; then
    find "$staging" -mindepth 1 -delete
else
    mkdir -p "$staging"
fi
mkdir -p "$staging/bin" "$staging/sbin" "$staging/dev" "$staging/proc" \
    "$staging/sys" "$staging/run" "$staging/tmp" "$staging/lib/firmware"

install -m 755 "$root/init" "$staging/init"

if [ -n "${FIRMWARE_DIR:-}" ]; then
    if [ ! -d "$FIRMWARE_DIR" ]; then
        echo "FIRMWARE_DIR is not a directory: $FIRMWARE_DIR" >&2
        exit 1
    fi
    cp -a "$FIRMWARE_DIR/." "$staging/lib/firmware/"
    echo "installed external firmware from $FIRMWARE_DIR"
fi

"$root/scripts/build-tools.sh" "$staging"
"$root/scripts/build-busybox.sh" "$staging"
"$root/scripts/build-bluez-tools.sh" "$staging"
"$root/scripts/package.sh" "$staging" "$output"
