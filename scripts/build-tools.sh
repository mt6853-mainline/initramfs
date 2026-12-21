#!/bin/sh
set -eu

root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
staging=${1:-"$root/build/rootfs"}
cross=${CROSS_COMPILE:-aarch64-linux-gnu-}
compiler=${CC:-${cross}gcc}
flags=${CFLAGS:--static -Os -s -Wall -Wextra -Werror}

mkdir -p "$staging/bin"

build_tool()
{
    name=$1
    source=$2

    "$compiler" $flags "$source" -o "$staging/bin/$name"
    echo "built $staging/bin/$name"
}

build_tool tcpshell "$root/tools/tcpshell/tcpshell.c"
build_tool pecm30-wlan "$root/tools/pecm30-wlan/pecm30-wlan.c"
build_tool pecm30-kexec "$root/tools/pecm30-kexec/pecm30-kexec.c"
build_tool pecm30-i2c-scan "$root/tools/pecm30-i2c-scan.c"
build_tool pecm30-spi-read "$root/tools/pecm30-spi-read.c"
build_tool pecm30-vibrate "$root/tools/pecm30-vibrate.c"
