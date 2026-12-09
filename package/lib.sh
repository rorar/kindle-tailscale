# shellcheck shell=sh disable=SC2034
# (SC2034: the path variables are used by the scripts that source this file.)
# lib.sh - shared functions for kindle-tailscale.
#
# Sourced by install.sh, uninstall.sh and launch.sh. POSIX sh only, so the
# scripts run on every busybox ash that KPM supports.
#
# All absolute paths start with ${KT_ROOT}. KT_ROOT is empty on the Kindle;
# the tests set it to a temporary directory.

KT_ROOT=${KT_ROOT:-}

PKG_ID=kindle-tailscale
PKG_DIR=${PKG_DIR:-$KT_ROOT/mnt/us/kmc/kpm/packages/$PKG_ID}
DATA_DIR=$KT_ROOT/mnt/us/kindle-tailscale
BIN_DIR=$DATA_DIR/bin
SETTINGS_FILE=$DATA_DIR/settings.txt
USB_KEY_FILE=$DATA_DIR/auth.key
LOGIN_URL_FILE=$DATA_DIR/login-url.txt
KILL_SWITCH=$DATA_DIR/NO_AUTOSTART
STATE_DIR=$KT_ROOT/var/local/tailscale
STATE_KEY_FILE=$STATE_DIR/auth.key
RUN_DIR=$KT_ROOT/tmp/kindle-tailscale
LOG_DIR=$RUN_DIR
DOCS_DIR=$KT_ROOT/mnt/us/documents
UPSTART_JOB=$KT_ROOT/etc/upstart/kindle-tailscale.conf
SOCKET=$KT_ROOT/var/run/tailscale/tailscaled.sock

TS=$BIN_DIR/tailscale
TSD=$BIN_DIR/tailscaled

# ts runs the tailscale command line tool against our tailscaled.
ts() {
    "$TS" --socket="$SOCKET" "$@"
}

PKGS_URL=${KTS_PKGS_URL:-https://pkgs.tailscale.com/stable}
MIN_KERNEL_MAJOR=3
MIN_KERNEL_MINOR=2
MIN_FREE_KB=174080 # 170 MB for archive, staging copy and .bak files
LOG_MAX_BYTES=65536

# ---------------------------------------------------------------- system tools

# sys CMD ARGS... runs a system tool. The tests put stand-ins into
# $KT_STUBS, because busybox ash runs its own applets (uname, df, mknod ...)
# before it searches PATH. On the Kindle KT_STUBS is empty.
sys() {
    if [ -n "${KT_STUBS:-}" ] && [ -x "$KT_STUBS/$1" ]; then
        _cmd=$1
        shift
        "$KT_STUBS/$_cmd" "$@"
    else
        "$@"
    fi
}

# ---------------------------------------------------------------- output

I18N_DIR=${I18N_DIR:-$PKG_DIR/i18n}
SYSTEM_LOCALE_FILE=$KT_ROOT/var/local/system/locale

# system_lang prints the Kindle language, for example de_DE, from the
# system locale file. It prints nothing if the file has no LANG line.
system_lang() {
    sed -n 's/^LANG=\([A-Za-z_]*\).*/\1/p' "$SYSTEM_LOCALE_FILE" 2>/dev/null | head -n 1
}

# resolve_lang CODE prints the best language file for CODE:
# de_AT -> de_AT, else de, else en.
resolve_lang() {
    _c=$1
    [ -n "$_c" ] && [ -f "$I18N_DIR/$_c.txt" ] && { echo "$_c"; return; }
    _c=${_c%%_*}
    [ -n "$_c" ] && [ -f "$I18N_DIR/$_c.txt" ] && { echo "$_c"; return; }
    echo en
}

# lang prints the language in use. The setting lang=auto follows the
# Kindle system language.
lang() {
    _l=$(setting lang auto)
    case "$_l" in
        auto|"") resolve_lang "$(system_lang)" ;;
        *) resolve_lang "$_l" ;;
    esac
}

# catalog_text LANG KEY prints the text of KEY from one language file.
catalog_text() {
    sed -n "s/^$2=//p" "$I18N_DIR/$1.txt" 2>/dev/null | head -n 1
}

# msg KEY [ARG ...] prints one message in the language in use. {1}, {2} ...
# in the text are replaced by the arguments. A missing key falls back to
# English, then to the key itself.
msg() {
    _key=$1
    shift
    _l=$(lang)
    _t=$(catalog_text "$_l" "$_key")
    [ -z "$_t" ] && _t=$(catalog_text en "$_key")
    [ -z "$_t" ] && _t=$_key
    _i=1
    for _a in "$@"; do
        _out=""
        while :; do
            case "$_t" in
                *"{$_i}"*)
                    _out=$_out${_t%%"{$_i}"*}$_a
                    _t=${_t#*"{$_i}"} ;;
                *) break ;;
            esac
        done
        _t=$_out$_t
        _i=$((_i + 1))
    done
    printf '%s\n' "$_t"
}

# languages prints one line per language file: code, flag, name.
languages() {
    for _f in "$I18N_DIR"/*.txt; do
        [ -f "$_f" ] || continue
        _c=${_f##*/}
        _c=${_c%.txt}
        printf '%s %s %s\n' "$_c" "$(catalog_text "$_c" _flag)" "$(catalog_text "$_c" _name)"
    done
}

# log TEXT appends one line to the package log in tmpfs.
log() {
    mkdir -p "$LOG_DIR" 2>/dev/null
    echo "$(date '+%Y-%m-%d %H:%M:%S') $1" >>"$LOG_DIR/kindle-tailscale.log" 2>/dev/null
}

# ---------------------------------------------------------------- files

# clean_text FILE prints FILE without UTF-8 byte order mark and without
# carriage returns. Files edited on Windows carry both.
clean_text() {
    _bom=$(printf '\357\273\277')
    sed "1s/^$_bom//" "$1" 2>/dev/null | tr -d '\r'
}

# setting NAME DEFAULT prints the value of NAME from settings.txt.
# The file is read as name=value lines. It is never sourced, because it
# lies on USB storage and every script runs as root.
setting() {
    _val=""
    if [ -f "$SETTINGS_FILE" ]; then
        _val=$(clean_text "$SETTINGS_FILE" | sed -n "s/^[[:space:]]*$1[[:space:]]*=[[:space:]]*//p" | tail -n 1 | sed 's/[[:space:]]*$//')
    fi
    if [ -n "$_val" ]; then
        echo "$_val"
    else
        echo "$2"
    fi
}

# valid_setting NAME VALUE returns 0 if VALUE is safe and allowed for NAME.
valid_setting() {
    case "$1" in
        hostname)
            case "$2" in
                ""|-*|*-|*[!A-Za-z0-9-]*) return 1 ;;
            esac
            [ "${#2}" -le 63 ] || return 1 ;;
        mode)
            case "$2" in auto|userspace|tun) ;; *) return 1 ;; esac ;;
        tun_dns)
            case "$2" in on|off) ;; *) return 1 ;; esac ;;
        ssh|no_logs)
            case "$2" in on|off) ;; *) return 1 ;; esac ;;
        proxy)
            case "$2" in
                127.0.0.1:*|localhost:*) ;;
                *) return 1 ;;
            esac
            _port=${2##*:}
            case "$_port" in ""|*[!0-9]*) return 1 ;; esac
            [ "$_port" -ge 1 ] && [ "$_port" -le 65535 ] || return 1 ;;
        taildrop_dir)
            case "$2" in
                /mnt/us/*) ;;
                *) return 1 ;;
            esac
            case "$2" in *[!A-Za-z0-9._/-]*|*..*) return 1 ;; esac ;;
        extra_up_args)
            case "$2" in *[!A-Za-z0-9=._,:/\ -]*) return 1 ;; esac ;;
        lang)
            case "$2" in
                auto) ;;
                [a-z][a-z]|[a-z][a-z]_[A-Z][A-Z]) [ -f "$I18N_DIR/$2.txt" ] || return 1 ;;
                *) return 1 ;;
            esac ;;
        auto_update)
            case "$2" in off|weekly) ;; *) return 1 ;; esac ;;
        onboarding)
            case "$2" in new|done) ;; *) return 1 ;; esac ;;
        expiry_note)
            # the expiry date whose note the user closed, or "show"
            case "$2" in show|[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]) ;; *) return 1 ;; esac ;;
        quick_actions)
            # on, off, or a comma list of quick action names
            case "$2" in
                on|off) ;;
                ""|,*|*,|*,,*|*[!a-z,-]*) return 1 ;;
                *)
                    _rest=$2,
                    while [ -n "$_rest" ]; do
                        _one=${_rest%%,*}
                        _rest=${_rest#*,}
                        is_quick_action "$_one" || return 1
                    done ;;
            esac ;;
        *) return 1 ;;
    esac
    return 0
}

# Defaults of all settings. settings.default in the package uses the same
# values.
DEFAULTS="hostname=kindle mode=auto tun_dns=on proxy=127.0.0.1:1055 ssh=off taildrop_dir=/mnt/us/documents no_logs=off lang=auto quick_actions=off auto_update=weekly onboarding=new expiry_note=show extra_up_args="

default_of() {
    for _pair in $DEFAULTS; do
        case "$_pair" in "$1="*) echo "${_pair#*=}"; return 0 ;; esac
    done
    echo ""
}

# get NAME prints a validated setting. An invalid value falls back to the
# default. check_settings reports invalid values on screen.
get() {
    _v=$(setting "$1" "$(default_of "$1")")
    if [ -z "$_v" ] && [ "$1" = extra_up_args ]; then
        echo ""
    elif valid_setting "$1" "$_v"; then
        echo "$_v"
    else
        log "invalid setting $1"
        default_of "$1"
    fi
}

# check_settings prints one line for each invalid setting.
check_settings() {
    for _pair in $DEFAULTS; do
        _name=${_pair%%=*}
        _v=$(setting "$_name" "$(default_of "$_name")")
        [ -z "$_v" ] && [ "$_name" = extra_up_args ] && continue
        valid_setting "$_name" "$_v" && continue
        _def=$(default_of "$_name")
        msg setting_is_invalid_using_default "$_name" "$_def"
    done
}

# set_setting NAME VALUE writes one validated setting to settings.txt.
# Other lines and comments stay as they are.
set_setting() {
    valid_setting "$1" "$2" || return 1
    mkdir -p "$DATA_DIR" || return 1
    if [ ! -f "$SETTINGS_FILE" ]; then
        cp "$PKG_DIR/settings.default" "$SETTINGS_FILE" 2>/dev/null || : >"$SETTINGS_FILE"
    fi
    _tmp=$SETTINGS_FILE.tmp
    if clean_text "$SETTINGS_FILE" | grep -q "^[[:space:]]*$1[[:space:]]*="; then
        clean_text "$SETTINGS_FILE" | sed "s|^[[:space:]]*$1[[:space:]]*=.*|$1=$2|" >"$_tmp"
    else
        { clean_text "$SETTINGS_FILE"; echo "$1=$2"; } >"$_tmp"
    fi
    mv -f "$_tmp" "$SETTINGS_FILE"
    log "setting $1=$2"
}

# json_str TEXT prints TEXT as a JSON string, quotes included.
json_str() {
    printf '%s' "$1" | tr -d '\000-\010\013-\037' | awk '
        BEGIN { ORS = ""; print "\"" }
        { gsub(/\\/, "\\\\"); gsub(/"/, "\\\""); gsub(/\t/, " ")
          if (NR > 1) print "\\n"; print }
        END { print "\"" }'
}

# roll_log FILE empties FILE if it is larger than LOG_MAX_BYTES.
roll_log() {
    if [ -f "$1" ] && [ "$(wc -c <"$1" | tr -d ' ')" -gt "$LOG_MAX_BYTES" ]; then
        : >"$1"
    fi
}

# ---------------------------------------------------------------- checks

# kernel_ok returns 0 if the kernel is new enough for Go 1.24 (Linux 3.2).
kernel_ok() {
    _rel=$(sys uname -r 2>/dev/null)
    _maj=${_rel%%.*}
    _rest=${_rel#*.}
    _min=${_rest%%[!0-9]*}
    case "$_maj$_min" in ""|*[!0-9]*) return 1 ;; esac
    [ "$_maj" -gt "$MIN_KERNEL_MAJOR" ] && return 0
    [ "$_maj" -eq "$MIN_KERNEL_MAJOR" ] && [ "$_min" -ge "$MIN_KERNEL_MINOR" ]
}

# mntus_exec_ok returns 0 if programs on /mnt/us can run.
# The jailbreak hotfix allows this with the /MNTUS_EXEC flag.
mntus_exec_ok() {
    mkdir -p "$DATA_DIR" 2>/dev/null || return 1
    _probe=$DATA_DIR/.exec-probe
    printf '#!/bin/sh\nexit 0\n' >"$_probe" 2>/dev/null || return 1
    chmod 755 "$_probe" 2>/dev/null
    "$_probe" 2>/dev/null
    _rc=$?
    rm -f "$_probe"
    return $_rc
}

# free_kb DIR prints the free space of DIR in KB.
free_kb() {
    sys df -k "$1" 2>/dev/null | awk 'NR>1 {v=$(NF-2)} END {print v+0}'
}

# binaries_ok returns 0 if both Tailscale programs are present and run.
binaries_ok() {
    [ -f "$TS" ] && [ -f "$TSD" ] && "$TS" version >/dev/null 2>&1
}

# require_runtime prints a message and returns 1 if this Kindle cannot run
# Tailscale.
require_runtime() {
    if ! kernel_ok; then
        msg kernel_is_too_old_tailscale "$(sys uname -r)"
        msg see_docs_compatibility
        return 1
    fi
    if ! binaries_ok; then
        msg tailscale_programs_are_missing_open
        return 1
    fi
    return 0
}

# ---------------------------------------------------------------- processes

# run_limited SECONDS CMD... runs CMD and kills it after SECONDS.
# busybox timeout differs between Kindle generations, so this is portable.
run_limited() {
    _secs=$1
    shift
    "$@" &
    _pid=$!
    ( sleep "$_secs"; kill "$_pid" 2>/dev/null ) </dev/null >/dev/null 2>&1 &
    _watch=$!
    wait "$_pid"
    _rc=$?
    kill "$_watch" 2>/dev/null
    return $_rc
}

# daemon_pid prints the PID of the running tailscaled. If the PID file is
# stale (for example after two starts at the same time), it takes the
# running tailscaled and repairs the file.
daemon_pid() {
    _p=$(cat "$RUN_DIR/tailscaled.pid" 2>/dev/null)
    if [ -n "$_p" ] && kill -0 "$_p" 2>/dev/null; then
        echo "$_p"
        return 0
    fi
    _p=$(sys pidof tailscaled 2>/dev/null | awk '{print $1}')
    if [ -n "$_p" ] && kill -0 "$_p" 2>/dev/null; then
        mkdir -p "$RUN_DIR" 2>/dev/null
        echo "$_p" >"$RUN_DIR/tailscaled.pid"
        echo "$_p"
        return 0
    fi
    return 1
}

# current_mode prints tun or userspace for the running tailscaled.
current_mode() {
    _m=$(cat "$RUN_DIR/mode" 2>/dev/null)
    if [ -z "$_m" ]; then
        if ts status --json --peers=false 2>/dev/null | grep -q '"TUN"[[:space:]]*:[[:space:]]*true'; then
            _m=tun
        else
            _m=userspace
        fi
        echo "$_m" >"$RUN_DIR/mode" 2>/dev/null
    fi
    echo "$_m"
}

# ---------------------------------------------------------------- run copy
#
# tailscaled must not run from /mnt/us: when a USB cable is plugged in, the
# Kindle takes the USB storage away and the running program gets SIGBUS
# (seen on a Paperwhite 4). So it runs from a copy in /var/local, which
# stays mounted. The copy is refreshed when the program in BIN_DIR changes.

RUN_BIN_DIR=$KT_ROOT/var/local/kindle-tailscale-bin
RUN_TSD=$RUN_BIN_DIR/tailscaled
RUN_MARGIN_KB=20480

# file_stamp FILE prints size and modification time of FILE.
file_stamp() {
    [ -f "$1" ] || return 1
    echo "$(wc -c <"$1" | tr -d ' ') $(date -r "$1" +%s 2>/dev/null)"
}

# run_copy prints the path of the tailscaled to start: the copy in
# /var/local if possible, else the original on /mnt/us.
run_copy() {
    _want=$(file_stamp "$TSD")
    if [ -x "$RUN_TSD" ] && [ "$(cat "$RUN_BIN_DIR/stamp" 2>/dev/null)" = "$_want" ]; then
        echo "$RUN_TSD"
        return 0
    fi
    _need=$(( $(wc -c <"$TSD" | tr -d ' ') / 1024 + RUN_MARGIN_KB ))
    rm -f "$RUN_TSD"
    if [ "$(free_kb "$KT_ROOT/var/local")" -ge "$_need" ] && mkdir -p "$RUN_BIN_DIR" &&
        cp "$TSD" "$RUN_TSD.new" && chmod 755 "$RUN_TSD.new" && mv -f "$RUN_TSD.new" "$RUN_TSD"; then
        echo "$_want" >"$RUN_BIN_DIR/stamp"
        log "run copy of tailscaled refreshed"
        echo "$RUN_TSD"
        return 0
    fi
    rm -f "$RUN_TSD.new"
    log "no space for a run copy in /var/local; tailscaled runs from USB storage"
    echo "$TSD"
}

# backend_state prints the BackendState of tailscaled, e.g. Running.
backend_state() {
    ts status --json 2>/dev/null |
        sed -n 's/.*"BackendState"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1
}

# self_tagged returns 0 if this Kindle has an ACL tag in the tailnet.
# Taildrop does not work with tagged devices.
self_tagged() {
    ts status --json --peers=false 2>/dev/null | grep -q '"tag:'
}

# key_expiry prints the date when the node key of this Kindle expires, or
# nothing if key expiry is off (always off for tagged devices).
key_expiry() {
    ts status --json --peers=false 2>/dev/null |
        sed -n 's/.*"KeyExpiry"[[:space:]]*:[[:space:]]*"\([0-9T:.Z+-]*\)".*/\1/p' | head -n 1
}

# wait_backend SECONDS waits until tailscaled answers on its socket.
wait_backend() {
    _n=0
    while [ "$_n" -lt "$1" ]; do
        [ -n "$(backend_state)" ] && return 0
        sleep 1
        _n=$((_n + 1))
    done
    return 1
}

# ---------------------------------------------------------------- downloads

sha256_of() {
    if command -v sha256sum >/dev/null 2>&1; then
        sha256sum "$1" | awk '{print $1}'
    elif command -v busybox >/dev/null 2>&1; then
        busybox sha256sum "$1" | awk '{print $1}'
    elif command -v openssl >/dev/null 2>&1; then
        openssl dgst -sha256 "$1" | awk '{print $NF}'
    fi
}

# fetch URL FILE downloads URL to FILE.
fetch() {
    if command -v curl >/dev/null 2>&1; then
        curl -fsSL --retry 2 -o "$2" "$1"
    else
        wget -q -O "$2" "$1"
    fi
}

# pinned_version and pinned_sha256 read tailscale.version from the package.
pinned_version() {
    sed -n 's/^version=//p' "$PKG_DIR/tailscale.version" | tr -d '\r'
}
pinned_sha256() {
    sed -n 's/^sha256_arm=//p' "$PKG_DIR/tailscale.version" | tr -d '\r'
}

# install_from_tgz TGZ SHA256 checks TGZ against SHA256 and installs its
# programs. The old programs stay as .bak files.
install_from_tgz() {
    _tgz=$1
    _want=$2
    _got=$(sha256_of "$_tgz")
    if [ -z "$_want" ] || [ "$_got" != "$_want" ]; then
        log "checksum mismatch for $_tgz"
        msg checksum_wrong_nothing_was_changed
        return 1
    fi
    _stage=$DATA_DIR/.staging
    rm -rf "$_stage"
    mkdir -p "$_stage" || return 1
    if ! tar -xzf "$_tgz" -C "$_stage" 2>/dev/null; then
        rm -rf "$_stage"
        msg archive_is_damaged
        return 1
    fi
    _new_ts=$(find "$_stage" -type f -name tailscale | head -n 1)
    _new_tsd=$(find "$_stage" -type f -name tailscaled | head -n 1)
    if [ -z "$_new_ts" ] || [ -z "$_new_tsd" ]; then
        rm -rf "$_stage"
        msg archive_has_no_tailscale_programs
        return 1
    fi
    install_pair "$_new_ts" "$_new_tsd"
    _rc=$?
    rm -rf "$_stage"
    return $_rc
}

# ---------------------------------------------------------------- versions
#
# The programs in use are in BIN_DIR. Older versions are kept in
# VERSIONS_DIR/<version>/ for a rollback; KEEP_VERSIONS of them stay.

VERSIONS_DIR=$DATA_DIR/versions
KEEP_VERSIONS=2
UPDATE_LOG=$STATE_DIR/update.log
UPDATE_STAMP=$STATE_DIR/update.checked

# version_of TS prints the version of a tailscale program, or nothing.
version_of() {
    "$1" version 2>/dev/null | head -n 1 | sed -n 's/^\([0-9][0-9.]*\).*/\1/p'
}

current_version() {
    version_of "$TS"
}

# version_gt A B returns 0 if version A is newer than B (numeric parts).
version_gt() {
    _a=$1.
    _b=$2.
    while [ -n "$_a" ] || [ -n "$_b" ]; do
        _x=${_a%%.*}
        _y=${_b%%.*}
        _a=${_a#*.}
        _b=${_b#*.}
        [ "${_x:-0}" -gt "${_y:-0}" ] && return 0
        [ "${_x:-0}" -lt "${_y:-0}" ] && return 1
        [ "$_a" = "$_x" ] && _a=""
        [ "$_b" = "$_y" ] && _b=""
    done
    return 1
}

# valid_version V returns 0 for a plain version like 1.106.4.
valid_version() {
    case "$1" in
        ""|.*|*.|*..*|*[!0-9.]*) return 1 ;;
    esac
    return 0
}

# kept_versions prints the versions in VERSIONS_DIR, newest first.
kept_versions() {
    for _d in "$VERSIONS_DIR"/*; do
        [ -f "$_d/tailscale" ] && [ -f "$_d/tailscaled" ] && echo "${_d##*/}"
    done | sort -t. -k1,1nr -k2,2nr -k3,3nr
}

update_log() {
    mkdir -p "$STATE_DIR"
    roll_log "$UPDATE_LOG"
    echo "$(date '+%Y-%m-%d %H:%M') $1" >>"$UPDATE_LOG"
    log "update: $1"
}

# archive_current moves the programs in use to VERSIONS_DIR/<version>.
archive_current() {
    [ -f "$TS" ] && [ -f "$TSD" ] || return 0
    _cv=$(current_version)
    [ -n "$_cv" ] || { rm -f "$TS" "$TSD"; return 0; }
    mkdir -p "$VERSIONS_DIR/$_cv" || return 1
    mv -f "$TS" "$VERSIONS_DIR/$_cv/tailscale" &&
        mv -f "$TSD" "$VERSIONS_DIR/$_cv/tailscaled"
}

# prune_versions keeps the KEEP_VERSIONS newest versions and deletes the rest.
prune_versions() {
    _cv=$(current_version)
    _k=0
    for _v in $(kept_versions); do
        if [ "$_v" = "$_cv" ]; then
            rm -rf "${VERSIONS_DIR:?}/$_v"
            continue
        fi
        _k=$((_k + 1))
        [ "$_k" -gt "$KEEP_VERSIONS" ] && rm -rf "${VERSIONS_DIR:?}/$_v"
    done
    rm -f "$BIN_DIR"/*.bak
}

# install_pair TS TSD makes two new programs the programs in use. It checks
# first that they run on this Kindle. The old ones go to VERSIONS_DIR.
install_pair() {
    mkdir -p "$BIN_DIR" || return 1
    rm -f "$BIN_DIR/tailscale.new" "$BIN_DIR/tailscaled.new"
    if ! cp "$1" "$BIN_DIR/tailscale.new" || ! cp "$2" "$BIN_DIR/tailscaled.new"; then
        rm -f "$BIN_DIR/tailscale.new" "$BIN_DIR/tailscaled.new"
        return 1
    fi
    chmod 755 "$BIN_DIR/tailscale.new" "$BIN_DIR/tailscaled.new" 2>/dev/null
    if [ -z "$(version_of "$BIN_DIR/tailscale.new")" ]; then
        rm -f "$BIN_DIR/tailscale.new" "$BIN_DIR/tailscaled.new"
        log "new programs do not run"
        return 1
    fi
    archive_current || return 1
    mv -f "$BIN_DIR/tailscale.new" "$TS" && mv -f "$BIN_DIR/tailscaled.new" "$TSD" || return 1
    log "installed $(current_version)"
    return 0
}

# restore_version V makes the kept version V the programs in use.
restore_version() {
    [ -f "$VERSIONS_DIR/$1/tailscale" ] && [ -f "$VERSIONS_DIR/$1/tailscaled" ] || return 1
    _from=$VERSIONS_DIR/.restore.$$
    rm -rf "$_from"
    mv "$VERSIONS_DIR/$1" "$_from" || return 1
    if archive_current; then
        mv -f "$_from/tailscale" "$TS" && mv -f "$_from/tailscaled" "$TSD"
        _rc=$?
    else
        _rc=1
    fi
    rm -rf "$_from"
    return $_rc
}

# adopt_existing copies programs of the pinned version from older Tailscale
# setups, so no download is needed.
adopt_existing() {
    _want=$(pinned_version)
    for _d in "$KT_ROOT/mnt/us/extensions/tailscale/bin" \
              "$KT_ROOT/mnt/us/tailscale/bin" \
              "$KT_ROOT/mnt/us/koreader/plugins/tailscale.koplugin/bin"; do
        [ -f "$_d/tailscale" ] && [ -f "$_d/tailscaled" ] || continue
        _have=$("$_d/tailscale" version 2>/dev/null | head -n 1)
        [ "$_have" = "$_want" ] || continue
        if install_pair "$_d/tailscale" "$_d/tailscaled"; then
            log "adopted programs from $_d"
            return 0
        fi
    done
    return 1
}

# install_pinned installs the pinned version: already present, adopted, from
# an archive on USB storage, or downloaded.
install_pinned() {
    _ver=$(pinned_version)
    if binaries_ok && [ "$("$TS" version 2>/dev/null | head -n 1)" = "$_ver" ]; then
        return 0
    fi
    adopt_existing && return 0
    _local=$DATA_DIR/tailscale_${_ver}_arm.tgz
    if [ -f "$_local" ]; then
        install_from_tgz "$_local" "$(pinned_sha256)" && rm -f "$_local" && return 0
    fi
    download_and_install "$_ver" "$(pinned_sha256)"
}

# download_and_install VERSION SHA256 downloads one release. An empty SHA256
# means: read the checksum that Tailscale publishes next to the archive.
download_and_install() {
    _ver=$1
    _sum=$2
    if [ "$(free_kb "$KT_ROOT/mnt/us")" -lt "$MIN_FREE_KB" ]; then
        msg not_enough_free_space_170
        return 1
    fi
    _tgz=$DATA_DIR/.download.tgz
    msg downloading_tailscale_about_33_mb "$_ver"
    if [ -z "$_sum" ]; then
        if ! fetch "$PKGS_URL/tailscale_${_ver}_arm.tgz.sha256" "$_tgz.sha256"; then
            msg download_failed_check_wi_fi
            return 1
        fi
        _sum=$(awk 'NR==1 {print tolower($1)}' "$_tgz.sha256")
        rm -f "$_tgz.sha256"
        case "$_sum" in *[!0-9a-f]*|"") _sum="" ;; esac
        [ ${#_sum} -eq 64 ] || _sum=""
    fi
    if ! fetch "$PKGS_URL/tailscale_${_ver}_arm.tgz" "$_tgz"; then
        rm -f "$_tgz"
        msg download_failed_check_wi_fi
        return 1
    fi
    install_from_tgz "$_tgz" "$_sum"
    _rc=$?
    rm -f "$_tgz"
    return $_rc
}

# latest_version prints the newest stable version on pkgs.tailscale.com and
# remembers it in RUN_DIR for latest_version_cached.
latest_version() {
    _json=$RUN_DIR/.versions.json
    mkdir -p "$RUN_DIR"
    fetch "$PKGS_URL/?mode=json" "$_json" || { rm -f "$_json"; return 1; }
    _lv=$(sed -n 's/.*"TarballsVersion"[[:space:]]*:[[:space:]]*"\([0-9.]*\)".*/\1/p' "$_json" | head -n 1)
    rm -f "$_json"
    valid_version "$_lv" || return 1
    echo "$_lv" >"$RUN_DIR/latest-version"
    echo "$_lv"
}

latest_version_cached() {
    cat "$RUN_DIR/latest-version" 2>/dev/null || latest_version
}

# remote_versions prints recent stable Tailscale versions, newest first,
# from the GitHub releases of tailscale/tailscale. Stable versions have an
# even minor number. The list is cached for one hour.
remote_versions() {
    _cache=$RUN_DIR/remote-versions
    if [ -f "$_cache" ] && [ -n "$(find "$_cache" -mmin -60 2>/dev/null)" ]; then
        cat "$_cache"
        return 0
    fi
    _json=$RUN_DIR/.releases.json
    mkdir -p "$RUN_DIR"
    fetch "https://api.github.com/repos/tailscale/tailscale/releases?per_page=12" "$_json" || { rm -f "$_json"; return 1; }
    tr ',' '\n' <"$_json" | sed -n 's/.*"tag_name"[[:space:]]*:[[:space:]]*"v\([0-9.]*\)".*/\1/p' |
        awk -F. '$2 % 2 == 0' | head -n 8 >"$_cache"
    rm -f "$_json"
    cat "$_cache"
}

# ---------------------------------------------------------------- root fs

mntroot_rw() {
    if [ -n "${KT_STUBS:-}" ] || command -v mntroot >/dev/null 2>&1; then
        sys mntroot rw >/dev/null 2>&1
    else
        mount -o remount,rw / >/dev/null 2>&1
    fi
}

mntroot_ro() {
    if [ -n "${KT_STUBS:-}" ] || command -v mntroot >/dev/null 2>&1; then
        sys mntroot ro >/dev/null 2>&1
    else
        mount -o remount,ro / >/dev/null 2>&1
    fi
}

# remove_upstart_job deletes the autostart job. It touches the root file
# system only if the job exists.
remove_upstart_job() {
    [ -e "$UPSTART_JOB" ] || return 0
    trap 'mntroot_ro' EXIT
    mntroot_rw
    rm -f "$UPSTART_JOB"
    mntroot_ro
    trap - EXIT
    if [ -e "$UPSTART_JOB" ]; then
        log "could not remove $UPSTART_JOB"
        return 1
    fi
    log "removed $UPSTART_JOB"
    return 0
}

# ---------------------------------------------------------------- app

WAF_ID=io.github.rorar.kindletailscale
WAF_DIR=$KT_ROOT/var/local/mesquite/kindle-tailscale
WAF_DATA_DIR=$KT_ROOT/var/local/mesquite/$WAF_ID
APPREG=$KT_ROOT/var/local/appreg.db

# appreg SQL runs SQL on the Kindle application registry. The framework can
# hold a lock for a moment, so the call waits and tries again.
appreg() {
    _try=0
    while [ "$_try" -lt 5 ]; do
        sys sqlite3 "$APPREG" "PRAGMA busy_timeout=3000; $1" >/dev/null 2>&1 && return 0
        _try=$((_try + 1))
        sleep 1
    done
    log "appreg failed: $1"
    return 1
}

# register_waf installs the app page and registers it with the Kindle
# application manager. Both live in /var/local, not in the root file system.
register_waf() {
    mkdir -p "$WAF_DIR" || return 1
    cp -R "$PKG_DIR"/app/waf/. "$WAF_DIR/" 2>/dev/null || return 1
    write_i18n_js >"$WAF_DIR/i18n.js" || return 1
    chmod -R a+rX "$WAF_DIR"
    appreg "INSERT OR IGNORE INTO interfaces(interface) VALUES('application');
INSERT OR IGNORE INTO handlerIds(handlerId) VALUES('$WAF_ID');
INSERT OR REPLACE INTO properties(handlerId,name,value) VALUES('$WAF_ID','lipcId','$WAF_ID');
INSERT OR REPLACE INTO properties(handlerId,name,value) VALUES('$WAF_ID','command','/usr/bin/mesquite -l $WAF_ID -c file:///var/local/mesquite/kindle-tailscale/');
INSERT OR REPLACE INTO properties(handlerId,name,value) VALUES('$WAF_ID','supportedOrientation','U');"
}

# write_i18n_js prints all language files as one JavaScript object for the
# app: KTS_I18N[code][key] = text.
write_i18n_js() {
    printf 'var KTS_I18N = {'
    _first=1
    for _f in "$I18N_DIR"/*.txt; do
        [ -f "$_f" ] || continue
        _c=${_f##*/}
        _c=${_c%.txt}
        [ "$_first" = 1 ] || printf ','
        _first=0
        printf '"%s":' "$_c"
        tr -d '\r' <"$_f" | awk '
            BEGIN { printf "{"; n = 0 }
            /^#/ || !/=/ { next }
            { k = $0; sub(/=.*/, "", k); v = $0; sub(/^[^=]*=/, "", v)
              gsub(/\\/, "\\\\", v); gsub(/"/, "\\\"", v)
              printf "%s\"%s\":\"%s\"", (n++ ? "," : ""), k, v }
            END { printf "}" }'
    done
    printf '};\n'
}

unregister_waf() {
    appreg "DELETE FROM properties WHERE handlerId='$WAF_ID'; DELETE FROM handlerIds WHERE handlerId='$WAF_ID';"
    rm -rf "$WAF_DIR" "$WAF_DATA_DIR"
}

# ---------------------------------------------------------------- KOReader

KO_DIR=$KT_ROOT/mnt/us/koreader
KO_SETTINGS=$KO_DIR/settings.reader.lua
KO_BACKUP_DIR=$DATA_DIR/koreader-backup
KO_PREV=$KO_BACKUP_DIR/proxy.prev
KO_KEEP_BACKUPS=5

koreader_installed() {
    [ -x "$KO_DIR/luajit" ] && [ -f "$KO_DIR/frontend/dump.lua" ]
}

koreader_running() {
    sys ps w 2>/dev/null | grep -q "[r]eader\.lua"
}

# ko_lua ARGS runs app/koreader-proxy.lua with KOReader's luajit in the
# KOReader folder.
ko_lua() {
    (cd "$KO_DIR" && ./luajit "$PKG_DIR/app/koreader-proxy.lua" "$KO_SETTINGS" "$@")
}

# koreader_proxy_state prints one word: missing, running, on, off or other.
# on: the proxy of this package is set and turned on. other: another proxy.
koreader_proxy_state() {
    koreader_installed || { echo missing; return; }
    _ks=$(ko_lua status 2>/dev/null)
    _en=$(echo "$_ks" | sed -n 's/^enabled=//p')
    _px=$(echo "$_ks" | sed -n 's/^proxy=s://p')
    if [ "$_en" = true ] && [ "$_px" = "http://$(get proxy)" ]; then
        echo on
    elif [ "$_en" = true ]; then
        echo other
    else
        echo off
    fi
}

# koreader_backup copies the KOReader settings file with a time stamp and
# keeps the newest KO_KEEP_BACKUPS copies.
koreader_backup() {
    [ -f "$KO_SETTINGS" ] || return 0
    mkdir -p "$KO_BACKUP_DIR" || return 1
    cp -p "$KO_SETTINGS" "$KO_BACKUP_DIR/settings.reader.lua.$(date +%Y%m%d-%H%M%S)" || return 1
    for _f in "$KO_BACKUP_DIR"/settings.reader.lua.*; do
        [ -f "$_f" ] && echo "$_f"
    done | sort -r | tail -n +$((KO_KEEP_BACKUPS + 1)) | while read -r _old; do rm -f "$_old"; done
}

# valid_probe_url URL returns 0 for a plain http or https URL without
# spaces, quotes or shell characters.
valid_probe_url() {
    case "$1" in
        http://?*|https://?*) ;;
        *) return 1 ;;
    esac
    case "$1" in *[!A-Za-z0-9._~:/?#@!\&*+,=%-]*) return 1 ;; esac
    [ "${#1}" -le 300 ]
}

# hex_decode HEX prints the text of a hex string such as 687474.
hex_decode() {
    printf '%s' "$1" | awk '{
        h = "0123456789abcdef"; out = ""
        for (i = 1; i < length($0); i += 2) {
            v = (index(h, substr($0, i, 1)) - 1) * 16 + index(h, substr($0, i + 1, 1)) - 1
            out = out sprintf("%c", v)
        }
        printf "%s", out }'
}

# probe URL prints the HTTP status code of URL, fetched through the local
# Tailscale proxy. 000 means: not reached.
probe() {
    valid_probe_url "$1" || { echo 000; return 1; }
    _code=$(curl -s -o /dev/null -m 15 -x "http://$(get proxy)" -w '%{http_code}' "$1" 2>/dev/null)
    echo "${_code:-000}"
}

# ---------------------------------------------------------------- library

# rescan_library makes the Kindle index new files in documents/.
rescan_library() {
    sys lipc-set-prop com.lab126.scanner doFullScan 1 >/dev/null 2>&1 || true
}

# The quick actions: one scriptlet each, package/scriptlets/kts-<name>.sh.
QUICK_ACTIONS="start stop status taildrop update autostart-on autostart-off"

is_quick_action() {
    for _q in $QUICK_ACTIONS; do
        [ "$_q" = "$1" ] && return 0
    done
    return 1
}

# quick_selected prints the quick actions that are switched on, one per line.
quick_selected() {
    _v=$(get quick_actions)
    case "$_v" in
        on) for _q in $QUICK_ACTIONS; do echo "$_q"; done ;;
        off) ;;
        *) echo "$_v" | tr ',' '\n' ;;
    esac
}

# install_scriptlets puts the app entry "Tailscale" into documents/. The
# single actions ("quick actions") follow the setting quick_actions.
install_scriptlets() {
    mkdir -p "$DOCS_DIR"
    cp -f "$PKG_DIR/scriptlets/kts-app.sh" "$DOCS_DIR/" 2>/dev/null
    _sel=" $(quick_selected | tr '\n' ' ') "
    for _q in $QUICK_ACTIONS; do
        _name=kts-$_q.sh
        case "$_sel" in
            *" $_q "*) cp -f "$PKG_DIR/scriptlets/$_name" "$DOCS_DIR/" 2>/dev/null ;;
            *)
                rm -f "$DOCS_DIR/$_name"
                rm -rf "$DOCS_DIR/$_name.sdr" ;;
        esac
    done
}

# remove_scriptlets deletes our scriptlets and their library folders.
remove_scriptlets() {
    for _s in "$PKG_DIR"/scriptlets/kts-*.sh; do
        [ -f "$_s" ] || continue
        _name=${_s##*/}
        rm -f "$DOCS_DIR/$_name"
        rm -rf "$DOCS_DIR/$_name.sdr"
    done
}
