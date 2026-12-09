#!/bin/sh
# launch.sh - all actions of kindle-tailscale.
#
# KPM runs this file with "kpm launch kindle-tailscale ACTION". The
# scriptlets in documents/ call it. KPM starts it in the package folder.
#
# Actions: start stop status taildrop update autostart-on autostart-off
#          autostart-run

PKG_DIR=${PKG_DIR:-$(cd "$(dirname "$0")" && pwd)}
# shellcheck source=package/lib.sh
. "$PKG_DIR/lib.sh"

mkdir -p "$RUN_DIR" 2>/dev/null

# ---------------------------------------------------------------- tun mode

# load_bundled_tun loads a tun.ko that the package ships for exactly this
# kernel build. A module matches only if /proc/version is the same text and
# the file has the recorded SHA-256. insmod loads it into memory only.
load_bundled_tun() {
    _pv=$(cat "$KT_ROOT/proc/version" 2>/dev/null)
    [ -n "$_pv" ] || return 1
    for _d in "$PKG_DIR"/kmod/*; do
        [ -f "$_d/tun.ko" ] && [ -f "$_d/proc_version" ] || continue
        [ "$(cat "$_d/proc_version")" = "$_pv" ] || continue
        [ "$(sha256_of "$_d/tun.ko")" = "$(cat "$_d/sha256" 2>/dev/null)" ] || { log "tun.ko checksum wrong in $_d"; continue; }
        if sys insmod "$_d/tun.ko" >/dev/null 2>&1; then
            log "loaded bundled tun.ko from $_d"
            return 0
        fi
        log "insmod failed for $_d"
    done
    return 1
}

tun_loaded() {
    grep -qw tun "$KT_ROOT/proc/misc" 2>/dev/null
}

tun_ready() {
    tun_loaded || sys modprobe tun >/dev/null 2>&1
    tun_loaded || load_bundled_tun
    if [ ! -c "$KT_ROOT/dev/net/tun" ]; then
        mkdir -p "$KT_ROOT/dev/net" 2>/dev/null
        sys mknod "$KT_ROOT/dev/net/tun" c 10 200 2>/dev/null
    fi
    [ -c "$KT_ROOT/dev/net/tun" ] && [ -r "$KT_ROOT/dev/net/tun" ] && [ -w "$KT_ROOT/dev/net/tun" ]
}

# firewall_open adds ACCEPT rules for tailscale0. The Kindle firewall drops
# incoming traffic by default. The rules live only in memory.
firewall_open() {
    [ -n "${KT_STUBS:-}" ] || command -v iptables >/dev/null 2>&1 || return 0
    sys iptables -C INPUT -i tailscale0 -j ACCEPT 2>/dev/null ||
        sys iptables -I INPUT -i tailscale0 -j ACCEPT 2>/dev/null
    sys iptables -C OUTPUT -o tailscale0 -j ACCEPT 2>/dev/null ||
        sys iptables -I OUTPUT -o tailscale0 -j ACCEPT 2>/dev/null
}

firewall_close() {
    [ -n "${KT_STUBS:-}" ] || command -v iptables >/dev/null 2>&1 || return 0
    while sys iptables -D INPUT -i tailscale0 -j ACCEPT 2>/dev/null; do :; done
    while sys iptables -D OUTPUT -o tailscale0 -j ACCEPT 2>/dev/null; do :; done
}

# ---------------------------------------------------------------- daemon

# ---------------------------------------------------------------- DNS
#
# In TUN mode, programs reach tailnet names (bookserver, bookserver.example.ts.net)
# through Tailscale's resolver 100.100.100.100. tailscaled cannot set this
# itself, because it keeps a backup in the read-only /etc. The keeper puts
# 100.100.100.100 first into /var/run/resolv.conf (tmpfs) and keeps the
# servers of the Wi-Fi as fallback. Wi-Fi reconnects rewrite the file, so
# the keeper checks it every 30 seconds. Stop restores the Wi-Fi file.

RESOLV=$KT_ROOT/var/run/resolv.conf
RESOLV_SAVED=$RUN_DIR/resolv.wifi

dns_apply() {
    [ -f "$RESOLV" ] || return 0
    _suffix=$(ts status --json --peers=false 2>/dev/null |
        sed -n 's/.*"MagicDNSSuffix"[[:space:]]*:[[:space:]]*"\([A-Za-z0-9.-]*\)".*/\1/p' | head -n 1)
    if grep -q "^nameserver 100\.100\.100\.100" "$RESOLV"; then
        # Already ours. Only add the search domain once it is known.
        { [ -z "$_suffix" ] || grep -q "^search $_suffix\$" "$RESOLV"; } && return 0
    else
        cp -f "$RESOLV" "$RESOLV_SAVED"
    fi
    {
        echo "nameserver 100.100.100.100"
        grep "^nameserver" "$RESOLV_SAVED" 2>/dev/null | grep -v "100\.100\.100\.100"
        [ -n "$_suffix" ] && echo "search $_suffix"
        echo "options timeout:2"
    } >"$RESOLV.kts"
    cat "$RESOLV.kts" >"$RESOLV" && rm -f "$RESOLV.kts"
    log "dns: tailnet resolver set${_suffix:+ (search $_suffix)}"
}

dns_restore() {
    _k=$(cat "$RUN_DIR/dns.pid" 2>/dev/null)
    [ -n "$_k" ] && kill "$_k" 2>/dev/null
    rm -f "$RUN_DIR/dns.pid"
    if [ -f "$RESOLV_SAVED" ] && grep -q "^nameserver 100\.100\.100\.100" "$RESOLV" 2>/dev/null; then
        cat "$RESOLV_SAVED" >"$RESOLV"
        log "dns: wifi resolver restored"
    fi
    rm -f "$RESOLV_SAVED"
}

start_dns_keeper() {
    [ "$(get tun_dns)" = on ] || return 0
    dns_apply
    # The keeper writes its own PID: $! here would be a subshell of sys().
    sys setsid sh "$PKG_DIR/launch.sh" dns-keeper </dev/null >/dev/null 2>&1 &
}

do_dns_keeper() {
    # One keeper only: an older one ends when its PID is no longer in the file.
    echo $$ >"$RUN_DIR/dns.pid"
    while :; do
        sleep "${KTS_DNS_INTERVAL:-30}"
        [ "$(cat "$RUN_DIR/dns.pid" 2>/dev/null)" = "$$" ] || break
        daemon_pid >/dev/null || break
        [ "$(cat "$RUN_DIR/mode" 2>/dev/null)" = tun ] || break
        dns_apply
    done
}

kill_daemon() {
    dns_restore
    _p=$(daemon_pid)
    if [ -n "$_p" ]; then
        kill "$_p" 2>/dev/null
        _n=0
        while kill -0 "$_p" 2>/dev/null && [ "$_n" -lt 10 ]; do
            sleep 1
            _n=$((_n + 1))
        done
        kill -9 "$_p" 2>/dev/null
    fi
    # Older Tailscale setups on the Kindle start their own tailscaled with
    # the same proxy port. Only one tailscaled can run. busybox "pgrep -x"
    # and "pkill -x" do not match on the Kindle, "pidof" does.
    for _p in $(sys pidof tailscaled 2>/dev/null); do
        kill "$_p" 2>/dev/null
    done
    # A stopping tailscaled holds the proxy port for a few seconds.
    _n=0
    while [ -n "$(sys pidof tailscaled 2>/dev/null)" ] && [ "$_n" -lt 10 ]; do
        sleep 1
        _n=$((_n + 1))
    done
    for _p in $(sys pidof tailscaled 2>/dev/null); do
        kill -9 "$_p" 2>/dev/null
    done
    sleep 1
    rm -f "$RUN_DIR/tailscaled.pid" "$SOCKET"
}

# start_daemon starts tailscaled. It prints nothing on success.
start_daemon() {
    kill_daemon
    mkdir -p "$STATE_DIR" "$RUN_DIR" "$(dirname "$SOCKET")"
    chmod 700 "$STATE_DIR"
    roll_log "$LOG_DIR/tailscaled.log"

    _proxy=$(get proxy)
    _mode=$(get mode)
    _tsd=$(run_copy)
    set -- --statedir="$STATE_DIR/" --socket="$SOCKET" \
        --socks5-server="$_proxy" --outbound-http-proxy-listen="$_proxy"
    [ "$(get no_logs)" = on ] && set -- "$@" --no-logs-no-support

    if [ "$_mode" = tun ] || [ "$_mode" = auto ]; then
        if tun_ready; then
            firewall_open
            "$_tsd" "$@" </dev/null >>"$LOG_DIR/tailscaled.log" 2>&1 &
            echo $! >"$RUN_DIR/tailscaled.pid"
            sleep 3
            if daemon_pid >/dev/null; then
                echo tun >"$RUN_DIR/mode"
                log "tailscaled started (tun)"
                start_dns_keeper
                return 0
            fi
            firewall_close
        fi
        [ "$_mode" = tun ] && msg tun_not_available_using_userspace
    fi

    "$_tsd" "$@" -tun userspace-networking </dev/null >>"$LOG_DIR/tailscaled.log" 2>&1 &
    echo $! >"$RUN_DIR/tailscaled.pid"
    sleep 3
    if daemon_pid >/dev/null; then
        echo userspace >"$RUN_DIR/mode"
        log "tailscaled started (userspace)"
        return 0
    fi
    msg tailscaled_did_not_start_log
    return 1
}

# up_args prints the flags for "tailscale up". --reset makes the flags the
# complete configuration, so a changed setting never conflicts with an old one.
up_args() {
    printf '%s' "--reset --timeout=25s --hostname=$(get hostname)"
    if [ "$(get ssh)" = on ]; then printf ' --ssh'; else printf ' --ssh=false'; fi
    if [ "$(cat "$RUN_DIR/mode" 2>/dev/null)" = tun ]; then
        printf ' --netfilter-mode=off --accept-dns=false'
    fi
    _extra=$(get extra_up_args)
    [ -n "$_extra" ] && printf ' %s' "$_extra"
    echo
}

# take_usb_key moves auth.key from USB storage into the state folder.
take_usb_key() {
    [ -s "$USB_KEY_FILE" ] || return 1
    clean_text "$USB_KEY_FILE" | tr -d ' \t\n' >"$STATE_KEY_FILE.tmp"
    rm -f "$USB_KEY_FILE"
    if [ -s "$STATE_KEY_FILE.tmp" ]; then
        chmod 600 "$STATE_KEY_FILE.tmp"
        mv -f "$STATE_KEY_FILE.tmp" "$STATE_KEY_FILE"
        return 0
    fi
    rm -f "$STATE_KEY_FILE.tmp"
    return 1
}

# show_login_url runs "tailscale up" until it prints a login URL, then shows
# the URL. The URL stays valid after "tailscale up" ends.
show_login_url() {
    _out=$RUN_DIR/up.out
    : >"$_out"
    # shellcheck disable=SC2046
    ts up $(up_args) </dev/null >"$_out" 2>&1 &
    _up=$!
    _n=0
    _url=""
    while [ "$_n" -lt 20 ]; do
        _url=$(grep -o 'https://login\.tailscale\.com/[A-Za-z0-9/_-]*' "$_out" | head -n 1)
        [ -n "$_url" ] && break
        kill -0 "$_up" 2>/dev/null || break
        sleep 1
        _n=$((_n + 1))
    done
    kill "$_up" 2>/dev/null
    rm -f "$_out"
    if [ -z "$_url" ]; then
        msg no_login_link_check_wi
        return 1
    fi
    echo "$_url" >"$LOGIN_URL_FILE"
    msg log_in_on_your_phone
    echo "$_url"
    msg the_link_is_also_in
    msg the_app_tailscale_updates_by
    return 0
}

# ---------------------------------------------------------------- actions

do_start() {
    require_runtime || return 1
    check_settings
    msg starting_tailscale
    start_daemon || return 1
    wait_backend 15 || {
        msg tailscaled_does_not_answer
        return 1
    }

    _key_args=""
    if take_usb_key || [ -s "$STATE_KEY_FILE" ]; then
        _key_args="--auth-key=file:$STATE_KEY_FILE"
    fi

    if [ -z "$_key_args" ] && [ "$(backend_state)" = NeedsLogin ]; then
        show_login_url
        return $?
    fi

    _out=$RUN_DIR/up.out
    # shellcheck disable=SC2046,SC2086
    run_limited 40 ts up $(up_args) $_key_args </dev/null >"$_out" 2>&1
    _rc=$?
    if [ "$_rc" -ne 0 ]; then
        log "tailscale up failed: $(head -n 3 "$_out" | tr '\n' ' ')"
    fi
    rm -f "$_out"

    if [ "$(backend_state)" = Running ]; then
        rm -f "$STATE_KEY_FILE" "$LOGIN_URL_FILE"
        [ "$(cat "$RUN_DIR/mode" 2>/dev/null)" = tun ] && [ "$(get tun_dns)" = on ] && dns_apply
        do_status
        [ -z "${KTS_NO_AUTO_UPDATE:-}" ] &&
            sys setsid sh "$PKG_DIR/launch.sh" auto-update </dev/null >/dev/null 2>&1 &
        return 0
    fi
    if [ "$(backend_state)" = NeedsLogin ]; then
        rm -f "$STATE_KEY_FILE"
        msg auth_key_was_not_accepted
        show_login_url
        return $?
    fi
    msg not_connected_yet_check_wi
    return 1
}

do_stop() {
    msg stopping_tailscale
    # No "tailscale down": it would store "off" and stop the next start
    # from connecting on its own.
    kill_daemon
    [ -f "$TSD" ] && "$TSD" -cleanup >/dev/null 2>&1
    firewall_close
    rm -f "$RUN_DIR/mode" "$LOGIN_URL_FILE"
    msg tailscale_stopped
}

# do_logout signs this Kindle out of the tailnet. The node key expires, so
# the next connect needs a new login. Whoever logs in then owns the device,
# and ACL tags are gone.
do_logout() {
    if ! daemon_pid >/dev/null; then
        start_daemon >/dev/null 2>&1 || { msg tailscaled_did_not_start_log; return 1; }
        wait_backend 15
    fi
    if [ "$(backend_state)" = NeedsLogin ]; then
        msg logout_already
        return 0
    fi
    msg logout_running
    run_limited 30 ts logout </dev/null >/dev/null 2>&1
    rm -f "$STATE_KEY_FILE" "$LOGIN_URL_FILE"
    if [ "$(backend_state)" = NeedsLogin ]; then
        log "logged out"
        msg logout_done
        return 0
    fi
    msg logout_failed
    return 1
}

do_status() {
    if ! daemon_pid >/dev/null; then
        msg tailscale_stopped_2
        return 0
    fi
    _state=$(backend_state)
    _ip=$(ts ip -4 2>/dev/null | head -n 1)
    _mode=$(current_mode)
    if [ -n "$_state" ]; then msg status_state "$_state"; else msg status_state_unknown; fi
    [ -n "$_ip" ] && msg address "$_ip"
    msg mode_proxy "$_mode" "$(get proxy)"
    msg status_version "$("$TS" version 2>/dev/null | head -n 1)"
    if [ "$_state" = Running ]; then
        rm -f "$LOGIN_URL_FILE" "$STATE_KEY_FILE"
    elif [ -f "$LOGIN_URL_FILE" ]; then
        msg login_link
        cat "$LOGIN_URL_FILE"
    fi
    if [ -e "$UPSTART_JOB" ]; then
        msg autostart_on
    else
        msg autostart_off
    fi
}

# do_taildrop waits up to 5 minutes for files and saves them in the
# Taildrop folder. The app can cancel it (action cancel).
do_taildrop() {
    require_runtime || return 1
    if [ "$(backend_state)" != Running ]; then
        msg tailscale_is_not_connected_connect
        return 1
    fi
    if self_tagged; then
        msg taildrop_tagged
        return 1
    fi
    _dir=$KT_ROOT$(get taildrop_dir)
    mkdir -p "$_dir"
    rm -f "$RUN_DIR/taildrop.cancel"
    msg taildrop_waiting
    # The PID file lets the app cancel the wait (server.sh, action cancel).
    "$TS" --socket="$SOCKET" file get --wait --conflict=rename "$_dir" </dev/null >/dev/null 2>&1 &
    _get=$!
    echo "$_get" >"$RUN_DIR/taildrop.pid"
    ( sleep "${KTS_TAILDROP_WAIT:-300}"; kill "$_get" 2>/dev/null ) </dev/null >/dev/null 2>&1 &
    _watch=$!
    wait "$_get"
    _rc=$?
    kill "$_watch" 2>/dev/null
    rm -f "$RUN_DIR/taildrop.pid"
    if [ -f "$RUN_DIR/taildrop.cancel" ]; then
        rm -f "$RUN_DIR/taildrop.cancel"
        msg taildrop_cancelled
        return 1
    fi
    if [ "$_rc" -eq 0 ]; then
        rescan_library
        msg files_received_the_library_updates
    else
        msg no_files_waiting
    fi
}

# health_check WAS_RUNNING returns 0 if the programs in use work. A
# Tailscale that ran before must reach "Running" again within 45 seconds.
health_check() {
    [ -n "$(current_version)" ] || return 1
    "$TSD" --version >/dev/null 2>&1 || return 1
    [ "$1" = 1 ] || return 0
    start_daemon >/dev/null 2>&1 || return 1
    _n=0
    while [ "$_n" -lt "${KTS_HEALTH_WAIT:-45}" ]; do
        [ "$(backend_state)" = Running ] && return 0
        sleep 2
        _n=$((_n + 2))
    done
    return 1
}

# do_update [VERSION] installs VERSION, or the newest stable version, or an
# archive on USB storage. Then it checks the new programs. If they fail, it
# goes back to the version before, without asking.
do_update() {
    _want=${1:-}
    _lock=$RUN_DIR/update.lock
    if ! mkdir "$_lock" 2>/dev/null; then
        msg an_update_is_already_running
        return 1
    fi
    trap 'rmdir "$_lock" 2>/dev/null' EXIT
    _was_running=0
    daemon_pid >/dev/null && _was_running=1
    _before=$(current_version)
    _offline=$DATA_DIR/tailscale_$(pinned_version)_arm.tgz

    if [ -z "$_want" ] && [ -f "$_offline" ]; then
        msg installing_from_usb_file
        install_from_tgz "$_offline" "$(pinned_sha256)" && rm -f "$_offline" || return 1
    else
        if [ -z "$_want" ]; then
            _want=$(latest_version)
            if [ -z "$_want" ]; then
                msg no_connection_to_pkgs_tailscale
                return 1
            fi
        fi
        valid_version "$_want" || return 1
        if [ "$_want" = "$_before" ]; then
            msg tailscale_is_up_to_date "$_before"
            return 0
        fi
        [ "$_was_running" = 1 ] && kill_daemon
        if [ -d "$VERSIONS_DIR/$_want" ]; then
            restore_version "$_want" || return 1
        elif [ "$_want" = "$(pinned_version)" ]; then
            download_and_install "$_want" "$(pinned_sha256)" || { [ "$_was_running" = 1 ] && start_daemon >/dev/null 2>&1; return 1; }
        else
            download_and_install "$_want" "" || { [ "$_was_running" = 1 ] && start_daemon >/dev/null 2>&1; return 1; }
        fi
    fi

    _after=$(current_version)
    msg update_checking "$_after"
    if health_check "$_was_running"; then
        update_log "$_before -> $_after ok"
        prune_versions
        msg update_installed "$_after"
        return 0
    fi
    update_log "$_before -> $_after failed, back to $_before"
    kill_daemon
    # The failed version is not kept, so nobody rolls back to it.
    [ -n "$_before" ] && [ -d "$VERSIONS_DIR/$_before" ] && rm -f "$TS" "$TSD"
    if [ -n "$_before" ] && restore_version "$_before"; then
        [ "$_was_running" = 1 ] && start_daemon >/dev/null 2>&1
        msg update_rolled_back "$_after" "$_before"
    else
        msg update_failed_no_rollback "$_after"
    fi
    return 1
}

# do_rollback VERSION installs an older version and pauses the automatic
# update, so it does not undo the choice.
do_rollback() {
    valid_version "${1:-}" || return 1
    do_update "$1" || return 1
    if version_gt "$(latest_version_cached)" "$1"; then
        set_setting auto_update off
        msg auto_update_paused
    fi
}

# do_auto_update updates once a week if auto_update=weekly. It runs in the
# background after a start.
do_auto_update() {
    [ "$(get auto_update)" = weekly ] || return 0
    _now=$(date +%s)
    _last=$(cat "$UPDATE_STAMP" 2>/dev/null)
    case "$_last" in ""|*[!0-9]*) _last=0 ;; esac
    [ $((_now - _last)) -ge 604800 ] || return 0
    _latest=$(latest_version)
    [ -n "$_latest" ] || return 0
    mkdir -p "$STATE_DIR"
    echo "$_now" >"$UPDATE_STAMP"
    _cur=$(current_version)
    if version_gt "$_latest" "$_cur"; then
        update_log "auto: $_cur -> $_latest"
        do_update "$_latest"
    fi
}


autostart_job_text() {
    cat <<EOF
# kindle-tailscale autostart.
# Written by the scriptlet "Tailscale Autostart on". Remove it with
# "Tailscale Autostart off". Emergency stop: create the file
# /mnt/us/kindle-tailscale/NO_AUTOSTART over USB.
start on framework_ready

script
    [ -e /mnt/us/kindle-tailscale/NO_AUTOSTART ] && exit 0
    L=/mnt/us/kmc/kpm/packages/$PKG_ID/launch.sh
    [ -f "\$L" ] || exit 0
    if command -v setsid >/dev/null 2>&1; then
        setsid sh "\$L" autostart-run </dev/null >/dev/null 2>&1 &
    else
        sh "\$L" autostart-run </dev/null >/dev/null 2>&1 &
    fi
end script
EOF
}

do_autostart_on() {
    require_runtime || return 1
    if [ -e "$UPSTART_JOB" ]; then
        msg autostart_is_already_on
        return 0
    fi
    msg writing_etc_upstart_kindle_tailscale
    _text=$(autostart_job_text)
    trap 'mntroot_ro' EXIT
    mntroot_rw
    printf '%s\n' "$_text" >"$UPSTART_JOB" 2>/dev/null
    mntroot_ro
    trap - EXIT
    if [ "$(cat "$UPSTART_JOB" 2>/dev/null)" = "$_text" ]; then
        log "autostart on"
        msg autostart_is_on_tailscale_starts
        msg emergency_stop_file_no_autostart
        return 0
    fi
    remove_upstart_job
    msg could_not_write_the_autostart
    return 1
}

do_autostart_off() {
    if [ ! -e "$UPSTART_JOB" ]; then
        msg autostart_is_already_off
        return 0
    fi
    if remove_upstart_job; then
        msg autostart_is_off
        return 0
    fi
    msg could_not_remove_the_autostart
    return 1
}

# do_autostart_run starts only tailscaled. tailscaled reads its stored state
# and connects on its own when Wi-Fi is up.
do_autostart_run() {
    [ -e "$KILL_SWITCH" ] && exit 0
    kernel_ok && binaries_ok || exit 0
    start_daemon >/dev/null 2>&1
}

# ---------------------------------------------------------------- app

APP_SERVER_PID=$RUN_DIR/app-server.pid
APP_SESSION=$WAF_DIR/session.js
APP_MAX_SECONDS=1800

random_hex() {
    od -An -N"$1" -tx1 /dev/urandom | tr -d ' \n'
}

stop_app_server() {
    _p=$(cat "$APP_SERVER_PID" 2>/dev/null)
    [ -n "$_p" ] && kill "$_p" 2>/dev/null
    rm -f "$APP_SERVER_PID" "$APP_SESSION"
}

active_app() {
    sys lipc-get-prop com.lab126.appmgrd activeApp 2>/dev/null
}

# do_app opens the Tailscale app. It starts a small HTTP server on
# 127.0.0.1 with a random port and token, and a watcher that stops the
# server when the app is no longer in front.
do_app() {
    if ! register_waf; then
        msg could_not_install_the_app
        return 1
    fi
    stop_app_server
    # Results of actions from an earlier session would confuse the new one.
    if [ -z "$(cat "$RUN_DIR/job.pid" 2>/dev/null)" ] || ! kill -0 "$(cat "$RUN_DIR/job.pid")" 2>/dev/null; then
        rm -f "$RUN_DIR/job.pid" "$RUN_DIR/job.name" "$RUN_DIR/job.out"
    fi
    _token=$(random_hex 16)
    _port=$((40000 + 0x$(random_hex 2) % 10000))
    _autotest=""
    case "${KTS_AUTOTEST:-}" in
        main|b-taildrop|b-update|b-lang|b-quick|b-ob|b-host|b-logout|b-mode|b-info) _autotest=$KTS_AUTOTEST ;;
    esac
    printf 'var KTS_SESSION = {"port": %s, "token": "%s", "autotest": "%s", "lang": "%s"};\n' \
        "$_port" "$_token" "$_autotest" "$(lang)" >"$APP_SESSION"
    chmod 644 "$APP_SESSION"

    (
        KTS_TOKEN=$_token
        KTS_PORT=$_port
        export KTS_TOKEN KTS_PORT PKG_DIR KT_ROOT
        if [ -n "${KT_STUBS:-}" ]; then
            exec "$KT_STUBS/tcpsvd" -c 4 -E 127.0.0.1 "$_port" sh "$PKG_DIR/app/server.sh"
        fi
        exec setsid tcpsvd -c 4 -E 127.0.0.1 "$_port" sh "$PKG_DIR/app/server.sh"
    ) </dev/null >/dev/null 2>&1 &
    echo $! >"$APP_SERVER_PID"

    sys lipc-set-prop com.lab126.appmgrd stop "app://$WAF_ID" >/dev/null 2>&1
    sleep 1
    sys lipc-set-prop com.lab126.appmgrd start "app://$WAF_ID" >/dev/null 2>&1
    log "app: open on port $_port"

    sys setsid sh "$PKG_DIR/launch.sh" app-watch "$(cat "$APP_SERVER_PID")" "$_port" </dev/null >/dev/null 2>&1 &

    # Stay until the app is in front. The scriptlet launcher returns to the
    # home screen as soon as this script ends.
    _n=0
    while [ "$_n" -lt 15 ] && [ "$(active_app)" != "$WAF_ID" ]; do
        sleep 1
        _n=$((_n + 1))
    done
    return 0
}

# do_app_watch SERVER_PID PORT stops the app server of one session when the
# app leaves the screen, and after APP_MAX_SECONDS at the latest. It touches
# only its own session, so a new session that starts in the same second
# stays alive.
do_app_watch() {
    _srv=${1:-}
    _port=${2:-}
    _n=0
    while [ "$_n" -lt "${KTS_WATCH_WAIT:-20}" ] && [ "$(active_app)" != "$WAF_ID" ]; do
        sleep 1
        _n=$((_n + 1))
    done
    _t=0
    while [ "$_t" -lt "$APP_MAX_SECONDS" ] && [ "$(active_app)" = "$WAF_ID" ]; do
        sleep 2
        _t=$((_t + 2))
        # A newer session replaced this one: leave it alone.
        grep -q "\"port\": $_port," "$APP_SESSION" 2>/dev/null || break
    done
    [ -n "$_srv" ] && kill "$_srv" 2>/dev/null
    if grep -q "\"port\": $_port," "$APP_SESSION" 2>/dev/null; then
        rm -f "$APP_SESSION"
        [ "$(cat "$APP_SERVER_PID" 2>/dev/null)" = "$_srv" ] && rm -f "$APP_SERVER_PID"
    fi
    log "app: session on port $_port closed after ${_t}s"
}

# do_koreader_proxy on|off sets the proxy of this package in KOReader, or
# puts the old values back. The KOReader settings file is backed up first.
do_koreader_proxy() {
    if ! koreader_installed; then
        msg koreader_not_installed
        return 1
    fi
    if koreader_running; then
        msg koreader_close_first
        return 1
    fi
    if ! koreader_backup; then
        msg koreader_backup_failed
        return 1
    fi
    if [ "$1" = on ]; then
        mkdir -p "$KO_BACKUP_DIR"
        if ko_lua set "http://$(get proxy)" "$KO_PREV" 2>>"$LOG_DIR/kindle-tailscale.log" &&
            [ "$(koreader_proxy_state)" = on ]; then
            log "koreader proxy on"
            msg koreader_proxy_set "http://$(get proxy)"
            return 0
        fi
    else
        if [ ! -f "$KO_PREV" ]; then
            msg koreader_nothing_to_restore
            return 1
        fi
        if ko_lua restore "$KO_PREV" 2>>"$LOG_DIR/kindle-tailscale.log"; then
            log "koreader proxy restored"
            msg koreader_proxy_restored
            return 0
        fi
    fi
    msg koreader_change_failed
    return 1
}

do_quick() {
    set_setting quick_actions "$1" || return 1
    install_scriptlets
    rescan_library
    if [ -n "$(quick_selected)" ]; then
        msg quick_actions_are_in_the
    else
        msg quick_actions_are_hidden
    fi
}

# do_report writes kindle-tailscale/device-report.tar.gz to USB storage.
# A maintainer needs it to build a tun module for a new kernel (see
# tools/kmod/build-tun.sh). It holds no serial number and no network data:
# kernel version, kernel configuration, firmware version, TUN state and a few
# small kernel modules for the symbol check.
do_report() {
    _r=$RUN_DIR/report
    rm -rf "$_r"
    mkdir -p "$_r/modules"
    cat "$KT_ROOT/proc/version" >"$_r/proc_version" 2>/dev/null
    sys uname -r >"$_r/uname_r" 2>/dev/null
    sys uname -m >"$_r/uname_m" 2>/dev/null
    cp "$KT_ROOT/proc/config.gz" "$_r/config.gz" 2>/dev/null
    sed -n '1p' "$KT_ROOT/etc/prettyversion.txt" >"$_r/firmware" 2>/dev/null
    { tun_loaded && echo "tun loaded" || echo "tun not loaded"
      zcat "$_r/config.gz" 2>/dev/null | grep -E "^(# )?CONFIG_(TUN|MODULES|MODVERSIONS|MODULE_SIG)[ =]"; } >"$_r/tun_state"
    # 5 small modules (under 200 KB) are enough for the symbol check
    find "$KT_ROOT/lib/modules/$(sys uname -r)" -name "*.ko" -size -200k 2>/dev/null | head -n 5 |
        while read -r _m; do cp "$_m" "$_r/modules/"; done
    tar -czf "$DATA_DIR/device-report.tar.gz" -C "$_r" . 2>/dev/null
    rm -rf "$_r"
    msg report_written
}

case "${1:-}" in
    report) do_report ;;
    app) do_app ;;
    app-watch) do_app_watch "${2:-}" "${3:-}" ;;
    quick-on) do_quick on ;;
    quick-off) do_quick off ;;
    quick) do_quick "${2:-}" ;;
    koreader-proxy-on) do_koreader_proxy on ;;
    koreader-proxy-off) do_koreader_proxy off ;;
    start) do_start ;;
    stop) do_stop ;;
    status) do_status ;;
    taildrop) do_taildrop ;;
    update) do_update "${2:-}" ;;
    rollback) do_rollback "${2:-}" ;;
    logout) do_logout ;;
    auto-update) KTS_NO_AUTO_UPDATE=1 do_auto_update ;;
    autostart-on) do_autostart_on ;;
    autostart-off) do_autostart_off ;;
    autostart-run) do_autostart_run ;;
    dns-keeper) do_dns_keeper ;;
    *)
        echo "usage: launch.sh app|start|stop|status|taildrop|update|autostart-on|autostart-off|quick-on|quick-off|quick LIST"
        exit 2 ;;
esac
