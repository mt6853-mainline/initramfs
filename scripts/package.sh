#!/bin/sh
set -eu

root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
source_dir=$(readlink -f -- "${1:-"$root/build/rootfs"}")
output=${2:-"$root/initramfs.cpio.gz"}
output_dir=$(dirname -- "$output")
output_real=$(readlink -m -- "$output")
partial="$output_real.part"

case "$output_real" in
    "$source_dir"/*)
        echo "output must not be inside staging directory: $output" >&2
        exit 1
        ;;
esac

if [ ! -x "$source_dir/init" ]; then
    echo "missing executable init: $source_dir/init" >&2
    exit 1
fi

cleanup()
{
    rm -f -- "$partial"
}
trap cleanup EXIT HUP INT TERM

mkdir -p -- "$output_dir"
(
    cd "$source_dir"
    find . -print0 | LC_ALL=C sort -z \
        | cpio --null --create --format=newc --owner=0:0 --reproducible
) | gzip -9 > "$partial"

gzip -t "$partial"
mv -f -- "$partial" "$output"
trap - EXIT HUP INT TERM
echo "created $output"
