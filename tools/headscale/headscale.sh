#!/usr/bin/env bash
# tools/headscale/headscale.sh - a throwaway Headscale (Tailscale control
# server) on 127.0.0.1 for emulated Kindles: a real "Running" state, login
# tests, screenshots and animations, without a Tailscale account.
#
#   headscale.sh up                start Headscale (pinned image), user "demo"
#   headscale.sh status            container, health, users, nodes
#   headscale.sh user [NAME]       create a user (default $HS_USER)
#   headscale.sh key [USER]        print a new pre-auth key (single use, 1 h)
#   headscale.sh approve URL|ID [USER]   register an interactive login
#   headscale.sh nodes             list the nodes
#   headscale.sh delete-node ID    remove a node (it must log in again)
#   headscale.sh tunnel SSH_PORT   make Headscale reachable in an emulated
#                                  Kindle (SSH port of its vm.sh) at
#                                  http://127.0.0.1:$HS_PORT
#   headscale.sh untunnel SSH_PORT end that tunnel
#   headscale.sh login-server      the --login-server URL for the guest
#   headscale.sh hs ARGS...        the headscale command in the container
#   headscale.sh down [--image]    end tunnels, remove container and data
#                                  (--image: the image too)
#
# Settings (environment):
#   KINDLE_EMU_CACHE  cache of the emulator (default ~/.cache/kindle-emu);
#                     the data folder is $KINDLE_EMU_CACHE/headscale/$HS_NAME,
#                     never in the repository
#   HS_NAME       container name (default kts-headscale); one per instance
#   HS_PORT       port on 127.0.0.1 of the host and in the guest (18080)
#   HS_USER       default user (demo)
#   HS_URL_STYLE  lookalike (default): login links read
#                 https://login.tailscale.com/register/<id>, like Tailscale's
#                 (README pictures); the link opens nothing, approve it with
#                 "approve".
#                 real: links read http://127.0.0.1:$HS_PORT/register/<id>.
#                 The app shows them too (it accepts the links of the
#                 --login-server in extra_up_args), and a browser on the host
#                 opens Headscale's register page with them (scenario
#                 ts_shortlink).
#   HS_BASE_DOMAIN  MagicDNS domain of the test tailnet (demo.example)
#
# Needs podman (rootless is enough), curl, ssh. See README.md here.

set -euo pipefail

# Pinned: version and digest of the multi-arch index on Docker Hub.
HS_VERSION=v0.29.8
HS_DIGEST=sha256:f549a444481d7ab0ad8b506a7ee43cadb00001a20fbaec34b56f8ccb136735e0
HS_IMAGE=docker.io/headscale/headscale:$HS_VERSION@$HS_DIGEST

KINDLE_EMU_CACHE=${KINDLE_EMU_CACHE:-$HOME/.cache/kindle-emu}
HS_NAME=${HS_NAME:-kts-headscale}
HS_PORT=${HS_PORT:-18080}
HS_USER=${HS_USER:-demo}
HS_URL_STYLE=${HS_URL_STYLE:-lookalike}
HS_BASE_DOMAIN=${HS_BASE_DOMAIN:-demo.example}
HS_DIR=$KINDLE_EMU_CACHE/headscale/$HS_NAME
EMU_KEY=$KINDLE_EMU_CACHE/eink-emulator/build/ssh/id_ed25519

die() { echo "headscale.sh: $*" >&2; exit 1; }
need() { command -v "$1" >/dev/null 2>&1 || die "needs $1"; }

case $HS_NAME in *[!A-Za-z0-9_.-]* | "") die "HS_NAME: letters, digits, . _ - only" ;; esac
case $HS_PORT in *[!0-9]* | "") die "HS_PORT must be a number" ;; esac

hs() { podman exec "$HS_NAME" headscale "$@"; }
running() { [ "$(podman inspect -f '{{.State.Running}}' "$HS_NAME" 2>/dev/null)" = true ]; }
healthy() { curl -fsS -m 3 "http://127.0.0.1:$HS_PORT/health" >/dev/null 2>&1; }

write_config() {
    local url
    case $HS_URL_STYLE in
        lookalike) url=https://login.tailscale.com ;;
        real) url=http://127.0.0.1:$HS_PORT ;;
        *) die "HS_URL_STYLE must be lookalike or real" ;;
    esac
    mkdir -p "$HS_DIR/config" "$HS_DIR/data"
    # server_url is only the base of the login links Headscale hands out;
    # clients reach Headscale through --login-server.
    cat >"$HS_DIR/config/config.yaml" <<EOF
server_url: $url
listen_addr: 0.0.0.0:8080
metrics_listen_addr: 127.0.0.1:9090
grpc_listen_addr: 127.0.0.1:50443
grpc_allow_insecure: false
noise:
  private_key_path: /var/lib/headscale/noise_private.key
prefixes:
  v4: 100.64.0.0/10
  v6: fd7a:115c:a1e0::/48
  allocation: sequential
derp:
  server:
    enabled: true
    region_id: 999
    region_code: hs
    region_name: Headscale (embedded, not in the map)
    verify_clients: true
    stun_listen_addr: 0.0.0.0:3478
    private_key_path: /var/lib/headscale/derp_server_private.key
    automatically_add_embedded_derp_region: false
  urls: []
  paths:
    - /etc/headscale/derp.yaml
  auto_update_enabled: false
  update_frequency: 24h
disable_check_updates: true
node:
  expiry: 0
database:
  type: sqlite
  sqlite:
    path: /var/lib/headscale/db.sqlite
    write_ahead_log: true
log:
  level: info
  format: text
policy:
  mode: file
  path: ""
dns:
  magic_dns: true
  base_domain: $HS_BASE_DOMAIN
  override_local_dns: false
  nameservers:
    global: []
  search_domains: []
unix_socket: /var/run/headscale/headscale.sock
unix_socket_permission: "0770"
logtail:
  enabled: false
taildrop:
  enabled: true
EOF
    # The DERP map has one region: the DERP server built into Headscale
    # (/derp on the same port), as 127.0.0.1:$HS_PORT, which is Headscale on
    # the host and, through the tunnel, in the guest. Tailscale speaks DERP
    # over TLS only; a tailscaled started with TS_DEBUG_USE_DERP_HTTP=1 uses
    # plain HTTP and then relays peer traffic through it (ping and HTTP
    # between two nodes in the guest). Without that variable the region is
    # unreachable, as before: nodes reach "Running" and see each other.
    cat >"$HS_DIR/config/derp.yaml" <<EOF
regions:
  900:
    regionid: 900
    regioncode: demo
    regionname: Demo (Headscale on 127.0.0.1)
    nodes:
      - name: 900a
        regionid: 900
        hostname: 127.0.0.1
        ipv4: 127.0.0.1
        ipv6: none
        stunport: -1
        derpport: $HS_PORT
EOF
}

cmd_up() {
    need podman
    need curl
    if running; then
        healthy && { echo "headscale.sh: $HS_NAME runs already on 127.0.0.1:$HS_PORT"; return 0; }
        die "$HS_NAME runs but does not answer on 127.0.0.1:$HS_PORT"
    fi
    podman rm -f "$HS_NAME" >/dev/null 2>&1 || true
    write_config
    podman image exists "$HS_IMAGE" || podman pull -q "$HS_IMAGE" >/dev/null
    podman run -d --name "$HS_NAME" -p "127.0.0.1:$HS_PORT:8080" \
        -v "$HS_DIR/config:/etc/headscale:Z" -v "$HS_DIR/data:/var/lib/headscale:Z" \
        "$HS_IMAGE" serve >/dev/null
    local n=0
    until healthy; do
        n=$((n + 1))
        if [ "$n" -gt 30 ] || ! running; then
            podman logs "$HS_NAME" 2>&1 | tail -n 5 >&2
            die "Headscale did not start"
        fi
        sleep 1
    done
    cmd_user "$HS_USER" >/dev/null
    echo "headscale.sh: Headscale $HS_VERSION on 127.0.0.1:$HS_PORT ($HS_URL_STYLE links), user $HS_USER, data $HS_DIR"
}

user_id() {
    hs users list -o json | python3 -I -c 'import json, sys
for u in json.load(sys.stdin) or []:
    if u.get("name") == sys.argv[1]:
        print(u["id"])' "$1"
}

cmd_user() {
    local name=${1:-$HS_USER}
    [ -n "$(user_id "$name")" ] || hs users create "$name" >/dev/null
    echo "user $name: id $(user_id "$name")"
}

cmd_key() {
    local name=${1:-$HS_USER} id
    id=$(user_id "$name")
    [ -n "$id" ] || die "no user $name (headscale.sh user $name)"
    hs preauthkeys create --user "$id" --expiration 1h -o json | python3 -I -c 'import json, sys
print(json.load(sys.stdin)["key"])'
}

cmd_approve() {
    [ -n "${1:-}" ] || die "approve URL|ID [USER]"
    local id=${1##*/}
    case $id in *[!A-Za-z0-9_-]* | "") die "not a registration link or id: $1" ;; esac
    hs auth register --auth-id "$id" --user "${2:-$HS_USER}"
}

cmd_status() {
    if ! running; then
        echo "headscale.sh: $HS_NAME is not running (data: $HS_DIR)"
        return 1
    fi
    echo "container $HS_NAME, $HS_IMAGE"
    echo "health: $(curl -fsS -m 3 "http://127.0.0.1:$HS_PORT/health" 2>&1 || true)"
    echo "server_url: $(sed -n 's/^server_url: //p' "$HS_DIR/config/config.yaml")"
    hs users list
    hs nodes list
}

# SSH control sockets of the tunnels: a short runtime folder (a Unix socket
# path must stay below 108 bytes; the cache path can be long).
HS_RUN=${XDG_RUNTIME_DIR:-/tmp}/kts-hs-$(printf '%s' "$HS_DIR" | cksum | cut -d' ' -f1)
tunnel_sock() { echo "$HS_RUN/t$1"; }

# The guest network of tests/emulator/vm.sh is QEMU user mode with
# restrict=on: the guest reaches nothing on the host. A QEMU guestfwd would
# open a host port as an address in the guest's 10.0.2.0/24, but the
# firmware's wifid takes the address off wlan0 after boot (no network in
# range), so that address is not routable. The guest's SSH (the one port
# forward vm.sh makes) works all the time: a reverse SSH forward opens
# 127.0.0.1:$HS_PORT in the guest to Headscale on the host.
cmd_tunnel() {
    local port=${1:-} sock
    case $port in *[!0-9]* | "") die "tunnel SSH_PORT (the host port of the guest's SSH, VM_SSH_PORT)" ;; esac
    [ -f "$EMU_KEY" ] || die "no emulator SSH key $EMU_KEY"
    sock=$(tunnel_sock "$port")
    if ssh -S "$sock" -O check root@127.0.0.1 >/dev/null 2>&1; then
        echo "headscale.sh: tunnel to the guest on port $port exists"
        return 0
    fi
    mkdir -p "$HS_RUN"
    chmod 700 "$HS_RUN"
    rm -f "$sock"
    ssh -f -N -M -S "$sock" -o ExitOnForwardFailure=yes -o BatchMode=yes -o ConnectTimeout=10 \
        -o ServerAliveInterval=15 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
        -o LogLevel=ERROR -i "$EMU_KEY" -p "$port" \
        -R "127.0.0.1:$HS_PORT:127.0.0.1:$HS_PORT" root@127.0.0.1
    echo "headscale.sh: guest of port $port reaches Headscale at $(cmd_login_server)"
}

cmd_untunnel() {
    local sock
    sock=$(tunnel_sock "${1:-}")
    ssh -S "$sock" -O exit root@127.0.0.1 >/dev/null 2>&1 || true
    rm -f "$sock"
}

cmd_login_server() { echo "http://127.0.0.1:$HS_PORT"; }

cmd_down() {
    local s
    for s in "$HS_RUN"/t*; do
        [ -e "$s" ] || continue
        ssh -S "$s" -O exit root@127.0.0.1 >/dev/null 2>&1 || true
    done
    rm -rf "$HS_RUN"
    if command -v podman >/dev/null 2>&1; then
        podman rm -f "$HS_NAME" >/dev/null 2>&1 || true
        # Files of the container belong to sub-UIDs of rootless podman.
        [ ! -d "$HS_DIR" ] || podman unshare rm -rf "$HS_DIR"
        if [ "${1:-}" = --image ]; then
            podman rmi "$HS_IMAGE" >/dev/null 2>&1 || true
        fi
    fi
    rm -rf "$HS_DIR"
    rmdir "$KINDLE_EMU_CACHE/headscale" 2>/dev/null || true
    echo "headscale.sh: $HS_NAME removed$([ "${1:-}" = --image ] && echo ", image removed")"
}

usage() { sed -n '2,38p' "$0" | sed 's/^# \{0,1\}//'; }

case ${1:-} in
    up) cmd_up ;;
    down) cmd_down "${2:-}" ;;
    status) cmd_status ;;
    user) cmd_user "${2:-}" ;;
    key) cmd_key "${2:-}" ;;
    approve) cmd_approve "${2:-}" "${3:-}" ;;
    nodes) hs nodes list ;;
    delete-node) hs nodes delete -i "${2:?node id}" --force ;;
    tunnel) cmd_tunnel "${2:-}" ;;
    untunnel) cmd_untunnel "${2:-}" ;;
    login-server) cmd_login_server ;;
    hs) shift; hs "$@" ;;
    -h | --help | help) usage ;;
    *) usage >&2; exit 2 ;;
esac
