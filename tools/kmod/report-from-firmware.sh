#!/bin/sh
# tools/kmod/report-from-firmware.sh - make a device report from Amazon's
# firmware update package, so that build-tun.sh needs no Kindle.
#
# usage: tools/kmod/report-from-firmware.sh UPDATE.bin REPORT.tar.gz
#
#   UPDATE.bin     Amazon's update_kindle_*.bin (see firmware.tsv; check its
#                  SHA-256 first, this script trusts the file no more than a
#                  device report)
#   REPORT.tar.gz  written; the same files as "kpm launch kindle-tailscale
#                  report": proc_version, uname_r, uname_m, config.gz,
#                  firmware, version, tun_state and modules/*.ko (all modules
#                  of the kernel, for the symbol check of verify-crcs.py),
#                  and kcrcs: the CRC of every symbol the kernel exports,
#                  read from its own table (only with CONFIG_MODVERSIONS)
#
# Needs: KindleTool (https://github.com/NiLuJe/KindleTool, GPL-3.0), run as
# an external program; build it with tools/kmod/build-kindletool.sh, or set
# KINDLETOOL to its path. Also python3, lzop, debugfs (e2fsprogs), GNU tar.
# Works for the i.MX packages: an Android boot.img (Paperwhite 4, Kindle 10,
# Oasis 2 and 3) or a U-Boot uImage (Paperwhite 2 and 3, Kindle 7 and 8,
# Voyage, Oasis 1). Other packages (MediaTek, from the Kindle 11 on) stop
# with an error. Peak disk use: about 2.5 times the package (work
# folder under TMPDIR).

set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
BIN=${1:?usage: report-from-firmware.sh UPDATE.bin REPORT.tar.gz}
OUT=${2:?usage: report-from-firmware.sh UPDATE.bin REPORT.tar.gz}
KT=${KINDLETOOL:-$HERE/work/kindletool/KindleTool/Release/kindletool}
[ -x "$KT" ] || KT=$(command -v kindletool) ||
    { echo "KindleTool not found: run tools/kmod/build-kindletool.sh or set KINDLETOOL" >&2; exit 1; }
for t in python3 lzop debugfs; do
    command -v "$t" >/dev/null || { echo "$t is not installed" >&2; exit 1; }
done
[ -f "$BIN" ] || { echo "no such file: $BIN" >&2; exit 1; }
case $OUT in /*) ;; *) OUT=$PWD/$OUT ;; esac

W=$(mktemp -d "${TMPDIR:-/tmp}/kmod-fw.XXXXXX")
trap 'rm -rf "$W"' EXIT INT TERM
mkdir -p "$W/x" "$W/k" "$W/m" "$W/r/modules" "$W/tmp"
die() { echo "report-from-firmware.sh: $*" >&2; exit 1; }

# 1. Unpack the package: signing envelope (SP01) around a recovery package
#    (FB03), whose payload is a tar archive with boot.img and rootfs.img.gz.
TARGET=$("$KT" convert -i "$BIN" 2>&1 </dev/null | sed -n 's/^Target OTA[[:space:]]*\([0-9][0-9]*\)$/\1/p' | head -n 1)
# KindleTool sets stdin to binary mode and fails without one: /dev/null.
TMPDIR=$W/tmp "$KT" extract "$BIN" "$W/x" >"$W/kindletool.log" 2>&1 </dev/null ||
    { cat "$W/kindletool.log" >&2; die "KindleTool could not unpack $BIN"; }
BOOT=$(find "$W/x" -type f -name boot.img | head -n 1)
UIMAGE=$(find "$W/x" -type f -name uImage | head -n 1)
ROOT=$(find "$W/x" -type f -name 'rootfs.img*' ! -name '*.sig' | head -n 1)
[ -n "$BOOT" ] || [ -n "$UIMAGE" ] || die "no boot.img and no uImage in the package (not an i.MX package?)"
[ -n "$ROOT" ] || die "no rootfs.img in the package"

# 2. Kernel: boot.img -> zImage (or the uImage) -> decompressed kernel ->
#    banner, config and the kernel's own symbol CRCs.
if [ -n "$BOOT" ]; then
    python3 -I "$HERE/kimage.py" split "$BOOT" "$W/k"
    python3 -I "$HERE/kimage.py" vmlinux "$W/k/kernel" "$W/k/vmlinux"
else
    python3 -I "$HERE/kimage.py" vmlinux "$UIMAGE" "$W/k/vmlinux"
fi
python3 -I "$HERE/kimage.py" banner "$W/k/vmlinux" >"$W/r/proc_version"
python3 -I "$HERE/kimage.py" ikconfig "$W/k/vmlinux" "$W/r/config.gz"
if zcat "$W/r/config.gz" | grep -qx 'CONFIG_MODVERSIONS=y'; then
    python3 -I "$HERE/kimage.py" kcrcs "$W/k/vmlinux" >"$W/r/kcrcs"
fi
KREL=$(sed -n 's/^Linux version \([^ ]*\) .*/\1/p' "$W/r/proc_version")
printf '%s\n' "$KREL" | grep -qxE '[A-Za-z0-9._+-]+' || die "bad kernel release in the banner"
rm -rf "$W/k"

# 3. Root file system: modules and version files, read with debugfs (no
#    mount, no root rights). Unpack it and drop the rest of the package first.
case $ROOT in
    *.gz) gzip -dc "$ROOT" >"$W/rootfs.img" ;;
    *) mv "$ROOT" "$W/rootfs.img" ;;
esac
rm -rf "$W/x"
fs_cat() { debugfs -R "cat $1" "$W/rootfs.img" 2>/dev/null; }
debugfs -R "rdump /lib/modules/$KREL $W/m" "$W/rootfs.img" >"$W/debugfs.log" 2>&1
[ -d "$W/m/$KREL" ] || { cat "$W/debugfs.log" >&2; die "no /lib/modules/$KREL in the root file system"; }
# Older firmware ships some modules with debug information (bcmdhd.ko of
# the Paperwhite 4 5.10.x has 7 MB). build-tun.sh takes reports up to 10 MB,
# so modules over 2 MB stay out; the CRC check has the other modules and,
# with CONFIG_MODVERSIONS, the kernel's own table (kcrcs).
find "$W/m/$KREL" -type f -name '*.ko' | while read -r m; do
    n=$(basename "$m")
    printf '%s\n' "$n" | grep -qxE '[A-Za-z0-9_.+-]+\.ko' || die "odd module name: $n"
    [ ! -e "$W/r/modules/$n" ] || die "two modules named $n"
    if [ "$(wc -c <"$m")" -gt 2097152 ]; then
        echo "left out (over 2 MB): $n" >&2
        continue
    fi
    cp "$m" "$W/r/modules/$n"
done
COUNT=$(find "$W/r/modules" -name '*.ko' | wc -l)
[ "$COUNT" -gt 0 ] || die "no modules in /lib/modules/$KREL"
fs_cat /etc/prettyversion.txt | awk 'NR == 1' >"$W/r/firmware"
fs_cat /etc/version.txt | awk 'NR == 1' >"$W/r/version"
rm -f "$W/rootfs.img"
[ -s "$W/r/firmware" ] || die "no /etc/prettyversion.txt"
[ -s "$W/r/version" ] || die "no /etc/version.txt"

printf '%s\n' "$KREL" >"$W/r/uname_r"
zcat "$W/r/config.gz" | grep -q '^CONFIG_CPU_V7=y' && echo armv7l >"$W/r/uname_m"
{ echo "from firmware package $(basename "$BIN")"
  zcat "$W/r/config.gz" | grep -E "^(# )?CONFIG_(TUN|MODULES|MODVERSIONS|MODULE_SIG)[ =]"; } >"$W/r/tun_state"

# The build number in /etc/version.txt ("... -441761", prefix "025-") must be
# the target of the package header (4417610025).
BUILD=$(sed -n 's/^System Software Version: \([0-9]\{1,4\}\)-.*-\([0-9]\{1,\}\)$/\2 \1/p' "$W/r/version" |
    awk '{ printf "%s%04d", $1, $2 }')
if [ -n "$TARGET" ] && [ "$BUILD" != "$TARGET" ]; then
    echo "warning: build $BUILD in /etc/version.txt, but the package targets $TARGET" >&2
fi

# Same bytes for the same package: sorted names, fixed owner and time.
tar --sort=name --owner=0 --group=0 --numeric-owner --mtime=@0 -C "$W/r" -cf - . | gzip -n >"$OUT"
echo "kernel: $(cat "$W/r/proc_version")"
echo "firmware: $(cat "$W/r/firmware"), build ${BUILD:-unknown}; $COUNT modules -> $OUT"
