#!/bin/sh
# app/shortlink-http.sh - answers one request to the short login link.
#
# busybox tcpsvd runs this script once per connection, on the Wi-Fi address
# of the Kindle only, while the controller (launch.sh shortlink-serve) runs.
# The request arrives on stdin, the answer goes to stdout. busybox tcpsvd
# sets TCPREMOTEADDR (address:port of the caller).
#
# Rules for every request:
#   - the link is ready, its controller runs and it has not expired
#   - the caller is in the Kindle's own subnet (the firewall rule says the
#     same; on a Kindle without netfilter only this check does)
#   - GET /tslogin (SL_PATH, any case, with or without a "/"), once: the
#     first request gets "302 Found" to the login link, which must still be
#     a link to the login server (valid_login_url); then the link is closed
#   - every other path gets "404 Not Found" and changes nothing
# No request reaches a shell command with its own text: the path is only
# compared with SL_PATH.

PKG_DIR=${PKG_DIR:?}
# shellcheck source=package/lib.sh
. "$PKG_DIR/lib.sh"

# page STATUS TITLE TEXT [LOCATION]: a small HTML answer in English (the
# browser is not the Kindle; the Kindle's language is not known there).
page() {
    _pb="<!DOCTYPE html><html><head><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width\"><title>$2</title></head><body style=\"font-family:sans-serif;max-width:32em;margin:2em auto;padding:0 1em\"><h1>$2</h1><p>$3</p></body></html>"
    printf 'HTTP/1.0 %s\r\n' "$1"
    [ -z "${4:-}" ] || printf 'Location: %s\r\n' "$4"
    printf 'Content-Type: text/html; charset=utf-8\r\nCache-Control: no-store\r\nReferrer-Policy: no-referrer\r\nX-Content-Type-Options: nosniff\r\nContent-Length: %s\r\nConnection: close\r\n\r\n%s' \
        "$(printf '%s' "$_pb" | wc -c | tr -d ' ')" "$_pb"
    exit 0
}

gone() { page "410 Gone" "Link not valid" "This short link is closed. Make a new one in the app Tailscale on the Kindle."; }

# A caller that sends nothing does not keep this process: 10 s per line
# (busybox ash and bash know read -t).
# shellcheck disable=SC3045
IFS= read -t 10 -r REQ || exit 0
REQ=$(printf '%s' "$REQ" | tr -d '\r')
_n=0
# shellcheck disable=SC3045
while IFS= read -t 10 -r _h; do
    _h=$(printf '%s' "$_h" | tr -d '\r')
    [ -z "$_h" ] && break
    _n=$((_n + 1))
    [ "$_n" -lt 60 ] || break
done

# The caller's address (busybox: TCPREMOTEADDR=ip:port; other tcpsvd:
# TCPREMOTEIP).
FROM=${TCPREMOTEIP:-${TCPREMOTEADDR%:*}}

shortlink_reap
if [ "$(sl_get state)" != ready ] || ! sl_alive; then gone; fi
[ "$(date +%s)" -lt "$(sl_get expires)" ] || gone
ip_in_net "$FROM" "$(sl_get net)" "$(sl_get prefix)" ||
    page "403 Forbidden" "Not allowed" "The short link works only in the Wi-Fi of the Kindle."

METHOD=${REQ%% *}
TARGET=${REQ#* }
TARGET=${TARGET%% *}
[ "$METHOD" = GET ] || page "405 Method Not Allowed" "Not allowed" "Open the link in a browser."
TARGET=${TARGET%%\?*}
TARGET=${TARGET#/}
TARGET=${TARGET%/}
[ "$(printf '%s' "$TARGET" | tr '[:upper:]' '[:lower:]')" = "$SL_PATH" ] ||
    page "404 Not Found" "Not found" "Check the address on the Kindle and type it again."

if mv "$SL_DIR/ticket" "$SL_DIR/ticket.$$" 2>/dev/null; then
    # This request won the link: nobody else gets it.
    rm -f "$SL_DIR/ticket.$$"
    echo used >"$SL_DIR/state"
    URL=$(sl_get url)
    if [ "$URL" != "$(head -n 1 "$LOGIN_URL_FILE" 2>/dev/null)" ] || ! valid_login_url "$URL"; then
        echo login >"$SL_DIR/close"
        gone
    fi
    # Before the link leaves the Kindle: from now on the login waits for
    # the user's confirmation on the Kindle.
    login_confirm_start
    : >"$SL_DIR/used"
    echo used >"$SL_DIR/close"
    log "shortlink: used from $FROM"
    _host=$(login_host_of "$URL")
    page "302 Found" "Log in to Tailscale" "Continue to the login at <a href=\"$URL\">$_host</a>." "$URL"
fi
gone
