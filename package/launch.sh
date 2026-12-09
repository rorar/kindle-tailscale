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

tun_ready() {
    sys modprobe tun >/dev/null 2>&1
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

kill_daemon() {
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
    set -- --statedir="$STATE_DIR/" --socket="$SOCKET" \
        --socks5-server="$_proxy" --outbound-http-proxy-listen="$_proxy"
    [ "$(get no_logs)" = on ] && set -- "$@" --no-logs-no-support

    if [ "$_mode" = tun ]; then
        if tun_ready; then
            firewall_open
            "$TSD" "$@" </dev/null >>"$LOG_DIR/tailscaled.log" 2>&1 &
            echo $! >"$RUN_DIR/tailscaled.pid"
            sleep 3
            if daemon_pid >/dev/null; then
                echo tun >"$RUN_DIR/mode"
                log "tailscaled started (tun)"
                return 0
            fi
            firewall_close
        fi
        say "TUN not available. Using userspace mode." \
            "TUN nicht verfügbar. Nutze Userspace-Modus."
    fi

    "$TSD" "$@" -tun userspace-networking </dev/null >>"$LOG_DIR/tailscaled.log" 2>&1 &
    echo $! >"$RUN_DIR/tailscaled.pid"
    sleep 3
    if daemon_pid >/dev/null; then
        echo userspace >"$RUN_DIR/mode"
        log "tailscaled started (userspace)"
        return 0
    fi
    say "tailscaled did not start. Log: /tmp/kindle-tailscale" \
        "tailscaled startet nicht. Log: /tmp/kindle-tailscale"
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
        say "No login link. Check Wi-Fi and tap Start again." \
            "Kein Anmelde-Link. WLAN prüfen, dann erneut Start."
        return 1
    fi
    echo "$_url" >"$LOGIN_URL_FILE"
    say "Log in on your phone or PC:" "Melde dich am Handy oder PC an:"
    echo "$_url"
    say "The link is also in kindle-tailscale/login-url.txt" \
        "Der Link steht auch in kindle-tailscale/login-url.txt"
    say "The app Tailscale updates by itself after the login." "Die App Tailscale aktualisiert sich nach der Anmeldung von selbst."
    return 0
}

# ---------------------------------------------------------------- actions

do_start() {
    require_runtime || return 1
    check_settings
    say "Starting Tailscale ..." "Starte Tailscale ..."
    start_daemon || return 1
    wait_backend 15 || {
        say "tailscaled does not answer." "tailscaled antwortet nicht."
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
        do_status
        return 0
    fi
    if [ "$(backend_state)" = NeedsLogin ]; then
        rm -f "$STATE_KEY_FILE"
        say "Auth key was not accepted." "Auth-Key wurde nicht angenommen."
        show_login_url
        return $?
    fi
    say "Not connected yet. Check Wi-Fi, then look at the status in the app." \
        "Noch nicht verbunden. WLAN prüfen, dann den Status in der App ansehen."
    return 1
}

do_stop() {
    say "Stopping Tailscale ..." "Stoppe Tailscale ..."
    # No "tailscale down": it would store "off" and stop the next start
    # from connecting on its own.
    kill_daemon
    [ -f "$TSD" ] && "$TSD" -cleanup >/dev/null 2>&1
    firewall_close
    rm -f "$RUN_DIR/mode" "$LOGIN_URL_FILE"
    say "Tailscale stopped." "Tailscale gestoppt."
}

do_status() {
    if ! daemon_pid >/dev/null; then
        say "Tailscale: stopped" "Tailscale: gestoppt"
        return 0
    fi
    _state=$(backend_state)
    _ip=$(ts ip -4 2>/dev/null | head -n 1)
    _mode=$(cat "$RUN_DIR/mode" 2>/dev/null)
    say "Tailscale: ${_state:-unknown}" "Tailscale: ${_state:-unbekannt}"
    [ -n "$_ip" ] && say "Address: $_ip" "Adresse: $_ip"
    say "Mode: $_mode   Proxy: $(get proxy)" "Modus: $_mode   Proxy: $(get proxy)"
    say "Version: $("$TS" version 2>/dev/null | head -n 1)" \
        "Version: $("$TS" version 2>/dev/null | head -n 1)"
    if [ "$_state" = Running ]; then
        rm -f "$LOGIN_URL_FILE" "$STATE_KEY_FILE"
    elif [ -f "$LOGIN_URL_FILE" ]; then
        say "Login link:" "Anmelde-Link:"
        cat "$LOGIN_URL_FILE"
    fi
    if [ -e "$UPSTART_JOB" ]; then
        say "Autostart: on" "Autostart: an"
    else
        say "Autostart: off" "Autostart: aus"
    fi
}

do_taildrop() {
    require_runtime || return 1
    if [ "$(backend_state)" != Running ]; then
        say "Tailscale is not connected. Connect first." \
            "Tailscale ist nicht verbunden. Erst verbinden."
        return 1
    fi
    _dir=$KT_ROOT$(get taildrop_dir)
    mkdir -p "$_dir"
    say "Receiving files ..." "Empfange Dateien ..."
    if run_limited 60 ts file get --conflict=rename "$_dir" </dev/null >/dev/null 2>&1; then
        rescan_library
        say "Files received. The library updates in a moment." \
            "Dateien empfangen. Die Bibliothek aktualisiert sich gleich."
    else
        say "No files waiting." "Keine Dateien vorhanden."
    fi
}

do_update() {
    _lock=$RUN_DIR/update.lock
    if ! mkdir "$_lock" 2>/dev/null; then
        say "An update is already running." "Ein Update läuft bereits."
        return 1
    fi
    trap 'rmdir "$_lock" 2>/dev/null' EXIT
    _was_running=0
    daemon_pid >/dev/null && _was_running=1

    _current=""
    binaries_ok && _current=$("$TS" version 2>/dev/null | head -n 1)
    _offline=$DATA_DIR/tailscale_$(pinned_version)_arm.tgz

    if [ -f "$_offline" ]; then
        say "Installing from USB file ..." "Installiere aus USB-Datei ..."
        install_from_tgz "$_offline" "$(pinned_sha256)" && rm -f "$_offline"
    else
        _latest=$(latest_version)
        if [ -z "$_latest" ]; then
            say "No connection to pkgs.tailscale.com. Check Wi-Fi." \
                "Keine Verbindung zu pkgs.tailscale.com. WLAN prüfen."
            return 1
        fi
        if [ "$_latest" = "$_current" ]; then
            say "Tailscale $_current is up to date." "Tailscale $_current ist aktuell."
            return 0
        fi
        if [ "$_latest" = "$(pinned_version)" ]; then
            download_and_install "$_latest" "$(pinned_sha256)"
        else
            download_and_install "$_latest" ""
        fi
    fi || return 1

    say "Installed: $("$TS" version 2>/dev/null | head -n 1)" \
        "Installiert: $("$TS" version 2>/dev/null | head -n 1)"
    if [ "$_was_running" = 1 ]; then
        do_start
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
        say "Autostart is already on." "Autostart ist schon an."
        return 0
    fi
    say "Writing /etc/upstart/kindle-tailscale.conf ..." \
        "Schreibe /etc/upstart/kindle-tailscale.conf ..."
    _text=$(autostart_job_text)
    trap 'mntroot_ro' EXIT
    mntroot_rw
    printf '%s\n' "$_text" >"$UPSTART_JOB" 2>/dev/null
    mntroot_ro
    trap - EXIT
    if [ "$(cat "$UPSTART_JOB" 2>/dev/null)" = "$_text" ]; then
        log "autostart on"
        say "Autostart is on. Tailscale starts after each restart." \
            "Autostart ist an. Tailscale startet nach jedem Neustart."
        say "Emergency stop: file NO_AUTOSTART in kindle-tailscale/" \
            "Notschalter: Datei NO_AUTOSTART in kindle-tailscale/"
        return 0
    fi
    remove_upstart_job
    say "Could not write the autostart job." "Autostart-Job ließ sich nicht schreiben."
    return 1
}

do_autostart_off() {
    if [ ! -e "$UPSTART_JOB" ]; then
        say "Autostart is already off." "Autostart ist schon aus."
        return 0
    fi
    if remove_upstart_job; then
        say "Autostart is off." "Autostart ist aus."
        return 0
    fi
    say "Could not remove the autostart job." "Autostart-Job ließ sich nicht entfernen."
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
        say "Could not install the app page." "App-Seite ließ sich nicht installieren."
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
        main|b-taildrop|b-update) _autotest=$KTS_AUTOTEST ;;
    esac
    printf 'var KTS_SESSION = {"port": %s, "token": "%s", "autotest": "%s"};\n' \
        "$_port" "$_token" "$_autotest" >"$APP_SESSION"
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

    sys setsid sh "$PKG_DIR/launch.sh" app-watch </dev/null >/dev/null 2>&1 &

    # Stay until the app is in front. The scriptlet launcher returns to the
    # home screen as soon as this script ends.
    _n=0
    while [ "$_n" -lt 15 ] && [ "$(active_app)" != "$WAF_ID" ]; do
        sleep 1
        _n=$((_n + 1))
    done
    return 0
}

# do_app_watch stops the app server when the app leaves the screen, and
# after APP_MAX_SECONDS at the latest.
do_app_watch() {
    _n=0
    while [ "$_n" -lt "${KTS_WATCH_WAIT:-20}" ] && [ "$(active_app)" != "$WAF_ID" ]; do
        sleep 1
        _n=$((_n + 1))
    done
    _t=0
    while [ "$_t" -lt "$APP_MAX_SECONDS" ] && [ "$(active_app)" = "$WAF_ID" ]; do
        sleep 2
        _t=$((_t + 2))
    done
    stop_app_server
    log "app: closed after ${_t}s"
}

do_quick() {
    set_setting quick_actions "$1" || return 1
    install_scriptlets
    rescan_library
    if [ "$1" = on ]; then
        say "Quick actions are in the library." "Quick Actions sind in der Bibliothek."
    else
        say "Quick actions are hidden." "Quick Actions sind ausgeblendet."
    fi
}

case "${1:-}" in
    app) do_app ;;
    app-watch) do_app_watch ;;
    quick-on) do_quick on ;;
    quick-off) do_quick off ;;
    start) do_start ;;
    stop) do_stop ;;
    status) do_status ;;
    taildrop) do_taildrop ;;
    update) do_update ;;
    autostart-on) do_autostart_on ;;
    autostart-off) do_autostart_off ;;
    autostart-run) do_autostart_run ;;
    *)
        echo "usage: launch.sh app|start|stop|status|taildrop|update|autostart-on|autostart-off|quick-on|quick-off"
        exit 2 ;;
esac
