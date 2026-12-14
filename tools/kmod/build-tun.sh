#!/bin/sh
# tools/kmod/build-tun.sh - build tun.ko for one Kindle kernel build.
#
# usage: tools/kmod/build-tun.sh REPORT.tar.gz SOURCE_KEY
#        tools/kmod/build-tun.sh REPORT.tar.gz SOURCE_URL SOURCE_MD5
#
#   REPORT.tar.gz  device report made on the Kindle with
#                  "kpm launch kindle-tailscale report" (contains
#                  proc_version, config.gz and reference modules), or
#                  made from a firmware package with report-from-firmware.sh
#   SOURCE_KEY     key of the Amazon GPL source archive in sources.tsv,
#                  e.g. 5.18.1_4417610025
#   SOURCE_URL     or the URL of the archive directly, from
#                  https://www.amazon.com/gp/help/customer/display.html/?nodeId=200203720
#   SOURCE_MD5     and its MD5 (Amazon's S3 ETag)
#
# Needs docker or podman. Builds in tools/kmod/work and writes
# $KMOD_OUT/<uname -r>_<first 8 hex digits of sha256(proc_version)>/
# (KMOD_OUT defaults to package/kmod). The module is only accepted if its
# symbol versions match the reference modules of the device (verify-crcs.py).

set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$HERE/../.." && pwd)
REPORT=${1:?usage: build-tun.sh REPORT.tar.gz SOURCE_KEY | SOURCE_URL SOURCE_MD5}
FIRMWARE=
if [ $# -eq 2 ]; then
    KEY=$2
    LINE=$(sh "$HERE/source-of.sh" "$KEY")
    URL=$(printf '%s' "$LINE" | cut -f1)
    MD5=$(printf '%s' "$LINE" | cut -f2)
    FIRMWARE=$(printf '%s' "$LINE" | cut -f4)
else
    KEY=
    URL=${2:?SOURCE_URL missing}
    MD5=${3:?SOURCE_MD5 missing}
fi
OUT_BASE=${KMOD_OUT:-$REPO/package/kmod}
W=${KMOD_WORK:-$HERE/work}
rm -rf "$W/report" "$W/build" "$W/ext"
mkdir -p "$W/report" "$W/build" "$W/ext" "$W/src"

# The report may come from anybody. Unpack only the files that do_report
# writes, all of them regular files, and at most 10 MB.
[ "$(wc -c <"$REPORT")" -le 10485760 ] || { echo "report is larger than 10 MB" >&2; exit 1; }
tar -tvzf "$REPORT" | awk '$1 !~ /^[-d]/ { bad = 1 } END { exit bad }' ||
    { echo "report contains links or special files" >&2; exit 1; }
tar -tzf "$REPORT" | sed 's|^\./||' |
    grep -vxE '|proc_version|uname_r|uname_m|config\.gz|firmware|version|tun_state|kcrcs|modules/?|modules/[A-Za-z0-9_.+-]+\.ko' &&
    { echo "report contains unexpected files (listed above)" >&2; exit 1; }
tar -xzf "$REPORT" -C "$W/report" --no-same-owner --no-same-permissions
for f in proc_version uname_r config.gz; do
    [ -s "$W/report/$f" ] || { echo "report has no $f" >&2; exit 1; }
done
PV=$(cat "$W/report/proc_version")
KREL=$(cat "$W/report/uname_r")
printf '%s\n' "$KREL" | grep -qxE '[A-Za-z0-9._+-]+' || { echo "bad uname_r in report" >&2; exit 1; }
echo "kernel: $PV"

# The optional files firmware ("Kindle 5.18.1 (...)") and version ("System
# Software Version: 025-juno_1801_moonshine_rex-441761", first line of
# /etc/version.txt) name the build: 5.18.1_4417610025. A source key for
# another build is most likely the source of another device.
FW=$(sed -n '1s/^Kindle \([0-9][0-9.]*\) .*/\1/p' "$W/report/firmware" 2>/dev/null || true)
BUILD=$(sed -n '1s/^System Software Version: \([0-9]\{1,4\}\)-.*-\([0-9]\{1,\}\)$/\2 \1/p' "$W/report/version" 2>/dev/null |
    awk '{ printf "%s%04d", $1, $2 }' || true)
if [ -n "$FW" ] && [ -n "$BUILD" ]; then
    echo "build: ${FW}_$BUILD"
    if [ -n "$KEY" ] && [ "$KEY" != "${FW}_$BUILD" ]; then
        echo "the report is from build ${FW}_$BUILD, but the source key is $KEY" >&2
        echo "(to build with another source anyway, give SOURCE_URL SOURCE_MD5)" >&2
        exit 1
    fi
fi

ARCHIVE=$W/src/$(basename "$URL")
[ -f "$ARCHIVE" ] || curl -fsSL -o "$ARCHIVE" "$URL"
[ "$(md5sum "$ARCHIVE" | cut -d' ' -f1)" = "$MD5" ] || { echo "MD5 of the source archive is wrong" >&2; exit 1; }

KTAR=$(tar -tzf "$ARCHIVE" | grep -E '(^|/)linux-[A-Za-z0-9._]+\.tar\.(gz|xz|bz2)$' | head -n 1)
[ -n "$KTAR" ] || { echo "no linux-*.tar.* in the source archive" >&2; exit 1; }
rm -rf "$W/src/kernel" && mkdir -p "$W/src/kernel"
tar -xzf "$ARCHIVE" -C "$W/src" "$KTAR"
tar -xf "$W/src/$KTAR" -C "$W/src/kernel"
KSRC=$W/src/kernel
[ -f "$KSRC/Makefile" ] || KSRC=$(dirname "$(find "$W/src/kernel" -maxdepth 2 -name Makefile | head -n 1)")

zcat "$W/report/config.gz" >"$W/build/.config"
cp "$KSRC/drivers/net/tun.c" "$W/ext/"
echo 'obj-m := tun.o' >"$W/ext/Kbuild"

# Compiler: gcc 5.4 (the shipped 4.1.15 modules were built with it). A
# kernel with include/linux/compiler-gcc4.h but no compiler-gcc5.h (Linux
# before 3.18, such as 3.0.35 and 3.10.53 of the older Kindles) does not
# build with gcc 5: there gcc 4.9, the major version Amazon's own kernels
# were built with. Linux 4.x has one compiler-gcc.h for all versions.
CC_BIN=arm-linux-gnueabihf-gcc
CC_NAME="arm-linux-gnueabihf-gcc 5.4.0"
if [ -f "$KSRC/include/linux/compiler-gcc4.h" ] && [ ! -f "$KSRC/include/linux/compiler-gcc5.h" ]; then
    CC_BIN=arm-linux-gnueabihf-gcc-4.9
    CC_NAME="arm-linux-gnueabihf-gcc-4.9 (4.9.3)"
fi
# A kernel without CONFIG_MODVERSIONS checks only the vermagic of a module:
# no symbol CRCs to collect, so the kernel objects are not needed, only the
# prepared tree (modules_prepare).
MODVERSIONS=no
grep -qx 'CONFIG_MODVERSIONS=y' "$W/build/.config" && MODVERSIONS=yes

DOCKER=$(command -v docker || command -v podman)
"$DOCKER" build -q -t kindle-kbuild:xenial "$HERE" >/dev/null
# Rootful docker writes as root; run as the calling user instead, so that
# this script can read and clean up the build. Rootless podman maps the
# user already.
RUN_AS=
"$DOCKER" --version | grep -qi podman || RUN_AS="--user $(id -u):$(id -g)"
# Build the kernel objects (not the image: Amazon leaves out some files),
# then the module as an external module against the collected CRCs.
# olddefconfig is missing before Linux 3.7; oldnoconfig does the same there
# for a complete configuration such as /proc/config.gz.
# shellcheck disable=SC2086,SC2016 # RUN_AS is empty or two words; $(nproc) runs in the container
"$DOCKER" run --rm $RUN_AS -e CC_BIN="$CC_BIN" -e MODVERSIONS="$MODVERSIONS" \
    -v "$KSRC:/src:ro,Z" -v "$W/build:/build:Z" kindle-kbuild:xenial sh -c '
    cd /src
    K="make O=/build ARCH=arm CROSS_COMPILE=arm-linux-gnueabihf- CC=$CC_BIN"
    $K olddefconfig >/dev/null 2>&1 || $K oldnoconfig >/dev/null
    scripts/config --file /build/.config --module CONFIG_TUN
    $K olddefconfig >/dev/null 2>&1 || $K oldnoconfig >/dev/null
    if [ "$MODVERSIONS" = yes ]; then
        $K -k -j"$(nproc)" vmlinux >/dev/null 2>&1 || true
    else
        $K -j"$(nproc)" modules_prepare >/dev/null
    fi'
python3 -I "$HERE/verify-crcs.py" symvers "$W/build" >"$W/build/Module.symvers"
# The module folder is /tunext in the container: its path ends up in tun.ko
# (__FILE__), and the shipped PW4 module was built there. Keep it, so that
# the same report and source give a byte-identical tun.ko.
# shellcheck disable=SC2086,SC2016 # $CC_BIN is expanded in the container
"$DOCKER" run --rm $RUN_AS -e CC_BIN="$CC_BIN" -v "$KSRC:/src:ro,Z" -v "$W/build:/build:Z" -v "$W/ext:/tunext:Z" kindle-kbuild:xenial sh -c '
    make -C /build ARCH=arm CROSS_COMPILE=arm-linux-gnueabihf- CC=$CC_BIN M=/tunext modules >/dev/null &&
    arm-linux-gnueabihf-strip --strip-debug /tunext/tun.ko'

python3 -I "$HERE/verify-crcs.py" check "$W/ext/tun.ko" "$W/report" "$W/build"

# Folder name: kernel release and the first 8 hex digits of the SHA-256 of
# proc_version (the text of /proc/version with its newline at the end).
NAME=${KREL}_$(printf '%s\n' "$PV" | sha256sum | cut -c1-8)
OUT=$OUT_BASE/$NAME
mkdir -p "$OUT"
cp "$W/ext/tun.ko" "$OUT/tun.ko"
cp "$W/report/config.gz" "$OUT/config.gz"
printf '%s\n' "$PV" >"$OUT/proc_version"
sha256sum "$OUT/tun.ko" | cut -d' ' -f1 >"$OUT/sha256"
[ -z "$FIRMWARE" ] || printf '%s\n' "$FIRMWARE" >"$OUT/firmware"
cat >"$OUT/SOURCE.txt" <<EOT
tun.ko for $PV
Source: $URL (MD5 $MD5${KEY:+, key $KEY in tools/kmod/sources.tsv})
Configuration: /proc/config.gz of the device (config.gz in this folder), CONFIG_TUN=m as the only change.
Compiler: $CC_NAME (Ubuntu 16.04, see Dockerfile), strip --strip-debug.
Checked with tools/kmod/verify-crcs.py against the reference modules of the device report.
License: GPL-2.0 (Linux kernel source).
EOT
echo "written: $OUT"
