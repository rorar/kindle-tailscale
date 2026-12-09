#!/bin/sh
# app/server.sh - answers one HTTP request from the Tailscale app.
#
# busybox tcpsvd runs this script once per connection, only on 127.0.0.1
# and only while the app is open (see do_app in launch.sh). The request
# arrives on stdin, the answer goes to stdout.
#
# Rules for every request:
#   - Host must be 127.0.0.1:<port of this session>
#   - no Origin header (web pages in the Kindle browser always send one)
#   - t=<token of this session>
#   - the action must be on the fixed list below
# There is no way to run any other command.

PKG_DIR=${PKG_DIR:?}
# shellcheck source=package/lib.sh
. "$PKG_DIR/lib.sh"

reply() {
    # reply STATUS JSON
    printf 'HTTP/1.0 %s\r\nContent-Type: application/json; charset=utf-8\r\nCache-Control: no-store\r\nContent-Length: %s\r\nConnection: close\r\n\r\n%s' \
        "$1" "$(printf '%s' "$2" | wc -c | tr -d ' ')" "$2"
    exit 0
}

fail() {
    reply "$1" "{\"ok\":false,\"error\":$(json_str "$2")}"
}

IFS= read -r REQUEST_LINE || exit 0
REQUEST_LINE=$(printf '%s' "$REQUEST_LINE" | tr -d '\r')
HOST=""
ORIGIN=""
while IFS= read -r _h; do
    _h=$(printf '%s' "$_h" | tr -d '\r')
    [ -z "$_h" ] && break
    case "$_h" in
        [Hh][Oo][Ss][Tt]:*) HOST=$(printf '%s' "${_h#*:}" | tr -d ' ') ;;
        [Oo][Rr][Ii][Gg][Ii][Nn]:*) ORIGIN=$(printf '%s' "${_h#*:}" | tr -d ' ') ;;
    esac
done

METHOD=${REQUEST_LINE%% *}
TARGET=${REQUEST_LINE#* }
TARGET=${TARGET%% *}
[ "$METHOD" = GET ] || fail "405 Method Not Allowed" "GET only"
[ "$HOST" = "127.0.0.1:${KTS_PORT:?}" ] || fail "403 Forbidden" "host"
[ -z "$ORIGIN" ] || fail "403 Forbidden" "origin"

PATH_PART=${TARGET%%\?*}
QUERY=""
case "$TARGET" in *\?*) QUERY=${TARGET#*\?} ;; esac

param() {
    printf '&%s' "$QUERY" | sed -n "s/.*&$1=\([A-Za-z0-9._,-]*\).*/\1/p" | head -n 1
}

[ -n "${KTS_TOKEN:-}" ] && [ "$(param t)" = "$KTS_TOKEN" ] || fail "403 Forbidden" "token"

ACTION=${PATH_PART#/api/}
[ "$ACTION" != "$PATH_PART" ] || fail "404 Not Found" "path"

JOB_PID_FILE=$RUN_DIR/job.pid
JOB_NAME_FILE=$RUN_DIR/job.name
JOB_OUT_FILE=$RUN_DIR/job.out

job_running() {
    _p=$(cat "$JOB_PID_FILE" 2>/dev/null)
    [ -n "$_p" ] && kill -0 "$_p" 2>/dev/null
}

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
    _bin=false
    _tsver=""
    if binaries_ok; then
        _bin=true
        _tsver=$("$TS" version 2>/dev/null | head -n 1)
    fi
    _kernel=false
    kernel_ok && _kernel=true
    _auto=false
    [ -e "$UPSTART_JOB" ] && _auto=true
    _url=""
    [ "$_state" != Running ] && _url=$(head -n 1 "$LOGIN_URL_FILE" 2>/dev/null)
    _job=""
    _job_running=false
    if job_running; then
        _job_running=true
        _job=$(cat "$JOB_NAME_FILE" 2>/dev/null)
    elif [ -f "$JOB_NAME_FILE" ]; then
        _job=$(cat "$JOB_NAME_FILE" 2>/dev/null)
    fi
    _out=$(tail -n 4 "$JOB_OUT_FILE" 2>/dev/null)
    _pkgver=$(sed -n 's/.*"version": *\[\([0-9]*\), *\([0-9]*\), *\([0-9]*\)\].*/\1.\2.\3/p' "$PKG_DIR/manifest.json")
    printf '{"ok":true,"package":%s,"kernel_ok":%s,"binaries":%s,"running":%s,"state":%s,"ip":%s,"hostname":%s,"mode":%s,"mode_setting":%s,"proxy":%s,"ts_version":%s,"autostart":%s,"quick_actions":%s,"ssh":%s,"lang":%s,"lang_setting":%s,"system_lang":%s,"auto_update":%s,"onboarding":%s,"tagged":%s,"key_expiry":%s,"expiry_note":%s,"koreader":%s,"koreader_restorable":%s,"koreader_running":%s,"update_note":%s,"login_url":%s,"job":%s,"job_running":%s,"job_output":%s}' \
        "$(json_str "$_pkgver")" "$_kernel" "$_bin" "$_running" "$(json_str "$_state")" \
        "$(json_str "$_ip")" "$(json_str "$(get hostname)")" \
        "$(json_str "$([ "$_running" = true ] && current_mode)")" "$(json_str "$(get mode)")" "$(json_str "$(get proxy)")" \
        "$(json_str "$_tsver")" "$_auto" \
        "$(json_str "$(quick_selected | tr '\n' ',' | sed 's/,$//')")" \
        "$([ "$(get ssh)" = on ] && echo true || echo false)" \
        "$(json_str "$(lang)")" "$(json_str "$(get lang)")" "$(json_str "$(system_lang)")" "$(json_str "$(get auto_update)")" "$(json_str "$(get onboarding)")" \
        "$([ "$_running" = true ] && self_tagged && echo true || echo false)" \
        "$(json_str "$([ "$_running" = true ] && key_expiry)")" "$(json_str "$(get expiry_note)")" \
        "$(json_str "$(koreader_proxy_state)")" "$([ -f "$KO_PREV" ] && echo true || echo false)" \
        "$(koreader_running && echo true || echo false)" \
        "$(json_str "$(tail -n 1 "$UPDATE_LOG" 2>/dev/null)")" "$(json_str "$_url")" \
        "$(json_str "$_job")" "$_job_running" "$(json_str "$_out")"
}

start_job() {
    # start_job ACTION [ARG]; ARG is validated by the caller.
    if job_running; then
        fail "409 Conflict" "busy"
    fi
    echo "$1" >"$JOB_NAME_FILE"
    : >"$JOB_OUT_FILE"
    if command -v setsid >/dev/null 2>&1; then
        setsid sh "$PKG_DIR/launch.sh" "$1" ${2:+"$2"} </dev/null >"$JOB_OUT_FILE" 2>&1 &
    else
        sh "$PKG_DIR/launch.sh" "$1" ${2:+"$2"} </dev/null >"$JOB_OUT_FILE" 2>&1 &
    fi
    echo $! >"$JOB_PID_FILE"
    log "app: job $1"
    reply "202 Accepted" "{\"ok\":true,\"job\":$(json_str "$1")}"
}

case "$ACTION" in
    status)
        reply "200 OK" "$(status_json)" ;;
    start|stop|taildrop|update|autostart-on|autostart-off|koreader-proxy-on|koreader-proxy-off|logout)
        start_job "$ACTION" ;;
    cancel)
        # Only waiting for Taildrop files can be cancelled. Other jobs change
        # files and must finish.
        if job_running && [ "$(cat "$JOB_NAME_FILE" 2>/dev/null)" = taildrop ]; then
            touch "$RUN_DIR/taildrop.cancel"
            _get=$(cat "$RUN_DIR/taildrop.pid" 2>/dev/null)
            [ -n "$_get" ] && kill "$_get" 2>/dev/null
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
        # The URL comes hex-encoded, so the query needs no escaping.
        _hex=$(param u)
        case "$_hex" in ""|*[!0-9a-f]*) fail "400 Bad Request" "url" ;; esac
        _url=$(hex_decode "$_hex")
        valid_probe_url "$_url" || fail "400 Bad Request" "url"
        _code=$(probe "$_url")
        reply "200 OK" "{\"ok\":true,\"url\":$(json_str "$_url"),\"code\":$(json_str "$_code")}" ;;
    done)
        set_setting onboarding "done" || fail "400 Bad Request" "value"
        reply "200 OK" "$(status_json)" ;;
    quick)
        _v=$(param v)
        set_setting quick_actions "$_v" || fail "400 Bad Request" "value"
        install_scriptlets
        rescan_library
        reply "200 OK" "$(status_json)" ;;
    set)
        _k=$(param k)
        _v=$(param v)
        case "$_k" in lang|ssh|auto_update|hostname|expiry_note|mode) ;; *) fail "400 Bad Request" "key" ;; esac
        set_setting "$_k" "$_v" || fail "400 Bad Request" "value"
        reply "200 OK" "$(status_json)" ;;
    *)
        fail "404 Not Found" "action" ;;
esac
