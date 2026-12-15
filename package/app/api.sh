#!/bin/sh
# shellcheck disable=SC2329 # app_route and its helpers are called by appkit/server.sh
# app/api.sh - the actions of the Tailscale app.
#
# appkit/server.sh (the kit's HTTP server, see do_app in launch.sh) sources
# this file for every request. The kit checks method, Host, Origin, token
# and the action name first; then app_route ACTION answers with reply or
# fail. An action that app_route does not know gets 404. Every parameter is
# checked here before use; no parameter reaches a shell command unchecked.

# shellcheck source=package/lib.sh
. "$PKG_DIR/lib.sh"

# status_json prints the state of Tailscale, the settings the app shows and
# the job that runs or ran last.
status_json() {
    _running=false
    _state=Stopped
    _ip=""
    _self=""
    _tagged=false
    _expiry=""
    # A short link whose controller was killed: listener and firewall rule
    # go now.
    shortlink_reap
    # While "launch.sh stop" ends tailscaled (and runs "tailscaled
    # -cleanup"), tailscaled answers nothing; that is not "Starting"
    # (finger test 2026-12-14: Disconnect showed "Starting" and the QR code
    # of the last login for a moment).
    if stopping_now; then
        _state=Stopping
    elif daemon_pid >/dev/null; then
        _running=true
        # One start of the tailscale program for all of its fields.
        _self=$(self_status)
        _state=$(state_of "$_self")
        # A login that waits for the user's confirmation stays disconnected.
        if [ "$_state" = Running ] && login_confirm_hold; then
            _self=$(self_status)
            _state=$(state_of "$_self")
        fi
        [ -n "$_state" ] || _state=Starting
        _ip=$(ip4_of "$_self")
        tagged_of "$_self" && _tagged=true
        _expiry=$(expiry_of "$_self")
    fi
    _bin=false
    _tsver=$(ts_version_cached) && _bin=true
    # The login link only while a login is needed; once connected, the
    # link of the last login is gone (an old QR code showed for a moment
    # when disconnecting).
    _url=""
    if [ "$_state" = NeedsLogin ]; then
        _url=$(head -n 1 "$LOGIN_URL_FILE" 2>/dev/null)
        valid_login_url "$_url" || _url=""
    elif [ "$_state" = Running ]; then
        rm -f "$LOGIN_URL_FILE"
    fi
    printf '{"ok":true,%s,"kernel_ok":%s,"kernel_level":%s,"kernel_usable":%s,"old_kernel":%s,"kernel":%s,"kernel_short":%s,"binaries":%s,"running":%s,"state":%s,"ip":%s,"hostname":%s,"mode":%s,"mode_setting":%s,"tun_reason":%s,"tun_module":%s,"tun_system":%s,"custom_ko":%s,"custom_vermagic":%s,"custom_same_kernel":%s,"proxy":%s,"ts_version":%s,"autostart":%s,"quick_actions":%s,"ssh":%s,"auto_update":%s,"onboarding":%s,"tagged":%s,"key_expiry":%s,"expiry_note":%s,"taildrop_dir":%s,"taildrop_note":%s,"koreader":%s,"koreader_restorable":%s,"koreader_running":%s,"update_note":%s,"login_url":%s,"login_host":%s,%s,"confirm":%s,"confirm_login":%s,"confirm_tailnet":%s,%s}' \
        "$(kit_status_fields)" "$(json_bool kernel_ok)" "$(json_str "$(kernel_level)")" "$(json_bool kernel_usable)" \
        "$(json_str "$(get old_kernel)")" "$(json_str "$(sys uname -r)")" "$(json_str "$(kernel_short)")" \
        "$_bin" "$_running" \
        "$(json_str "$_state")" "$(json_str "$_ip")" "$(json_str "$(get hostname)")" \
        "$(json_str "$([ "$_running" = true ] && current_mode)")" "$(json_str "$(get mode)")" "$(json_str "$(tun_reason)")" \
        "$(json_str "$(get tun_module)")" "$(json_str "$(system_tun)")" \
        "$(json_str "$(sed -n 's,.*/,,p' "$KMOD_CUSTOM_DIR/source" 2>/dev/null | head -n 1)")" \
        "$(json_str "$(head -n 1 "$KMOD_CUSTOM_DIR/vermagic" 2>/dev/null)")" \
        "$([ -f "$KMOD_CUSTOM_DIR/proc_version" ] && [ "$(cat "$KMOD_CUSTOM_DIR/proc_version")" = "$(cat "$KT_ROOT/proc/version" 2>/dev/null)" ] && echo true || echo false)" \
        "$(json_str "$(get proxy)")" \
        "$(json_str "$_tsver")" "$(json_bool ak_autostart_enabled)" \
        "$(json_str "$(ak_quick_selected | tr '\n' ',' | sed 's/,$//')")" \
        "$([ "$(get ssh)" = on ] && echo true || echo false)" \
        "$(json_str "$(get auto_update)")" "$(json_str "$(get onboarding)")" \
        "$_tagged" \
        "$(json_str "$_expiry")" "$(json_str "$(get expiry_note)")" \
        "$(json_str "$(get taildrop_dir)")" "$(json_str "$(get taildrop_note)")" \
        "$(json_str "$(koreader_proxy_state)")" "$([ -f "$KO_PREV" ] && echo true || echo false)" \
        "$(json_bool koreader_running)" \
        "$(json_str "$(tail -n 1 "$UPDATE_LOG" 2>/dev/null)")" "$(json_str "$_url")" \
        "$(json_str "$([ -n "$_url" ] && login_host_of "$_url")")" "$(shortlink_fields)" \
        "$(json_str "$(login_confirm_state)")" "$(json_str "$(login_confirm_field login)")" \
        "$(json_str "$(login_confirm_field tailnet)")" \
        "$(job_fields)"
}

# set_taildrop_dir stores the Taildrop folder from the hex parameter v. The
# folder may not exist yet (Taildrop creates it), but it must not be a file.
set_taildrop_dir() {
    _dir=$(param_hex v) || fail "400 Bad Request" "value"
    _dir=${_dir%/}
    valid_taildrop_text "$_dir" || fail "400 Bad Request" "value"
    [ -e "$KT_ROOT$_dir" ] && [ ! -d "$KT_ROOT$_dir" ] && fail "400 Bad Request" "notdir"
    taildrop_dir_inside "$_dir" || fail "400 Bad Request" "value"
    set_setting taildrop_dir "$_dir" || fail "400 Bad Request" "value"
    # A chosen folder answers the note about the folder of old installs.
    set_setting taildrop_note "done"
}

# reply_kofiles answers the tun modules (*.ko) in the folder p (hex) for
# the settings page: name, size, vermagic and whether each one fits this
# kernel (ko_fits), at most 20 files.
reply_kofiles() {
    _kd=$(param_hex p) || fail "400 Bad Request" "path"
    ak_resolve "$_kd" || fail "400 Bad Request" "path"
    _kl=""
    _kn=0
    for _kf in "$_ak_real"/*.ko "$_ak_real"/*.KO; do
        [ -f "$_kf" ] && [ ! -L "$_kf" ] || continue
        _kb=${_kf##*/}
        case "$_kb" in .*|*["$_ak_cc"]*) continue ;; esac
        _kn=$((_kn + 1))
        [ "$_kn" -le 20 ] || break
        _ks=$(wc -c <"$_kf" | tr -d ' ')
        _kfit=$(ko_fits "$_kf")
        _kv=""
        [ "$_kfit" = notelf ] || _kv=$(ko_vermagic "$_kf")
        _kl="$_kl,{\"name\":$(json_str "$_kb"),\"size\":$(json_num "$_ks"),\"vermagic\":$(json_str "$_kv"),\"fit\":$(json_str "$_kfit")}"
    done
    reply "200 OK" "{\"ok\":true,\"path\":$(json_str "$_ak_shown"),\"kernel_vermagic\":$(json_str "$(cat "$RUN_DIR/kernel.vermagic" 2>/dev/null)"),\"files\":[${_kl#,}]}"
}

# reply_kouse stores the tun.ko p (hex: a file below /mnt/us) as the
# user's own module (kmod_custom_store) and sets tun_module=custom.
reply_kouse() {
    _kp=$(param_hex p) || fail "400 Bad Request" "path"
    _kb=${_kp##*/}
    case "$_kb" in *.ko|*.KO) ;; *) fail "400 Bad Request" "path" ;; esac
    case "$_kb" in .*|*["$_ak_cc"]*) fail "400 Bad Request" "path" ;; esac
    ak_resolve "${_kp%/*}" || fail "400 Bad Request" "path"
    _kr=$(kmod_custom_store "$_ak_real/$_kb" "$_ak_shown/$_kb")
    [ "$_kr" = ok ] || fail "400 Bad Request" "$_kr"
    reply "200 OK" "$(status_json)"
}

app_route() {
    case "$1" in
        status)
            reply "200 OK" "$(status_json)" ;;
        update-*)
            # updates of the app itself (app kit 3, appkit/server.sh)
            reply_update "$1" ;;
        start|restart|stop|taildrop|update|autostart-on|autostart-off|koreader-proxy-on|koreader-proxy-off|logout|report|kmod-fetch)
            start_job "$1" ;;
        cancel)
            # Only waiting for Taildrop files can be cancelled. Other jobs
            # change files and must finish.
            if job_running && [ "$(cat "$JOB_NAME_FILE" 2>/dev/null)" = taildrop ]; then
                touch "$RUN_DIR/taildrop.cancel"
                _get=$(cat "$RUN_DIR/taildrop.pid" 2>/dev/null)
                case "$_get" in ""|*[!0-9]*) ;; *) kill "$_get" 2>/dev/null ;; esac
                sleep 1
            fi
            reply "200 OK" "$(status_json)" ;;
        shortlink)
            # "Short link" in the login: the controller makes it in the
            # background (launch.sh shortlink-serve); the answer comes when
            # the link is ready or could not be made (short.state error,
            # short.reason).
            shortlink_reap
            if sl_alive; then
                case "$(sl_get state)" in starting|ready) reply "200 OK" "$(status_json)" ;; esac
            fi
            [ "$(login_confirm_state)" = ask ] && fail "409 Conflict" "confirm"
            rm -rf "$SL_DIR"
            ak_spawn sh "$AK_LAUNCH" shortlink-serve app
            _sn=0
            while [ "$_sn" -lt 16 ]; do
                sys usleep 500000 2>/dev/null || sleep 1
                _sn=$((_sn + 1))
                case "$(sl_get state)" in ready|error) break ;; esac
            done
            reply "200 OK" "$(status_json)" ;;
        shortlink-close)
            shortlink_close closed
            reply "200 OK" "$(status_json)" ;;
        login-confirm)
            # The answer to "Is this your account?": yes connects, no signs out.
            _v=$(param v)
            case "$_v" in yes|no) ;; *) fail "400 Bad Request" "value" ;; esac
            start_job login-confirm "$_v" ;;
        rollback)
            _v=$(param v)
            valid_version "$_v" || fail "400 Bad Request" "version"
            start_job rollback "$_v" ;;
        versions)
            _kept=$(kept_versions | awk '{printf "%s\"%s\"", (NR > 1 ? "," : ""), $0}')
            _remote=$(run_limited 20 remote_versions 2>/dev/null | awk '{printf "%s\"%s\"", (NR > 1 ? "," : ""), $0}')
            _latest=$(run_limited 20 latest_version 2>/dev/null)
            reply "200 OK" "{\"ok\":true,\"programs\":$(json_str "$(programs_state)"),\"current\":$(json_str "$(current_version)"),\"latest\":$(json_str "$_latest"),\"kept\":[$_kept],\"remote\":[$_remote],\"auto_update\":$(json_str "$(get auto_update)"),\"log\":$(json_str "$(tail -n 5 "$UPDATE_LOG" 2>/dev/null)")}" ;;
        catalogs)
            _list=""
            if koreader_installed; then
                _list=$(ko_lua catalogs 2>/dev/null | while IFS= read -r _u; do
                    valid_probe_url "$_u" && printf ',%s' "$(json_str "$_u")"
                done)
            fi
            reply "200 OK" "{\"ok\":true,\"catalogs\":[${_list#,}]}" ;;
        probe)
            # The URL comes hex-encoded (AK.hex), so the query needs no escaping.
            _url=$(param_hex u) || fail "400 Bad Request" "url"
            valid_probe_url "$_url" || fail "400 Bad Request" "url"
            _code=$(probe "$_url")
            reply "200 OK" "{\"ok\":true,\"url\":$(json_str "$_url"),\"code\":$(json_str "$_code")}" ;;
        dirs)
            # subfolders for the folder picker (AK.folderPicker)
            reply_dirs ;;
        mkdir)
            # "New folder" in the folder picker
            reply_mkdir ;;
        rename)
            # "Rename" in the folder picker
            reply_rename ;;
        kofiles)
            reply_kofiles ;;
        kouse)
            reply_kouse ;;
        hints-reset)
            # "Show hints again" in the settings
            hints_reset || fail "500 Internal Server Error" "failed"
            reply "200 OK" "$(status_json)" ;;
        done)
            set_setting onboarding "done" || fail "400 Bad Request" "value"
            reply "200 OK" "$(status_json)" ;;
        quick)
            _v=$(param v)
            set_setting quick_actions "$_v" || fail "400 Bad Request" "value"
            install_scriptlets kts- "$(ak_quick_selected)"
            rescan_library
            reply "200 OK" "$(status_json)" ;;
        set)
            if [ "$(param k)" = taildrop_dir ]; then
                set_taildrop_dir
            else
                set_from_query lang ssh auto_update hostname expiry_note mode taildrop_note tun_module old_kernel
            fi
            reply "200 OK" "$(status_json)" ;;
    esac
}
