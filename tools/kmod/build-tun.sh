#!/bin/sh
# tools/kmod/build-tun.sh - build tun.ko for one Kindle kernel build.
#
# usage: tools/kmod/build-tun.sh REPORT.tar.gz SOURCE_URL SOURCE_MD5
#
#   REPORT.tar.gz  device report made on the Kindle with
#                  "kpm launch kindle-tailscale report" (contains
#                  proc_version, config.gz and reference modules)
#   SOURCE_URL     Amazon GPL source archive for the firmware of the device,
#                  listed on https://www.amazon.com/gp/help/customer/display.html/?nodeId=200203720
#   SOURCE_MD5     MD5 of that archive (Amazon's S3 ETag)
#
# Needs docker or podman. Builds in ./work, writes package/kmod/<name>/.
# The module is only accepted if its symbol versions match the reference
# modules of the device (see verify-crcs.py).

set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$HERE/../.." && pwd)
REPORT=$1
URL=$2
MD5=$3
W=$HERE/work
rm -rf "$W/report" "$W/build" "$W/ext"
mkdir -p "$W/report" "$W/build" "$W/ext" "$W/src"

tar -xzf "$REPORT" -C "$W/report"
PV=$(cat "$W/report/proc_version")
KREL=$(cat "$W/report/uname_r")
echo "kernel: $PV"

ARCHIVE=$W/src/$(basename "$URL")
[ -f "$ARCHIVE" ] || curl -fsSL -o "$ARCHIVE" "$URL"
[ "$(md5sum "$ARCHIVE" | cut -d' ' -f1)" = "$MD5" ] || { echo "MD5 of the source archive is wrong" >&2; exit 1; }

KTAR=$(tar -tzf "$ARCHIVE" | grep -E '(^|/)linux-[0-9.]+\.tar\.(gz|xz|bz2)$' | head -n 1)
[ -n "$KTAR" ] || { echo "no linux-*.tar.* in the source archive" >&2; exit 1; }
rm -rf "$W/src/kernel" && mkdir -p "$W/src/kernel"
tar -xzf "$ARCHIVE" -C "$W/src" "$KTAR"
tar -xf "$W/src/$KTAR" -C "$W/src/kernel"
KSRC=$W/src/kernel
[ -f "$KSRC/Makefile" ] || KSRC=$(dirname "$(find "$W/src/kernel" -maxdepth 2 -name Makefile | head -n 1)")

zcat "$W/report/config.gz" >"$W/build/.config"
cp "$KSRC/drivers/net/tun.c" "$W/ext/"
echo 'obj-m := tun.o' >"$W/ext/Kbuild"

DOCKER=$(command -v docker || command -v podman)
"$DOCKER" build -q -t kindle-kbuild:xenial "$HERE" >/dev/null
# Build the kernel objects (not the image: Amazon leaves out some files),
# then the module as an external module against the collected CRCs.
"$DOCKER" run --rm -v "$KSRC:/src:ro,Z" -v "$W/build:/build:Z" kindle-kbuild:xenial sh -c '
    cd /src
    make O=/build ARCH=arm CROSS_COMPILE=arm-linux-gnueabihf- olddefconfig >/dev/null
    scripts/config --file /build/.config --module CONFIG_TUN
    make O=/build ARCH=arm CROSS_COMPILE=arm-linux-gnueabihf- olddefconfig >/dev/null
    make O=/build ARCH=arm CROSS_COMPILE=arm-linux-gnueabihf- -k -j"$(nproc)" vmlinux >/dev/null 2>&1 || true'
python3 -I "$HERE/verify-crcs.py" symvers "$W/build" >"$W/build/Module.symvers"
"$DOCKER" run --rm -v "$KSRC:/src:ro,Z" -v "$W/build:/build:Z" -v "$W/ext:/ext:Z" kindle-kbuild:xenial sh -c '
    make -C /build ARCH=arm CROSS_COMPILE=arm-linux-gnueabihf- M=/ext modules >/dev/null &&
    arm-linux-gnueabihf-strip --strip-debug /ext/tun.ko'

python3 -I "$HERE/verify-crcs.py" check "$W/ext/tun.ko" "$W/report" "$W/build"

NAME=${KREL}_$(echo "$PV" | sha256sum | cut -c1-8)
OUT=$REPO/package/kmod/$NAME
mkdir -p "$OUT"
cp "$W/ext/tun.ko" "$OUT/tun.ko"
cp "$W/report/config.gz" "$OUT/config.gz"
printf '%s\n' "$PV" >"$OUT/proc_version"
sha256sum "$OUT/tun.ko" | cut -d' ' -f1 >"$OUT/sha256"
cat >"$OUT/SOURCE.txt" <<EOT
tun.ko for $PV
Source: $URL (MD5 $MD5)
Configuration: /proc/config.gz of the device (config.gz in this folder), CONFIG_TUN=m as the only change.
Compiler: arm-linux-gnueabihf-gcc 5.4.0 (Ubuntu 16.04, see Dockerfile), strip --strip-debug.
Checked with tools/kmod/verify-crcs.py against the reference modules of the device report.
License: GPL-2.0 (Linux kernel source).
EOT
echo "written: $OUT"
