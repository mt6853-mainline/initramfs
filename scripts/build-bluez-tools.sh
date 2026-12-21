#!/bin/sh
set -eu

root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
staging=${1:-"$root/build/rootfs"}
version=5.79
url="https://www.kernel.org/pub/linux/bluetooth/bluez-$version.tar.xz"
sha256=4164a5303a9f71c70f48c03ff60be34231b568d93a9ad5e79928d34e6aa0ea8a
cache=${CACHE_DIR:-"$root/.cache"}
work=${BLUEZ_WORK:-"$root/build/bluez"}
archive=${BLUEZ_TARBALL:-"$cache/bluez-$version.tar.xz"}
source=${BLUEZ_SOURCE:-"$work/bluez-$version"}
cross=${CROSS_COMPILE:-aarch64-linux-gnu-}
compiler=${CC:-${cross}gcc}

mkdir -p "$work" "$staging/bin"

if [ -z "${BLUEZ_SOURCE:-}" ]; then
    if [ ! -f "$archive" ]; then
        mkdir -p "$cache"
        curl -fsSL --connect-timeout 15 "$url" -o "$archive.part"
        mv -f "$archive.part" "$archive"
    fi
    printf '%s  %s\n' "$sha256" "$archive" | sha256sum --check -
    if [ ! -f "$source/tools/hcitool.c" ]; then
        tar -xJf "$archive" -C "$work"
    fi
fi

if [ ! -f "$source/tools/hcitool.c" ]; then
    echo "BlueZ source tree not found at $source" >&2
    exit 1
fi

build_bluez_tool()
{
    tool=$1
    shift

    "$compiler" -Os -static -s -ffunction-sections -fdata-sections \
        -Wl,--gc-sections '-DVERSION="5.79"' -I "$source" \
        "$source/tools/$tool.c" "$source/lib/bluetooth.c" \
        "$source/lib/hci.c" "$@" -o "$staging/bin/$tool"
    echo "built $staging/bin/$tool"
}

build_bluez_tool hcitool "$source/src/oui.c"
build_bluez_tool hciconfig
