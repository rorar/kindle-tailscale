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
#
# tun_ready, load_tun_module and the module checks are in lib.sh.

# firewall_open adds ACCEPT rules for tailscale0. The Kindle firewall drops
# incoming traffic by default. The rules live only in memory.
# Without netfilter in the kernel there is no firewall: nothing to open.
firewall_open() {
    if ! netfilter_present; then
        log "firewall: this kernel has no iptables; no rules needed"
        return 0
    fi
    sys iptables -C INPUT -i tailscale0 -j ACCEPT 2>/dev/null ||
        sys iptables -I INPUT -i tailscale0 -j ACCEPT 2>/dev/null
    sys iptables -C OUTPUT -o tailscale0 -j ACCEPT 2>/dev/null ||
        sys iptables -I OUTPUT -o tailscale0 -j ACCEPT 2>/dev/null
}

firewall_close() {
    netfilter_present || return 0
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
    # A login that waits for the user's confirmation (short link) does not
    # get the tailnet's DNS.
    [ -f "$LOGIN_CONFIRM_FILE" ] && return 0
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
    # ak_spawn (app kit): the keeper runs on after "launch.sh start" ends and
    # must not hold its output, which the library tile reads to the end.
    # The keeper writes its own PID.
    ak_spawn sh "$PKG_DIR/launch.sh" dns-keeper
}

do_dns_keeper() {
    # One keeper only: an older one ends when its PID is no longer in the file.
    echo $$ >"$RUN_DIR/dns.pid"
    _dk_n=0
    while :; do
        sleep "${KTS_DNS_INTERVAL:-30}"
        [ "$(cat "$RUN_DIR/dns.pid" 2>/dev/null)" = "$$" ] || break
        daemon_pid >/dev/null || break
        [ "$(cat "$RUN_DIR/mode" 2>/dev/null)" = tun ] || break
        login_confirm_hold
        dns_apply
        # About every 10 minutes: an app update check may be due (app kit 3).
        _dk_n=$((_dk_n + 1))
        if [ "$_dk_n" -ge 20 ]; then _dk_n=0; ak_update_tick; fi
    done
}

# stop_dns_keeper ends the keeper and leaves resolv.conf as it is (an
# upgrade: the keeper of the new package takes over).
stop_dns_keeper() {
    _k=$(cat "$RUN_DIR/dns.pid" 2>/dev/null)
    case "$_k" in ""|*[!0-9]*) ;; *) kill "$_k" 2>/dev/null ;; esac
    rm -f "$RUN_DIR/dns.pid"
}

# do_upgrade_resume: install.sh upgrade calls it while tailscaled runs. It
# keeps running when the programs and the start logic are the same as when
# it started (tsd_stamp); then only the DNS keeper of the new package
# starts. Otherwise tailscaled starts again, in the same mode.
do_upgrade_resume() {
    daemon_pid >/dev/null || return 0
    if [ -s "$TSD_STAMP_FILE" ] && [ "$(cat "$TSD_STAMP_FILE")" = "$(tsd_stamp)" ]; then
        log "upgrade: tailscaled keeps running (programs and start logic unchanged, pid $(daemon_pid))"
        [ "$(cat "$RUN_DIR/mode" 2>/dev/null)" = tun ] && start_dns_keeper
        msg tailscale_kept_running
        return 0
    fi
    log "upgrade: programs or start logic changed: tailscaled starts again"
    KTS_NO_AUTO_UPDATE=1 do_start restart >/dev/null 2>&1
    msg tailscale_was_running_before_the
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
                tsd_stamp >"$TSD_STAMP_FILE"
                log "tailscaled started (tun)"
                start_dns_keeper
                return 0
            fi
            firewall_close
        fi
        [ "$_mode" = tun ] && msg tun_not_available_using_userspace
    else
        set_tun_reason not_tried
    fi

    "$_tsd" "$@" -tun userspace-networking </dev/null >>"$LOG_DIR/tailscaled.log" 2>&1 &
    echo $! >"$RUN_DIR/tailscaled.pid"
    sleep 3
    if daemon_pid >/dev/null; then
        echo userspace >"$RUN_DIR/mode"
        tsd_stamp >"$TSD_STAMP_FILE"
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
    # A login link went over the Wi-Fi (short link): no incoming connections
    # until the user confirmed the account.
    [ -f "$LOGIN_CONFIRM_FILE" ] && printf ' --shields-up'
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
# the URL. The URL stays valid after "tailscale up" ends. Accepted are links
# to login.tailscale.com and to the --login-server of extra_up_args
# (valid_login_url in lib.sh).
show_login_url() {
    _out=$RUN_DIR/up.out
    : >"$_out"
    # The program itself in the background, not the function ts (a forked
    # shell would hold the caller's output); it is killed after 20 s.
    # shellcheck disable=SC2046
    "$TS" --socket="$SOCKET" up $(up_args) </dev/null >"$_out" 2>&1 &
    _up=$!
    _n=0
    _url=""
    while [ "$_n" -lt 20 ]; do
        # The link of Tailscale or of the login server in extra_up_args
        # (Headscale, for example); nothing else.
        _url=$(grep -o 'https\{0,1\}://[A-Za-z0-9.:-]*/[A-Za-z0-9/_.~-]*' "$_out" |
            while IFS= read -r _c; do valid_login_url "$_c" && { echo "$_c"; break; }; done)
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

# do_start [restart] connects. A Tailscale that is connected already stays
# as it is ("already running", for the quick action Start and the app's
# Connect); with "restart" (launch.sh restart: the app after a changed
# setting, a new tun module) tailscaled starts again. start_daemon ends
# every tailscaled first, so only one runs.
do_start() {
    require_runtime || return 1
    check_settings
    if login_confirm_hold; then
        msg login_confirm_first
        return 0
    fi
    if [ "${1:-}" != restart ] && daemon_pid >/dev/null && [ "$(backend_state)" = Running ]; then
        log "start: already running"
        msg tailscale_already_running "$(current_mode)"
        return 0
    fi
    msg starting_tailscale
    start_daemon || return 1
    wait_backend 15 || {
        msg tailscaled_does_not_answer
        return 1
    }

    # A short link was used: the login waits until the user confirmed the
    # account in the app (login-confirm yes). Until then no "tailscale up"
    # that would connect: autostart, the quick action Start and Connect
    # only start tailscaled. A login that is not done yet goes on.
    if [ -f "$LOGIN_CONFIRM_FILE" ] && [ "$(backend_state)" != NeedsLogin ]; then
        login_confirm_hold
        msg login_confirm_first
        return 0
    fi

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
        if [ -z "${KTS_NO_AUTO_UPDATE:-}" ]; then
            ak_spawn sh "$PKG_DIR/launch.sh" auto-update
            # The app itself (app kit 3): a check may be due.
            ak_update_tick
        fi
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
    if ! daemon_pid >/dev/null; then
        # Nothing runs; the cleanup below changes nothing then, but it
        # removes what a crashed tailscaled may have left.
        kill_daemon
        firewall_close
        shortlink_close closed
        rm -f "$RUN_DIR/mode" "$LOGIN_URL_FILE"
        msg tailscale_already_off
        return 0
    fi
    msg stopping_tailscale
    # The app shows "Disconnecting" while tailscaled ends (it answers
    # nothing then), and no old login link (finger test 2026-12-14: the app
    # showed "Starting" and the QR code of the last login for a moment).
    echo $$ >"$RUN_DIR/stopping"
    rm -f "$LOGIN_URL_FILE"
    shortlink_close closed
    # No "tailscale down": it would store "off" and stop the next start
    # from connecting on its own.
    kill_daemon
    [ -f "$TSD" ] && "$TSD" -cleanup >/dev/null 2>&1
    firewall_close
    rm -f "$RUN_DIR/mode" "$LOGIN_URL_FILE" "$RUN_DIR/stopping"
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
        rm -f "$LOGIN_CONFIRM_FILE"
        msg logout_already
        return 0
    fi
    msg logout_running
    shortlink_close closed
    run_limited 30 ts logout </dev/null >/dev/null 2>&1
    rm -f "$STATE_KEY_FILE" "$LOGIN_URL_FILE"
    if [ "$(backend_state)" = NeedsLogin ]; then
        # A new login starts without the confirmation of the old one, and
        # with incoming connections allowed again (the next "up --reset").
        rm -f "$LOGIN_CONFIRM_FILE"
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
    if ak_autostart_enabled; then
        msg autostart_on
    else
        msg autostart_off
    fi
}

# do_taildrop waits up to 5 minutes for files and saves them in the
# Taildrop folder (setting taildrop_dir). The app can cancel it (action
# cancel). The library is scanned only if the folder is in documents/;
# files elsewhere are for KOReader or other readers.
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
    # get checks the folder (valid_taildrop_dir); the path can have spaces,
    # so it is quoted everywhere.
    _dir=$KT_ROOT$(get taildrop_dir)
    if ! mkdir -p "$_dir" || [ ! -d "$_dir" ]; then
        msg taildrop_folder_failed "$(get taildrop_dir)"
        return 1
    fi
    rm -f "$RUN_DIR/taildrop.cancel"
    msg taildrop_waiting
    # The PID file lets the app cancel the wait (app/api.sh, action cancel).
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
        if taildrop_in_library; then
            rescan_library
            msg files_received_the_library_updates
        else
            msg files_received_in_folder "$(get taildrop_dir)"
        fi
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
    # Damaged programs (programs_state) are downloaded again, also in the
    # same version; they are not kept for a rollback.
    _pstate=$(programs_state)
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
        if [ "$_want" = "$_before" ] && [ "$_pstate" = ok ]; then
            msg tailscale_is_up_to_date "$_before"
            return 0
        fi
        [ "$_was_running" = 1 ] && kill_daemon
        if [ "$_pstate" = broken ]; then
            msg programs_damaged
            update_log "${_before:-?} damaged, download $_want"
            rm -f "$TS" "$TSD" "$PROG_SUMS"
        fi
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


# do_allow_old_kernel lets Tailscale start on Linux 3.0 or 3.1 (experimental):
# the user confirmed the warning in the app, or ran
# "launch.sh allow-old-kernel".
do_allow_old_kernel() {
    case "$(kernel_level)" in
        old) ;;
        ok) msg old_kernel_not_needed; return 0 ;;
        *) msg old_kernel_too_old "$(kernel_short)"; return 1 ;;
    esac
    set_setting old_kernel allow || return 1
    log "old kernel allowed by the user"
    msg old_kernel_allowed
}

do_autostart_on() {
    require_runtime || return 1
    # A job that is there stays as it is, also one of an older version.
    if ak_autostart_enabled; then
        msg autostart_is_already_on
        return 0
    fi
    msg writing_etc_upstart_kindle_tailscale
    if ak_autostart_on autostart-run; then
        msg autostart_is_on_tailscale_starts
        msg emergency_stop_file_no_autostart
        return 0
    fi
    msg could_not_write_the_autostart
    return 1
}

do_autostart_off() {
    if ! ak_autostart_enabled; then
        msg autostart_is_already_off
        return 0
    fi
    if ak_autostart_off; then
        msg autostart_is_off
        return 0
    fi
    msg could_not_remove_the_autostart
    return 1
}

# do_autostart_run starts only tailscaled. tailscaled reads its stored state
# and connects on its own when Wi-Fi is up.
#
# The job runs on every framework_ready, not only at boot: a restart of the
# user interface (the UI watchdog of kindle-devkit, "kdev ui-restart",
# Power > Restart user interface) emits it again. start_daemon begins with
# kill_daemon, so up to 0.10.0 each of them restarted a running tailscaled
# (a new PID, about 20 s without the tailnet). Now a tailscaled that runs
# and is healthy (BackendState Running or Starting) stays; only the DNS
# keeper starts again if it is gone. Any other state, or no answer within
# 20 s, starts it again as before.
do_autostart_run() {
    ak_autostart_allowed || exit 0
    kernel_usable && binaries_ok || exit 0
    if _ar_pid=$(daemon_pid); then
        _ar_state=$(run_limited 20 backend_state)
        case "$_ar_state" in
            Running|Starting)
                log "autostart: tailscaled already runs ($_ar_state, pid $_ar_pid); kept"
                dns_keeper_rearm
                ak_update_tick
                return 0 ;;
        esac
        log "autostart: tailscaled runs but is ${_ar_state:-not answering} (pid $_ar_pid); starting it again"
    fi
    start_daemon >/dev/null 2>&1
    # An app update check may be due; it waits for Wi-Fi by itself.
    ak_update_tick
}

# dns_keeper_rearm starts the DNS keeper again in TUN mode (with tun_dns=on)
# if none runs.
dns_keeper_rearm() {
    [ "$(cat "$RUN_DIR/mode" 2>/dev/null)" = tun ] && [ "$(get tun_dns)" = on ] || return 0
    _dr_k=$(cat "$RUN_DIR/dns.pid" 2>/dev/null)
    case "$_dr_k" in ""|*[!0-9]*) ;; *) kill -0 "$_dr_k" 2>/dev/null && return 0 ;; esac
    log "autostart: DNS keeper started again"
    start_dns_keeper
}

# ---------------------------------------------------------------- short link

# sl_error REASON: the short link could not be made; the app shows why.
sl_error() {
    echo "$1" >"$SL_DIR/reason"
    echo error >"$SL_DIR/state"
    log "shortlink: not made ($1)"
    exit 1
}

# sl_port_busy IP PORT returns 0 if something listens on PORT (on IP or on
# all addresses).
sl_port_busy() {
    sys netstat -ltn 2>/dev/null | awk -v a="$1:$2" -v b="0.0.0.0:$2" -v c=":::$2" \
        '$4 == a || $4 == b || $4 == c { f = 1 } END { exit !f }'
}

# do_shortlink_serve [app]: the controller of the short link (see "short
# link" in lib.sh). The app starts it with ak_spawn; "app": the link ends
# when the app's session ends. It runs until the link ends; after a use it
# waits (without a listener) up to 30 minutes for the login and then holds
# it for the user's confirmation (login_confirm_hold).
do_shortlink_serve() {
    shortlink_reap
    if [ -d "$SL_DIR" ] && sl_alive; then
        log "shortlink: one runs already"
        return 0
    fi
    rm -rf "$SL_DIR"
    mkdir -p "$SL_DIR" || return 1
    chmod 700 "$SL_DIR"
    echo $$ >"$SL_DIR/pid"
    echo starting >"$SL_DIR/state"
    trap 'sl_listener_stop closed' EXIT
    trap 'exit 0' INT TERM HUP

    _url=$(head -n 1 "$LOGIN_URL_FILE" 2>/dev/null)
    valid_login_url "$_url" || sl_error nologin
    [ "$(backend_state)" = NeedsLogin ] || sl_error nologin
    _wa=$(wifi_addr) || sl_error nowifi
    _ip=${_wa% *}
    _prefix=${_wa#* }
    _net=$(ip_net "$_ip" "$_prefix")
    _port=""
    for _p in "$SL_PORT" $((SL_PORT + 1)) $((SL_PORT + 2)) $((SL_PORT + 3)); do
        sl_port_busy "$_ip" "$_p" || { _port=$_p; break; }
    done
    [ -n "$_port" ] || sl_error port
    echo "$_ip" >"$SL_DIR/ip"
    echo "$_prefix" >"$SL_DIR/prefix"
    echo "$_net" >"$SL_DIR/net"
    echo "$_port" >"$SL_DIR/port"
    echo "$_url" >"$SL_DIR/url"
    login_host_of "$_url" >"$SL_DIR/host"
    : >"$SL_DIR/ticket"

    # The Kindle's firewall drops what comes in from the Wi-Fi. One rule
    # opens this port on this address for the own subnet. A kernel without
    # netfilter (Kindle 8) has no firewall: the listener checks the subnet
    # itself (app/shortlink-http.sh).
    if netfilter_present; then
        echo 1 >"$SL_DIR/rule"
        sl_rule -I "$SL_IF" "$_net" "$_prefix" "$_ip" "$_port" || { rm -f "$SL_DIR/rule"; sl_error firewall; }
        log "shortlink: firewall open for $_net/$_prefix to $_ip:$_port"
    else
        log "shortlink: this kernel has no iptables; the listener checks the subnet"
    fi

    # The listener: on the Wi-Fi address only, at most 8 connections, 4 per
    # caller.
    (
        export PKG_DIR KT_ROOT KT_STUBS
        if [ -n "${KT_STUBS:-}" ] && [ -x "$KT_STUBS/tcpsvd" ]; then
            exec "$KT_STUBS/tcpsvd" -c 8 -C 4 "$_ip" "$_port" sh "$PKG_DIR/app/shortlink-http.sh"
        fi
        exec tcpsvd -c 8 -C 4 "$_ip" "$_port" sh "$PKG_DIR/app/shortlink-http.sh"
    ) </dev/null >>"$LOG_DIR/shortlink.log" 2>&1 &
    echo $! >"$SL_DIR/tcpsvd.pid"
    sleep 1
    sl_pid_ok "$SL_DIR/tcpsvd.pid" || sl_error listen
    echo $(($(date +%s) + SL_TTL)) >"$SL_DIR/expires"
    echo ready >"$SL_DIR/state"
    log "shortlink: ready on $_ip:$_port for ${SL_TTL}s"

    _why=""
    _n=0
    while [ -z "$_why" ]; do
        sleep 1
        _n=$((_n + 1))
        if [ -f "$SL_DIR/close" ]; then _why=$(sl_get close)
        elif [ "$(date +%s)" -ge "$(sl_get expires)" ]; then _why=expired
        elif ! sl_pid_ok "$SL_DIR/tcpsvd.pid"; then _why=error
        elif [ "${1:-}" = app ] && ! sl_pid_ok "$APP_SERVER_PID"; then _why=app
        elif [ $((_n % 5)) = 0 ]; then
            [ "$(backend_state)" = NeedsLogin ] || _why=login
            [ "$(wifi_addr)" = "$_wa" ] || _why=wifi
        fi
    done
    sl_listener_stop "${_why:-closed}"
    trap - EXIT
    [ -f "$SL_DIR/used" ] || return 0

    # Used: the listener and the firewall rule are gone. Wait for the login
    # and hold it until the user confirmed the account.
    _n=0
    while [ "$_n" -lt 900 ] && [ -f "$LOGIN_CONFIRM_FILE" ]; do
        login_confirm_hold && break
        [ "$(login_confirm_state)" = ask ] && break
        sleep 2
        _n=$((_n + 1))
    done
}

# do_login_confirm yes|no: the user's answer to "Is this your account?".
# yes: the confirmation is done; Tailscale connects. no: sign out.
do_login_confirm() {
    case "$1" in
        yes)
            [ -f "$LOGIN_CONFIRM_FILE" ] || { do_start; return; }
            log "login: the user confirmed the account $(login_confirm_field login)"
            rm -f "$LOGIN_CONFIRM_FILE"
            msg login_confirmed
            do_start restart ;;
        no)
            log "login: the user did not confirm the account $(login_confirm_field login); signing out"
            do_logout ;;
        *) return 2 ;;
    esac
}

# ---------------------------------------------------------------- app

# do_app opens the Tailscale app: the kit's session with a small HTTP
# server on 127.0.0.1 (appkit/server.sh, actions in app/api.sh) and a
# watcher that stops it when the app leaves the screen.
do_app() {
    if ! app_open; then
        msg could_not_install_the_app
        return 1
    fi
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
    install_scriptlets kts- "$(ak_quick_selected)"
    rescan_library
    if [ -n "$(ak_quick_selected)" ]; then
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
    # the build number, which names Amazon's source archive of the firmware
    sed -n '1p' "$KT_ROOT/etc/version.txt" >"$_r/version" 2>/dev/null
    { tun_loaded && echo "tun loaded" || echo "tun not loaded"
      zcat "$_r/config.gz" 2>/dev/null | grep -E "^(# )?CONFIG_(TUN|MODULES|MODVERSIONS|MODULE_SIG)[ =]"; } >"$_r/tun_state"
    # 5 small modules (under 200 KB) are enough for the symbol check
    find "$KT_ROOT/lib/modules/$(sys uname -r)" -name "*.ko" -size -200k 2>/dev/null | head -n 5 |
        while read -r _m; do cp "$_m" "$_r/modules/"; done
    tar -czf "$DATA_DIR/device-report.tar.gz" -C "$_r" . 2>/dev/null
    rm -rf "$_r"
    msg report_written
}

# kmod_index_entries INDEX prints one line per module of a module index of
# format 1 or 2, fields separated by "|": proc_version_sha256, asset,
# sha256, size, url, uname_r, firmware, vermagic, imports (format 2 only).
# It prints "format=other" for another format. The index has one key per
# line (see tools/kmod/make-index.sh and docs/en/development.md, "Module
# index").
kmod_index_entries() {
    awk '
        /"format"[[:space:]]*:/ { v = $0; sub(/.*:[[:space:]]*/, "", v); sub(/[^0-9].*/, "", v)
                                  if (v != "1" && v != "2") { print "format=other"; exit } next }
        /^[[:space:]]*\{[[:space:]]*$/ { for (k in f) delete f[k]; next }
        /^[[:space:]]*"[a-z0-9_]+"[[:space:]]*:/ {
            k = $0; sub(/^[[:space:]]*"/, "", k); sub(/".*/, "", k)
            v = $0; sub(/^[^:]*:[[:space:]]*/, "", v); sub(/,[[:space:]]*$/, "", v); gsub(/"/, "", v); gsub(/\|/, "", v)
            f[k] = v; next }
        /^[[:space:]]*\}[[:space:]]*,?[[:space:]]*$/ {
            if (f["asset"] != "")
                printf "%s|%s|%s|%s|%s|%s|%s|%s|%s\n", f["proc_version_sha256"], f["asset"], f["sha256"], f["size"], \
                    f["url"], f["uname_r"], f["firmware"], f["vermagic"], f["imports"]
            for (k in f) delete f[k] } ' "$1"
}

# kmod_pick ENTRIES PVSHA prints the line of the module to download: the
# one built for exactly this /proc/version, else (format 2) one whose
# vermagic and CRCs fit the running kernel (ko_fits rules), with "exact" or
# "fits" in front. Nothing if none fits.
kmod_pick() {
    _kp=$(awk -F '|' -v want="$2" '$1 == want { print; exit }' "$1")
    if [ -n "$_kp" ]; then echo "exact|$_kp"; return 0; fi
    kernel_modinfo
    _kp_vm=$(cat "$RUN_DIR/kernel.vermagic" 2>/dev/null)
    while IFS='|' read -r _kp_pv _kp_asset _kp_sum _kp_size _kp_url _kp_rel _kp_fw _kp_magic _kp_imp; do
        [ -n "$_kp_magic" ] && [ -n "$_kp_imp" ] || continue
        if [ -n "$_kp_vm" ]; then
            [ "$_kp_magic" = "$_kp_vm" ] || continue
        else
            [ "${_kp_magic%% *}" = "$(kernel_release)" ] || continue
        fi
        echo "$_kp_imp" | tr ',' '\n' | sed -n 's/^\([A-Za-z0-9_.]*\):\([0-9a-f]\{8\}\)$/\1 0x\2/p' >"$RUN_DIR/index.crcs"
        if [ -s "$RUN_DIR/index.crcs" ] && crcs_fit "$RUN_DIR/index.crcs" "$RUN_DIR/kernel.crcs" >/dev/null; then
            rm -f "$RUN_DIR/index.crcs"
            echo "fits|$_kp_pv|$_kp_asset|$_kp_sum|$_kp_size|$_kp_url|$_kp_rel|$_kp_fw|$_kp_magic|$_kp_imp"
            return 0
        fi
    done <"$1"
    rm -f "$RUN_DIR/index.crcs"
    return 1
}

# do_kmod_fetch looks for a tun module for this kernel in the module index
# of the release, after a tap in the app. Not if the system has TUN itself
# or tun_module is off. It takes the module built for exactly this kernel
# build, else (index format 2) one whose vermagic and CRCs fit. It
# downloads the module, checks size and SHA-256, and stores it in
# KMOD_DL_DIR/<name>/ next to a copy of /proc/version, so that
# load_tun_module finds it. A wrong module is deleted and nothing is
# stored. If Tailscale runs, it starts again and tries TUN with the new
# module.
do_kmod_fetch() {
    case "$(system_tun)" in
        builtin|loaded|module)
            msg kmod_system_has_tun
            return 0 ;;
    esac
    if [ "$(get tun_module)" = off ]; then
        msg kmod_off
        return 1
    fi
    _w=$RUN_DIR/kmod-fetch
    rm -rf "$_w"
    mkdir -p "$_w" || return 1
    cat "$KT_ROOT/proc/version" >"$_w/proc_version" 2>/dev/null
    if [ ! -s "$_w/proc_version" ]; then
        rm -rf "$_w"
        msg kmod_no_proc_version
        return 1
    fi
    _pvsha=$(sha256_of "$_w/proc_version")
    _base=$(kmod_base_url)
    msg kmod_index_loading
    if ! fetch "$_base/kmod-index.json" "$_w/index.json" 2>>"$AK_LOG" || [ ! -s "$_w/index.json" ]; then
        rm -rf "$_w"
        log "kmod: no index at $_base"
        msg kmod_index_failed "$_base/kmod-index.json"
        return 1
    fi
    kmod_index_entries "$_w/index.json" >"$_w/entries"
    if grep -q "^format=other" "$_w/entries"; then
        rm -rf "$_w"
        msg kmod_index_format
        return 1
    fi
    _line=$(kmod_pick "$_w/entries" "$_pvsha")
    if [ -z "$_line" ]; then
        rm -rf "$_w"
        log "kmod: no module for $_pvsha"
        msg kmod_none_for_kernel "$(sys uname -r)"
        return 1
    fi
    IFS='|' read -r _how _pv _asset _sum _size _url _rel _fw _magic _imp <<EOF
$_line
EOF
    _name=${_asset#tun-}
    _name=${_name%.ko}
    # Every value from the download is checked before use.
    case "$_asset" in tun-?*.ko) ;; *) _name="" ;; esac
    case "$_name" in ""|.*|custom|kernel|*[!A-Za-z0-9._+-]*) _name="" ;; esac
    case "$_sum" in *[!0-9a-f]*) _sum="" ;; esac
    case "$_size" in ""|*[!0-9]*) _size="" ;; esac
    [ "$_url" = "" ] || valid_kmod_url "$_url" || _url=bad
    if [ -z "$_name" ] || [ "${#_sum}" -ne 64 ] || [ -z "$_size" ] || [ "$_url" = bad ] || [ "$_size" -gt "$KMOD_MAX_BYTES" ]; then
        rm -rf "$_w"
        msg kmod_index_format
        return 1
    fi
    [ -n "$_url" ] || _url=$_base/$_asset
    [ "$_how" = fits ] && log "kmod: $_asset was built for another build of this kernel; vermagic and CRCs fit"
    msg kmod_downloading "$(echo "$_rel" | tr -cd 'A-Za-z0-9._+-')"
    if ! fetch "$_url" "$_w/tun.ko" 2>>"$AK_LOG"; then
        rm -rf "$_w"
        msg kmod_download_failed "$_url"
        return 1
    fi
    if [ "$(wc -c <"$_w/tun.ko" | tr -d ' ')" != "$_size" ] || [ "$(sha256_of "$_w/tun.ko")" != "$_sum" ]; then
        rm -rf "$_w"
        log "kmod: $_asset has a wrong size or SHA-256"
        msg kmod_checksum_wrong
        return 1
    fi
    # The module itself must fit too, not only its entry in the index.
    if [ "$_how" = fits ] && [ "$(ko_fits "$_w/tun.ko")" != ok ]; then
        rm -rf "$_w"
        log "kmod: $_asset does not fit this kernel after all"
        msg kmod_none_for_kernel "$(sys uname -r)"
        return 1
    fi
    _dest=$KMOD_DL_DIR/$_name
    rm -rf "$_dest.new"
    mkdir -p "$_dest.new" &&
        cp "$_w/tun.ko" "$_dest.new/tun.ko" &&
        cp "$_w/proc_version" "$_dest.new/proc_version" &&
        echo "$_sum" >"$_dest.new/sha256" &&
        rm -rf "$_dest" && mv "$_dest.new" "$_dest"
    _rc=$?
    rm -rf "$_w"
    if [ "$_rc" -ne 0 ]; then
        rm -rf "$_dest.new"
        msg kmod_store_failed
        return 1
    fi
    log "kmod: stored $_name ($_how)"
    msg kmod_stored "$_name"
    if daemon_pid >/dev/null && [ "$(get mode)" != userspace ]; then
        do_start restart
    else
        msg kmod_next_connect
    fi
}

case "${1:-}" in
    report) do_report ;;
    shortlink-serve) do_shortlink_serve "${2:-}" ;;
    login-confirm) do_login_confirm "${2:-}" ;;
    kmod-fetch) do_kmod_fetch ;;
    app) do_app ;;
    app-watch) app_watch "${2:-}" "${3:-}" ;;
    # The open page loads again without closing the app (app kit 2.1,
    # kdev app reload kindle-tailscale); exit 1: not open, 2: no request.
    app-reload) app_reload ;;
    # Update check and self-update of the app (app kit 3): check, install,
    # auto, tick, health, badge, dismiss, status.
    ak-update) shift; ak_update_cmd "$@" ;;
    # install.sh upgrade: tailscaled keeps running unless its programs or
    # start logic changed.
    upgrade-resume) do_upgrade_resume ;;
    quick-on) do_quick on ;;
    quick-off) do_quick off ;;
    quick) do_quick "${2:-}" ;;
    koreader-proxy-on) do_koreader_proxy on ;;
    koreader-proxy-off) do_koreader_proxy off ;;
    start) do_start ;;
    restart) do_start restart ;;
    hints-reset) hints_reset && msg hints_shown_again ;;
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
    allow-old-kernel) do_allow_old_kernel ;;
    *)
        echo "usage: launch.sh app|start|restart|stop|status|taildrop|update|autostart-on|autostart-off|quick-on|quick-off|quick LIST|hints-reset|login-confirm yes|no"
        exit 2 ;;
esac
