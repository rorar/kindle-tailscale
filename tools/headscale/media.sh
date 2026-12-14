#!/usr/bin/env bash
# tools/headscale/media.sh - screenshots and animations for the README from
# an emulated Kindle (tests/emulator), and a contact sheet for the privacy
# review. Never record a real Kindle or a real tailnet (README.md here).
#
# A session keeps one emulated Kindle running between commands:
#   media.sh vm-up [INSTANCE]      boot (default pw4-5.18.1-jb260; -snapshot:
#                                  nothing stays on the disk); 2-4 min
#   media.sh vm-down               stop it
#   media.sh env                   VM_SSH_PORT, VM_SOCK_DIR, panel size
#   media.sh install               build the package from this working tree
#                                  and install it with the guest's KPM
#   media.sh set NAME VALUE        a setting of kindle-tailscale in the guest
#   media.sh ssh CMD...            run CMD as root in the guest
#   media.sh shot FILE.png         one screenshot (QMP screendump)
#   media.sh tap X Y               a finger tap at panel pixel X,Y (QEMU
#                                  input-send-event; never write touch events
#                                  to /dev/input in the guest)
#   media.sh frames DIR SECONDS [INTERVAL]   screenshots DIR/000.png ... every
#                                  INTERVAL s (default 0.4) until SECONDS pass
#                                  or DIR/end exists
# Then, without a VM:
#   media.sh uniq DIR              the distinct frames of DIR and how many
#                                  captures each lasted (pick the stable ones)
#   media.sh mark IN.png X Y OUT.png   a grey tap mark at X,Y
#   media.sh png IN.png OUT.png    a README screenshot: 643 px wide (60 %),
#                                  grey, 16 colours, no metadata
#   media.sh gif OUT.gif LIST      LIST: lines "CENTISECONDS FILE" (files
#                                  relative to LIST); 600 px wide, grey,
#                                  16 colours, no metadata, loops
#   media.sh sheet OUT.png FILE.gif|FILES...   contact sheet of all frames
#   media.sh check FILE.gif        size, frames, length, metadata
#
# Settings: KINDLE_EMU_CACHE (default ~/.cache/kindle-emu), EMU_INSTANCE
# (instead of the argument of vm-up and for the other commands),
# MEDIA_WIDTH (600), MEDIA_COLORS (16).

set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$HERE/../.." && pwd)
export KINDLE_EMU_CACHE=${KINDLE_EMU_CACHE:-$HOME/.cache/kindle-emu}
EMU_INSTANCE=${EMU_INSTANCE:-pw4-5.18.1-jb260}
MEDIA_WIDTH=${MEDIA_WIDTH:-600}
MEDIA_COLORS=${MEDIA_COLORS:-16}
EINK_DIR=$KINDLE_EMU_CACHE/eink-emulator

die() { echo "media.sh: $*" >&2; exit 1; }
session_dir() { echo "$KINDLE_EMU_CACHE/media/${EMU_INSTANCE//./_}"; }

load_env() {
    local f
    f=$(session_dir)/vm.env
    [ -f "$f" ] || die "no session for $EMU_INSTANCE (media.sh vm-up)"
    # shellcheck disable=SC1090 # written by _keep
    . "$f"
}

gssh() {
    ssh -o BatchMode=yes -o ConnectTimeout=5 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
        -o LogLevel=ERROR -i "$EINK_DIR/build/ssh/id_ed25519" -p "$VM_SSH_PORT" root@127.0.0.1 "$@"
}
qmp() { python3 -I "$EINK_DIR/scripts/eink-qmp.py" --socket "$VM_SOCK_DIR/q.sock" "$@"; }

# _keep INSTANCE: the session process. Boots with tests/emulator/vm.sh and
# holds the instance (and its lock) until vm-down.
cmd_keep() {
    local sd
    sd=$(session_dir)
    LOG_DIR=$sd/log
    export LOG_DIR
    FIRMWARE_TSV=$REPO/tests/emulator/firmware.tsv
    # shellcheck source=../../tests/emulator/vm.sh
    . "$REPO/tests/emulator/vm.sh"
    set +e # vm.sh is written for scripts without -e
    vm_use "$EMU_INSTANCE" || exit 1
    trap vm_stop EXIT
    vm_boot || { echo "boot failed"; exit 1; }
    vm_screenshot "$sd/size.png"
    local size
    size=$(magick identify -format '%w %h' "$sd/size.png")
    printf 'VM_SSH_PORT=%s\nVM_SOCK_DIR=%s\nVM_PID=%s\nVM_W=%s\nVM_H=%s\n' \
        "$VM_SSH_PORT" "$VM_SOCK_DIR" "$VM_PID" "${size% *}" "${size#* }" >"$sd/vm.env.tmp"
    mv "$sd/vm.env.tmp" "$sd/vm.env"
    while [ ! -e "$sd/stop" ] && vm_alive; do sleep 2; done
    rm -f "$sd/vm.env" "$sd/stop"
}

cmd_vm_up() {
    [ -z "${1:-}" ] || EMU_INSTANCE=$1
    export EMU_INSTANCE
    local sd n=0
    sd=$(session_dir)
    [ ! -f "$sd/vm.env" ] || { echo "media.sh: session $EMU_INSTANCE runs"; return 0; }
    mkdir -p "$sd"
    rm -f "$sd/stop"
    setsid bash "$0" _keep </dev/null >"$sd/keep.log" 2>&1 &
    echo $! >"$sd/keep.pid"
    until [ -f "$sd/vm.env" ]; do
        kill -0 "$(cat "$sd/keep.pid")" 2>/dev/null || { tail -n 5 "$sd/keep.log" >&2; die "boot failed"; }
        n=$((n + 1))
        [ "$n" -lt 400 ] || die "boot takes too long (see $sd/keep.log)"
        sleep 3
    done
    cat "$sd/vm.env"
}

cmd_vm_down() {
    local sd n=0 pid
    sd=$(session_dir)
    pid=$(cat "$sd/keep.pid" 2>/dev/null || true)
    if [ -z "$pid" ] || ! kill -0 "$pid" 2>/dev/null; then
        echo "media.sh: no session"
        rm -f "$sd/vm.env"
        return 0
    fi
    touch "$sd/stop"
    while kill -0 "$pid" 2>/dev/null && [ "$n" -lt 60 ]; do sleep 1; n=$((n + 1)); done
    kill "$pid" 2>/dev/null || true
    rm -f "$sd/keep.pid"
    echo "media.sh: session $EMU_INSTANCE stopped"
}

PKG=/mnt/us/kmc/kpm/packages/kindle-tailscale

# install: tools/build.sh on a copy of the working tree (tracked files and
# new files that are not ignored), the pinned Tailscale archive from the
# emulator cache (downloaded and checked once), then KPM in the guest.
cmd_install() {
    load_env
    local work ver sum tgz
    work=$(session_dir)/build
    rm -rf "$work"
    mkdir -p "$work"
    (cd "$REPO" && git ls-files -z --cached --others --exclude-standard |
        while IFS= read -r -d '' f; do [ -e "$f" ] && printf '%s\0' "$f"; done |
        tar --null -T - -cf -) | tar -x -C "$work"
    (cd "$work" && sh tools/build.sh >build.log 2>&1) || die "build failed, see $work/build.log"
    ver=$(sed -n 's/^version=//p' "$work/package/tailscale.version")
    sum=$(sed -n 's/^sha256_arm=//p' "$work/package/tailscale.version")
    tgz=$KINDLE_EMU_CACHE/downloads/tailscale-$ver/tailscale_${ver}_arm.tgz
    if [ ! -f "$tgz" ]; then
        mkdir -p "$(dirname "$tgz")"
        curl -fsSL -o "$tgz.part" "https://pkgs.tailscale.com/stable/tailscale_${ver}_arm.tgz"
        mv "$tgz.part" "$tgz"
    fi
    [ "$(sha256sum "$tgz" | cut -d' ' -f1)" = "$sum" ] || die "SHA-256 of $tgz does not match"
    local name
    name=$(basename "$tgz")
    # shellcheck disable=SC2094 # the remote path, not the local file
    gssh "mkdir -p /mnt/us/kindle-tailscale && cat > /mnt/us/kindle-tailscale/$name" <"$tgz"
    tar -C "$work/dist/repo" -cf - . |
        gssh 'rm -rf /mnt/us/test-repos/media; mkdir -p /mnt/us/test-repos/media && tar -xf - -C /mnt/us/test-repos/media'
    # shellcheck disable=SC2016 # expands in the guest
    gssh 'cd /tmp; K=/var/local/kmc/bin/kpm
$K -y add-repo file:///mnt/us/test-repos/media/manifest.v2.json >/dev/null 2>&1
$K update >/dev/null 2>&1; $K -y install kindle-tailscale 2>&1 | tail -n 2'
}

cmd_set() {
    load_env
    case $1 in *[!a-z_]* | "") die "set NAME VALUE" ;; esac
    case $2 in *"'"*) die "no ' in VALUE" ;; esac
    gssh "cd /tmp && PKG_DIR=$PKG sh -c '. $PKG/lib.sh && set_setting $1 \"$2\"' && grep '^$1=' /mnt/us/kindle-tailscale/settings.txt"
}

cmd_png() {
    magick "$1" -resize 643x -colorspace Gray -colors 16 -strip \
        -define png:exclude-chunks=date,time "$2"
    echo "media.sh: $2 ($(magick identify -format '%wx%h' "$2"), $(stat -c %s "$2") bytes)"
}

cmd_tap() {
    load_env
    qmp tap "$1" "$2" --size "$VM_W" "$VM_H" >/dev/null
}

cmd_frames() {
    load_env
    local dir=$1 secs=$2 every=${3:-0.4} i=0 end
    mkdir -p "$dir"
    end=$(($(date +%s) + secs))
    while [ "$(date +%s)" -lt "$end" ] && [ ! -e "$dir/end" ]; do
        qmp screendump "$dir/$(printf %03d "$i").png" >/dev/null
        echo "$i $(date +%s.%N)" >>"$dir/times"
        i=$((i + 1))
        sleep "$every"
    done
    echo "media.sh: $i frames in $dir"
}

# uniq DIR: "FILE CAPTURES" for each frame that differs from the one before.
cmd_uniq() {
    local dir=$1 f h prev="" first="" n=0
    for f in "$dir"/[0-9]*.png; do
        h=$(magick "$f" -depth 8 gray:- | md5sum | cut -c1-16)
        if [ "$h" != "$prev" ]; then
            [ -z "$first" ] || echo "$first $n"
            first=$(basename "$f")
            n=0
            prev=$h
        fi
        n=$((n + 1))
    done
    [ -z "$first" ] || echo "$first $n"
}

cmd_mark() {
    local x=$2 y=$3
    magick "$1" -fill none -stroke gray50 -strokewidth 10 -draw "circle $x,$y $((x + 46)),$y" \
        -fill gray50 -stroke none -draw "circle $x,$y $((x + 14)),$y" "$4"
}

cmd_gif() {
    local out=$1 list=$2 base d f
    base=$(cd "$(dirname "$list")" && pwd)
    set --
    while read -r d f; do
        [ -n "${f:-}" ] || continue
        case $d in '#'*) continue ;; esac
        case $f in /*) ;; *) f=$base/$f ;; esac
        set -- "$@" -delay "$d" "$f"
    done <"$list"
    [ "$#" -gt 0 ] || die "no frames in $list"
    magick "$@" -resize "${MEDIA_WIDTH}x" -colorspace Gray +dither -colors "$MEDIA_COLORS" \
        -layers OptimizeTransparency -loop 0 -strip "$out"
    cmd_check "$out"
}

cmd_sheet() {
    local out=$1 tmp
    shift
    if [ "$#" = 1 ] && [ "${1%.gif}" != "$1" ]; then
        tmp=$(mktemp -d)
        magick "$1" -coalesce "$tmp/%03d.png"
        set -- "$tmp"/*.png
    fi
    magick montage "$@" -tile 6x -geometry 300x+3+3 "$out"
    [ -z "${tmp:-}" ] || rm -rf "$tmp"
    echo "media.sh: $out ($# frames): look at every frame before a commit"
}

cmd_check() {
    local g=$1 cs=0 d
    for d in $(magick identify -format '%T ' "$g"); do cs=$((cs + d)); done
    printf '%s: %s bytes, %s frames, %s.%02d s, %s\n' "$g" "$(stat -c %s "$g")" \
        "$(magick identify "$g" | wc -l)" "$((cs / 100))" "$((cs % 100))" \
        "$(magick identify -format '%wx%h' "${g}[0]")"
    # A GIF made with -strip has no comment, XMP or application data except
    # the loop block (NETSCAPE2.0).
    if grep -qiE 'xmp|comment|exif|adobe|imagemagick' <<<"$(strings -n 6 "$g" | grep -v -e '^GIF8' -e NETSCAPE2.0 || true)"; then
        echo "media.sh: $g has metadata" >&2
        return 1
    fi
}

command -v magick >/dev/null 2>&1 || die "needs ImageMagick 7 (magick)"
case ${1:-} in
    vm-up) cmd_vm_up "${2:-}" ;;
    vm-down) cmd_vm_down ;;
    _keep) cmd_keep ;;
    env) load_env; cat "$(session_dir)/vm.env" ;;
    ssh) shift; load_env; gssh "$@" ;;
    install) cmd_install ;;
    set) cmd_set "${2:-}" "${3-}" ;;
    png) cmd_png "${2:?IN}" "${3:?OUT}" ;;
    shot) load_env; qmp screendump "$2" >/dev/null ;;
    tap) cmd_tap "${2:?X}" "${3:?Y}" ;;
    frames) cmd_frames "${2:?DIR}" "${3:?SECONDS}" "${4:-}" ;;
    uniq) cmd_uniq "${2:?DIR}" ;;
    mark) cmd_mark "${2:?IN}" "${3:?X}" "${4:?Y}" "${5:?OUT}" ;;
    gif) cmd_gif "${2:?OUT}" "${3:?LIST}" ;;
    sheet) shift; [ "$#" -ge 2 ] || die "sheet OUT FILES..."; cmd_sheet "$@" ;;
    check) cmd_check "${2:?GIF}" ;;
    -h | --help | help) sed -n '2,36p' "$0" | sed 's/^# \{0,1\}//' ;;
    *) sed -n '2,36p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 2 ;;
esac
