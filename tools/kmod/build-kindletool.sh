#!/bin/sh
# tools/kmod/build-kindletool.sh - build KindleTool at a fixed commit.
#
# usage: tools/kmod/build-kindletool.sh [DIR]
#
# KindleTool (https://github.com/NiLuJe/KindleTool, GPL-3.0, by NiLuJe and
# others) unpacks Amazon's update packages for report-from-firmware.sh. This
# repository uses it as an external program only and contains none of its
# code. The script clones the commit below into DIR (default
# tools/kmod/work/kindletool) and builds DIR/KindleTool/Release/kindletool.
# If that program exists and runs, it does nothing.
#
# Needs git, make, gcc, pkg-config and the headers of libarchive, nettle and
# zlib (Debian/Ubuntu: libarchive-dev nettle-dev zlib1g-dev).
#
# The program contains user@host of the build machine in its version text:
# do not commit or publish a program built on your own computer.

set -eu
COMMIT=f31462807b2d50c6ecf2ab4357446b14b882068b
REPO_URL=https://github.com/NiLuJe/KindleTool.git
HERE=$(cd "$(dirname "$0")" && pwd)
DIR=${1:-$HERE/work/kindletool}
KT=$DIR/KindleTool/Release/kindletool

if [ -x "$KT" ] && "$KT" version >/dev/null 2>&1 &&
    [ "$(git -C "$DIR" rev-parse HEAD 2>/dev/null)" = "$COMMIT" ]; then
    echo "$KT"
    exit 0
fi
rm -rf "$DIR"
mkdir -p "$DIR"
git -C "$DIR" init -q
git -C "$DIR" fetch -q --depth 1 "$REPO_URL" "$COMMIT"
git -C "$DIR" -c advice.detachedHead=false checkout -q FETCH_HEAD
[ "$(git -C "$DIR" rev-parse HEAD)" = "$COMMIT" ] || { echo "wrong KindleTool commit" >&2; exit 1; }
# The Makefile optimizes with -march=native. A program for the CPU of one
# machine may crash on another (CI runners differ), so build without it.
make -C "$DIR/KindleTool" -s CFLAGS="-O2 -pipe" >"$DIR/build.log" 2>&1 ||
    { cat "$DIR/build.log" >&2; echo "KindleTool did not build" >&2; exit 1; }
"$KT" version >/dev/null 2>&1 || { echo "the built KindleTool does not run" >&2; exit 1; }
echo "$KT"
