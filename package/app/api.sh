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
    if daemon_pid >/dev/null; then
        _running=true
        _state=$(backend_state)
        [ -n "$_state" ] || _state=Starting
        _ip=$(ts ip -4 2>/dev/null | head -n 1)
    fi
    _tsver=""
    binaries_ok && _tsver=$("$TS" version 2>/dev/null | head -n 1)
    _url=""
    [ "$_state" != Running ] && _url=$(head -n 1 "$LOGIN_URL_FILE" 2>/dev/null)
    printf '{"ok":true,%s,"kernel_ok":%s,"binaries":%s,"running":%s,"state":%s,"ip":%s,"hostname":%s,"mode":%s,"mode_setting":%s,"tun_reason":%s,"proxy":%s,"ts_version":%s,"autostart":%s,"quick_actions":%s,"ssh":%s,"auto_update":%s,"onboarding":%s,"tagged":%s,"key_expiry":%s,"expiry_note":%s,"taildrop_dir":%s,"taildrop_note":%s,"koreader":%s,"koreader_restorable":%s,"koreader_running":%s,"update_note":%s,"login_url":%s,%s}' \
        "$(kit_status_fields)" "$(json_bool kernel_ok)" "$(json_bool binaries_ok)" "$_running" \
        "$(json_str "$_state")" "$(json_str "$_ip")" "$(json_str "$(get hostname)")" \
        "$(json_str "$([ "$_running" = true ] && current_mode)")" "$(json_str "$(get mode)")" "$(json_str "$(tun_reason)")" "$(json_str "$(get proxy)")" \
        "$(json_str "$_tsver")" "$(json_bool ak_autostart_enabled)" \
        "$(json_str "$(ak_quick_selected | tr '\n' ',' | sed 's/,$//')")" \
        "$([ "$(get ssh)" = on ] && echo true || echo false)" \
        "$(json_str "$(get auto_update)")" "$(json_str "$(get onboarding)")" \
        "$([ "$_running" = true ] && self_tagged && echo true || echo false)" \
        "$(json_str "$([ "$_running" = true ] && key_expiry)")" "$(json_str "$(get expiry_note)")" \
        "$(json_str "$(get taildrop_dir)")" "$(json_str "$(get taildrop_note)")" \
        "$(json_str "$(koreader_proxy_state)")" "$([ -f "$KO_PREV" ] && echo true || echo false)" \
        "$(json_bool koreader_running)" \
        "$(json_str "$(tail -n 1 "$UPDATE_LOG" 2>/dev/null)")" "$(json_str "$_url")" \
        "$(job_fields)"
}

# set_taildrop_dir stores the Taildrop folder from the hex parameter v. The
# folder may not exist yet (Taildrop creates it), but it must not be a file.
set_taildrop_dir() {
    _dir=$(param_hex v) || fail "400 Bad Request" "value"
    _dir=${_dir%/}
    valid_taildrop_dir "$_dir" || fail "400 Bad Request" "value"
    [ -e "$KT_ROOT$_dir" ] && [ ! -d "$KT_ROOT$_dir" ] && fail "400 Bad Request" "notdir"
    set_setting taildrop_dir "$_dir" || fail "400 Bad Request" "value"
    # A chosen folder answers the note about the folder of old installs.
    set_setting taildrop_note "done"
}

app_route() {
    case "$1" in
        status)
            reply "200 OK" "$(status_json)" ;;
        start|stop|taildrop|update|autostart-on|autostart-off|koreader-proxy-on|koreader-proxy-off|logout|report|kmod-fetch)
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
        rollback)
            _v=$(param v)
            valid_version "$_v" || fail "400 Bad Request" "version"
            start_job rollback "$_v" ;;
        versions)
            _kept=$(kept_versions | awk '{printf "%s\"%s\"", (NR > 1 ? "," : ""), $0}')
            _remote=$(run_limited 20 remote_versions 2>/dev/null | awk '{printf "%s\"%s\"", (NR > 1 ? "," : ""), $0}')
            _latest=$(run_limited 20 latest_version 2>/dev/null)
            reply "200 OK" "{\"ok\":true,\"current\":$(json_str "$(current_version)"),\"latest\":$(json_str "$_latest"),\"kept\":[$_kept],\"remote\":[$_remote],\"auto_update\":$(json_str "$(get auto_update)"),\"log\":$(json_str "$(tail -n 5 "$UPDATE_LOG" 2>/dev/null)")}" ;;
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
                set_from_query lang ssh auto_update hostname expiry_note mode taildrop_note
            fi
            reply "200 OK" "$(status_json)" ;;
    esac
}
