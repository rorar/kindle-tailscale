#!/usr/bin/env bash
# tools/kmod/make-index.sh - write kmod-index.json for the release assets.
#
# usage: tools/kmod/make-index.sh [-o OUTDIR] [-u BASE_URL] [DIR...]
#
#   DIR          folder with one subfolder per kernel build, as package/kmod/
#                (the default), kmod/ (the modules of the release only) or
#                the unpacked artifact of build-tun.yml. Several folders
#                make one index.
#                A subfolder counts if it has tun.ko, proc_version and sha256
#                (a module), or proc_version and the file "module" with the
#                name of a module folder in one of the DIRs (another kernel
#                build whose kernel takes the same tun.ko: its own entry,
#                the same asset).
#   -o OUTDIR    copy each tun.ko as OUTDIR/tun-<folder>.ko and write
#                OUTDIR/kmod-index.json. Without -o the index goes to stdout.
#   -u BASE_URL  also write "url": "BASE_URL/<asset>" for each module.
#
# The output is deterministic: no time stamps, modules sorted by
# proc_version_sha256. The format is described in docs/en/development.md,
# "Module index". Format 2 adds to each module of format 1 its "vermagic"
# and "imports" (the symbols tun.ko imports with their CRCs), so that a
# Kindle with another build of the same kernel finds a module that fits.
# Readers of format 2 also read format 1. Needs python3 for the ELF part
# (tools/kmod/verify-crcs.py); a tun.ko that is no ELF file (the test
# fixtures) gets empty values.

set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
OUTDIR=
BASE_URL=
while getopts "o:u:" opt; do
    case $opt in
        o) OUTDIR=$OPTARG ;;
        u) BASE_URL=${OPTARG%/} ;;
        *) echo "usage: make-index.sh [-o OUTDIR] [-u BASE_URL] [DIR...]" >&2; exit 2 ;;
    esac
done
shift $((OPTIND - 1))
[ $# -gt 0 ] || set -- "$HERE/../../package/kmod"

die() { echo "make-index: $*" >&2; exit 1; }
sha() { sha256sum "$1" | cut -d' ' -f1; }

for DIR in "$@"; do
    [ -d "$DIR" ] || die "no folder $DIR"
done
[ -z "$BASE_URL" ] || [[ $BASE_URL =~ ^https://[A-Za-z0-9._~:/%+-]+$ ]] || die "BASE_URL must be https:// without special characters"
[ -z "$OUTDIR" ] || mkdir -p "$OUTDIR"

# module_dir NAME: the module folder NAME in one of the DIRs.
module_dir() {
    local dir
    for dir in "${DIRS[@]}"; do
        if [ -f "$dir/$1/tun.ko" ] && [ -f "$dir/$1/sha256" ]; then
            echo "$dir/$1"
            return 0
        fi
    done
    return 1
}
DIRS=("$@")

entries=()
subdirs=()
for DIR in "$@"; do
    for d in "$DIR"/*/; do [ -d "$d" ] && subdirs+=("${d%/}"); done
done
for d in "${subdirs[@]}"; do
    name=$(basename "$d")
    [ -f "$d/proc_version" ] || continue
    ko_dir=$d
    if [ ! -f "$d/tun.ko" ] && [ -f "$d/module" ]; then
        # another kernel build that takes the module of another folder
        target=$(tr -d ' \r\n' <"$d/module")
        [[ $target =~ ^[A-Za-z0-9._+-]+$ ]] || die "$name: bad folder name in module"
        ko_dir=$(module_dir "$target") || die "$name: module $target not found in ${DIRS[*]}"
    fi
    [ -f "$ko_dir/tun.ko" ] && [ -f "$ko_dir/sha256" ] || continue

    # proc_version_sha256 is the SHA-256 of the bytes of /proc/version: the
    # text with exactly one newline at the end.
    pv=$(cat "$d/proc_version")
    pv_sha=$(printf '%s\n' "$pv" | sha256sum | cut -d' ' -f1)
    uname_r=$(printf '%s\n' "$pv" | awk 'NR == 1 && $1 == "Linux" && $2 == "version" { print $3 }')
    [[ $uname_r =~ ^[A-Za-z0-9._+-]+$ ]] || die "$name: proc_version does not start with \"Linux version <release>\""
    [ "$name" = "${uname_r}_${pv_sha:0:8}" ] || die "$name: folder name must be ${uname_r}_${pv_sha:0:8}"

    ko=$ko_dir/tun.ko
    ko_sha=$(sha "$ko")
    [ "$ko_sha" = "$(tr -d ' \n\r' <"$ko_dir/sha256")" ] || die "$(basename "$ko_dir"): sha256 does not match tun.ko"
    size=$(wc -c <"$ko" | tr -d ' ')

    firmware=
    [ ! -f "$d/firmware" ] || firmware=$(head -n 1 "$d/firmware")
    [[ $firmware =~ ^[A-Za-z0-9._+\ -]*$ ]] || die "$name: firmware has special characters"

    vermagic=
    imports=
    if [ "$(head -c 4 "$ko")" = $'\x7fELF' ]; then
        vermagic=$(python3 -I "$HERE/verify-crcs.py" vermagic "$ko") || die "$name: cannot read vermagic"
        imports=$(python3 -I "$HERE/verify-crcs.py" imports "$ko") || die "$name: cannot read __versions"
        [ "$ko_dir" = "$d" ] || [ "${vermagic%% *}" = "$uname_r" ] ||
            die "$name: module ${ko_dir##*/} is for ${vermagic%% *}, not $uname_r"
    fi
    [[ $vermagic =~ ^[A-Za-z0-9._+\ -]*$ ]] || die "$name: vermagic has special characters"
    [[ $imports =~ ^[A-Za-z0-9_.:,]*$ ]] || die "$name: imports have special characters"

    asset=tun-$(basename "$ko_dir").ko
    url=
    [ -z "$BASE_URL" ] || url=$(printf ',\n      "url": "%s/%s"' "$BASE_URL" "$asset")
    entries+=("$(printf '%s\t    {\n      "proc_version_sha256": "%s",\n      "uname_r": "%s",\n      "firmware": "%s",\n      "vermagic": "%s",\n      "imports": "%s",\n      "asset": "%s",\n      "sha256": "%s",\n      "size": %s%s\n    }' \
        "$pv_sha" "$pv_sha" "$uname_r" "$firmware" "$vermagic" "$imports" "$asset" "$ko_sha" "$size" "$url")")
    [ -z "$OUTDIR" ] || cp "$ko" "$OUTDIR/$asset"
done

dups=$(printf '%s\n' "${entries[@]}" | awk -F '\t' 'NF > 1 { print $1 }' | LC_ALL=C sort | uniq -d)
[ -z "$dups" ] || die "two modules for the same /proc/version: $dups"

index() {
    printf '{\n  "format": 2,\n  "modules": ['
    local first=1
    while IFS= read -r -d '' e; do
        [ $first -eq 1 ] && printf '\n' || printf ',\n'
        first=0
        printf '%s' "${e#*$'\t'}"
    done < <(for e in "${entries[@]}"; do printf '%s\0' "$e"; done | LC_ALL=C sort -z)
    [ $first -eq 1 ] && printf ']\n}\n' || printf '\n  ]\n}\n'
}

if [ -n "$OUTDIR" ]; then
    index >"$OUTDIR/kmod-index.json"
    echo "written: $OUTDIR/kmod-index.json (${#entries[@]} module(s))" >&2
else
    index
fi
