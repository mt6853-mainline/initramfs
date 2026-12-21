#!/bin/sh
set -eu

root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
staging=${1:-"$root/build/rootfs"}
version=1.38.0
url="https://busybox.net/downloads/busybox-$version.tar.bz2"
sha256=34f9ea6ff8636f2c9241153b9114eefa9e65674a45318ae1ef95bb5f31c53bb2
cache=${CACHE_DIR:-"$root/.cache"}
work=${BUSYBOX_WORK:-"$root/build/busybox"}
build=$work/out
archive=${BUSYBOX_TARBALL:-"$cache/busybox-$version.tar.bz2"}
source=${BUSYBOX_SOURCE:-"$work/busybox-$version"}
arch=${ARCH:-arm64}
cross=${CROSS_COMPILE:-aarch64-linux-gnu-}
compiler=${CC:-${cross}gcc}
jobs=${JOBS:-$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 2)}

mkdir -p "$work" "$staging"

if [ -z "${BUSYBOX_SOURCE:-}" ]; then
    if [ ! -f "$archive" ]; then
        mkdir -p "$cache"
        curl -fsSL --connect-timeout 15 "$url" -o "$archive.part"
        mv -f "$archive.part" "$archive"
    fi
    printf '%s  %s\n' "$sha256" "$archive" | sha256sum --check -
    if [ ! -f "$source/Makefile" ]; then
        tar -xjf "$archive" -C "$work"
    fi
fi

if [ ! -f "$source/Makefile" ]; then
    echo "BusyBox source tree not found at $source" >&2
    exit 1
fi

if [ -d "$build" ]; then
    find "$build" -mindepth 1 -delete
fi
mkdir -p "$build"
cp "$root/configs/busybox.config" "$build/.config"

yes '' | make -C "$source" O="$build" ARCH="$arch" CROSS_COMPILE="$cross" \
    CC="$compiler" oldconfig >/dev/null
make -C "$source" O="$build" ARCH="$arch" CROSS_COMPILE="$cross" \
    CC="$compiler" -j"$jobs"
make -C "$source" O="$build" ARCH="$arch" CROSS_COMPILE="$cross" \
    CC="$compiler" CONFIG_PREFIX="$staging" install

for applet in ash sh ip mount mdev rfkill; do
    if [ ! -e "$staging/bin/$applet" ] && [ ! -e "$staging/sbin/$applet" ] &&
       [ ! -e "$staging/usr/bin/$applet" ] && [ ! -e "$staging/usr/sbin/$applet" ]; then
        echo "BusyBox applet missing after install: $applet" >&2
        exit 1
    fi
done

echo "installed BusyBox $version into $staging"
