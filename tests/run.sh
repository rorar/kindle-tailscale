#!/bin/sh
# shellcheck disable=SC2016,SC2034 # check strings are evaluated later, by check
# tests/run.sh - tests for kindle-tailscale.
#
# Runs with any POSIX sh: "sh tests/run.sh". It also runs on a Kindle with
# busybox ash. Every test uses its own KT_ROOT, a temporary folder that
# stands in for the Kindle file system. Stub programs replace tailscale,
# tailscaled and the Kindle tools, so no test touches the real system.

HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$HERE/.." && pwd)
PASS=0
FAIL=0
TMP_BASE=${TMPDIR:-/tmp}/kts-test.$$

ok() { PASS=$((PASS + 1)); echo "ok   - $1"; }
not_ok() { FAIL=$((FAIL + 1)); echo "FAIL - $1"; }
check() { if eval "$2"; then ok "$1"; else not_ok "$1"; fi; }
# skip GROUP WHAT: a block of tests that cannot run here. tools/check-all.sh
# counts these lines; with --strict each one fails the check.
SKIP=0
skip() { SKIP=$((SKIP + 1)); echo "skip - $1: needs $2"; }

# setup builds a fresh fake Kindle and exports the stub environment.
setup() {
    R=$TMP_BASE/$1
    rm -rf "$R"
    mkdir -p "$R/pkg" "$R/stubs" "$R/stubstate" "$R/mnt/us/documents" \
        "$R/var/local" "$R/tmp" "$R/etc/upstart" "$R/var/run"
    cp -R "$REPO/package/." "$R/pkg/"
    # App updates (app kit 3): no check in the background unless a part
    # asks for it, and never a source on the network.
    sed -i 's/^update_auto=check$/update_auto=off/' "$R/pkg/settings.default"
    sed -i 's/ update_auto=check / update_auto=off /' "$R/pkg/appkit/update.sh" 2>/dev/null
    sed -i "s|^AK_UPDATE_URL=.*|AK_UPDATE_URL=file://$R/repo/manifest.v2.json|" "$R/pkg/lib.sh"
    export KT_ROOT="$R" PKG_DIR="$R/pkg" STUB="$R/stubstate" KT_STUBS="$R/stubs" AK_STOP_WAIT=1
    export STUB_KERNEL=4.1.15-lab126
    PATH="$R/stubs:$ORIG_PATH"
    export PATH

    # Kindle tools: record calls, change nothing.
    for t in modprobe mknod iptables pidof lipc-set-prop mntroot sqlite3 tcpsvd ps insmod; do
        printf '#!/bin/sh\necho "%s $*" >>"$STUB/calls"\nexit 1\n' "$t" >"$R/stubs/$t"
    done
    printf '#!/bin/sh\necho "mntroot $*" >>"$STUB/calls"\nexit 0\n' >"$R/stubs/mntroot"
    printf '#!/bin/sh\necho "lipc-set-prop $*" >>"$STUB/calls"\nexit 0\n' >"$R/stubs/lipc-set-prop"
    printf '#!/bin/sh\necho "sqlite3 $*" >>"$STUB/calls"\nexit 0\n' >"$R/stubs/sqlite3"
    printf '#!/bin/sh\necho "tcpsvd $*" >>"$STUB/calls"\nexec sleep 30\n' >"$R/stubs/tcpsvd"
    printf '#!/bin/sh\nshift 0; exec "$@"\n' >"$R/stubs/setsid"
    printf '#!/bin/sh\ncat "$STUB/active_app" 2>/dev/null\n' >"$R/stubs/lipc-get-prop"
    printf '#!/bin/sh\n[ "$1" = -r ] && echo "$STUB_KERNEL" || echo Linux\n' >"$R/stubs/uname"
    printf '#!/bin/sh\necho "Filesystem 1K-blocks Used Available Use%% Mounted"\necho "fsp 6000000 100 ${STUB_FREE_KB:-5000000} 1%% /mnt/us"\n' >"$R/stubs/df"
    # Network: fail unless a fixture exists.
    cat >"$R/stubs/curl" <<'EOF'
#!/bin/sh
out=""; url=""
while [ $# -gt 0 ]; do
    case "$1" in -o) out=$2; shift ;; -*) ;; *) url=$1 ;; esac
    shift
done
echo "curl $url" >>"$STUB/calls"
f="$STUB/net/$(echo "$url" | sed 's|.*/||')"
[ -f "$f" ] || exit 22
cp "$f" "$out"
EOF
    chmod 755 "$R/stubs/"*
}

# make_ts_stubs DIR VERSION writes fake tailscale and tailscaled to DIR.
make_ts_stubs() {
    mkdir -p "$1"
    cat >"$1/tailscale" <<EOF
#!/bin/sh
case "\$1" in --socket=*) shift ;; esac
# Every start is counted: the app's status must not start it often.
[ -n "\${STUB:-}" ] && [ -d "\$STUB" ] && echo "\$*" >>"\$STUB/runs"
case "\$1" in
    version) echo "$2"; echo "  tailscale commit: test" ;;
    status)
        [ -f "\$STUB/daemon" ] || exit 1
        [ -f "\$STUB/status_fails" ] && exit 1
        # The layout of tailscale 1.106 (status --json --peers=false).
        tags=""
        [ -f "\$STUB/tagged" ] && tags='    "Tags": [
      "tag:kindle"
    ],'
        exp=""
        [ -f "\$STUB/expiry" ] && exp='    "KeyExpiry": "2027-06-01T10:00:00Z",'
        cat <<EOJ
{
  "Version": "1.106.4",
  "BackendState": "\$(cat "\$STUB/state" 2>/dev/null || echo NeedsLogin)",
  "TailscaleIPs": [
    "fd7a:115c:a1e0::1",
    "100.64.0.1"
  ],
  "Self": {
    "TailscaleIPs": [
      "100.64.0.1",
      "fd7a:115c:a1e0::1"
    ],
    "Addrs": [
      "10.0.0.5:41641"
    ],
\$tags
\$exp
    "UserID": 7,
    "Online": true
  },
  "MagicDNSSuffix": "demo.example",
  "CurrentTailnet": {
    "Name": "demo.example",
    "MagicDNSSuffix": "demo.example",
    "MagicDNSEnabled": true
  },
  "User": {
    "3": {
      "ID": 3,
      "LoginName": "other@demo.example"
    },
    "7": {
      "ID": 7,
      "LoginName": "demo@demo.example",
      "DisplayName": "Demo"
    }
  }
}
EOJ
        ;;
    ip) echo 100.64.0.1 ;;
    logout) echo NeedsLogin >"\$STUB/state"; echo logout >>"\$STUB/calls" ;;
    set) shift; echo "set \$*" >>"\$STUB/calls" ;;
    down) echo Stopped >"\$STUB/state"; echo down >>"\$STUB/calls" ;;
    up)
        shift
        echo "\$*" >"\$STUB/up_args"
        case "\$*" in *--auth-key=file:*)
            all="\$*"; k=\${all##*--auth-key=file:}; k=\${k%% *}
            cat "\$k" >"\$STUB/key_seen" ;;
        esac
        if [ -f "\$STUB/up_prints_url" ]; then
            echo "To authenticate, visit:"
            if [ -f "\$STUB/up_url" ]; then echo "	\$(cat "\$STUB/up_url")"; else echo "	https://login.tailscale.com/a/0123456789abcdef"; fi
            sleep 30
            exit 1
        fi
        [ -f "\$STUB/up_fails" ] && exit 1
        echo Running >"\$STUB/state" ;;
    file) shift; echo "file \$*" >>"\$STUB/calls"; [ -f "\$STUB/taildrop_slow" ] && sleep 30
        # The target is the last argument, one word also with spaces.
        for a in "\$@"; do d=\$a; done
        printf '%s' "\$d" >"\$STUB/file_dir"
        [ -f "\$STUB/taildrop_deliver" ] && [ -d "\$d" ] && printf book >"\$d/Buch 1.epub"
        [ ! -f "\$STUB/taildrop_none" ] ;;
esac
EOF
    if [ "${3:-}" = broken ]; then
        printf '#!/bin/sh\ncase "$1" in --version) echo "%s"; exit 0 ;; esac\nexit 1\n' "$2" >"$1/tailscaled"
        chmod 755 "$1/tailscale" "$1/tailscaled"
        return
    fi
    cat >"$1/tailscaled" <<'EOF'
#!/bin/sh
case "$1" in -cleanup) exit 0 ;; --version) echo test; exit 0 ;; esac
echo "$*" >"$STUB/daemon_args"
touch "$STUB/daemon"
trap 'rm -f "$STUB/daemon"; exit 0' TERM INT
# Ends by itself when the test folder is gone.
while [ -d "$STUB" ]; do sleep 1; done
EOF
    chmod 755 "$1/tailscale" "$1/tailscaled"
}

# make_tgz VERSION [broken] writes a Tailscale-like archive and prints its path.
make_tgz() {
    _d=$TMP_BASE/tgz-$1${2:+-$2}
    rm -rf "$_d"
    make_ts_stubs "$_d/tailscale_$1_arm" "$1" "${2:-}"
    tar -czf "$_d.tgz" -C "$_d" "tailscale_$1_arm"
    echo "$_d.tgz"
}

sha() { sha256sum "$1" 2>/dev/null | awk '{print $1}' || busybox sha256sum "$1" | awk '{print $1}'; }

# shellcheck source=/dev/null
lib() { ( . "$PKG_DIR/lib.sh"; "$@" ); }

# leftover_pids prints the processes whose command line contains TMP_BASE
# (stub tailscaled, DNS keeper, launch.sh jobs). /proc works with every ps,
# also busybox on a Kindle.
leftover_pids() {
    for _d in /proc/[0-9]*; do
        _lp=${_d#/proc/}
        [ "$_lp" = "$$" ] && continue
        case "$(tr '\000' ' ' <"$_d/cmdline" 2>/dev/null)" in *"$TMP_BASE"*) echo "$_lp" ;; esac
    done
}

# kill_leftovers ends them and the background jobs of this shell.
kill_leftovers() {
    # shellcheck disable=SC2046
    kill $(jobs -p) 2>/dev/null
    for _try in 1 2 3 4 5; do
        _left=$(leftover_pids)
        [ -n "$_left" ] || return 0
        # shellcheck disable=SC2086
        if [ "$_try" -lt 5 ]; then kill $_left 2>/dev/null; sleep 1; else kill -9 $_left 2>/dev/null; fi
    done
}

# The suite cleans up on every exit, also after Ctrl-C or a failed check.
finish() {
    kill_leftovers
    chmod -R u+w "$TMP_BASE" 2>/dev/null
    rm -rf "$TMP_BASE"
}
trap finish EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

ORIG_PATH=$PATH
PIN=$(sed -n 's/^version=//p' "$REPO/package/tailscale.version")
mkdir -p "$TMP_BASE"

# ---------------------------------------------------------------- lib

setup lib
for k in 2.6.31 3.0.35-lab126 3.1.10; do
    STUB_KERNEL=$k; export STUB_KERNEL
    check "kernel $k is too old" "! lib kernel_ok"
done
for k in 3.2.0 4.1.15-lab126 5.10.0; do
    STUB_KERNEL=$k; export STUB_KERNEL
    check "kernel $k is new enough" "lib kernel_ok"
done
for k in 2.6.31:too_old 2.6.35-lab126:too_old 3.0.35-lab126:old 3.1.10:old 3.2.0:ok 4.1.15-lab126:ok; do
    STUB_KERNEL=${k%%:*}; export STUB_KERNEL
    check "kernel ${k%%:*} has the level ${k##*:}" '[ "$(lib kernel_level)" = "${k##*:}" ]'
done
STUB_KERNEL=3.0.35-lab126; export STUB_KERNEL
mkdir -p "$R/mnt/us/kindle-tailscale"
check "Linux 3.0 is usable only with old_kernel=allow" '! lib kernel_usable && echo old_kernel=allow >"$R/mnt/us/kindle-tailscale/settings.txt" && lib kernel_usable && ! lib valid_setting old_kernel yes && [ "$(lib default_of old_kernel)" = ask ]'
rm -f "$R/mnt/us/kindle-tailscale/settings.txt"
BB=""
for _b in "${BUSYBOX:-}" "$(command -v busybox 2>/dev/null)" /usr/lib/initcpio/busybox; do
    [ -n "$_b" ] && [ -x "$_b" ] && "$_b" sh -c 'exit 0' 2>/dev/null && { BB=$_b; break; }
done
check "the warning for Linux 3.0 has its version filled in${BB:+ (busybox ash)}" '[ "$(${BB:+"$BB"} sh -c ". \"\$PKG_DIR/lib.sh\"; msg old_kernel_experimental 3.0" 2>/dev/null)" = "Experimental: this Kindle has Linux 3.0. Tailscale is released for Linux 3.2 and newer only. It may run, but it is not tested." ]'
STUB_KERNEL=4.1.15-lab126

mkdir -p "$R/mnt/us/kindle-tailscale"
printf '\357\273\277# test\r\nhostname = reader-1 \r\nssh=on\r\nhostname=reader-2\r\n' >"$R/mnt/us/kindle-tailscale/settings.txt"
check "setting reads last value, strips CR, BOM and spaces" '[ "$(lib setting hostname x)" = reader-2 ]'
check "setting falls back to default" '[ "$(lib setting proxy 127.0.0.1:1055)" = 127.0.0.1:1055 ]'
check "get returns validated value" '[ "$(lib get ssh)" = on ]'
for bad in 'a;b' '-x' 'a b' ''; do
    check "hostname '$bad' is rejected" "! lib valid_setting hostname '$bad'"
done
check "extra_up_args with command substitution is rejected" "! lib valid_setting extra_up_args '\$(reboot)'"
check "extra_up_args with flags is accepted" "lib valid_setting extra_up_args '--accept-routes --exit-node=100.64.0.2'"
check "proxy outside localhost is rejected" "! lib valid_setting proxy 0.0.0.0:1055"
check "taildrop_dir outside /mnt/us is rejected" "! lib valid_setting taildrop_dir /etc"
check "taildrop_dir with .. is rejected" "! lib valid_setting taildrop_dir /mnt/us/../etc"
echo 'hostname=bad;name' >"$R/mnt/us/kindle-tailscale/settings.txt"
check "invalid hostname falls back to default" '[ "$(lib get hostname)" = kindle ]'
check "check_settings reports the invalid value" 'lib check_settings | grep -q hostname'

check "run_limited stops a slow command" '! lib run_limited 1 sleep 20'
check "run_limited passes the exit code" 'lib run_limited 5 true'

mkdir -p "$R/tmp/kindle-tailscale"
dd if=/dev/zero of="$R/tmp/kindle-tailscale/big.log" bs=1024 count=70 2>/dev/null
lib roll_log "$R/tmp/kindle-tailscale/big.log"
check "roll_log empties a log above 64 KB" '[ ! -s "$R/tmp/kindle-tailscale/big.log" ]'

# ---------------------------------------------------------------- install

setup install_offline_fail
sh "$PKG_DIR/install.sh" >"$R/out" 2>&1
check "install ends with 0 when the download fails" '[ $? -eq 0 ]'
check "install seeds settings.txt" '[ -f "$R/mnt/us/kindle-tailscale/settings.txt" ]'
check "install adds only the app entry by default" '[ "$(ls "$R/mnt/us/documents" | grep "^kts-.*\.sh$")" = kts-app.sh ]'
check "install registers the app page" 'grep -q "INTO handlerIds(handlerId) VALUES(.io.github.rorar.kindletailscale.)" "$STUB/calls" && [ -f "$R/var/local/mesquite/kindle-tailscale/index.html" ]'
check "install points to the versions in the app" 'grep -q "Versions" "$R/out"'

setup install_old_kernel
STUB_KERNEL=2.6.31; export STUB_KERNEL
sh "$PKG_DIR/install.sh" >"$R/out" 2>&1
check "install ends with 0 on an old kernel" '[ $? -eq 0 ]'
check "install explains the old kernel" 'grep -q "3.2" "$R/out"'
check "install does not download on an old kernel" '! grep -q curl "$STUB/calls" 2>/dev/null'
STUB_KERNEL=4.1.15-lab126; export STUB_KERNEL

# Linux 3.0 (Paperwhite 2 and 3, Kindle 7, Voyage, Oasis 1): experimental.
# The programs are installed with a warning; Tailscale starts only after
# the user allowed it once.
setup install_kernel_30
STUB_KERNEL=3.0.35-lab126; export STUB_KERNEL
make_ts_stubs "$R/mnt/us/extensions/tailscale/bin" "$PIN"
sh "$PKG_DIR/install.sh" >"$R/out" 2>&1
check "install on Linux 3.0 installs the programs and warns: experimental" '[ -x "$R/mnt/us/kindle-tailscale/bin/tailscaled" ] && grep -q "Experimental: this Kindle has Linux 3.0. Tailscale is released for Linux 3.2 and newer only" "$R/out" && grep -q "allow-old-kernel" "$R/out"'
sh "$PKG_DIR/launch.sh" start >"$R/out" 2>&1
check "start on Linux 3.0 refuses until the user allowed it" '! grep -q "Starting Tailscale" "$R/out" && grep -q "Experimental" "$R/out" && [ ! -e "$STUB/daemon" ]'
sh "$PKG_DIR/launch.sh" allow-old-kernel >"$R/out" 2>&1
check "launch.sh allow-old-kernel sets old_kernel=allow" 'grep -qx "old_kernel=allow" "$R/mnt/us/kindle-tailscale/settings.txt" && grep -q "Allowed" "$R/out"'
echo Running >"$STUB/state"
KTS_NO_AUTO_UPDATE=1 sh "$PKG_DIR/launch.sh" start >"$R/out" 2>&1
check "after that, start on Linux 3.0 runs Tailscale" 'grep -q "Starting Tailscale" "$R/out" && [ -e "$STUB/daemon" ] && grep -q "experimental, allowed by the user" "$R/tmp/kindle-tailscale/kindle-tailscale.log"'
sh "$PKG_DIR/launch.sh" stop >/dev/null 2>&1
STUB_KERNEL=2.6.31; export STUB_KERNEL
sh "$PKG_DIR/launch.sh" start >"$R/out" 2>&1
check "Linux 2.6 stays refused, also with old_kernel=allow" 'grep -q "needs at least 3.2" "$R/out" && [ ! -e "$STUB/daemon" ]'
check "allow-old-kernel on a supported kernel changes nothing" 'STUB_KERNEL=4.1.15-lab126 sh "$PKG_DIR/launch.sh" allow-old-kernel | grep -q "needs no permission"'
# 0.9.0 said "has Linux 3.2 or newer and needs no permission" on Linux 2.6.
lib set_setting old_kernel ask
sh "$PKG_DIR/launch.sh" allow-old-kernel >"$R/out" 2>&1
RC=$?
check "allow-old-kernel on Linux 2.6 refuses with the right reason (exit 1)" '[ "$RC" = 1 ] && grep -q "This Kindle has Linux 2.6. Tailscale needs Linux 3.2 or newer" "$R/out" && ! grep -q "needs no permission" "$R/out" && grep -qx "old_kernel=ask" "$R/mnt/us/kindle-tailscale/settings.txt"'
STUB_KERNEL=4.1.15-lab126; export STUB_KERNEL

setup install_adopt
make_ts_stubs "$R/mnt/us/extensions/tailscale/bin" "$PIN"
sh "$PKG_DIR/install.sh" >"$R/out" 2>&1
check "install adopts programs of the pinned version" '[ -x "$R/mnt/us/kindle-tailscale/bin/tailscaled" ]'
check "adopting needs no download" '! grep -q curl "$STUB/calls" 2>/dev/null'

setup install_tgz_good
TGZ=$(make_tgz "$PIN")
printf 'version=%s\nsha256_arm=%s\n' "$PIN" "$(sha "$TGZ")" >"$PKG_DIR/tailscale.version"
mkdir -p "$STUB/net"
cp "$TGZ" "$STUB/net/tailscale_${PIN}_arm.tgz"
sh "$PKG_DIR/install.sh" >"$R/out" 2>&1
check "install downloads and checks the pinned archive" '[ "$("$R/mnt/us/kindle-tailscale/bin/tailscale" version | head -n 1)" = "$PIN" ]'
check "download leaves no temporary files" '[ ! -e "$R/mnt/us/kindle-tailscale/.download.tgz" ] && [ ! -e "$R/mnt/us/kindle-tailscale/.staging" ]'

setup install_tgz_bad
TGZ=$(make_tgz "$PIN")
printf 'version=%s\nsha256_arm=%s\n' "$PIN" "0000000000000000000000000000000000000000000000000000000000000000" >"$PKG_DIR/tailscale.version"
mkdir -p "$R/mnt/us/kindle-tailscale"
cp "$TGZ" "$R/mnt/us/kindle-tailscale/tailscale_${PIN}_arm.tgz"
sh "$PKG_DIR/install.sh" >"$R/out" 2>&1
check "install ends with 0 on a wrong checksum" '[ $? -eq 0 ]'
check "a wrong checksum installs nothing" '[ ! -e "$R/mnt/us/kindle-tailscale/bin/tailscale" ]'
check "a wrong checksum is reported" 'grep -qi "checksum" "$R/out"'

# ---------------------------------------------------------------- start

setup start_key
make_ts_stubs "$R/mnt/us/kindle-tailscale/bin" "$PIN"
cp "$PKG_DIR/settings.default" "$R/mnt/us/kindle-tailscale/settings.txt"
printf '\357\273\277tskey-auth-TEST123\r\n' >"$R/mnt/us/kindle-tailscale/auth.key"
sh "$PKG_DIR/launch.sh" start >"$R/out" 2>&1
check "start connects" 'grep -q "Running" "$R/out"'
check "start moves the key away from USB storage" '[ ! -e "$R/mnt/us/kindle-tailscale/auth.key" ]'
check "the key reaches tailscale up without BOM and CR" '[ "$(cat "$STUB/key_seen")" = tskey-auth-TEST123 ]'
check "the key is deleted after the login" '[ ! -e "$R/var/local/tailscale/auth.key" ]'
check "the state folder is private" '[ "$(ls -ld "$R/var/local/tailscale" | cut -c1-10)" = drwx------ ]'
check "tailscaled runs in userspace mode with the proxy" 'grep -q -- "-tun userspace-networking" "$STUB/daemon_args" && grep -q -- "--socks5-server=127.0.0.1:1055" "$STUB/daemon_args" && grep -q -- "--outbound-http-proxy-listen=127.0.0.1:1055" "$STUB/daemon_args"'
check "SSH is off by default" 'grep -q -- "--ssh=false" "$STUB/up_args"'
check "the hostname comes from the settings" 'grep -q -- "--hostname=kindle" "$STUB/up_args"'
check "logs are in tmpfs, not in /var/local" '[ -f "$R/tmp/kindle-tailscale/tailscaled.log" ] && [ ! -e "$R/var/local/tailscale/tailscaled.log" ]'

sh "$PKG_DIR/launch.sh" status >"$R/out" 2>&1
check "status shows the address" 'grep -q "100.64.0.1" "$R/out"'
check "status shows autostart off" 'grep -q "Autostart: off" "$R/out"'

# tsd_count prints how many stub tailscaled of this test run.
tsd_count() {
    for _d in /proc/[0-9]*; do
        tr '\000' ' ' <"$_d/cmdline" 2>/dev/null | grep -q "^/bin/sh $R/.*/tailscaled --statedir" && echo x
    done | wc -l | tr -d ' '
}
# Finger test of 0.9.0: the quick action Start on a running Tailscale said
# "Starting Tailscale" and started tailscaled again. Start leaves it now.
P1=$(cat "$R/tmp/kindle-tailscale/tailscaled.pid")
KTS_NO_AUTO_UPDATE=1 sh "$PKG_DIR/launch.sh" start >"$R/out" 2>&1
check "start while connected: already running, with the mode, the same single tailscaled" 'grep -qx "Tailscale is already running. Mode: userspace" "$R/out" && ! grep -q "Starting" "$R/out" && [ "$(cat "$R/tmp/kindle-tailscale/tailscaled.pid")" = "$P1" ] && kill -0 "$P1" && [ "$(tsd_count)" = 1 ]'
KTS_NO_AUTO_UPDATE=1 sh "$PKG_DIR/launch.sh" restart >"$R/out" 2>&1
check "restart starts tailscaled again, still one" 'grep -q "Starting Tailscale" "$R/out" && P2=$(cat "$R/tmp/kindle-tailscale/tailscaled.pid") && [ "$P2" != "$P1" ] && ! kill -0 "$P1" 2>/dev/null && [ "$(tsd_count)" = 1 ]'
echo NeedsLogin >"$STUB/state"
KTS_NO_AUTO_UPDATE=1 sh "$PKG_DIR/launch.sh" start >"$R/out" 2>&1
check "start with a tailscaled that is not connected starts it again (one tailscaled)" 'grep -q "Starting Tailscale" "$R/out" && ! grep -q "already running" "$R/out" && [ "$(tsd_count)" = 1 ]'

sh "$PKG_DIR/launch.sh" stop >"$R/out" 2>&1
sleep 1
check "stop ends tailscaled" '[ ! -e "$STUB/daemon" ] && [ "$(tsd_count)" = 0 ] && grep -q "Tailscale stopped" "$R/out"'
check "stop does not run tailscale down" '! grep -q " down" "$STUB/calls" 2>/dev/null'
sh "$PKG_DIR/launch.sh" stop >"$R/out" 2>&1
check "stop when it is off says so" 'grep -qx "Tailscale is already off." "$R/out" && ! grep -q "Stopping" "$R/out"'
sh "$PKG_DIR/launch.sh" hints-reset >"$R/out" 2>&1
check "launch.sh hints-reset shows the notes again" 'grep -qx "taildrop_note=again" "$R/mnt/us/kindle-tailscale/settings.txt" && grep -qx "expiry_note=show" "$R/mnt/us/kindle-tailscale/settings.txt" && grep -q "shows its notes again" "$R/out"'

setup start_login_url
make_ts_stubs "$R/mnt/us/kindle-tailscale/bin" "$PIN"
touch "$STUB/up_prints_url"
sh "$PKG_DIR/launch.sh" start >"$R/out" 2>&1
check "without a key, start shows the login link" 'grep -q "https://login.tailscale.com/a/0123456789abcdef" "$R/out"'
check "the login link is saved" 'grep -q "login.tailscale.com" "$R/mnt/us/kindle-tailscale/login-url.txt"'
echo Running >"$STUB/state"
sh "$PKG_DIR/launch.sh" status >/dev/null 2>&1
check "status deletes the login link once connected" '[ ! -e "$R/mnt/us/kindle-tailscale/login-url.txt" ]'
sh "$PKG_DIR/launch.sh" stop >/dev/null 2>&1

setup start_de
make_ts_stubs "$R/mnt/us/kindle-tailscale/bin" "$PIN"
printf 'lang=de\nssh=on\nhostname=leser\n' >"$R/mnt/us/kindle-tailscale/settings.txt"
echo Running >"$STUB/state"
sh "$PKG_DIR/launch.sh" start >"$R/out" 2>&1
check "German messages" 'grep -q "Starte Tailscale" "$R/out"'
check "ssh=on adds --ssh" 'grep -q -- " --ssh" "$STUB/up_args" && ! grep -q -- "--ssh=false" "$STUB/up_args"'
sh "$PKG_DIR/launch.sh" stop >/dev/null 2>&1

setup start_tun_fallback
make_ts_stubs "$R/mnt/us/kindle-tailscale/bin" "$PIN"
printf 'mode=tun\n' >"$R/mnt/us/kindle-tailscale/settings.txt"
echo Running >"$STUB/state"
sh "$PKG_DIR/launch.sh" start >"$R/out" 2>&1
check "mode=tun without TUN falls back to userspace" 'grep -q "userspace" "$R/out" && grep -q -- "-tun userspace-networking" "$STUB/daemon_args"'
check "TUN fallback opens no firewall rule" '! grep -q "iptables -I" "$STUB/calls"'
sh "$PKG_DIR/launch.sh" stop >/dev/null 2>&1

setup start_no_binaries
sh "$PKG_DIR/launch.sh" start >"$R/out" 2>&1
check "start without programs points to the versions in the app" 'grep -q "tap Versions" "$R/out"'

# ---------------------------------------------------------------- autostart

setup autostart
make_ts_stubs "$R/mnt/us/kindle-tailscale/bin" "$PIN"
sh "$PKG_DIR/launch.sh" autostart-on >"$R/out" 2>&1
# shellcheck disable=SC2034 # used inside check strings
JOB=$R/etc/upstart/kindle-tailscale.conf
check "autostart-on writes the job" '[ -f "$JOB" ]'
check "the job starts on framework_ready" 'grep -q "^start on framework_ready" "$JOB"'
check "the job has no respawn" '! grep -q respawn "$JOB"'
check "the job honours the kill switch" 'grep -q NO_AUTOSTART "$JOB"'
check "the root file system is set back to read-only" '[ "$(grep mntroot "$STUB/calls" | tail -n 1)" = "mntroot ro" ]'
check "the job is byte for byte the job of 0.7 (tests/fixtures/kts-autostart.conf)" 'cmp -s "$JOB" "$REPO/tests/fixtures/kts-autostart.conf"'
: >"$STUB/calls"
sh "$PKG_DIR/launch.sh" autostart-on >"$R/out" 2>&1
check "autostart-on with a job leaves it alone" 'grep -q "already on" "$R/out" && ! grep -q mntroot "$STUB/calls" && cmp -s "$JOB" "$REPO/tests/fixtures/kts-autostart.conf"'

: >"$STUB/calls"
sh "$PKG_DIR/uninstall.sh" upgrade >/dev/null 2>&1
check "an upgrade keeps the job" '[ -f "$JOB" ]'
check "an upgrade keeps the programs" '[ -f "$R/mnt/us/kindle-tailscale/bin/tailscaled" ]'
check "an upgrade does not touch the root file system" '! grep -q mntroot "$STUB/calls"'

sh "$PKG_DIR/launch.sh" autostart-off >"$R/out" 2>&1
check "autostart-off removes the job" '[ ! -e "$JOB" ]'
: >"$STUB/calls"
sh "$PKG_DIR/launch.sh" autostart-off >"$R/out" 2>&1
check "autostart-off without a job does not touch the root file system" '! grep -q mntroot "$STUB/calls"'

# Firmware 5.14 and older (Paperwhite 5 with 5.14.1.1): mntroot greps "ro"
# anywhere in the options, and with errors=remount-ro "mntroot ro" leaves /
# writable. The app kit remounts / read-only itself if it was read-only
# before. Stand-ins: proc/mounts, such a mntroot, and mount.
mkdir -p "$R/proc"
printf 'rootfs / rootfs rw 0 0\n/dev/root / ext3 ro,noatime,nodiratime,errors=remount-ro,data=ordered 0 0\n' >"$R/proc/mounts"
cat >"$R/stubs/mntroot" <<'EOS'
#!/bin/sh
echo "mntroot $*" >>"$STUB/calls"
opts=$(awk '$2 == "/" { o = $4 } END { print o }' "$KT_ROOT/proc/mounts")
case "$1:$opts" in
    rw:*ro*) sed -i 's|^\(/dev/root / [^ ]* \)ro,|\1rw,|' "$KT_ROOT/proc/mounts" ;;
    ro:*ro*) ;;
    ro:*) sed -i 's|^\(/dev/root / [^ ]* \)rw,|\1ro,|' "$KT_ROOT/proc/mounts" ;;
esac
exit 0
EOS
cat >"$R/stubs/mount" <<'EOS'
#!/bin/sh
echo "mount $*" >>"$STUB/calls"
[ "$*" = "-o remount,ro /" ] || exit 1
sed -i 's|^\(/dev/root / [^ ]* \)rw,|\1ro,|' "$KT_ROOT/proc/mounts"
EOS
chmod 755 "$R/stubs/mntroot" "$R/stubs/mount"
root_first() { awk '$2 == "/" { o = $4 } END { split(o, a, ","); print a[1] }' "$R/proc/mounts"; }
: >"$STUB/calls"
sh "$PKG_DIR/launch.sh" autostart-on >"$R/out" 2>&1
check "old firmware: autostart-on leaves / read-only (the kit remounts it)" '[ -f "$JOB" ] && [ "$(root_first)" = ro ] && [ "$(tr "\n" , <"$STUB/calls")" = "mntroot rw,mntroot ro,mount -o remount,ro /," ]'
check "old firmware: the remount is in the log" 'grep -q "still writable after mntroot ro: remounted read-only" "$R/tmp/kindle-tailscale/kindle-tailscale.log"'
: >"$STUB/calls"
sh "$PKG_DIR/launch.sh" autostart-off >"$R/out" 2>&1
check "old firmware: autostart-off leaves / read-only (the kit remounts it)" '[ ! -e "$JOB" ] && [ "$(root_first)" = ro ] && [ "$(tr "\n" , <"$STUB/calls")" = "mntroot rw,mntroot ro,mount -o remount,ro /," ]'
rm -f "$R/stubs/mount" "$R/proc/mounts"
printf '#!/bin/sh\necho "mntroot $*" >>"$STUB/calls"\nexit 0\n' >"$R/stubs/mntroot"

touch "$R/mnt/us/kindle-tailscale/NO_AUTOSTART"
sh "$PKG_DIR/launch.sh" autostart-run >/dev/null 2>&1
check "the kill switch stops autostart-run" '[ ! -e "$STUB/daemon" ]'
rm -f "$R/mnt/us/kindle-tailscale/NO_AUTOSTART"

# The job runs on every framework_ready, also when the user interface
# restarts (UI watchdog, kdev ui-restart): a healthy tailscaled stays.
ASLOG=$R/tmp/kindle-tailscale/kindle-tailscale.log
tsd_pid() { cat "$R/tmp/kindle-tailscale/tailscaled.pid" 2>/dev/null; }
echo Running >"$STUB/state"
KTS_NO_AUTO_UPDATE=1 sh "$PKG_DIR/launch.sh" start >/dev/null 2>&1
AS_PID=$(tsd_pid)
sh "$PKG_DIR/launch.sh" autostart-run >/dev/null 2>&1
check "autostart-run keeps a running tailscaled in state Running (same PID, logged)" '[ -n "$AS_PID" ] && [ "$(tsd_pid)" = "$AS_PID" ] && kill -0 "$AS_PID" 2>/dev/null && grep -q "autostart: tailscaled already runs (Running, pid $AS_PID); kept" "$ASLOG"'
echo Starting >"$STUB/state"
sh "$PKG_DIR/launch.sh" autostart-run >/dev/null 2>&1
check "autostart-run keeps it in state Starting" '[ "$(tsd_pid)" = "$AS_PID" ] && kill -0 "$AS_PID" 2>/dev/null'
echo NeedsLogin >"$STUB/state"
sh "$PKG_DIR/launch.sh" autostart-run >/dev/null 2>&1
check "autostart-run starts tailscaled again in any other state (NeedsLogin)" '[ -n "$(tsd_pid)" ] && [ "$(tsd_pid)" != "$AS_PID" ] && [ -e "$STUB/daemon" ] && grep -q "autostart: tailscaled runs but is NeedsLogin (pid $AS_PID); starting it again" "$ASLOG"'
AS_PID=$(tsd_pid)
touch "$STUB/status_fails"
sh "$PKG_DIR/launch.sh" autostart-run >/dev/null 2>&1
rm -f "$STUB/status_fails"
check "autostart-run starts tailscaled again when it does not answer" '[ -n "$(tsd_pid)" ] && [ "$(tsd_pid)" != "$AS_PID" ] && [ -e "$STUB/daemon" ] && grep -q "autostart: tailscaled runs but is not answering (pid $AS_PID); starting it again" "$ASLOG"'
sh "$PKG_DIR/launch.sh" stop >/dev/null 2>&1
sh "$PKG_DIR/launch.sh" autostart-run >/dev/null 2>&1
check "autostart-run starts tailscaled when none runs (boot)" '[ -e "$STUB/daemon" ] && kill -0 "$(tsd_pid)" 2>/dev/null'
sh "$PKG_DIR/launch.sh" stop >/dev/null 2>&1

# ---------------------------------------------------------------- upgrade from 0.7.1

# A Kindle with 0.7.1: settings with taildrop_dir=/mnt/us/documents, the
# autostart job of 0.7, and two quick actions in the library. The upgrade
# keeps all of them as they are.
setup upgrade071
make_ts_stubs "$R/mnt/us/kindle-tailscale/bin" "$PIN"
mkdir -p "$R/mnt/us/kindle-tailscale"
sed 's/^quick_actions=off$/quick_actions=start,stop/; s/^onboarding=new$/onboarding=done/; s/^hostname=kindle$/hostname=reader-7/' \
    "$REPO/tests/fixtures/settings-0.7.1.txt" >"$R/mnt/us/kindle-tailscale/settings.txt"
cp "$R/mnt/us/kindle-tailscale/settings.txt" "$R/settings.before"
cp "$REPO/tests/fixtures/kts-autostart.conf" "$R/etc/upstart/kindle-tailscale.conf"
for q in app start stop; do cp "$PKG_DIR/scriptlets/kts-$q.sh" "$R/mnt/us/documents/"; done
mkdir -p "$R/mnt/us/documents/kts-start.sh.sdr"
sh "$PKG_DIR/uninstall.sh" upgrade >/dev/null 2>&1
sh "$PKG_DIR/install.sh" upgrade >"$R/out" 2>&1
check "an upgrade from 0.7.1 keeps settings.txt byte for byte" 'cmp -s "$R/mnt/us/kindle-tailscale/settings.txt" "$R/settings.before"'
check "an upgrade from 0.7.1 keeps the autostart job byte for byte" 'cmp -s "$R/etc/upstart/kindle-tailscale.conf" "$REPO/tests/fixtures/kts-autostart.conf" && ! grep -q mntroot "$STUB/calls"'
check "an upgrade from 0.7.1 keeps the chosen quick actions" '[ "$(ls "$R/mnt/us/documents" | grep "^kts-.*\.sh$" | tr "\n" " ")" = "kts-app.sh kts-start.sh kts-stop.sh " ] && [ -d "$R/mnt/us/documents/kts-start.sh.sdr" ]'
check "an upgrade from 0.7.1 keeps Taildrop in documents" '[ "$(lib get taildrop_dir)" = /mnt/us/documents ] && lib taildrop_in_library'
check "the 0.7 job counts as autostart on" 'lib ak_autostart_enabled'
grep -v "^taildrop_dir=" "$R/settings.before" >"$R/mnt/us/kindle-tailscale/settings.txt"
sh "$PKG_DIR/install.sh" upgrade >/dev/null 2>&1
check "an old install without taildrop_dir line gets documents written" 'grep -qx "taildrop_dir=/mnt/us/documents" "$R/mnt/us/kindle-tailscale/settings.txt"'

setup newinstall
sh "$PKG_DIR/install.sh" >/dev/null 2>&1
check "a new install receives Taildrop files in /mnt/us/taildrop" '[ "$(lib get taildrop_dir)" = /mnt/us/taildrop ] && ! lib taildrop_in_library'
for good in /mnt/us/taildrop /mnt/us/documents/Taildrop /mnt/us/a_b-c.d/e "/mnt/us/Neue Bücher" "/mnt/us/Hörbücher/Kinder 2" "/mnt/us/A & B (2)" /mnt/us/books/; do
    check "Taildrop folder $good is accepted" "lib valid_setting taildrop_dir '$good'"
done
for bad in /mnt/us /mnt/us/ /etc /mnt/us/../etc /mnt/us/x/.. /mnt/us/. /mnt/us/.hidden "/mnt/us/ lead" "/mnt/us/trail /x" /mnt/us/dot. "/mnt/us/a:b" "/mnt/us/a*b" "/mnt/us/a?b" '/mnt/us/a"b' "/mnt/us/a<b" "/mnt/us/a>b" "/mnt/us/a|b" '/mnt/us/a\b' /mnt/us//x /mnt/usx/y; do
    check "Taildrop folder '$bad' is rejected" "! lib valid_setting taildrop_dir '$bad'"
done

# ---------------------------------------------------------------- uninstall

setup uninstall
make_ts_stubs "$R/mnt/us/kindle-tailscale/bin" "$PIN"
sh "$PKG_DIR/install.sh" >/dev/null 2>&1
sh "$PKG_DIR/launch.sh" autostart-on >/dev/null 2>&1
mkdir -p "$R/var/local/tailscale" "$R/mnt/us/documents/kts-start.sh.sdr"
echo state >"$R/var/local/tailscale/tailscaled.state"
sh "$PKG_DIR/uninstall.sh" >"$R/out" 2>&1
check "uninstall ends with 0" '[ $? -eq 0 ]'
check "uninstall unregisters the app page" 'grep -q "sqlite3 .*DELETE FROM properties WHERE handlerId=.io.github.rorar.kindletailscale" "$STUB/calls" && [ ! -e "$R/var/local/mesquite/kindle-tailscale" ]'
check "uninstall removes the scriptlets and their .sdr folders" '[ -z "$(ls "$R/mnt/us/documents" | grep "^kts-")" ]'
check "uninstall removes the programs" '[ ! -e "$R/mnt/us/kindle-tailscale/bin" ]'
check "uninstall removes the autostart job" '[ ! -e "$R/etc/upstart/kindle-tailscale.conf" ]'
check "uninstall keeps the settings" '[ -f "$R/mnt/us/kindle-tailscale/settings.txt" ]'
check "uninstall keeps the login state" '[ -f "$R/var/local/tailscale/tailscaled.state" ]'
check "uninstall asks the Kindle to rescan the library" 'grep -q doFullScan "$STUB/calls"'

setup upgrade_running
make_ts_stubs "$R/mnt/us/kindle-tailscale/bin" "$PIN"
echo Running >"$STUB/state"
sh "$PKG_DIR/launch.sh" start >/dev/null 2>&1
TSD_PID=$(cat "$R/tmp/kindle-tailscale/tailscaled.pid")
sh "$PKG_DIR/uninstall.sh" upgrade >/dev/null 2>&1
check "an upgrade keeps Tailscale running (uninstall.sh upgrade)" '[ -e "$STUB/daemon" ] && kill -0 "$TSD_PID" 2>/dev/null && [ ! -e "$R/tmp/kindle-tailscale/restart-after-upgrade" ]'
check "start wrote the stamp of programs and start logic" '[ "$(cat "$R/tmp/kindle-tailscale/tsd.stamp")" = "$(lib tsd_stamp)" ]'
sh "$PKG_DIR/install.sh" upgrade >"$R/out" 2>&1
check "install.sh upgrade keeps it when nothing of it changed (same PID)" '[ "$(cat "$R/tmp/kindle-tailscale/tailscaled.pid")" = "$TSD_PID" ] && kill -0 "$TSD_PID" 2>/dev/null && grep -q "keeps running" "$R/out" && grep -q "tailscaled keeps running (programs and start logic unchanged" "$R/tmp/kindle-tailscale/kindle-tailscale.log"'
check "another text elsewhere in launch.sh does not change the stamp" 'S1=$(lib tsd_stamp); printf "\n# a comment\n" >>"$PKG_DIR/launch.sh"; [ "$(lib tsd_stamp)" = "$S1" ]'
check "a changed start logic changes the stamp" 'S1=$(lib tsd_stamp); cp "$PKG_DIR/launch.sh" "$R/launch.keep"; sed -i "s/^kill_daemon() {/kill_daemon() {\n    : changed/" "$PKG_DIR/launch.sh"; S2=$(lib tsd_stamp); cp "$R/launch.keep" "$PKG_DIR/launch.sh"; [ "$S1" != "$S2" ] && [ "$(lib tsd_stamp)" = "$S1" ]'
sh "$PKG_DIR/uninstall.sh" upgrade >/dev/null 2>&1
sleep 1; echo "# new build" >>"$R/mnt/us/kindle-tailscale/bin/tailscaled"
sh "$PKG_DIR/install.sh" upgrade >"$R/out" 2>&1
check "changed programs: install.sh upgrade starts tailscaled again" '[ -e "$STUB/daemon" ] && [ "$(cat "$R/tmp/kindle-tailscale/tailscaled.pid")" != "$TSD_PID" ] && grep -q "runs again" "$R/out" && grep -q "programs or start logic changed" "$R/tmp/kindle-tailscale/kindle-tailscale.log"'
# An uninstall.sh of a version before 0.10.0 stopped Tailscale and left a mark.
sh "$PKG_DIR/launch.sh" stop >/dev/null 2>&1
touch "$R/tmp/kindle-tailscale/restart-after-upgrade"
sh "$PKG_DIR/install.sh" upgrade >"$R/out" 2>&1
check "an upgrade from a version before 0.10.0 (it stopped Tailscale) starts it again" '[ -e "$STUB/daemon" ] && grep -q "runs again" "$R/out" && [ ! -e "$R/tmp/kindle-tailscale/restart-after-upgrade" ]'
check "the app update hooks: snapshot and health of a running tailscaled" 'lib app_update_snapshot >"$R/snap" && grep -q "^pid=[0-9]" "$R/snap" && grep -qx "mode=userspace" "$R/snap" && KTS_HEALTH_WAIT=0 lib app_update_health "$R/snap"'
check "health fails when tailscaled ran before and is gone" 'sh "$PKG_DIR/launch.sh" stop >/dev/null 2>&1; ! KTS_HEALTH_WAIT=0 lib app_update_health "$R/snap"'
check "a Tailscale programs update makes the app update wait (app_update_busy)" 'mkdir "$R/tmp/kindle-tailscale/update.lock" && [ "$(lib app_update_busy)" = "Tailscale programs update" ] && rmdir "$R/tmp/kindle-tailscale/update.lock" && ! lib app_update_busy'
sh "$PKG_DIR/launch.sh" stop >/dev/null 2>&1
# During a self-update the full uninstall.sh of a failed new version keeps all.
sh "$PKG_DIR/install.sh" >/dev/null 2>&1
sh "$PKG_DIR/launch.sh" start >/dev/null 2>&1
sleep 30 & echo $! >"$R/tmp/kindle-tailscale/update.pid"
sh "$PKG_DIR/uninstall.sh" >/dev/null 2>&1
check "a full uninstall during a self-update keeps programs, library entry and tailscaled" '[ -x "$R/mnt/us/kindle-tailscale/bin/tailscaled" ] && [ -f "$R/mnt/us/documents/kts-app.sh" ] && [ -e "$STUB/daemon" ]'
kill "$(cat "$R/tmp/kindle-tailscale/update.pid")" 2>/dev/null; rm -f "$R/tmp/kindle-tailscale/update.pid"
sh "$PKG_DIR/launch.sh" stop >/dev/null 2>&1

# ---------------------------------------------------------------- run copy

setup runcopy
make_ts_stubs "$R/mnt/us/kindle-tailscale/bin" "$PIN"
echo Running >"$STUB/state"
KTS_NO_AUTO_UPDATE=1 sh "$PKG_DIR/launch.sh" start >/dev/null 2>&1
check "tailscaled runs from a copy in /var/local" 'cmp -s "$R/var/local/kindle-tailscale-bin/tailscaled" "$R/mnt/us/kindle-tailscale/bin/tailscaled" && grep -q "kindle-tailscale-bin/tailscaled" "$R/tmp/kindle-tailscale/tailscaled.log" 2>/dev/null || [ -x "$R/var/local/kindle-tailscale-bin/tailscaled" ]'
sh "$PKG_DIR/launch.sh" stop >/dev/null 2>&1
STAMP1=$(cat "$R/var/local/kindle-tailscale-bin/stamp")
sleep 1; echo "# changed" >>"$R/mnt/us/kindle-tailscale/bin/tailscaled"
KTS_NO_AUTO_UPDATE=1 sh "$PKG_DIR/launch.sh" start >/dev/null 2>&1
check "a changed program refreshes the copy" '[ "$(cat "$R/var/local/kindle-tailscale-bin/stamp")" != "$STAMP1" ] && cmp -s "$R/var/local/kindle-tailscale-bin/tailscaled" "$R/mnt/us/kindle-tailscale/bin/tailscaled"'
sh "$PKG_DIR/launch.sh" stop >/dev/null 2>&1
STUB_FREE_KB=100; export STUB_FREE_KB
rm -rf "$R/var/local/kindle-tailscale-bin"
check "without space the original is used" '[ "$(lib run_copy)" = "$R/mnt/us/kindle-tailscale/bin/tailscaled" ]'
unset STUB_FREE_KB
sh "$PKG_DIR/uninstall.sh" >/dev/null 2>&1
check "uninstall removes the copy" '[ ! -e "$R/var/local/kindle-tailscale-bin" ]'

# ---------------------------------------------------------------- stale PID file

setup stalepid
make_ts_stubs "$R/mnt/us/kindle-tailscale/bin" "$PIN"
sleep 60 &
LIVE=$!
printf '#!/bin/sh\necho %s\n' "$LIVE" >"$R/stubs/pidof"
mkdir -p "$R/tmp/kindle-tailscale"
echo 999999 >"$R/tmp/kindle-tailscale/tailscaled.pid"
check "a stale PID file is repaired from the running tailscaled" '[ "$(lib daemon_pid)" = "$LIVE" ] && [ "$(cat "$R/tmp/kindle-tailscale/tailscaled.pid")" = "$LIVE" ]'
# Tailscale SSH: the daemon runs "tailscaled be-child ssh-monitor" helpers,
# which pidof lists too (seen on a Paperwhite 4); never take one of them.
mkdir -p "$R/bechild"
printf '#!/bin/sh\nsleep 60\n' >"$R/bechild/tailscaled"
chmod 755 "$R/bechild/tailscaled"
"$R/bechild/tailscaled" be-child ssh-monitor --uid=0 &
HELPER=$!
sleep 1
printf '#!/bin/sh\necho %s %s\n' "$HELPER" "$LIVE" >"$R/stubs/pidof"
echo 999999 >"$R/tmp/kindle-tailscale/tailscaled.pid"
check "a be-child helper of Tailscale SSH is never taken for the daemon" '[ "$(lib daemon_pid)" = "$LIVE" ] && [ "$(cat "$R/tmp/kindle-tailscale/tailscaled.pid")" = "$LIVE" ]'
printf '#!/bin/sh\necho 999998 %s %s\n' "$HELPER" "$LIVE" >"$R/stubs/pidof"
echo 999999 >"$R/tmp/kindle-tailscale/tailscaled.pid"
check "a helper that ended between pidof and the look is skipped too" '[ "$(lib daemon_pid)" = "$LIVE" ]'
printf '#!/bin/sh\necho %s\n' "$HELPER" >"$R/stubs/pidof"
echo 999999 >"$R/tmp/kindle-tailscale/tailscaled.pid"
check "only a be-child helper left: no daemon" '! lib daemon_pid >/dev/null'
# A child of the daemon for a moment before its exec has the daemon's
# command line; its parent is a tailscaled, so it is skipped.
sh -c 'sleep 60' &
FORK=$!
sleep 1
FPARENT=$(sed -n "s/^PPid:[[:space:]]*//p" /proc/$FORK/status)
printf '#!/bin/sh\necho %s %s\n' "$FORK" "$FPARENT" >"$R/stubs/pidof"
echo 999999 >"$R/tmp/kindle-tailscale/tailscaled.pid"
check "a child of a tailscaled (its parent is listed by pidof) is skipped: the parent is the daemon" '[ "$(lib daemon_pid)" = "$FPARENT" ]'
kill "$FORK" 2>/dev/null; wait "$FORK" 2>/dev/null
kill "$HELPER" "$LIVE" 2>/dev/null
wait "$HELPER" "$LIVE" 2>/dev/null

# ---------------------------------------------------------------- TUN module and DNS

# ko_load runs load_tun_module (lib.sh): the modules of the package.
ko_load() { lib load_tun_module; }

setup tunmod
make_ts_stubs "$R/mnt/us/kindle-tailscale/bin" "$PIN"
rm -rf "$PKG_DIR/kmod/4.1.15-lab126_a45d9def"
mkdir -p "$R/proc" "$PKG_DIR/kmod/testkernel" "$R/var/run" "$R/dev/net"
echo "Linux version 9.9.9-test #1 SMP" >"$R/proc/version"
echo "fake module" >"$PKG_DIR/kmod/testkernel/tun.ko"
echo "Linux version 9.9.9-test #1 SMP" >"$PKG_DIR/kmod/testkernel/proc_version"
sha "$PKG_DIR/kmod/testkernel/tun.ko" >"$PKG_DIR/kmod/testkernel/sha256"
# insmod stand-in: "loads" the module by creating the device node and /proc/misc entry
printf '#!/bin/sh\necho "insmod $*" >>"$STUB/calls"\necho "200 tun" >"$KT_ROOT/proc/misc"\necho "tun 20480 0 - Live 0xbf000000" >"$KT_ROOT/proc/modules"\nexit 0\n' >"$R/stubs/insmod"
printf '#!/bin/sh\necho "mknod $*" >>"$STUB/calls"\n: >"$KT_ROOT/dev/net/tun.fake"\nexit 1\n' >"$R/stubs/mknod"
printf '#!/bin/sh\necho "rmmod $*" >>"$STUB/calls"\nrm -f "$KT_ROOT/proc/misc" "$KT_ROOT/proc/modules"\nexit 0\n' >"$R/stubs/rmmod"
chmod 755 "$R/stubs/insmod" "$R/stubs/mknod" "$R/stubs/rmmod"
TR=$R/tmp/kindle-tailscale/tun_reason
TL=$R/tmp/kindle-tailscale/tun_loaded
check "a module for this exact kernel is loaded" 'ko_load && grep -q "insmod .*kmod/testkernel/tun.ko" "$STUB/calls" && [ "$(cat "$TR")" = ok ] && [ "$(cat "$TL")" = "package testkernel" ]'
: >"$STUB/calls"; rm -f "$R/proc/misc" "$R/proc/modules"
echo "Linux version 9.9.9-test #2 SMP" >"$R/proc/version"
check "a module for another kernel build that is no kernel module is not loaded" '! ko_load && ! grep -q insmod "$STUB/calls" && [ "$(cat "$TR")" = no_match ]'
echo "Linux version 9.9.9-test #1 SMP" >"$R/proc/version"
echo "0000" >"$PKG_DIR/kmod/testkernel/sha256"
check "a module with a wrong checksum is not loaded" '! ko_load && ! grep -q insmod "$STUB/calls"'
check "a wrong checksum is the TUN reason checksum" '[ "$(cat "$TR")" = checksum ]'
sha "$PKG_DIR/kmod/testkernel/tun.ko" >"$PKG_DIR/kmod/testkernel/sha256"
printf '#!/bin/sh\necho "insmod $*" >>"$STUB/calls"\nexit 1\n' >"$R/stubs/insmod"
ko_load
check "a refused insmod is the TUN reason insmod_failed" '[ "$(cat "$TR")" = insmod_failed ]'
lib set_setting tun_module off
: >"$STUB/calls"
check "tun_module=off loads no module of the package" '! ko_load && ! grep -q insmod "$STUB/calls" && [ "$(cat "$TR")" = off ]'
lib set_setting tun_module custom
check "tun_module=custom without an own module is the TUN reason custom_missing" '! ko_load && ! grep -q insmod "$STUB/calls" && [ "$(cat "$TR")" = custom_missing ]'
lib set_setting tun_module auto
check "tun_module accepts only auto, custom and off" 'lib valid_setting tun_module custom && ! lib valid_setting tun_module on && ! lib valid_setting tun_module "auto;x" && [ "$(lib default_of tun_module)" = auto ]'

# tun_ready: TUN of the system first, never a download or a module of the
# package then.
tunr() { lib tun_ready; cat "$TR"; }
printf '#!/bin/sh\necho "insmod $*" >>"$STUB/calls"\necho "200 tun" >"$KT_ROOT/proc/misc"\necho "tun 20480 0 - Live 0xbf000000" >"$KT_ROOT/proc/modules"\nexit 0\n' >"$R/stubs/insmod"
rm -f "$R/proc/misc" "$R/proc/modules" "$TL" "$TR"
echo "200 tun" >"$R/proc/misc"
: >"$STUB/calls"
check "TUN in the kernel (/proc/misc, no module) is the TUN reason builtin" '[ "$(tunr)" = builtin ] && ! grep -q insmod "$STUB/calls"'
echo "tun 20480 0 - Live 0xbf000000" >"$R/proc/modules"
check "a tun module that someone else loaded is the TUN reason system_module" '[ "$(tunr)" = system_module ] && ! grep -q insmod "$STUB/calls"'
echo ok >"$TR"
check "a module that kindle-tailscale 0.8 loaded (reason ok, no marker) stays ok" '[ "$(tunr)" = ok ] && [ -s "$TL" ]'
lib set_setting tun_module off
check "with tun_module=off a module of the package is removed again (rmmod)" '[ "$(tunr)" = off ] && grep -q "^rmmod tun" "$STUB/calls" && [ ! -e "$TL" ]'
lib set_setting tun_module auto
rm -f "$R/proc/misc" "$R/proc/modules" "$TR"
printf 'CONFIG_MODULES=y\nCONFIG_TUN=y\n' | gzip >"$R/proc/config.gz"
: >"$STUB/calls"
check "CONFIG_TUN=y in /proc/config.gz is the TUN reason builtin" '[ "$(tunr)" = builtin ] && ! grep -q insmod "$STUB/calls"'
rm -f "$R/proc/config.gz"
mkdir -p "$R/lib/modules/4.1.15-lab126/kernel/drivers/net"
echo "system module" >"$R/lib/modules/4.1.15-lab126/kernel/drivers/net/tun.ko"
printf '#!/bin/sh\necho "modprobe $*" >>"$STUB/calls"\necho "200 tun" >"$KT_ROOT/proc/misc"\necho "tun 20480 0 - Live 0xbf000000" >"$KT_ROOT/proc/modules"\nexit 0\n' >"$R/stubs/modprobe"
chmod 755 "$R/stubs/modprobe"
check "a tun.ko of the system in /lib/modules is loaded with modprobe: system_module" '[ "$(tunr)" = system_module ] && grep -q "^modprobe tun" "$STUB/calls" && ! grep -q insmod "$STUB/calls"'
rm -f "$R/proc/misc" "$R/proc/modules"
check "system_tun names the module of the system" '[ "$(lib system_tun)" = module ]'
mkdir -p "$R/mnt/us/kindle-tailscale"
printf 'kmod_url=file:///nonexistent\n' >"$R/mnt/us/kindle-tailscale/settings.txt"
sh "$PKG_DIR/launch.sh" kmod-fetch >"$R/out" 2>&1
check "kmod-fetch downloads nothing when the system has TUN" 'grep -q "has TUN itself" "$R/out" && [ ! -e "$R/var/local/kindle-tailscale/kmod" ]'
rm -rf "$R/lib/modules/4.1.15-lab126/kernel/drivers/net/tun.ko"
printf 'kmod_url=file:///nonexistent\ntun_module=off\n' >"$R/mnt/us/kindle-tailscale/settings.txt"
sh "$PKG_DIR/launch.sh" kmod-fetch >"$R/out" 2>&1
check "kmod-fetch downloads nothing with tun_module=off" 'grep -q "Modules are turned off" "$R/out"'
: >"$R/mnt/us/kindle-tailscale/settings.txt"
rm -f "$R/proc/misc" "$TR"
check "without an attempt the TUN reason is not_tried" '[ "$(lib tun_reason)" = not_tried ]'

# Module checks on the real PW4 module: ELF, vermagic, the CRCs of
# __versions (busybox od and awk on the Kindle; here the host's), and the
# match by vermagic and CRCs with the "modules of the system".
PW4KO=$REPO/package/kmod/4.1.15-lab126_a45d9def/tun.ko
PW4MAGIC="4.1.15-lab126 SMP preempt mod_unload modversions ARMv7 p2v8"
check "ko_is_elf accepts the PW4 tun.ko and refuses a text file" 'lib ko_is_elf "$PW4KO" && ! lib ko_is_elf "$PKG_DIR/kmod/testkernel/tun.ko"'
check "ko_vermagic reads the vermagic of the PW4 tun.ko" '[ "$(lib ko_vermagic "$PW4KO")" = "$PW4MAGIC" ]'
check "ko_versions reads 110 imports with module_layout 0xd6000be0 and printk 0x27e1a049" '[ "$(lib ko_versions "$PW4KO" | wc -l | tr -d " ")" = 110 ] && lib ko_versions "$PW4KO" | grep -qx "module_layout 0xd6000be0" && lib ko_versions "$PW4KO" | grep -qx "printk 0x27e1a049"'
if command -v python3 >/dev/null 2>&1; then
    check "ko_versions gives the same list as a Python ELF reader" '[ "$(lib ko_versions "$PW4KO")" = "$(python3 -I "$HERE/ko-variant.py" "$PW4KO" /dev/null versions)" ]'
    KV=$TMP_BASE/kovar
    mkdir -p "$KV"
    python3 -I "$HERE/ko-variant.py" "$PW4KO" "$KV/crc.ko" crc register_netdevice
    python3 -I "$HERE/ko-variant.py" "$PW4KO" "$KV/layout.ko" crc module_layout
    python3 -I "$HERE/ko-variant.py" "$PW4KO" "$KV/magic.ko" vermagic "4.1.15-lab126 SMP preempt mod_unload ARMv7 p2v8"
    # The "system" has two modules that import module_layout and printk with
    # the CRCs of the PW4 kernel (copies of tun.ko under other names).
    SYSMOD=$R/lib/modules/4.1.15-lab126/kernel/drivers
    mkdir -p "$SYSMOD"
    cp "$PW4KO" "$SYSMOD/evbug.ko"
    cp "$PW4KO" "$SYSMOD/dmatest.ko"
    echo "Linux version 4.1.15-lab126 (builder@example) #1 SMP PREEMPT Thu May 21 05:14:34 UTC 2026" >"$R/proc/version"
    check "kernel_modinfo reads vermagic and CRCs from the modules of the system" 'lib kernel_modinfo && [ "$(cat "$R/tmp/kindle-tailscale/kernel.vermagic")" = "$PW4MAGIC" ] && grep -qx "module_layout 0xd6000be0" "$R/tmp/kindle-tailscale/kernel.crcs"'
    check "kernel_modinfo keeps a copy for this /proc/version in /var/local" 'cmp -s "$R/tmp/kindle-tailscale/kernel.crcs" "$R/var/local/kindle-tailscale/kmod/kernel/crcs" && cmp -s "$R/proc/version" "$R/var/local/kindle-tailscale/kmod/kernel/proc_version"'
    check "ko_fits: the PW4 module fits a kernel with the same vermagic and CRCs" '[ "$(lib ko_fits "$PW4KO")" = ok ]'
    check "ko_fits: one other CRC is crc" '[ "$(lib ko_fits "$KV/crc.ko")" = crc ] && [ "$(lib ko_fits "$KV/layout.ko")" = crc ]'
    check "ko_fits: another vermagic is vermagic" '[ "$(lib ko_fits "$KV/magic.ko")" = vermagic ]'
    check "ko_fits: a text file is notelf" '[ "$(lib ko_fits "$PKG_DIR/kmod/testkernel/tun.ko")" = notelf ]'
    # The bundled module on another build of the same kernel (PW4 5.18.1.1.1:
    # only the build time in /proc/version differs): no download, it loads.
    rm -rf "$PKG_DIR/kmod/testkernel" "$R/var/local/kindle-tailscale/kmod/kernel"
    cp -R "$REPO/package/kmod/4.1.15-lab126_a45d9def" "$PKG_DIR/kmod/"
    rm -f "$R/tmp/kindle-tailscale/kernel."* "$R/proc/misc" "$R/proc/modules" "$TL"
    : >"$STUB/calls"
    check "the PW4 module loads on 5.18.1.1.1 by vermagic and CRCs: TUN reason compatible" '[ "$(tunr)" = compatible ] && grep -q "insmod .*kmod/4.1.15-lab126_a45d9def/tun.ko" "$STUB/calls" && ! grep -q curl "$STUB/calls"'
    rm -f "$R/proc/misc" "$R/proc/modules" "$TL"
    cp "$KV/crc.ko" "$PKG_DIR/kmod/4.1.15-lab126_a45d9def/tun.ko"
    sha "$KV/crc.ko" >"$PKG_DIR/kmod/4.1.15-lab126_a45d9def/sha256"
    : >"$STUB/calls"
    check "a module with one other CRC is not loaded: no_match" '[ "$(tunr)" = no_match ] && ! grep -q insmod "$STUB/calls"'
    cp "$PW4KO" "$PKG_DIR/kmod/4.1.15-lab126_a45d9def/tun.ko"
    cp "$REPO/package/kmod/4.1.15-lab126_a45d9def/sha256" "$PKG_DIR/kmod/4.1.15-lab126_a45d9def/sha256"
    # The own module (Settings > Advanced): checked, copied, then the only one.
    CU=$R/var/local/kindle-tailscale/kmod/custom
    check "kmod_custom_store refuses a file that is not a kernel module" '[ "$(lib kmod_custom_store "$R/proc/version" /mnt/us/x.ko)" = notelf ] && [ ! -e "$CU" ]'
    check "kmod_custom_store refuses a module with another vermagic" '[ "$(lib kmod_custom_store "$KV/magic.ko" /mnt/us/magic.ko)" = vermagic ] && [ ! -e "$CU" ]'
    check "kmod_custom_store refuses a module with other CRCs" '[ "$(lib kmod_custom_store "$KV/crc.ko" /mnt/us/crc.ko)" = crc ] && [ ! -e "$CU" ]'
    check "kmod_custom_store takes a module that fits and sets tun_module=custom" '[ "$(lib kmod_custom_store "$PW4KO" /mnt/us/my/tun.ko)" = ok ] && cmp -s "$CU/tun.ko" "$PW4KO" && [ "$(cat "$CU/sha256")" = "$(sha "$PW4KO")" ] && cmp -s "$CU/proc_version" "$R/proc/version" && [ "$(cat "$CU/source")" = /mnt/us/my/tun.ko ] && [ "$(cat "$CU/vermagic")" = "$PW4MAGIC" ] && [ "$(lib get tun_module)" = custom ]'
    : >"$STUB/calls"
    rm -f "$R/proc/misc" "$R/proc/modules" "$TL"
    check "with tun_module=custom only the own module is loaded: TUN reason custom" '[ "$(tunr)" = custom ] && grep -q "insmod .*/var/local/kindle-tailscale/kmod/custom/tun.ko" "$STUB/calls" && [ "$(grep -c insmod "$STUB/calls")" = 1 ] && [ "$(cat "$TL")" = custom ]'
    lib set_setting tun_module auto
    : >"$STUB/calls"
    check "back to auto: the own module is removed and the package module loads" '[ "$(tunr)" = compatible ] && grep -q "^rmmod tun" "$STUB/calls" && grep -q "insmod .*kmod/4.1.15-lab126_a45d9def/tun.ko" "$STUB/calls"'
    rm -rf "$CU" "$SYSMOD" "$R/var/local/kindle-tailscale/kmod/kernel" "$R/tmp/kindle-tailscale/kernel."* "$PKG_DIR/kmod/4.1.15-lab126_a45d9def" "$R/proc/misc" "$R/proc/modules" "$TL"
else
    skip "TUN module and DNS: module checks with changed copies of tun.ko" "python3"
fi
rm -rf "$R/lib/modules"

# Module index: a release folder with kmod-index.json and tun-<name>.ko,
# reached with kmod_url=file://... The index comes from
# tools/kmod/make-index.sh (it needs bash); without bash it is written in
# the same format here.
PV="Linux version 9.9.9-test (builder@example) (gcc version 5.4.0) #1 SMP PREEMPT Mon Jan 1 00:00:00 UTC 2026"
printf '%s\n' "$PV" >"$R/proc/version"
PVSHA=$(sha "$R/proc/version")
KNAME=9.9.9-test_$(printf '%s' "$PVSHA" | cut -c1-8)
mkdir -p "$R/mods/$KNAME" "$R/rel"
printf 'fake tun module for %s\n' "$KNAME" >"$R/mods/$KNAME/tun.ko"
printf '%s\n' "$PV" >"$R/mods/$KNAME/proc_version"
sha "$R/mods/$KNAME/tun.ko" >"$R/mods/$KNAME/sha256"
echo "5.99.0" >"$R/mods/$KNAME/firmware"
if [ -f "$REPO/tools/kmod/make-index.sh" ] && command -v bash >/dev/null 2>&1; then
    bash "$REPO/tools/kmod/make-index.sh" -o "$R/rel" "$R/mods" 2>/dev/null
    echo "info - module index made by tools/kmod/make-index.sh"
else
    cp "$R/mods/$KNAME/tun.ko" "$R/rel/tun-$KNAME.ko"
    printf '{\n  "format": 1,\n  "modules": [\n    {\n      "proc_version_sha256": "%s",\n      "uname_r": "9.9.9-test",\n      "firmware": "5.99.0",\n      "asset": "tun-%s.ko",\n      "sha256": "%s",\n      "size": %s\n    }\n  ]\n}\n' \
        "$PVSHA" "$KNAME" "$(sha "$R/mods/$KNAME/tun.ko")" "$(wc -c <"$R/mods/$KNAME/tun.ko" | tr -d ' ')" >"$R/rel/kmod-index.json"
fi
mkdir -p "$R/mnt/us/kindle-tailscale"
echo "kmod_url=file://$R/rel" >"$R/mnt/us/kindle-tailscale/settings.txt"
DL=$R/var/local/kindle-tailscale/kmod
check "the index has the module for this /proc/version" 'grep -q "\"proc_version_sha256\": \"$PVSHA\"" "$R/rel/kmod-index.json" && [ -f "$R/rel/tun-$KNAME.ko" ]'
sh "$PKG_DIR/launch.sh" kmod-fetch >"$R/out" 2>&1
check "kmod-fetch stores the module of the index" 'cmp -s "$DL/$KNAME/tun.ko" "$R/mods/$KNAME/tun.ko" && cmp -s "$DL/$KNAME/proc_version" "$R/proc/version" && [ "$(cat "$DL/$KNAME/sha256")" = "$(sha "$R/mods/$KNAME/tun.ko")" ] && grep -q "stored" "$R/out"'
check "kmod-fetch leaves no work files" '[ ! -e "$R/tmp/kindle-tailscale/kmod-fetch" ] && [ "$(ls "$DL")" = "$KNAME" ]'
printf '#!/bin/sh\necho "insmod $*" >>"$STUB/calls"\necho "200 tun" >"$KT_ROOT/proc/misc"\nexit 0\n' >"$R/stubs/insmod"
: >"$STUB/calls"
check "the loader takes the stored module" 'ko_load && grep -q "insmod .*/var/local/kindle-tailscale/kmod/$KNAME/tun.ko" "$STUB/calls" && [ "$(cat "$TR")" = ok ]'
rm -f "$R/proc/misc"
rm -rf "$DL"
printf 'evil' >>"$R/rel/tun-$KNAME.ko"
: >"$STUB/calls"
sh "$PKG_DIR/launch.sh" kmod-fetch >"$R/out" 2>&1
check "a module with a wrong checksum is not stored" '[ ! -e "$DL/$KNAME" ] && grep -q "wrong size or checksum" "$R/out" && ! grep -q insmod "$STUB/calls"'
cp "$R/mods/$KNAME/tun.ko" "$R/rel/tun-$KNAME.ko"
echo "Linux version 9.9.9-test #3 SMP" >"$R/proc/version"
sh "$PKG_DIR/launch.sh" kmod-fetch >"$R/out" 2>&1
check "kmod-fetch says when there is no module for this kernel" 'grep -q "No module for this firmware" "$R/out" && [ ! -e "$DL" ]'
printf '%s\n' "$PV" >"$R/proc/version"
sed "s/tun-$KNAME.ko/..\/..\/x.ko/" "$R/rel/kmod-index.json" >"$R/rel/bad.json"
mv "$R/rel/kmod-index.json" "$R/rel/good.json"; mv "$R/rel/bad.json" "$R/rel/kmod-index.json"
sh "$PKG_DIR/launch.sh" kmod-fetch >"$R/out" 2>&1
check "an asset name with a path is refused" 'grep -q "unknown format" "$R/out" && [ ! -e "$DL" ]'
sed 's/"format": [12]/"format": 3/' "$R/rel/good.json" >"$R/rel/kmod-index.json"
sh "$PKG_DIR/launch.sh" kmod-fetch >"$R/out" 2>&1
check "an index of another format is refused" 'grep -q "unknown format" "$R/out" && [ ! -e "$DL" ]'
mv "$R/rel/good.json" "$R/rel/kmod-index.json"
echo "kmod_url=file://$R/nowhere" >"$R/mnt/us/kindle-tailscale/settings.txt"
sh "$PKG_DIR/launch.sh" kmod-fetch >"$R/out" 2>&1
check "a missing index gives a clear message" 'grep -q "could not be loaded from file://$R/nowhere/kmod-index.json" "$R/out" && [ ! -e "$DL" ]'
: >"$R/mnt/us/kindle-tailscale/settings.txt"
check "the index is in the release of the installed version by default" '[ "$(lib kmod_base_url)" = "https://github.com/rorar/kindle-tailscale/releases/download/v$(sed -n "s/.*\"version\": *\[\([0-9]*\), *\([0-9]*\), *\([0-9]*\)\].*/\1.\2.\3/p" "$PKG_DIR/manifest.json")" ]'
check "an https download that fails gives a clear message" 'sh "$PKG_DIR/launch.sh" kmod-fetch >"$R/out" 2>&1; grep -q "could not be loaded from https://github.com/rorar/kindle-tailscale/releases/download/v" "$R/out"'
for bad in http://x "file:///a b" "https://x/\$(reboot)" "https://x/../y" ftp://x; do
    check "kmod_url '$bad' is refused" "! lib valid_setting kmod_url '$bad'"
done
check "kmod_url with https or file:/// is accepted" 'lib valid_setting kmod_url https://example.org/rel && lib valid_setting kmod_url file:///mnt/us/kmod && lib valid_setting kmod_url ""'
# The real release path: make-index.sh on package/kmod/, read by the app on a
# Kindle with the /proc/version of the shipped PW4 module.
if command -v bash >/dev/null 2>&1; then
    PW4=$REPO/package/kmod/4.1.15-lab126_a45d9def
    bash "$REPO/tools/kmod/make-index.sh" -o "$R/relpkg" "$REPO/package/kmod" 2>/dev/null
    cp "$PW4/proc_version" "$R/proc/version"
    echo "kmod_url=file://$R/relpkg" >"$R/mnt/us/kindle-tailscale/settings.txt"
    rm -rf "$DL"
    sh "$PKG_DIR/launch.sh" kmod-fetch >"$R/out" 2>&1
    check "the app reads the index of make-index.sh on package/kmod and stores the PW4 module" 'cmp -s "$DL/4.1.15-lab126_a45d9def/tun.ko" "$PW4/tun.ko" && [ "$(cat "$DL/4.1.15-lab126_a45d9def/sha256")" = "$(cat "$PW4/sha256")" ] && cmp -s "$DL/4.1.15-lab126_a45d9def/proc_version" "$PW4/proc_version" && grep -q "stored" "$R/out"'
    # Format 2: PW4 5.18.1.1.1 has another /proc/version (only the build
    # time differs). The index has no module for it, but the one of 5.18.1
    # fits by vermagic and CRCs: kmod-fetch takes that one.
    check "make-index.sh writes format 2 with vermagic and imports" 'grep -q "\"format\": 2" "$R/relpkg/kmod-index.json" && grep -q "\"vermagic\": \"4.1.15-lab126 SMP preempt mod_unload modversions ARMv7 p2v8\"" "$R/relpkg/kmod-index.json" && grep -q "\"imports\": \"module_layout:d6000be0,register_netdevice:1736da79," "$R/relpkg/kmod-index.json"'
    rm -rf "$DL" "$PKG_DIR/kmod/4.1.15-lab126_a45d9def"
    mkdir -p "$R/lib/modules/4.1.15-lab126/kernel"
    cp "$PW4/tun.ko" "$R/lib/modules/4.1.15-lab126/kernel/evbug.ko"
    echo "Linux version 4.1.15-lab126 (builder@eink-builds) (gcc version 4.9.1 (GCC) ) #1 SMP PREEMPT Thu May 21 05:14:34 UTC 2026" >"$R/proc/version"
    rm -f "$R/tmp/kindle-tailscale/kernel."*
    sh "$PKG_DIR/launch.sh" kmod-fetch >"$R/out" 2>&1
    check "kmod-fetch takes a module of another build of the same kernel that fits (format 2)" 'cmp -s "$DL/4.1.15-lab126_a45d9def/tun.ko" "$PW4/tun.ko" && cmp -s "$DL/4.1.15-lab126_a45d9def/proc_version" "$R/proc/version" && grep -q "stored" "$R/out" && grep -q "vermagic and CRCs fit" "$R/tmp/kindle-tailscale/kindle-tailscale.log"'
    rm -rf "$DL"
    sed "s/module_layout:d6000be0/module_layout:d6000be1/" "$R/relpkg/kmod-index.json" >"$R/relpkg/i2" && mv "$R/relpkg/i2" "$R/relpkg/kmod-index.json"
    sh "$PKG_DIR/launch.sh" kmod-fetch >"$R/out" 2>&1
    check "an index entry with another module_layout CRC is not taken" 'grep -q "No module for this firmware" "$R/out" && [ ! -e "$DL/4.1.15-lab126_a45d9def" ]'
    rm -rf "$DL" "$R/lib/modules" "$R/tmp/kindle-tailscale/kernel."*
    : >"$R/mnt/us/kindle-tailscale/settings.txt"
    printf '%s\n' "$PV" >"$R/proc/version"
else
    skip "TUN module and DNS: index of package/kmod read by kmod-fetch" "bash"
fi
mkdir -p "$R/etc"
echo "5.99.0" >"$R/etc/prettyversion.txt"
echo "123456789" >"$R/etc/version.txt"
sh "$PKG_DIR/launch.sh" report >"$R/out" 2>&1
check "the device report has the build number (version)" 'tar -xzOf "$R/mnt/us/kindle-tailscale/device-report.tar.gz" ./version | grep -qx 123456789 && grep -q "no serial number" "$R/out"'
check "the shipped PW4 module has a matching checksum file" '[ "$(sha "$REPO/package/kmod/4.1.15-lab126_a45d9def/tun.ko")" = "$(cat "$REPO/package/kmod/4.1.15-lab126_a45d9def/sha256")" ]'
# kmod_names_ok: every shipped folder is <uname -r>_<sha8 of proc_version>, as build-tun.sh names it
kmod_names_ok() {
    for _d in "$REPO"/package/kmod/*/; do
        _d=${_d%/}
        _pv=$(cat "$_d/proc_version") || return 1
        _rel=$(echo "$_pv" | awk '{print $3}')
        [ "$(basename "$_d")" = "${_rel}_$(printf '%s\n' "$_pv" | sha256sum | cut -c1-8)" ] || return 1
    done
}
check "every shipped module folder is named <kernel release>_<sha8 of proc_version>" 'kmod_names_ok'
check "sources.tsv has the PW4 source archive with its MD5 and size" '[ "$(sh "$REPO/tools/kmod/source-of.sh" 5.18.1_4417610025 | cut -f2,3)" = "$(printf "cb8b18f2e43472792610a248905ad726\t393773608")" ]'
check "every line of sources.tsv is well-formed" 'for _k in $(grep -v "^#" "$REPO/tools/kmod/sources.tsv" | cut -f1); do sh "$REPO/tools/kmod/source-of.sh" "$_k" >/dev/null || exit 1; done'
check "source-of.sh rejects an unknown key" '! sh "$REPO/tools/kmod/source-of.sh" 0.0.0_0 2>/dev/null'
# Host tools (bash, GNU tar): the module index and the report check of build-tun.sh.
if command -v bash >/dev/null 2>&1 && tar --version 2>/dev/null | grep -q GNU; then
    KI=$TMP_BASE/kmodindex
    mkdir -p "$KI"
    bash "$REPO/tools/kmod/make-index.sh" >"$KI/a.json" 2>/dev/null
    bash "$REPO/tools/kmod/make-index.sh" -o "$KI/out" -u https://example.invalid/v1 2>/dev/null
    check "make-index.sh lists the shipped PW4 module" 'grep -q "\"proc_version_sha256\": \"$(sha256sum <"$REPO/package/kmod/4.1.15-lab126_a45d9def/proc_version" | cut -c1-64)\"" "$KI/a.json" && grep -q "\"asset\": \"tun-4.1.15-lab126_a45d9def.ko\"" "$KI/a.json" && grep -q "\"sha256\": \"$(cat "$REPO/package/kmod/4.1.15-lab126_a45d9def/sha256")\"" "$KI/a.json" && grep -q "\"size\": $(wc -c <"$REPO/package/kmod/4.1.15-lab126_a45d9def/tun.ko" | tr -d " ")" "$KI/a.json"'
    check "make-index.sh writes the same index twice and copies the assets" '[ -s "$KI/a.json" ] && [ "$(bash "$REPO/tools/kmod/make-index.sh" 2>/dev/null)" = "$(cat "$KI/a.json")" ] && cmp -s "$KI/out/tun-4.1.15-lab126_a45d9def.ko" "$REPO/package/kmod/4.1.15-lab126_a45d9def/tun.ko" && grep -q "\"url\": \"https://example.invalid/v1/tun-4.1.15-lab126_a45d9def.ko\"" "$KI/out/kmod-index.json"'
    if command -v python3 >/dev/null 2>&1; then
        check "the module index is valid JSON" 'python3 -I -m json.tool "$KI/out/kmod-index.json" >/dev/null'
    else
        skip "TUN module and DNS: module index is valid JSON" "python3"
    fi
    mkdir -p "$KI/bad" && cp -R "$REPO/package/kmod/4.1.15-lab126_a45d9def" "$KI/bad/"
    echo 0000 >"$KI/bad/4.1.15-lab126_a45d9def/sha256"
    check "make-index.sh stops on a wrong checksum" '! bash "$REPO/tools/kmod/make-index.sh" "$KI/bad" >/dev/null 2>&1'
    sha "$KI/bad/4.1.15-lab126_a45d9def/tun.ko" >"$KI/bad/4.1.15-lab126_a45d9def/sha256"
    mv "$KI/bad/4.1.15-lab126_a45d9def" "$KI/bad/4.1.15-lab126_2025-03-14"
    check "make-index.sh stops on a folder name that does not fit proc_version" '! bash "$REPO/tools/kmod/make-index.sh" "$KI/bad" >/dev/null 2>&1'
    # Several folders, and a kernel build that takes the module of another
    # folder (file "module"): its own entry, the same asset.
    mkdir -p "$KI/rel/4.1.15-lab126_3e4c7426"
    cp "$REPO/kmod/4.1.15-lab126_3e4c7426/proc_version" "$KI/rel/4.1.15-lab126_3e4c7426/" 2>/dev/null ||
        printf 'Linux version 4.1.15-lab126 (builder@eink-builds) (gcc version 4.9.1 (GCC) ) #1 SMP PREEMPT Thu May 21 05:14:34 UTC 2026\n' >"$KI/rel/4.1.15-lab126_3e4c7426/proc_version"
    echo 4.1.15-lab126_a45d9def >"$KI/rel/4.1.15-lab126_3e4c7426/module"
    bash "$REPO/tools/kmod/make-index.sh" -o "$KI/two" "$REPO/package/kmod" "$KI/rel" >/dev/null 2>&1
    check "make-index.sh: a folder with \"module\" gets its own entry with the asset of that module" '[ "$(grep -c "\"asset\": \"tun-4.1.15-lab126_a45d9def.ko\"" "$KI/two/kmod-index.json")" = 2 ] && grep -q "\"proc_version_sha256\": \"3e4c7426" "$KI/two/kmod-index.json" && [ "$(ls "$KI/two" | grep -c "\.ko$")" = 1 ]'
    echo 4.1.15-lab126_00000000 >"$KI/rel/4.1.15-lab126_3e4c7426/module"
    check "make-index.sh stops on a \"module\" that names no module folder" '! bash "$REPO/tools/kmod/make-index.sh" "$REPO/package/kmod" "$KI/rel" >/dev/null 2>&1'
    # build-tun.sh must refuse a report with other files before it downloads or builds anything
    mkdir -p "$KI/rep/modules" && echo x >"$KI/rep/proc_version" && echo x >"$KI/rep/uname_r" && echo x >"$KI/rep/notes.txt"
    tar -czf "$KI/extra.tar.gz" -C "$KI/rep" .
    rm "$KI/rep/notes.txt" && ln -s /etc/passwd "$KI/rep/config.gz"
    tar -czf "$KI/link.tar.gz" -C "$KI/rep" .
    check "build-tun.sh refuses a report with unexpected files" '! KMOD_WORK="$KI/w1" sh "$REPO/tools/kmod/build-tun.sh" "$KI/extra.tar.gz" 5.18.1_4417610025 >/dev/null 2>&1 && [ ! -e "$KI/w1/report/notes.txt" ]'
    check "build-tun.sh refuses a report with a symbolic link" '! KMOD_WORK="$KI/w2" sh "$REPO/tools/kmod/build-tun.sh" "$KI/link.tar.gz" 5.18.1_4417610025 >/dev/null 2>&1 && [ ! -e "$KI/w2/report/config.gz" ]'
    # A report with firmware and version names its build; a source key of another build is refused.
    rm -f "$KI/rep/config.gz" && echo x | gzip >"$KI/rep/config.gz"
    echo "Kindle 5.18.1 (~~otaVersion~~)" >"$KI/rep/firmware"
    printf 'System Software Version: 025-juno_1801_moonshine_rex-441761\n' >"$KI/rep/version"
    tar -czf "$KI/ver.tar.gz" -C "$KI/rep" .
    KMOD_WORK="$KI/w3" sh "$REPO/tools/kmod/build-tun.sh" "$KI/ver.tar.gz" 5.18.1.1.1_4769680023 >"$KI/w3.out" 2>&1
    check "build-tun.sh refuses a source key of another build than the report" 'grep -q "from build 5.18.1_4417610025, but the source key is 5.18.1.1.1_4769680023" "$KI/w3.out" && [ -z "$(ls "$KI/w3/src")" ]'
    KMOD_WORK="$KI/w4" sh "$REPO/tools/kmod/build-tun.sh" "$KI/ver.tar.gz" file:///nonexistent/src.tar.gz 00000000000000000000000000000000 >"$KI/w4.out" 2>&1
    check "build-tun.sh accepts the report file version and reads the build from it" '! grep -q "unexpected files" "$KI/w4.out" && grep -qx "build: 5.18.1_4417610025" "$KI/w4.out"'
else
    skip "TUN module and DNS: make-index.sh and build-tun.sh" "bash and GNU tar"
fi

# firmware.tsv: every line names a package and a line of sources.tsv.
firmware_tsv_ok() {
    grep -v '^#' "$REPO/tools/kmod/firmware.tsv" | while IFS="$(printf '\t')" read -r _k _model _fw _url _sha _size _src; do
        _l=$(sh "$REPO/tools/kmod/firmware-of.sh" "$_k") || return 1
        case $_k in *_"$_fw") ;; *) echo "key $_k does not end in _$_fw"; return 1 ;; esac
        case $_src in "$_fw"_*) ;; *) echo "source $_src is not for firmware $_fw"; return 1 ;; esac
        case $_url in *"_$_fw.bin") ;; *) echo "URL of $_k is not for firmware $_fw"; return 1 ;; esac
        [ "$(printf '%s' "$_l" | cut -f4)" = "$_src" ] || return 1
    done
}
check "every line of firmware.tsv is well-formed and names a line of sources.tsv" 'firmware_tsv_ok'
check "firmware.tsv has the PW4 5.18.1 package with its SHA-256, size and source" '[ "$(sh "$REPO/tools/kmod/firmware-of.sh" pw4_5.18.1 | cut -f2-4)" = "$(printf "159d3f1a72181504df73a587b9f5f8d0c29cad4efb5c34e5175cf1a290582412\t352154191\t5.18.1_4417610025")" ]'
check "firmware-of.sh rejects an unknown key" '! sh "$REPO/tools/kmod/firmware-of.sh" xx_0.0 2>/dev/null'

# kimage.py and report-from-firmware.sh on a tiny fake firmware package.
if command -v python3 >/dev/null 2>&1; then
    KF=$TMP_BASE/kimage
    mkdir -p "$KF/gz" "$KF/gz/k"
    python3 -I "$HERE/kmod-fixture.py" "$KF/gz" gzip
    python3 -I "$REPO/tools/kmod/kimage.py" split "$KF/gz/boot.img" "$KF/gz/k" >/dev/null &&
        python3 -I "$REPO/tools/kmod/kimage.py" vmlinux "$KF/gz/k/kernel" "$KF/gz/vmlinux" >/dev/null &&
        python3 -I "$REPO/tools/kmod/kimage.py" banner "$KF/gz/vmlinux" >"$KF/gz/pv" &&
        python3 -I "$REPO/tools/kmod/kimage.py" ikconfig "$KF/gz/vmlinux" "$KF/gz/config.gz"
    check "kimage.py reads banner and config from a gzip kernel in a boot.img" 'cmp -s "$KF/gz/pv" "$KF/gz/banner" && [ "$(gzip -dc "$KF/gz/config.gz")" = "$(cat "$KF/gz/config")" ]'
    check "kimage.py reads the kernel's own symbol CRCs (kcrcs)" 'python3 -I "$REPO/tools/kmod/kimage.py" kcrcs "$KF/gz/vmlinux" | cmp -s - "$KF/gz/kcrcs"'
    check "kimage.py unpacks the kernel of a uImage" 'python3 -I "$REPO/tools/kmod/kimage.py" vmlinux "$KF/gz/uImage" "$KF/gz/vm2" >/dev/null && cmp -s "$KF/gz/vm2" "$KF/gz/vmlinux"'
    head -c 3000 "$KF/gz/boot.img" >"$KF/short.img"
    check "kimage.py stops on a cut-off boot.img" '! python3 -I "$REPO/tools/kmod/kimage.py" split "$KF/short.img" "$KF/gz/k" 2>/dev/null'
    check "kimage.py stops on a file without a kernel" '! python3 -I "$REPO/tools/kmod/kimage.py" vmlinux "$KF/gz/config" "$KF/none" 2>/dev/null && [ ! -e "$KF/none" ]'
    if command -v lzop >/dev/null 2>&1 && command -v debugfs >/dev/null 2>&1 && command -v mke2fs >/dev/null 2>&1 &&
        tar --version 2>/dev/null | grep -q GNU; then
        mkdir -p "$KF/lzo/k"
        python3 -I "$HERE/kmod-fixture.py" "$KF/lzo" lzo
        python3 -I "$REPO/tools/kmod/kimage.py" split "$KF/lzo/boot.img" "$KF/lzo/k" >/dev/null &&
            python3 -I "$REPO/tools/kmod/kimage.py" vmlinux "$KF/lzo/k/kernel" "$KF/lzo/vmlinux" >/dev/null
        check "kimage.py unpacks an LZO kernel" 'python3 -I "$REPO/tools/kmod/kimage.py" banner "$KF/lzo/vmlinux" | cmp -s - "$KF/lzo/banner"'
        # A package as KindleTool unpacks it: boot.img and an ext4 rootfs.img.gz.
        mkdir -p "$KF/pkg/imx6sll_rex" "$KF/fs/lib/modules/9.9.9-test/kernel/x" "$KF/fs/etc"
        cp "$KF/lzo/boot.img" "$KF/pkg/imx6sll_rex/boot.img"
        echo "module a" >"$KF/fs/lib/modules/9.9.9-test/kernel/x/a.ko"
        echo "module b" >"$KF/fs/lib/modules/9.9.9-test/b-c.ko"
        printf 'Kindle 9.9.9 (~~otaVersion~~)' >"$KF/fs/etc/prettyversion.txt"
        printf 'System Software Version: 025-test_rex-123456\nThu Jan 1 2026\n' >"$KF/fs/etc/version.txt"
        mke2fs -q -t ext4 -d "$KF/fs" "$KF/rootfs.img" 4M >/dev/null 2>&1 && gzip -c "$KF/rootfs.img" >"$KF/pkg/rootfs.img.gz"
        printf '#!/bin/sh\ncase $1 in\n  convert) echo "Target OTA     1234560025" ;;\n  extract) cp -R "%s/." "$3/" ;;\nesac\n' "$KF/pkg" >"$KF/kindletool"
        chmod 755 "$KF/kindletool"
        echo fake >"$KF/update.bin"
        KINDLETOOL="$KF/kindletool" TMPDIR=$KF sh "$REPO/tools/kmod/report-from-firmware.sh" "$KF/update.bin" "$KF/r1.tar.gz" >"$KF/r1.out" 2>&1
        KINDLETOOL="$KF/kindletool" TMPDIR=$KF sh "$REPO/tools/kmod/report-from-firmware.sh" "$KF/update.bin" "$KF/r2.tar.gz" >/dev/null 2>&1
        mkdir -p "$KF/r" && tar -xzf "$KF/r1.tar.gz" -C "$KF/r" 2>/dev/null
        check "report-from-firmware.sh writes the files of a device report" 'cmp -s "$KF/r/proc_version" "$KF/lzo/banner" && [ "$(gzip -dc "$KF/r/config.gz")" = "$(cat "$KF/lzo/config")" ] && [ "$(cat "$KF/r/uname_r")" = 9.9.9-test ] && [ "$(cat "$KF/r/firmware")" = "Kindle 9.9.9 (~~otaVersion~~)" ] && [ "$(wc -l <"$KF/r/firmware")" -eq 1 ] && [ "$(cat "$KF/r/version")" = "System Software Version: 025-test_rex-123456" ] && [ "$(ls "$KF/r/modules")" = "$(printf "a.ko\nb-c.ko")" ] && grep -q "build 1234560025; 2 modules" "$KF/r1.out"'
        check "report-from-firmware.sh adds the kernel's symbol CRCs (kcrcs)" 'cmp -s "$KF/r/kcrcs" "$KF/lzo/kcrcs"'
        check "report-from-firmware.sh writes the same bytes twice" 'cmp -s "$KF/r1.tar.gz" "$KF/r2.tar.gz"'
        check "report-from-firmware.sh leaves no work folder behind" '[ -z "$(find "$KF" -maxdepth 1 -name "kmod-fw.*")" ]'
        KMOD_WORK="$KF/w" sh "$REPO/tools/kmod/build-tun.sh" "$KF/r1.tar.gz" file:///nonexistent/src.tar.gz 00000000000000000000000000000000 >"$KF/w.out" 2>&1
        check "build-tun.sh accepts a report from report-from-firmware.sh" '! grep -q "unexpected files" "$KF/w.out" && grep -qx "build: 9.9.9_1234560025" "$KF/w.out"'
        # The older packages: a uImage instead of boot.img.
        rm "$KF/pkg/imx6sll_rex/boot.img"
        cp "$KF/lzo/uImage" "$KF/pkg/imx6sll_rex/uImage"
        KINDLETOOL="$KF/kindletool" TMPDIR=$KF sh "$REPO/tools/kmod/report-from-firmware.sh" "$KF/update.bin" "$KF/r4.tar.gz" >/dev/null 2>&1
        check "report-from-firmware.sh takes a uImage (older packages)" '[ "$(tar -xzOf "$KF/r4.tar.gz" ./proc_version 2>/dev/null)" = "$(cat "$KF/lzo/banner")" ]'
        rm "$KF/pkg/imx6sll_rex/uImage"
        check "report-from-firmware.sh stops on a package without boot.img and uImage" '! KINDLETOOL="$KF/kindletool" TMPDIR=$KF sh "$REPO/tools/kmod/report-from-firmware.sh" "$KF/update.bin" "$KF/r3.tar.gz" 2>/dev/null && [ ! -e "$KF/r3.tar.gz" ]'
    else
        skip "TUN module and DNS: report-from-firmware.sh" "lzop, debugfs, mke2fs and GNU tar"
    fi
else
    skip "TUN module and DNS: kimage.py" "python3"
fi

printf 'nameserver 192.0.2.1\n' >"$R/var/run/resolv.conf"
echo Running >"$STUB/state"
# shellcheck source=/dev/null
( . "$PKG_DIR/lib.sh"; eval "$(sed -n "/^dns_apply()/,/^}/p;/^dns_restore()/,/^}/p" "$PKG_DIR/launch.sh")"; RESOLV=$R/var/run/resolv.conf; RESOLV_SAVED=$R/tmp/kindle-tailscale/resolv.wifi; mkdir -p "$R/tmp/kindle-tailscale"; dns_apply )
check "DNS puts the tailnet resolver first and keeps the Wi-Fi server" '[ "$(sed -n 1p "$R/var/run/resolv.conf")" = "nameserver 100.100.100.100" ] && grep -q "^nameserver 192.0.2.1" "$R/var/run/resolv.conf"'
# shellcheck source=/dev/null
( . "$PKG_DIR/lib.sh"; eval "$(sed -n "/^dns_apply()/,/^}/p;/^dns_restore()/,/^}/p" "$PKG_DIR/launch.sh")"; RESOLV=$R/var/run/resolv.conf; RESOLV_SAVED=$R/tmp/kindle-tailscale/resolv.wifi; dns_restore )
check "DNS restore puts the Wi-Fi file back" '[ "$(cat "$R/var/run/resolv.conf")" = "nameserver 192.0.2.1" ]'
echo tun >"$R/tmp/kindle-tailscale/mode"
sleep 60 &
DAEMON_STUB=$!
echo "$DAEMON_STUB" >"$R/tmp/kindle-tailscale/tailscaled.pid"
KTS_DNS_INTERVAL=1 sh "$PKG_DIR/launch.sh" dns-keeper </dev/null >/dev/null 2>&1 &
KEEPER=$!
sleep 2
check "the DNS keeper records its own PID" '[ "$(cat "$R/tmp/kindle-tailscale/dns.pid")" = "$KEEPER" ]'
echo 1 >"$R/tmp/kindle-tailscale/dns.pid"
sleep 3
check "a keeper ends when another one took over" '! kill -0 "$KEEPER" 2>/dev/null'
KTS_DNS_INTERVAL=1 sh "$PKG_DIR/launch.sh" dns-keeper </dev/null >/dev/null 2>&1 &
KEEPER=$!
sleep 2
kill "$DAEMON_STUB" 2>/dev/null; wait "$DAEMON_STUB" 2>/dev/null
printf '#!/bin/sh\nexit 1\n' >"$R/stubs/pidof"; chmod 755 "$R/stubs/pidof"
sleep 3
check "the keeper ends when tailscaled stops" '! kill -0 "$KEEPER" 2>/dev/null'
check "mode auto is the default" '[ "$(lib get mode)" = auto ]'

# ---------------------------------------------------------------- TUN start and the library tile

# "Tailscale Start" in the library: the launcher reads the output of
# launch.sh start to the end. In TUN mode the DNS keeper keeps running, so
# no process may hold the caller's output open (0.8.0 did: busybox ash
# forked a shell for "sys setsid ... &" that waited for the keeper with a
# copy of the output). /dev/net/tun is a link to /dev/null here (a
# character device the test can create without root).
setup tun_start
make_ts_stubs "$R/mnt/us/kindle-tailscale/bin" "$PIN"
mkdir -p "$R/proc" "$R/dev/net" "$R/var/run"
echo "200 tun" >"$R/proc/misc"
ln -s /dev/null "$R/dev/net/tun"
printf 'nameserver 192.0.2.1\n' >"$R/var/run/resolv.conf"
printf 'mode=auto\ntun_dns=on\n' >"$R/mnt/us/kindle-tailscale/settings.txt"
echo Running >"$STUB/state"
BB=""
for _b in "${BUSYBOX:-}" "$(command -v busybox 2>/dev/null)" /usr/lib/initcpio/busybox /bin/busybox; do
    [ -n "$_b" ] && [ -x "$_b" ] && "$_b" sh -c 'exit 0' 2>/dev/null && { BB=$_b; break; }
done
# The pipe runs in the background: with the error it would never end (a
# timeout kills only the first shell, not the one that holds the pipe).
( KTS_NO_AUTO_UPDATE=1 KTS_DNS_INTERVAL=1 ${BB:+"$BB"} sh "$PKG_DIR/launch.sh" start 2>&1 | cat >"$R/out"; : >"$R/piped" ) &
n=0
while [ ! -e "$R/piped" ] && [ "$n" -lt 30 ]; do sleep 1; n=$((n + 1)); done
check "TUN start: tailscaled in TUN mode and the DNS keeper runs" 'grep -qx tun "$R/tmp/kindle-tailscale/mode" && kill -0 "$(cat "$R/tmp/kindle-tailscale/dns.pid")" 2>/dev/null && [ "$(sed -n 1p "$R/var/run/resolv.conf")" = "nameserver 100.100.100.100" ]'
check "TUN start through a pipe ends while the DNS keeper runs${BB:+ (busybox ash)}" '[ -e "$R/piped" ] && grep -q "Running" "$R/out" && kill -0 "$(cat "$R/tmp/kindle-tailscale/dns.pid")" 2>/dev/null'
[ -n "$BB" ] || echo "info - no busybox found: the pipe test ran with $(readlink -f /bin/sh 2>/dev/null || echo sh)"
# A restart of the user interface runs autostart-run (framework_ready):
# tailscaled stays, and a DNS keeper that is gone starts again.
TSD1=$(cat "$R/tmp/kindle-tailscale/tailscaled.pid")
K1=$(cat "$R/tmp/kindle-tailscale/dns.pid")
kill "$K1" 2>/dev/null; sleep 1
KTS_DNS_INTERVAL=1 ${BB:+"$BB"} sh "$PKG_DIR/launch.sh" autostart-run >/dev/null 2>&1
# The keeper writes its own PID once it runs.
n=0
while [ "$(cat "$R/tmp/kindle-tailscale/dns.pid" 2>/dev/null)" = "$K1" ] || [ ! -s "$R/tmp/kindle-tailscale/dns.pid" ]; do
    [ "$n" -lt 10 ] || break
    sleep 1; n=$((n + 1))
done
grep "autostart" "$R/tmp/kindle-tailscale/kindle-tailscale.log" | sed 's/^/info - log: /'
check "autostart-run in TUN mode: tailscaled kept, the DNS keeper started again" '[ "$(cat "$R/tmp/kindle-tailscale/tailscaled.pid")" = "$TSD1" ] && kill -0 "$TSD1" 2>/dev/null && K2=$(cat "$R/tmp/kindle-tailscale/dns.pid") && [ "$K2" != "$K1" ] && kill -0 "$K2" 2>/dev/null && grep -q "autostart: DNS keeper started again" "$R/tmp/kindle-tailscale/kindle-tailscale.log"'
KTS_DNS_INTERVAL=1 sh "$PKG_DIR/launch.sh" autostart-run >/dev/null 2>&1
check "autostart-run with a live DNS keeper starts no second one" '[ "$(cat "$R/tmp/kindle-tailscale/dns.pid")" = "$K2" ] && [ "$(grep -c "autostart: DNS keeper started again" "$R/tmp/kindle-tailscale/kindle-tailscale.log")" = 1 ]'
check "no shell function is started in the background in the package scripts" '! grep -nE "^[[:space:]]*(\[.*\] && )?(sys|ts|msg|log|get) [^|]*&[[:space:]]*$" "$PKG_DIR/launch.sh" "$PKG_DIR/lib.sh" "$PKG_DIR/install.sh" "$PKG_DIR/app/api.sh"'
sh "$PKG_DIR/launch.sh" stop >/dev/null 2>&1
sleep 2
check "stop ends the DNS keeper" '[ ! -e "$R/tmp/kindle-tailscale/dns.pid" ] && [ "$(cat "$R/var/run/resolv.conf")" = "nameserver 192.0.2.1" ]'
# Kindle 8 (Linux 3.10) has no netfilter: TUN mode then sets no rules.
mkdir -p "$R/proc/net" && : >"$R/proc/net/no_netfilter"
: >"$STUB/calls"
KTS_NO_AUTO_UPDATE=1 sh "$PKG_DIR/launch.sh" start >"$R/out" 2>&1
check "without netfilter TUN mode runs without iptables rules and says so in the log" 'grep -qx tun "$R/tmp/kindle-tailscale/mode" && ! grep -q "iptables -[ICD]" "$STUB/calls" && grep -q "no iptables; no rules needed" "$R/tmp/kindle-tailscale/kindle-tailscale.log"'
sh "$PKG_DIR/launch.sh" stop >/dev/null 2>&1
rm -f "$R/proc/net/no_netfilter"

# ---------------------------------------------------------------- taildrop and device name

setup taildrop
make_ts_stubs "$R/mnt/us/kindle-tailscale/bin" "$PIN"
echo Running >"$STUB/state"
KTS_NO_AUTO_UPDATE=1 sh "$PKG_DIR/launch.sh" start >/dev/null 2>&1
sh "$PKG_DIR/launch.sh" taildrop >"$R/out" 2>&1
check "taildrop waits for files" 'grep -q "file get --wait --conflict=rename" "$STUB/calls" && grep -q "Waiting for files" "$R/out"'
check "taildrop to /mnt/us/taildrop does not scan the library" 'grep -q "file get --wait --conflict=rename $R/mnt/us/taildrop" "$STUB/calls" && ! grep -q doFullScan "$STUB/calls" && grep -q "Files received in /mnt/us/taildrop" "$R/out"'
lib set_setting taildrop_dir /mnt/us/documents/Taildrop
: >"$STUB/calls"
sh "$PKG_DIR/launch.sh" taildrop >"$R/out" 2>&1
check "taildrop to a folder in documents scans the library" 'grep -q "file get --wait --conflict=rename $R/mnt/us/documents/Taildrop" "$STUB/calls" && grep -q doFullScan "$STUB/calls" && [ -d "$R/mnt/us/documents/Taildrop" ]'
# 0.9.1: folder names with spaces and umlauts (the user's decision after
# the finger test). The folder is created and gets the file, one argument.
lib set_setting taildrop_dir "/mnt/us/Hörbücher/Kinder 2"
touch "$STUB/taildrop_deliver"
sh "$PKG_DIR/launch.sh" taildrop >"$R/out" 2>&1
check "taildrop receives a file into a new folder with a space and umlauts" '[ "$(cat "$STUB/file_dir")" = "$R/mnt/us/Hörbücher/Kinder 2" ] && [ "$(cat "$R/mnt/us/Hörbücher/Kinder 2/Buch 1.epub")" = book ] && grep -qx "Files received in /mnt/us/Hörbücher/Kinder 2." "$R/out" && grep -qxF "taildrop_dir=/mnt/us/Hörbücher/Kinder 2" "$R/mnt/us/kindle-tailscale/settings.txt"'
printf '\357\273\277hostname=kindle\r\ntaildrop_dir=/mnt/us/documents/Neue Bücher\r\n' >"$R/mnt/us/kindle-tailscale/settings.txt"
sh "$PKG_DIR/launch.sh" taildrop >"$R/out" 2>&1
check "a folder with a space in a settings file with BOM and CRLF works, in documents with a library scan" '[ "$(lib get taildrop_dir)" = "/mnt/us/documents/Neue Bücher" ] && [ -f "$R/mnt/us/documents/Neue Bücher/Buch 1.epub" ] && grep -q "The library updates" "$R/out"'
ln -s /etc "$R/mnt/us/outside"
printf 'taildrop_dir=/mnt/us/outside/x\n' >"$R/mnt/us/kindle-tailscale/settings.txt"
check "a folder behind a link out of /mnt/us is not used (default instead)" '[ "$(lib get taildrop_dir)" = /mnt/us/taildrop ]'
rm -f "$R/mnt/us/outside" "$STUB/taildrop_deliver"
touch "$STUB/tagged"
: >"$STUB/calls"
sh "$PKG_DIR/launch.sh" taildrop >"$R/out" 2>&1
check "taildrop explains that a tagged Kindle cannot receive" 'grep -q "ACL tag" "$R/out" && ! grep -q "file get" "$STUB/calls"'
rm -f "$STUB/tagged"
sh "$PKG_DIR/launch.sh" logout >"$R/out" 2>&1
check "logout signs the Kindle out" 'grep -q "^logout" "$STUB/calls" && [ "$(cat "$STUB/state")" = NeedsLogin ] && grep -q "Signed out" "$R/out"'
sh "$PKG_DIR/launch.sh" logout >"$R/out" 2>&1
check "a second logout says it is already signed out" 'grep -q "already signed out" "$R/out"'
for good in kindle kindle-MaxMustermann k1 "$(printf "a%.0s" $(seq 1 63))"; do
    check "device name '$good' is accepted" "lib valid_setting hostname '$good'"
done
for bad in kindle- -kindle "kindle max" "kindle_max" "$(printf "a%.0s" $(seq 1 64))"; do
    check "device name '$bad' is rejected" "! lib valid_setting hostname '$bad'"
done
sh "$PKG_DIR/launch.sh" stop >/dev/null 2>&1

# ---------------------------------------------------------------- settings

setup settings_write
mkdir -p "$R/mnt/us/kindle-tailscale"
cp "$PKG_DIR/settings.default" "$R/mnt/us/kindle-tailscale/settings.txt"
lib set_setting lang de
check "set_setting changes a value" '[ "$(lib get lang)" = de ]'
check "set_setting keeps the comments" 'grep -q "^# Device name" "$R/mnt/us/kindle-tailscale/settings.txt"'
check "set_setting keeps one line per setting" '[ "$(grep -c "^lang=" "$R/mnt/us/kindle-tailscale/settings.txt")" -eq 1 ]'
check "set_setting rejects an invalid value" '! lib set_setting lang xx && [ "$(lib get lang)" = de ]'
check "set_setting rejects an unknown name" '! lib set_setting evil 1'
check "json_str escapes quotes, backslashes and new lines" '[ "$(lib json_str "a\"b\\c
d")" = "\"a\\\"b\\\\c\\nd\"" ]'

# ---------------------------------------------------------------- updates

check "version_gt orders versions by number" 'lib version_gt 1.106.10 1.106.9 && ! lib version_gt 1.104.2 1.106.4 && ! lib version_gt 1.106.4 1.106.4'
check "valid_version rejects anything but digits and dots" '! lib valid_version "1.2;reboot" && ! lib valid_version "" && lib valid_version 1.106.4'

# serve VERSION [broken]: put a release VERSION on the fake download server
serve() {
    mkdir -p "$STUB/net"
    _tgz=$(make_tgz "$1" "${2:-}")
    cp "$_tgz" "$STUB/net/tailscale_$1_arm.tgz"
    sha "$_tgz" >"$STUB/net/tailscale_$1_arm.tgz.sha256"
    printf '{"TarballsVersion": "%s"}' "$1" >"$STUB/net/?mode=json"
}

setup update_ok
make_ts_stubs "$R/mnt/us/kindle-tailscale/bin" 1.0.0
echo Running >"$STUB/state"
KTS_NO_AUTO_UPDATE=1 sh "$PKG_DIR/launch.sh" start >/dev/null 2>&1
serve 1.2.0
KTS_HEALTH_WAIT=5 sh "$PKG_DIR/launch.sh" update >"$R/out" 2>&1
check "update installs the newest version" '[ "$(lib current_version)" = 1.2.0 ]'
check "update keeps the old version for a rollback" '[ "$(lib kept_versions)" = 1.0.0 ]'
check "update writes the update log" 'grep -q "1.0.0 -> 1.2.0 ok" "$R/var/local/tailscale/update.log"'
check "a running Tailscale runs again after the update" '[ -e "$STUB/daemon" ]'

serve 1.4.0 broken
KTS_HEALTH_WAIT=4 sh "$PKG_DIR/launch.sh" update >"$R/out" 2>&1
check "a broken update goes back to the version before" '[ "$(lib current_version)" = 1.2.0 ]'
check "a broken update says so" 'grep -q "1.4.0 did not work. Back to 1.2.0" "$R/out"'
check "after a broken update Tailscale runs again" '[ -e "$STUB/daemon" ]'
check "the broken version is not kept" '! lib kept_versions | grep -qx 1.4.0'
check "a broken update is in the log" 'grep -q "1.2.0 -> 1.4.0 failed, back to 1.2.0" "$R/var/local/tailscale/update.log"'

KTS_HEALTH_WAIT=5 sh "$PKG_DIR/launch.sh" rollback 1.0.0 >"$R/out" 2>&1
check "rollback restores a kept version without download" '[ "$(lib current_version)" = 1.0.0 ] && ! grep -q "tailscale_1.0.0_arm.tgz" "$STUB/calls"'
check "rollback to an older version pauses the automatic update" 'grep -q "^auto_update=off" "$R/mnt/us/kindle-tailscale/settings.txt"'
check "rollback keeps the version it replaced" 'lib kept_versions | grep -qx 1.2.0'

serve 1.6.0
KTS_HEALTH_WAIT=5 sh "$PKG_DIR/launch.sh" update >/dev/null 2>&1
serve 1.8.0
KTS_HEALTH_WAIT=5 sh "$PKG_DIR/launch.sh" update >/dev/null 2>&1
check "only the 2 newest old versions are kept" '[ "$(lib kept_versions | tr "\n" " ")" = "1.6.0 1.2.0 " ]'
check "the rollback refuses a bad version string" '! sh "$PKG_DIR/launch.sh" rollback "1.0;reboot" >/dev/null 2>&1'
sh "$PKG_DIR/launch.sh" stop >/dev/null 2>&1

# The programs step of the assistant (0.12.1): the SHA-256 record of the
# programs in use, damaged programs, no download when nothing is to do.
setup programs
make_ts_stubs "$R/mnt/us/kindle-tailscale/bin" 1.0.0
serve 1.2.0
KTS_HEALTH_WAIT=5 sh "$PKG_DIR/launch.sh" update >/dev/null 2>&1
P=$R/mnt/us/kindle-tailscale/bin
check "programs: an install records version and SHA-256 of both programs" 'grep -qx "version 1.2.0" "$P/programs.sha256" && grep -qx "tailscale $(sha "$P/tailscale")" "$P/programs.sha256" && grep -qx "tailscaled $(sha "$P/tailscaled")" "$P/programs.sha256"'
check "programs: intact programs are ok" '[ "$(lib programs_state)" = ok ]'
: >"$STUB/calls"
KTS_HEALTH_WAIT=5 sh "$PKG_DIR/launch.sh" rollback 1.2.0 >"$R/out" 2>&1
check "programs: the newest version is installed and intact: nothing is downloaded" 'grep -q "1.2.0 is up to date" "$R/out" && ! grep -q "tailscale_1.2.0_arm.tgz" "$STUB/calls"'
check "programs: a kept version keeps its record" 'KTS_HEALTH_WAIT=5 sh "$PKG_DIR/launch.sh" rollback 1.0.0 >/dev/null 2>&1; [ -f "$P/programs.sha256" ] && grep -qx "version 1.0.0" "$P/programs.sha256" && [ "$(lib programs_state)" = ok ]'
serve 1.3.0
: >"$STUB/calls"
KTS_HEALTH_WAIT=5 sh "$PKG_DIR/launch.sh" rollback 1.3.0 >"$R/out" 2>&1
check "programs: another version is downloaded and checked" '[ "$(lib current_version)" = 1.3.0 ] && grep -q "tailscale_1.3.0_arm.tgz" "$STUB/calls" && [ "$(lib programs_state)" = ok ]'
# one changed byte (the stub still runs): the hash shows it
printf '#' >>"$P/tailscaled"
check "programs: one changed byte in tailscaled is damage" '[ "$(lib programs_state)" = broken ]'
check "programs: the answer is kept for the same files and session" '[ -f "$R/tmp/kindle-tailscale/progcheck" ] && [ "$(lib programs_state)" = broken ]'
: >"$STUB/calls"
KTS_HEALTH_WAIT=5 sh "$PKG_DIR/launch.sh" rollback 1.3.0 >"$R/out" 2>&1
check "programs: damaged programs of the chosen version are downloaded again" 'grep -q "damaged. They are downloaded again" "$R/out" && grep -q "tailscale_1.3.0_arm.tgz" "$STUB/calls" && [ "$(lib programs_state)" = ok ] && ! lib kept_versions | grep -qx 1.3.0'
check "programs: the damage is in the update log" 'grep -q "1.3.0 damaged, download 1.3.0" "$R/var/local/tailscale/update.log"'
rm -f "$P/tailscale"
check "programs: a missing tailscale (tailscaled there) is damage" '[ "$(lib programs_state)" = broken ]'
rm -f "$P/tailscaled"
check "programs: none at all is missing" '[ "$(lib programs_state)" = missing ]'
make_ts_stubs "$P" 1.3.0
rm -f "$P/programs.sha256"
check "programs: running programs without a record (before 0.12.1) are taken and recorded" '[ "$(lib programs_state)" = ok ] && grep -qx "version 1.3.0" "$P/programs.sha256"'
export AK_TOKEN=0123456789abcdef AK_PORT=45000 AK_API="$PKG_DIR/app/api.sh"
rm -rf "$STUB/net"
printf 'GET /api/versions?t=%s HTTP/1.1\r\nHost: 127.0.0.1:45000\r\n\r\n' "$AK_TOKEN" | sh "$PKG_DIR/appkit/server.sh" | tail -n 1 >"$R/versions.json"
check "programs: without Wi-Fi the versions answer has no newest version, the installed one and its state" 'grep -q "\"programs\":\"ok\",\"current\":\"1.3.0\",\"latest\":\"\"" "$R/versions.json" && grep -q "\"remote\":\[\]" "$R/versions.json"'
printf '#' >>"$P/tailscaled"
: >"$STUB/calls"
KTS_HEALTH_WAIT=5 sh "$PKG_DIR/launch.sh" rollback 1.3.0 >"$R/out" 2>&1
check "programs: damaged and without Wi-Fi: the download fails and says to check Wi-Fi" 'grep -q "Check Wi-Fi" "$R/out" && [ "$(lib programs_state)" != ok ]'
unset AK_TOKEN AK_PORT AK_API

setup auto_update
make_ts_stubs "$R/mnt/us/kindle-tailscale/bin" 1.0.0
mkdir -p "$R/mnt/us/kindle-tailscale"
echo "auto_update=weekly" >"$R/mnt/us/kindle-tailscale/settings.txt"
serve 1.2.0
KTS_HEALTH_WAIT=5 sh "$PKG_DIR/launch.sh" auto-update >/dev/null 2>&1
check "auto-update installs a newer version" '[ "$(lib current_version)" = 1.2.0 ]'
serve 1.4.0
KTS_HEALTH_WAIT=5 sh "$PKG_DIR/launch.sh" auto-update >/dev/null 2>&1
check "auto-update waits a week before the next check" '[ "$(lib current_version)" = 1.2.0 ]'
echo "auto_update=off" >"$R/mnt/us/kindle-tailscale/settings.txt"
rm -f "$R/var/local/tailscale/update.checked"
KTS_HEALTH_WAIT=5 sh "$PKG_DIR/launch.sh" auto-update >/dev/null 2>&1
check "auto_update=off does nothing" '[ "$(lib current_version)" = 1.2.0 ]'

# ---------------------------------------------------------------- KOReader proxy

LUAJIT=$(command -v luajit 2>/dev/null)
[ -z "$LUAJIT" ] && [ -x /mnt/us/koreader/luajit ] && LUAJIT=/mnt/us/koreader/luajit
if [ -n "$LUAJIT" ]; then
    setup koreader
    KO=$R/mnt/us/koreader
    mkdir -p "$KO/frontend"
    printf '#!/bin/sh\nexec "%s" "$@"\n' "$LUAJIT" >"$KO/luajit"
    chmod 755 "$KO/luajit"
    # A small stand-in for KOReader's serializer with the same output style.
    cat >"$KO/frontend/dump.lua" <<'LUA'
local function dump(v, indent, ordered)
    indent = indent or ""
    if type(v) == "string" then return string.format("%q", v) end
    if type(v) ~= "table" then return tostring(v) end
    local keys = {}
    for k in pairs(v) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    local out = { "{\n" }
    for _, k in ipairs(keys) do
        local key = type(k) == "string" and string.format("[%q]", k) or "[" .. tostring(k) .. "]"
        out[#out + 1] = indent .. "    " .. key .. " = " .. dump(v[k], indent .. "    ", ordered) .. ",\n"
    end
    out[#out + 1] = indent .. "}"
    return table.concat(out)
end
return dump
LUA
    printf -- '-- settings.reader.lua\nreturn {\n    ["font_size"] = 22,\n    ["http_proxy"] = "http://10.0.0.1:3128",\n    ["http_proxy_enabled"] = false,\n    ["opds_servers"] = {\n        [1] = {\n            ["title"] = "Books",\n            ["url"] = "http://bookserver:25600/opds",\n        },\n    },\n}\n' >"$KO/settings.reader.lua"
    cp "$KO/settings.reader.lua" "$R/original.lua"
    printf '#!/bin/sh\necho "  PID USER COMMAND"\n[ -f "$STUB/ko_running" ] && echo "  42 root ./luajit ./reader.lua"\nexit 0\n' >"$R/stubs/ps"
    chmod 755 "$R/stubs/ps"
    BK=$R/mnt/us/kindle-tailscale/koreader-backup

    check "KOReader proxy state is off at the start" '[ "$(lib koreader_proxy_state)" = off ]'
    touch "$STUB/ko_running"
    sh "$PKG_DIR/launch.sh" koreader-proxy-on >"$R/out" 2>&1
    check "a running KOReader is not changed" 'grep -q "Close KOReader first" "$R/out" && cmp -s "$KO/settings.reader.lua" "$R/original.lua"'
    rm -f "$STUB/ko_running"
    sh "$PKG_DIR/launch.sh" koreader-proxy-on >"$R/out" 2>&1
    check "proxy on sets the proxy" '[ "$(lib koreader_proxy_state)" = on ]'
    check "proxy on keeps the other settings" '"$LUAJIT" -e "local t=dofile(\"$KO/settings.reader.lua\") assert(t.font_size==22 and t.opds_servers[1].url==\"http://bookserver:25600/opds\")"'
    check "proxy on makes a time-stamped backup" 'cmp -s "$(ls "$BK"/settings.reader.lua.* | head -n 1)" "$R/original.lua"'
    check "proxy on stores the old values" 'grep -q "^proxy=s:http://10.0.0.1:3128" "$BK/proxy.prev"'
    sh "$PKG_DIR/launch.sh" koreader-proxy-on >/dev/null 2>&1
    check "a second proxy on keeps the first old values" 'grep -q "^proxy=s:http://10.0.0.1:3128" "$BK/proxy.prev"'
    sh "$PKG_DIR/launch.sh" koreader-proxy-off >"$R/out" 2>&1
    check "proxy off restores the old values" '"$LUAJIT" -e "local t=dofile(\"$KO/settings.reader.lua\") assert(t.http_proxy==\"http://10.0.0.1:3128\" and t.http_proxy_enabled==false and t.font_size==22)"'
    check "proxy off removes the stored old values" '[ ! -e "$BK/proxy.prev" ]'
    check "after proxy off the state is off" '[ "$(lib koreader_proxy_state)" = off ]'
    rm -f "$KO/settings.reader.lua"
    sh "$PKG_DIR/launch.sh" koreader-proxy-on >/dev/null 2>&1
    check "proxy on works without a settings file" '[ "$(lib koreader_proxy_state)" = on ]'
    sh "$PKG_DIR/launch.sh" koreader-proxy-off >/dev/null 2>&1
    check "proxy off removes keys that did not exist before" '"$LUAJIT" -e "local t=dofile(\"$KO/settings.reader.lua\") assert(t.http_proxy==nil and t.http_proxy_enabled==nil)"'
    printf 'return { broken =\n' >"$KO/settings.reader.lua"
    cp "$KO/settings.reader.lua" "$R/broken.lua"
    sh "$PKG_DIR/launch.sh" koreader-proxy-on >"$R/out" 2>&1
    check "a damaged settings file is left alone" 'cmp -s "$KO/settings.reader.lua" "$R/broken.lua" && grep -q "could not be changed" "$R/out"'
    i=0
    while [ "$i" -lt 7 ]; do
        touch "$BK/settings.reader.lua.2026010$i-000000"
        i=$((i + 1))
    done
    printf 'return {}\n' >"$KO/settings.reader.lua"
    sh "$PKG_DIR/launch.sh" koreader-proxy-on >/dev/null 2>&1
    printf 'return { ["opds_servers"] = { { ["title"] = "A", ["url"] = "http://bookserver:25600/opds", ["password"] = "secret" }, { ["url"] = "http://bad;x" } } }\n' >"$KO/settings.reader.lua"
    check "catalogs lists KOReader OPDS URLs without passwords" '[ "$(lib ko_lua catalogs)" = "$(printf "http://bookserver:25600/opds\nhttp://bad;x")" ] && ! lib ko_lua catalogs | grep -q secret'
    printf 'return {}\n' >"$KO/settings.reader.lua"
    check "only the 5 newest backups stay" '[ "$(ls "$BK"/settings.reader.lua.* | wc -l | tr -d " ")" -eq 5 ]'
else
    skip "KOReader proxy" "luajit"
fi

setup koreader_missing
sh "$PKG_DIR/launch.sh" koreader-proxy-on >"$R/out" 2>&1
check "proxy on without KOReader says so" 'grep -q "KOReader is not installed" "$R/out"'
check "state without KOReader is missing" '[ "$(lib koreader_proxy_state)" = missing ]'

# ---------------------------------------------------------------- languages

setup languages
mkdir -p "$R/mnt/us/kindle-tailscale" "$R/var/local/system"
echo "lang=auto" >"$R/mnt/us/kindle-tailscale/settings.txt"
printf 'LANG=de_DE.utf8\nLC_ALL=de_DE.utf8\n' >"$R/var/local/system/locale"
check "lang=auto follows a German Kindle" '[ "$(lib lang)" = de ]'
printf 'LANG=fr_FR.utf8\n' >"$R/var/local/system/locale"
check "lang=auto falls back to English for a language without a file" '[ "$(lib lang)" = en ]'
rm -f "$R/var/local/system/locale"
check "lang=auto without a locale file is English" '[ "$(lib lang)" = en ]'
echo "lang=de" >"$R/mnt/us/kindle-tailscale/settings.txt"
check "msg fills placeholders" '[ "$(lib msg downloading_tailscale_about_33_mb 9.9.9)" = "Lade Tailscale 9.9.9 (etwa 33 MB) ..." ]'
check "msg survives an argument with a placeholder in it" '[ "$(lib msg status_state "{1}")" = "Tailscale: {1}" ]'
check "msg falls back to the key" '[ "$(lib msg no_such_key_here)" = no_such_key_here ]'
check "lang accepts only languages with a file" '! lib valid_setting lang fr && lib valid_setting lang de && lib valid_setting lang auto'
check "languages lists every language file" '[ "$(lib languages | cut -d" " -f1 | tr "\n" " ")" = "de en " ]'
lib write_i18n_js >"$R/i18n.js"
check "i18n.js defines AK_I18N with all languages" 'grep -q "^var AK_I18N = {\"de\":{" "$R/i18n.js" && grep -q ",\"en\":{" "$R/i18n.js"'
check "i18n.js has the texts of the kit" 'grep -q "\"kit.folderChoose\":\"Diesen Ordner wählen\"" "$R/i18n.js"'
if command -v node >/dev/null 2>&1; then
    check "i18n.js is valid JavaScript" 'node -e "eval(require(\"fs\").readFileSync(process.argv[1],\"utf8\"))" "$R/i18n.js"'
else
    skip "languages: i18n.js is valid JavaScript" "node"
fi
check "all language files are complete" 'sh "$REPO/tests/check-i18n.sh" >/dev/null'

# ---------------------------------------------------------------- quick actions

setup quick
make_ts_stubs "$R/mnt/us/kindle-tailscale/bin" "$PIN"
sh "$PKG_DIR/install.sh" >/dev/null 2>&1
sh "$PKG_DIR/launch.sh" quick-on >"$R/out" 2>&1
check "quick-on adds the 7 single entries" '[ "$(ls "$R/mnt/us/documents" | grep -c "^kts-.*\.sh$")" -eq 8 ]'
check "quick-on is stored in the settings" 'grep -q "^quick_actions=on" "$R/mnt/us/kindle-tailscale/settings.txt"'
mkdir -p "$R/mnt/us/documents/kts-start.sh.sdr"
sh "$PKG_DIR/launch.sh" quick-off >"$R/out" 2>&1
sh "$PKG_DIR/launch.sh" quick start,status >/dev/null 2>&1
check "quick with a list adds only those entries" '[ "$(ls "$R/mnt/us/documents" | grep "^kts-.*\.sh$" | tr "\n" " ")" = "kts-app.sh kts-start.sh kts-status.sh " ]'
check "quick list is stored in the settings" 'grep -q "^quick_actions=start,status" "$R/mnt/us/kindle-tailscale/settings.txt"'
for bad in "start,,stop" ",start" "start;reboot" "reboot" ""; do
    check "quick list '$bad' is rejected" "! lib valid_setting quick_actions '$bad'"
done
sh "$PKG_DIR/launch.sh" quick-off >"$R/out" 2>&1
check "quick-off keeps only the app entry" '[ "$(ls "$R/mnt/us/documents" | grep "^kts-")" = kts-app.sh ]'
sh "$PKG_DIR/install.sh" upgrade >/dev/null 2>&1
check "an upgrade keeps quick actions hidden" '[ "$(ls "$R/mnt/us/documents" | grep "^kts-")" = kts-app.sh ]'

# ---------------------------------------------------------------- app server

setup server
make_ts_stubs "$R/mnt/us/kindle-tailscale/bin" "$PIN"
cp "$PKG_DIR/settings.default" "$R/mnt/us/kindle-tailscale/settings.txt"
export AK_TOKEN=0123456789abcdef AK_PORT=45000 AK_API="$PKG_DIR/app/api.sh"
req() {
    # req TARGET [EXTRA HEADER] prints the response of the app server
    { printf 'GET %s HTTP/1.1\r\nHost: %s\r\n' "$1" "${HOST_HDR:-127.0.0.1:45000}"
      [ -n "${2:-}" ] && printf '%s\r\n' "$2"
      printf '\r\n'; } | sh "$PKG_DIR/appkit/server.sh"
}
code() { req "$@" | head -n 1 | cut -d" " -f2; }
hx() { printf '%s' "$1" | od -An -tx1 | tr -d ' \n'; }
check "status with token answers 200" '[ "$(code "/api/status?t=$AK_TOKEN")" = 200 ]'
req "/api/status?t=$AK_TOKEN" | tail -n 1 >"$R/status.json"
check "status is JSON with the fields of the app" 'grep -q "^{\"ok\":true,\"package\":" "$R/status.json" && grep -q "\"quick_actions\":\"\"" "$R/status.json" && grep -q "\"state\":\"Stopped\"" "$R/status.json"'
if command -v python3 >/dev/null 2>&1; then
    check "status parses as JSON" 'python3 -I -c "import json,sys; json.load(open(sys.argv[1]))" "$R/status.json"'
else
    skip "app server: status parses as JSON" "python3"
fi
check "a wrong token is refused" '[ "$(code "/api/status?t=ffff")" = 403 ]'
check "a missing token is refused" '[ "$(code "/api/status")" = 403 ]'
check "a request with an Origin header is refused" '[ "$(code "/api/status?t=$AK_TOKEN" "Origin: http://evil.example")" = 403 ]'
HOST_HDR=evil.example:45000
check "a foreign Host header is refused" '[ "$(code "/api/status?t=$AK_TOKEN")" = 403 ]'
HOST_HDR=""
check "POST is refused" '[ "$(printf "POST /api/start?t=%s HTTP/1.1\r\nHost: 127.0.0.1:45000\r\n\r\n" "$AK_TOKEN" | sh "$PKG_DIR/appkit/server.sh" | head -n 1 | cut -d" " -f2)" = 405 ]'
check "an unknown action is refused" '[ "$(code "/api/reboot?t=$AK_TOKEN")" = 404 ]'
check "a path outside /api is refused" '[ "$(code "/etc/passwd?t=$AK_TOKEN")" = 404 ]'
check "set lang=de works" '[ "$(code "/api/set?k=lang&v=de&t=$AK_TOKEN")" = 200 ] && grep -q "^lang=de" "$R/mnt/us/kindle-tailscale/settings.txt"'
check "set of another key is refused" '[ "$(code "/api/set?k=proxy&v=x&t=$AK_TOKEN")" = 400 ]'
check "set of an invalid value is refused" '[ "$(code "/api/set?k=ssh&v=maybe&t=$AK_TOKEN")" = 400 ]'
check "quick on via the app adds the entries" '[ "$(code "/api/quick?v=on&t=$AK_TOKEN")" = 200 ] && [ -f "$R/mnt/us/documents/kts-start.sh" ]'
check "quick list via the app" '[ "$(code "/api/quick?v=stop,update&t=$AK_TOKEN")" = 200 ] && [ -f "$R/mnt/us/documents/kts-stop.sh" ] && [ ! -e "$R/mnt/us/documents/kts-start.sh" ]'
check "quick with a bad list is refused" '[ "$(code "/api/quick?v=stop,reboot&t=$AK_TOKEN")" = 400 ]'
sleep 30 &
echo $! >"$R/tmp/kindle-tailscale/job.pid"
check "a second action while one runs answers 409" '[ "$(code "/api/stop?t=$AK_TOKEN")" = 409 ]'
kill "$(cat "$R/tmp/kindle-tailscale/job.pid")" 2>/dev/null
wait 2>/dev/null
check "an action starts as a job" '[ "$(code "/api/taildrop?t=$AK_TOKEN")" = 202 ] && [ "$(cat "$R/tmp/kindle-tailscale/job.name")" = taildrop ]'
check "probe refuses a URL that is not hex" '[ "$(code "/api/probe?u=http://x&t=$AK_TOKEN")" = 400 ]'
check "probe refuses a non-http URL" '[ "$(code "/api/probe?u=$(printf "ftp://x" | od -An -tx1 | tr -d " \n")&t=$AK_TOKEN")" = 400 ]'
check "probe refuses shell characters" '[ "$(code "/api/probe?u=$(printf "http://x;reboot" | od -An -tx1 | tr -d " \n")&t=$AK_TOKEN")" = 400 ]'
printf '#!/bin/sh\necho "curl $*" >>"$STUB/calls"\nprintf 401\n' >"$R/stubs/curl"
check "probe fetches through the local proxy" '[ "$(code "/api/probe?u=$(printf "http://bookserver:25600/opds" | od -An -tx1 | tr -d " \n")&t=$AK_TOKEN")" = 200 ] && grep -q "curl .*-x http://127.0.0.1:1055 .*http://bookserver:25600/opds" "$STUB/calls"'
check "done marks the assistant as finished" '[ "$(code "/api/done?t=$AK_TOKEN")" = 200 ] && grep -q "^onboarding=done" "$R/mnt/us/kindle-tailscale/settings.txt"'
check "catalogs without KOReader is an empty list" 'req "/api/catalogs?t=$AK_TOKEN" | tail -n 1 | grep -q "\"catalogs\":\[\]"'
check "set hostname via the app" '[ "$(code "/api/set?k=hostname&v=kindle-MaxMustermann&t=$AK_TOKEN")" = 200 ] && grep -q "^hostname=kindle-MaxMustermann" "$R/mnt/us/kindle-tailscale/settings.txt"'
check "logout runs as a job" '[ "$(code "/api/logout?t=$AK_TOKEN")" = 202 ] && [ "$(cat "$R/tmp/kindle-tailscale/job.name")" = logout ]'
n=0
while kill -0 "$(cat "$R/tmp/kindle-tailscale/job.pid")" 2>/dev/null && [ "$n" -lt 40 ]; do sleep 1; n=$((n + 1)); done
echo Running >"$STUB/state"; touch "$STUB/expiry"
check "status reports the key expiry" 'lib key_expiry | grep -qx "2027-06-01T10:00:00Z"'
# The app's status took about 4 s on a Paperwhite 4: six starts of the
# tailscale program (0.25 s each). Now one status --json for state,
# address, tag and expiry, and the version once per program file.
touch "$STUB/tagged"
SJ=$(lib self_status)
check "status fields from one status --json: state, IPv4 (not the IPv6 first), tag, key expiry" '[ "$(lib state_of "$SJ")" = Running ] && [ "$(lib ip4_of "$SJ")" = 100.64.0.1 ] && lib tagged_of "$SJ" && [ "$(lib expiry_of "$SJ")" = "2027-06-01T10:00:00Z" ]'
req "/api/status?t=$AK_TOKEN" >/dev/null
: >"$STUB/runs"
req "/api/status?t=$AK_TOKEN" | tail -n 1 >"$R/status.json"
check "a status of a running Tailscale starts the tailscale program once" '[ "$(cat "$STUB/runs")" = "status --json --peers=false" ]'
check "that status has state, address, tag, expiry and version" 'grep -q "\"binaries\":true,\"running\":true,\"state\":\"Running\",\"ip\":\"100.64.0.1\"" "$R/status.json" && grep -q "\"ts_version\":\"$PIN\"" "$R/status.json" && grep -q "\"tagged\":true,\"key_expiry\":\"2027-06-01T10:00:00Z\"" "$R/status.json"'
make_ts_stubs "$R/newbin" 9.9.9
mv -f "$R/newbin/tailscale" "$R/mnt/us/kindle-tailscale/bin/tailscale"
check "a new tailscale program: the status reads its version again" 'req "/api/status?t=$AK_TOKEN" | tail -n 1 | grep -q "\"ts_version\":\"9.9.9\""'
make_ts_stubs "$R/newbin" "$PIN"
mv -f "$R/newbin/tailscale" "$R/mnt/us/kindle-tailscale/bin/tailscale"
rm -f "$STUB/expiry" "$STUB/tagged"
check "without tag and expiry the status says so" 'req "/api/status?t=$AK_TOKEN" | tail -n 1 | grep -q "\"tagged\":false,\"key_expiry\":\"\""'
check "closing the expiry note stores the date" '[ "$(code "/api/set?k=expiry_note&v=2027-06-01&t=$AK_TOKEN")" = 200 ] && grep -q "^expiry_note=2027-06-01" "$R/mnt/us/kindle-tailscale/settings.txt"'
check "a bad expiry_note value is refused" '[ "$(code "/api/set?k=expiry_note&v=x;y&t=$AK_TOKEN")" = 400 ]'
check "no key expiry is reported when it is off" '[ -z "$(lib key_expiry)" ]'
check "set of an invalid hostname is refused" '[ "$(code "/api/set?k=hostname&v=-bad&t=$AK_TOKEN")" = 400 ]'
check "status reports the TUN reason" 'req "/api/status?t=$AK_TOKEN" | tail -n 1 | grep -Eq "\"tun_reason\":\"(ok|builtin|no_match|checksum|insmod_failed|not_tried)\""'
check "status reports the tun module setting, the TUN of the system and the kernel" 'req "/api/status?t=$AK_TOKEN" | tail -n 1 | grep "\"tun_module\":\"auto\",\"tun_system\":\"none\",\"custom_ko\":\"\"" | grep -q "\"kernel\":\"4.1.15-lab126\",\"kernel_short\":\"4.1\""'
check "set tun_module=off works, tun_module=x is refused" '[ "$(code "/api/set?k=tun_module&v=off&t=$AK_TOKEN")" = 200 ] && grep -qx "tun_module=off" "$R/mnt/us/kindle-tailscale/settings.txt" && [ "$(code "/api/set?k=tun_module&v=x&t=$AK_TOKEN")" = 400 ] && [ "$(code "/api/set?k=tun_module&v=auto&t=$AK_TOKEN")" = 200 ]'
mkdir -p "$R/mnt/us/mods" "$R/proc"
cp "$REPO/package/kmod/4.1.15-lab126_a45d9def/tun.ko" "$R/mnt/us/mods/tun.ko"
echo "not a module" >"$R/mnt/us/mods/notes.ko"
: >"$R/mnt/us/mods/readme.txt"
cp "$REPO/package/kmod/4.1.15-lab126_a45d9def/proc_version" "$R/proc/version"
check "kofiles lists the .ko files of a folder with vermagic and the check" 'req "/api/kofiles?p=$(hx /mnt/us/mods)&t=$AK_TOKEN" | tail -n 1 | grep "\"name\":\"notes.ko\",\"size\":13,\"vermagic\":\"\",\"fit\":\"notelf\"" | grep "\"name\":\"tun.ko\",\"size\":36044,\"vermagic\":\"4.1.15-lab126 SMP preempt mod_unload modversions ARMv7 p2v8\",\"fit\":\"ok\"" | grep -qv readme'
check "kofiles refuses a folder outside /mnt/us" '[ "$(code "/api/kofiles?p=$(hx /etc)&t=$AK_TOKEN")" = 400 ]'
check "kouse refuses a file that is no kernel module" 'req "/api/kouse?p=$(hx /mnt/us/mods/notes.ko)&t=$AK_TOKEN" | tail -n 1 | grep -q "\"error\":\"notelf\"" && [ ! -e "$R/var/local/kindle-tailscale/kmod/custom" ]'
check "kouse refuses a path outside /mnt/us and other names" '[ "$(code "/api/kouse?p=$(hx /etc/tun.ko)&t=$AK_TOKEN")" = 400 ] && [ "$(code "/api/kouse?p=$(hx /mnt/us/mods/readme.txt)&t=$AK_TOKEN")" = 400 ] && [ "$(code "/api/kouse?p=$(hx /mnt/us/../etc/x.ko)&t=$AK_TOKEN")" = 400 ]'
check "kouse stores a module that fits and the status names it" 'req "/api/kouse?p=$(hx /mnt/us/mods/tun.ko)&t=$AK_TOKEN" | tail -n 1 | grep "\"tun_module\":\"custom\"" | grep "\"custom_ko\":\"tun.ko\"" | grep -q "\"custom_same_kernel\":true" && cmp -s "$R/var/local/kindle-tailscale/kmod/custom/tun.ko" "$R/mnt/us/mods/tun.ko"'
check "mkdir and rename of the folder picker are routed (kit 2)" '[ "$(code "/api/mkdir?p=$(hx /mnt/us/mods)&n=$(hx Neu)&t=$AK_TOKEN")" = 200 ] && [ -d "$R/mnt/us/mods/Neu" ] && [ "$(code "/api/rename?p=$(hx /mnt/us/mods/Neu)&n=$(hx Alt)&t=$AK_TOKEN")" = 200 ] && [ -d "$R/mnt/us/mods/Alt" ]'
# The URLs that the kit's page builds for New folder and Rename (vendored
# tests/kit-web.js) through this app's server: kit 2.1 fixed the clash of
# the cache buster with the name parameter n ("This name is not allowed").
if command -v node >/dev/null 2>&1; then
    KIT_URL_LOG=$R/urls.txt node "$HERE/kit-web.js" "$REPO/package/appkit/web/appkit.js" >/dev/null 2>&1
    mkdir -p "$R/mnt/us/music"
    preq() {
        _u=$(sed -n "/^$1 /{s|^$1 http://127\.0\.0\.1:45000||;s|t=abc|t=$AK_TOKEN|;p;}" "$R/urls.txt")
        [ -n "$_u" ] || return 1
        req "$_u" | tail -n 1
    }
    check "New folder and Rename of the page work through the app server (test, Testordner, Neue Bücher 2)" '[ "$(preq mkdir-test)" = "{\"ok\":true,\"path\":\"/mnt/us/music/test\"}" ] && [ "$(preq mkdir-Testordner)" = "{\"ok\":true,\"path\":\"/mnt/us/music/Testordner\"}" ] && [ "$(preq rename-Testordner)" = "{\"ok\":true,\"path\":\"/mnt/us/music/Neue Bücher 2\"}" ] && [ -d "$R/mnt/us/music/test" ] && [ -d "$R/mnt/us/music/Neue Bücher 2" ] && [ ! -e "$R/mnt/us/music/Testordner" ]'
else
    skip "app server: New folder and Rename of the page" "node"
fi
check "hints-reset shows the notes again" 'lib set_setting taildrop_note done && req "/api/hints-reset?t=$AK_TOKEN" | tail -n 1 | grep -q "\"taildrop_note\":\"again\"" && grep -qx "taildrop_note=again" "$R/mnt/us/kindle-tailscale/settings.txt"'
check "set taildrop_note accepts show, done, again only" '[ "$(code "/api/set?k=taildrop_note&v=again&t=$AK_TOKEN")" = 200 ] && [ "$(code "/api/set?k=taildrop_note&v=x&t=$AK_TOKEN")" = 400 ]'
lib set_setting taildrop_note show
rm -rf "$R/var/local/kindle-tailscale/kmod/custom" "$R/proc/version"
lib set_setting tun_module auto
check "report runs as a job" '[ "$(code "/api/report?t=$AK_TOKEN")" = 202 ] && [ "$(cat "$R/tmp/kindle-tailscale/job.name")" = report ]'
n=0
while kill -0 "$(cat "$R/tmp/kindle-tailscale/job.pid")" 2>/dev/null && [ "$n" -lt 20 ]; do sleep 1; n=$((n + 1)); done
check "kmod-fetch runs as a job" '[ "$(code "/api/kmod-fetch?t=$AK_TOKEN")" = 202 ] && [ "$(cat "$R/tmp/kindle-tailscale/job.name")" = kmod-fetch ]'
n=0
while kill -0 "$(cat "$R/tmp/kindle-tailscale/job.pid")" 2>/dev/null && [ "$n" -lt 20 ]; do sleep 1; n=$((n + 1)); done
check "status reports the mode setting" 'req "/api/status?t=$AK_TOKEN" | tail -n 1 | grep -q "\"mode_setting\":\"auto\""'
for m in tun userspace auto; do
    check "set mode=$m via the app" '[ "$(code "/api/set?k=mode&v='"$m"'&t=$AK_TOKEN")" = 200 ] && grep -q "^mode='"$m"'\$" "$R/mnt/us/kindle-tailscale/settings.txt" && req "/api/status?t=$AK_TOKEN" | tail -n 1 | grep -q "\"mode_setting\":\"'"$m"'\""'
done
for bad in kernel TUN ""; do
    check "set mode='$bad' is refused" '[ "$(code "/api/set?k=mode&v='"$bad"'&t=$AK_TOKEN")" = 400 ] && grep -q "^mode=auto\$" "$R/mnt/us/kindle-tailscale/settings.txt"'
done
check "a mode value with shell characters is refused" '[ "$(code "/api/set?k=mode&v=userspace;reboot&t=$AK_TOKEN")" = 400 ] && grep -q "^mode=auto\$" "$R/mnt/us/kindle-tailscale/settings.txt"'
check "status reports the Taildrop folder" 'req "/api/status?t=$AK_TOKEN" | tail -n 1 | grep -q "\"taildrop_dir\":\"/mnt/us/taildrop\",\"taildrop_note\":\"show\""'
check "set taildrop_dir with a hex path" '[ "$(code "/api/set?k=taildrop_dir&v=$(hx /mnt/us/documents/Taildrop/)&t=$AK_TOKEN")" = 200 ] && grep -qx "taildrop_dir=/mnt/us/documents/Taildrop" "$R/mnt/us/kindle-tailscale/settings.txt" && grep -qx "taildrop_note=done" "$R/mnt/us/kindle-tailscale/settings.txt"'
ln -s /etc "$R/mnt/us/outside"
for bad in /etc "/mnt/us/../etc" "/mnt/us/a:b" "/mnt/us/a|b" "/mnt/us/Neu " /mnt/us/outside /mnt/us/outside/new; do
    check "set taildrop_dir '$bad' is refused" '[ "$(code "/api/set?k=taildrop_dir&v=$(hx "'"$bad"'")&t=$AK_TOKEN")" = 400 ] && grep -qx "taildrop_dir=/mnt/us/documents/Taildrop" "$R/mnt/us/kindle-tailscale/settings.txt"'
done
rm -f "$R/mnt/us/outside"
check "set taildrop_dir with spaces and umlauts (hex) is stored exactly and reported" '[ "$(code "/api/set?k=taildrop_dir&v=$(hx "/mnt/us/Neue Bücher")&t=$AK_TOKEN")" = 200 ] && grep -qxF "taildrop_dir=/mnt/us/Neue Bücher" "$R/mnt/us/kindle-tailscale/settings.txt" && req "/api/status?t=$AK_TOKEN" | tail -n 1 | grep -qF "\"taildrop_dir\":\"/mnt/us/Neue Bücher\""'
lib set_setting taildrop_dir /mnt/us/documents/Taildrop
check "set taildrop_dir without hex is refused" '[ "$(code "/api/set?k=taildrop_dir&v=/mnt/us/x&t=$AK_TOKEN")" = 400 ]'
: >"$R/mnt/us/afile"
check "set taildrop_dir to a file is refused" 'req "/api/set?k=taildrop_dir&v=$(hx /mnt/us/afile)&t=$AK_TOKEN" | tail -n 1 | grep -q "\"error\":\"notdir\""'
check "set taildrop_note done" '[ "$(code "/api/set?k=taildrop_note&v=done&t=$AK_TOKEN")" = 200 ] && [ "$(code "/api/set?k=taildrop_note&v=x&t=$AK_TOKEN")" = 400 ]'
mkdir -p "$R/mnt/us/documents/Books" "$R/mnt/us/.hidden"
check "dirs lists the folders for the folder picker" 'req "/api/dirs?p=$(hx /mnt/us)&t=$AK_TOKEN" | tail -n 1 | grep "\"path\":\"/mnt/us\",\"parent\":null,\"fixed\":true,\"dirs\":\[\"documents\"," | grep -v hidden | grep -qv afile'
check "dirs refuses a path outside /mnt/us" '[ "$(code "/api/dirs?p=$(hx /etc)&t=$AK_TOKEN")" = 400 ]'
echo Running >"$STUB/state"
touch "$STUB/taildrop_slow" "$STUB/daemon"
echo 999999 >"$R/tmp/kindle-tailscale/tailscaled.pid"
sleep 60 &
echo $! >"$R/tmp/kindle-tailscale/tailscaled.pid"
DAEMON_STUB=$!
code "/api/taildrop?t=$AK_TOKEN" >/dev/null
sleep 2
JOB=$(cat "$R/tmp/kindle-tailscale/job.pid")
check "the taildrop job runs" 'kill -0 "$JOB" 2>/dev/null'
code "/api/cancel?t=$AK_TOKEN" >/dev/null
sleep 2
check "cancel ends the taildrop job" '! kill -0 "$JOB" 2>/dev/null'
check "cancel says so" 'grep -q "abgebrochen" "$R/tmp/kindle-tailscale/job.out"'
kill "$DAEMON_STUB" 2>/dev/null
rm -f "$STUB/taildrop_slow"
unset AK_TOKEN AK_PORT AK_API

# ---------------------------------------------------------------- short login link

# The short link of the login (lib.sh "short link", launch.sh
# shortlink-serve, app/shortlink-http.sh) and the confirmation of the
# account after it; the disconnect glitch of 2026-12-14.
setup shortlink
make_ts_stubs "$R/mnt/us/kindle-tailscale/bin" "$PIN"
cp "$PKG_DIR/settings.default" "$R/mnt/us/kindle-tailscale/settings.txt"
# Wi-Fi 10.0.2.15/24 (ip), a firewall that keeps its rules (iptables),
# nothing listens (netstat), a listener that waits (tcpsvd).
echo "10.0.2.15/24" >"$STUB/wlan"
cat >"$R/stubs/ip" <<'EOF'
#!/bin/sh
[ -f "$STUB/wlan" ] && printf '3: wlan0    inet %s brd 10.0.2.255 scope global wlan0\\       valid_lft forever\n' "$(cat "$STUB/wlan")"
exit 0
EOF
cat >"$R/stubs/iptables" <<'EOF'
#!/bin/sh
echo "iptables $*" >>"$STUB/calls"
op=$1; shift
case "$op" in
    -L) [ ! -e "$KT_ROOT/proc/net/no_netfilter" ] ;;
    -I|-A) echo "$*" >>"$STUB/rules" ;;
    -C) grep -qxF -- "$*" "$STUB/rules" 2>/dev/null ;;
    -D) grep -qxF -- "$*" "$STUB/rules" 2>/dev/null || exit 1
        awk -v r="$*" '$0 == r && !d { d = 1; next } { print }' "$STUB/rules" >"$STUB/rules.n"
        mv "$STUB/rules.n" "$STUB/rules" ;;
esac
EOF
printf '#!/bin/sh\ncat "$STUB/listen" 2>/dev/null\n' >"$R/stubs/netstat"
printf '#!/bin/sh\necho "tcpsvd $*" >>"$STUB/calls"\nexec sleep 300\n' >"$R/stubs/tcpsvd"
chmod 755 "$R/stubs/ip" "$R/stubs/iptables" "$R/stubs/netstat" "$R/stubs/tcpsvd"
SLD=$R/tmp/kindle-tailscale/shortlink
LOGIN=https://login.tailscale.com/a/0123456789abcdef
RULE="-i wlan0 -p tcp -s 10.0.2.0/24 -d 10.0.2.15 --dport 8765 -j ACCEPT"

# A running "tailscaled" that needs a login, and its login link.
mkdir -p "$R/tmp/kindle-tailscale" "$R/var/local/tailscale"
sleep 600 &
echo $! >"$R/tmp/kindle-tailscale/tailscaled.pid"
touch "$STUB/daemon"
echo NeedsLogin >"$STUB/state"
echo "$LOGIN" >"$R/mnt/us/kindle-tailscale/login-url.txt"

check "no code generator is left (fixed address /tslogin)" '! grep -q "sl_code\|SL_ALPHABET\|SL_MAX_FAILS" "$PKG_DIR/lib.sh" "$PKG_DIR/launch.sh" "$PKG_DIR/app/shortlink-http.sh"'
check "addresses: network, subnet and mask" '[ "$(lib ip_net 10.0.2.15 24)" = 10.0.2.0 ] && [ "$(lib ip_net 172.20.5.9 20)" = 172.20.0.0 ] && [ "$(lib ip_net 172.20.37.9 20)" = 172.20.32.0 ] && [ "$(lib ip_net 192.168.1.200 25)" = 192.168.1.128 ] && lib ip_in_net 10.0.2.2 10.0.2.0 24 && ! lib ip_in_net 10.0.3.2 10.0.2.0 24 && ! lib ip_in_net 10.0.2.256 10.0.2.0 24 && [ "$(lib mask_prefix 255.255.240.0)" = 20 ]'
check "Wi-Fi address: 10.0.2.15/24" '[ "$(lib wifi_addr)" = "10.0.2.15 24" ]'
echo "203.0.113.7/24" >"$STUB/wlan"
check "Wi-Fi address: a public address is refused" '! lib wifi_addr'
echo "10.1.2.3/8" >"$STUB/wlan"
check "Wi-Fi address: a network larger than /16 is refused" '! lib wifi_addr'
rm -f "$STUB/wlan"
printf '#!/bin/sh\nprintf "wlan0 Link encap:Ethernet\\n inet addr:192.168.1.23  Bcast:192.168.1.255  Mask:255.255.255.0\\n"\n' >"$R/stubs/ifconfig"
chmod 755 "$R/stubs/ifconfig"
check "Wi-Fi address: from ifconfig when ip has none" '[ "$(lib wifi_addr)" = "192.168.1.23 24" ]'
rm -f "$R/stubs/ifconfig"
check "Wi-Fi address: none without Wi-Fi" '! lib wifi_addr'
echo "10.0.2.15/24" >"$STUB/wlan"

check "login links: Tailscale's" 'lib valid_login_url "$LOGIN" && [ "$(lib login_host_of "$LOGIN")" = login.tailscale.com ]'
for bad in "http://login.tailscale.com/a/0123" "https://login.tailscale.com.evil.example/a/0123" "https://evil.example/a/0123" "https://login.tailscale.com/a/01<b>" "https://login.tailscale.com/" "https://user@login.tailscale.com/a/1" "https://login.tailscale.com/a/x y"; do
    check "login links: '$bad' is refused" '! lib valid_login_url "'"$bad"'"'
done
lib set_setting extra_up_args "--login-server=http://127.0.0.1:18090"
check "login links: the configured login server (Headscale) too, only that one" 'lib valid_login_url http://127.0.0.1:18090/register/hskey-authreq-Ab12_x && lib valid_login_url "$LOGIN" && ! lib valid_login_url http://127.0.0.1:18091/register/x && ! lib valid_login_url https://127.0.0.1:18090/register/x'
lib set_setting extra_up_args "--login-server https://hs.demo.example/ --accept-routes"
check "login links: --login-server with a space and a path" 'lib valid_login_url https://hs.demo.example/register/x && ! lib valid_login_url http://hs.demo.example/register/x'
lib set_setting extra_up_args ""

# The controller: ready, the firewall rule, the listener on the Wi-Fi
# address only.
slwait() { # STATE SECONDS
    _w=0
    while [ "$(cat "$SLD/state" 2>/dev/null)" != "$1" ] && [ "$_w" -lt "$2" ]; do sleep 1; _w=$((_w + 1)); done
    [ "$(cat "$SLD/state" 2>/dev/null)" = "$1" ]
}
slpid() { cat "$SLD/$1" 2>/dev/null; }
alive() { [ -n "$1" ] && kill -0 "$1" 2>/dev/null; }
hreq() { # PATH [FROM] [METHOD]: one request to the short link, the answer
    # (busybox tcpsvd names the caller in TCPREMOTEADDR=ip:port)
    printf '%s %s HTTP/1.1\r\nHost: 10.0.2.15:8765\r\nUser-Agent: test\r\n\r\n' "${3:-GET}" "$1" |
        TCPREMOTEADDR=${2:-10.0.2.2}:40123 sh "$PKG_DIR/app/shortlink-http.sh"
}
hcode() { hreq "$@" | head -n 1 | cut -d" " -f2; }
slstart() { # [ARGS]: a new link
    : >"$STUB/rules"
    sh "$PKG_DIR/launch.sh" shortlink-serve "$@" >/dev/null 2>&1 &
    SLC=$!
    slwait ready 10
}
slgone() { # no listener, no rule, no controller, no ticket
    ! alive "$1" && ! alive "$2" && [ ! -s "$STUB/rules" ] && [ ! -e "$SLD/ticket" ] && [ ! -e "$SLD/tcpsvd.pid" ]
}

check "short link: ready within 10 s" 'slstart'
TCP=$(slpid tcpsvd.pid)
check "short link: the firewall opens one port, for the own subnet, on the Wi-Fi address only" '[ "$(cat "$STUB/rules")" = "INPUT $RULE" ]'
check "short link: the listener binds the Wi-Fi address (not 0.0.0.0), port 8765" 'grep -q "^tcpsvd -c 8 -C 4 10.0.2.15 8765 sh .*/app/shortlink-http.sh" "$STUB/calls" && alive "$TCP"'
check "short link: the ticket for one use is there, nothing on USB storage" '[ -e "$SLD/ticket" ] && ! grep -rq "tslogin" "$R/mnt/us" 2>/dev/null'
export AK_TOKEN=0123456789abcdef AK_PORT=45000 AK_API="$PKG_DIR/app/api.sh"
req "/api/status?t=$AK_TOKEN" | tail -n 1 >"$R/status.json"
check "status: the short link /tslogin, its id (end time), target and time" 'grep -q "\"short\":{\"state\":\"ready\",\"link\":\"http://10.0.2.15:8765/tslogin\",\"id\":\"$(cat "$SLD/expires")\",\"left\":[0-9]*,\"host\":\"login.tailscale.com\",\"reason\":\"\"}" "$R/status.json" && grep -q "\"login_url\":\"$LOGIN\",\"login_host\":\"login.tailscale.com\"" "$R/status.json"'
check "status: the short link has no code field" '! grep -q "\"short\":{[^}]*\"code\"" "$R/status.json"'
if command -v python3 >/dev/null 2>&1; then
    check "status with a short link parses as JSON" 'python3 -I -c "import json,sys; json.load(open(sys.argv[1]))" "$R/status.json"'
else
    skip "short link: status parses as JSON" "python3"
fi
check "request from another subnet: 403, the link stays" '[ "$(hcode /tslogin 10.0.3.9)" = 403 ] && [ -e "$SLD/ticket" ]'
check "POST: 405, the link stays" '[ "$(hcode /tslogin 10.0.2.2 POST)" = 405 ] && [ -e "$SLD/ticket" ]'
check "other paths: 404, nothing counted, the link stays" '[ "$(hcode /favicon.ico)" = 404 ] && [ "$(hcode /)" = 404 ] && [ "$(hcode /abcde)" = 404 ] && [ "$(hcode /tslogin2)" = 404 ] && [ "$(hcode /x/tslogin)" = 404 ] && [ ! -e "$SLD/fails" ] && [ -e "$SLD/ticket" ] && [ "$(cat "$SLD/state")" = ready ]'
i=0
while [ "$i" -lt 12 ]; do hcode "/wrong$i" >/dev/null; i=$((i + 1)); done
check "many other paths do not close the link (no wrong-code counter)" '[ "$(cat "$SLD/state")" = ready ] && [ -e "$SLD/ticket" ]'
hreq "/TSLogin/?x=1" >"$R/answer"
check "/tslogin (any case, with /): 302 to the login link, nothing else" 'head -n 1 "$R/answer" | grep -q "^HTTP/1.0 302 Found" && [ "$(grep -c "^Location:" "$R/answer")" = 1 ] && grep -q "^Location: $LOGIN$(printf "\r")\$" "$R/answer" && grep -q "Cache-Control: no-store" "$R/answer"'
check "the page names the target" 'grep -q "Continue to the login at <a href=\"$LOGIN\">login.tailscale.com</a>" "$R/answer"'
check "before the link leaves: shields up, the login waits for a confirmation" 'grep -q "^set --shields-up=true" "$STUB/calls" && [ -f "$R/var/local/tailscale/login-confirm" ]'
check "the link works once: the second request gets 410" '[ "$(hcode /tslogin)" = 410 ]'
check "after the use: listener, firewall rule and ticket gone within 3 s" 'n=0; while [ -e "$SLD/tcpsvd.pid" ] && [ $n -lt 6 ]; do sleep 1; n=$((n + 1)); done; slgone "$TCP" && [ "$(cat "$SLD/state")" = used ]'
check "the controller waits for the login (no listener)" 'alive "$SLC" && [ ! -e "$SLD/tcpsvd.pid" ]'
req "/api/status?t=$AK_TOKEN" | tail -n 1 >"$R/status.json"
check "status: used, the confirmation pending" 'grep -q "\"short\":{\"state\":\"used\"" "$R/status.json" && grep -q "\"confirm\":\"pending\"" "$R/status.json"'

# The login completes (by whoever): the Kindle disconnects at once and asks.
echo Running >"$STUB/state"
check "the login: the controller disconnects at once (down) and ends" 'n=0; while alive "$SLC" && [ $n -lt 8 ]; do sleep 1; n=$((n + 1)); done; ! alive "$SLC" && grep -qx down "$STUB/calls" && [ "$(cat "$STUB/state")" = Stopped ]'
req "/api/status?t=$AK_TOKEN" | tail -n 1 >"$R/status.json"
check "status: confirm ask, with the account and the tailnet" 'grep -q "\"confirm\":\"ask\",\"confirm_login\":\"demo@demo.example\",\"confirm_tailnet\":\"demo.example\"" "$R/status.json" && grep -q "\"state\":\"Stopped\"" "$R/status.json"'
# lfun NAME: a function of launch.sh (which runs an action when sourced).
lfun() { sed -n "/^$1() {/,/^}/p" "$PKG_DIR/launch.sh"; }
upargs() { ( . "$PKG_DIR/lib.sh"; eval "$(lfun up_args)"; up_args ); }
check "while it waits: tailscale up has --shields-up" 'upargs | grep -q -- " --shields-up"'
printf 'nameserver 100.100.100.100\nnameserver 10.0.2.3\n' >"$R/var/run/resolv.conf"
echo "nameserver 10.0.2.3" >"$R/tmp/kindle-tailscale/resolv.wifi"
check "while it waits: the resolver of the tailnet set at the TUN start goes" '( . "$PKG_DIR/lib.sh"; login_dns_off ) && [ "$(cat "$R/var/run/resolv.conf")" = "nameserver 10.0.2.3" ] && [ ! -e "$R/tmp/kindle-tailscale/resolv.wifi" ]'
dnsapply() { ( . "$PKG_DIR/lib.sh"; RESOLV=$R/var/run/resolv.conf; RESOLV_SAVED=$R/resolv.saved; eval "$(lfun dns_apply)"; dns_apply ); }
check "while it waits: the tailnet DNS is not set" 'dnsapply && ! grep -q 100.100.100.100 "$R/var/run/resolv.conf"'
echo Running >"$STUB/state"
: >"$STUB/calls"
: >"$STUB/runs"
KTS_NO_AUTO_UPDATE=1 sh "$PKG_DIR/launch.sh" start >"$R/out" 2>&1
check "start (autostart, quick action) does not connect while it waits" 'grep -q "confirm the account in the app" "$R/out" && grep -qx down "$STUB/calls" && ! grep -q "^up" "$STUB/runs" && [ "$(cat "$STUB/state")" = Stopped ]'
check "login-confirm with another answer is refused" '[ "$(code "/api/login-confirm?v=maybe&t=$AK_TOKEN")" = 400 ]'
: >"$STUB/runs"
check "Yes (login-confirm v=yes) runs as a job" '[ "$(code "/api/login-confirm?v=yes&t=$AK_TOKEN")" = 202 ]'
n=0
while kill -0 "$(cat "$R/tmp/kindle-tailscale/job.pid")" 2>/dev/null && [ "$n" -lt 40 ]; do sleep 1; n=$((n + 1)); done
check "Yes: the confirmation is gone, Tailscale connects without --shields-up" '[ ! -e "$R/var/local/tailscale/login-confirm" ] && grep -q "^up .*--reset" "$STUB/runs" && ! grep -q "shields-up" "$STUB/up_args" && [ "$(cat "$STUB/state")" = Running ]'
sh "$PKG_DIR/launch.sh" stop >/dev/null 2>&1
sleep 600 &
echo $! >"$R/tmp/kindle-tailscale/tailscaled.pid"
touch "$STUB/daemon"
printf 'since=1\nheld=1\nlogin=other@demo.example\ntailnet=other.example\n' >"$R/var/local/tailscale/login-confirm"
echo Stopped >"$STUB/state"
check "No (login-confirm v=no) signs out and forgets the confirmation" '[ "$(code "/api/login-confirm?v=no&t=$AK_TOKEN")" = 202 ] && n=0 && while kill -0 "$(cat "$R/tmp/kindle-tailscale/job.pid")" 2>/dev/null && [ "$n" -lt 40 ]; do sleep 1; n=$((n + 1)); done && grep -qx logout "$STUB/calls" && [ ! -e "$R/var/local/tailscale/login-confirm" ]'
echo NeedsLogin >"$STUB/state"
echo "$LOGIN" >"$R/mnt/us/kindle-tailscale/login-url.txt"
touch "$STUB/daemon"

# Expiry, End link, the app closing, a killed controller.
KTS_SL_TTL=3 slstart
TCP=$(slpid tcpsvd.pid)
check "expiry: after its time the link is closed, listener and rule gone" 'slwait expired 8 && n=0; while alive "$SLC" && [ $n -lt 4 ]; do sleep 1; n=$((n + 1)); done; slgone "$SLC" "$TCP"'
check "expiry: /tslogin no longer works (410)" '[ "$(hcode /tslogin)" = 410 ] && [ ! -e "$R/var/local/tailscale/login-confirm" ]'
sleep 600 &
APPSRV=$!
echo "$APPSRV" >"$R/tmp/kindle-tailscale/app-server.pid"
check "the app makes a short link (api shortlink)" '[ "$(code "/api/shortlink?t=$AK_TOKEN")" = 200 ] && slwait ready 10'
SLC=$(slpid pid)
TCP=$(slpid tcpsvd.pid)
check "End link (api shortlink-close) ends it" 'req "/api/shortlink-close?t=$AK_TOKEN" | tail -n 1 | grep -q "\"short\":{\"state\":\"closed\"" && n=0; while alive "$SLC" && [ $n -lt 4 ]; do sleep 1; n=$((n + 1)); done; slgone "$SLC" "$TCP"'
slstart app
TCP=$(slpid tcpsvd.pid)
kill "$APPSRV"
check "the app closes (its server ends): the link closes" 'slwait app 6 && n=0; while alive "$SLC" && [ $n -lt 4 ]; do sleep 1; n=$((n + 1)); done; slgone "$SLC" "$TCP"'
rm -f "$R/tmp/kindle-tailscale/app-server.pid"
slstart
TCP=$(slpid tcpsvd.pid)
kill -9 "$SLC"; wait "$SLC" 2>/dev/null
sleep 1
check "a killed controller leaves listener and rule ..." 'alive "$TCP" && [ -s "$STUB/rules" ]'
req "/api/status?t=$AK_TOKEN" >/dev/null
check "... which the next status removes" 'slgone "$SLC" "$TCP" && [ "$(cat "$SLD/state")" = closed ]'
slstart
TCP=$(slpid tcpsvd.pid)
kill -9 "$SLC"; wait "$SLC" 2>/dev/null
sleep 1
check "a killed controller: the next request gets 410 and cleans up" '[ "$(hcode /tslogin)" = 410 ] && slgone "$SLC" "$TCP"'
slstart
TCP=$(slpid tcpsvd.pid)
sh "$PKG_DIR/launch.sh" stop >/dev/null 2>&1
check "Disconnect (stop) closes a short link" 'n=0; while alive "$SLC" && [ $n -lt 4 ]; do sleep 1; n=$((n + 1)); done; slgone "$SLC" "$TCP"'
sleep 600 &
echo $! >"$R/tmp/kindle-tailscale/tailscaled.pid"
touch "$STUB/daemon"
echo NeedsLogin >"$STUB/state"
echo "$LOGIN" >"$R/mnt/us/kindle-tailscale/login-url.txt"

# Only to the login link of the moment, only to an allowed host.
slstart
echo "https://login.tailscale.com/a/ffffffffffff" >"$R/mnt/us/kindle-tailscale/login-url.txt"
check "a newer login link: the old short link gets 410, no redirect" '[ "$(hcode /tslogin)" = 410 ] && ! hreq /tslogin | grep -q "^Location"'
shortlink_close_t() {
    ( . "$PKG_DIR/lib.sh"; shortlink_close closed )
    n=0; while alive "$SLC" && [ $n -lt 4 ]; do sleep 1; n=$((n + 1)); done
}
shortlink_close_t
echo "https://evil.example/a/0123456789ab" >"$R/mnt/us/kindle-tailscale/login-url.txt"
: >"$STUB/rules"
sh "$PKG_DIR/launch.sh" shortlink-serve >/dev/null 2>&1
check "a login link to another host: no short link, no rule, no listener" '[ "$(cat "$SLD/state")" = error ] && [ "$(cat "$SLD/reason")" = nologin ] && [ ! -s "$STUB/rules" ] && [ ! -e "$SLD/tcpsvd.pid" ]'
echo "$LOGIN" >"$R/mnt/us/kindle-tailscale/login-url.txt"
rm -f "$STUB/wlan"
sh "$PKG_DIR/launch.sh" shortlink-serve >/dev/null 2>&1
check "without Wi-Fi: no short link (nowifi)" '[ "$(cat "$SLD/state")" = error ] && [ "$(cat "$SLD/reason")" = nowifi ] && [ ! -s "$STUB/rules" ]'
echo "10.0.2.15/24" >"$STUB/wlan"
echo "tcp 0 0 0.0.0.0:8765 0.0.0.0:* LISTEN" >"$STUB/listen"
slstart
check "port 8765 taken: the next one (8766)" '[ "$(cat "$SLD/port")" = 8766 ] && grep -q -- "--dport 8766" "$STUB/rules"'
req "/api/status?t=$AK_TOKEN" | tail -n 1 >"$R/status.json"
check "port 8766: the status shows http://10.0.2.15:8766/tslogin" 'grep -q "\"link\":\"http://10.0.2.15:8766/tslogin\"" "$R/status.json"'
shortlink_close_t
rm -f "$STUB/listen"

# Kindle 8: no netfilter, so no firewall. The listener checks the subnet.
mkdir -p "$R/proc/net" && : >"$R/proc/net/no_netfilter"
: >"$STUB/calls"
slstart
check "no netfilter: the link works without an iptables rule" '! grep -q "^iptables -[IDA]" "$STUB/calls" && grep -q "no iptables; the listener checks the subnet" "$R/tmp/kindle-tailscale/kindle-tailscale.log"'
check "no netfilter: another subnet is refused, the own one gets the link" '[ "$(hcode /tslogin 192.168.1.9)" = 403 ] && [ "$(hcode /tslogin 10.0.2.77)" = 302 ]'
rm -f "$R/proc/net/no_netfilter" "$R/var/local/tailscale/login-confirm"
n=0; while alive "$SLC" && [ $n -lt 4 ]; do sleep 1; n=$((n + 1)); done
kill "$SLC" 2>/dev/null

# Headscale: the login link of the configured login server.
sh "$PKG_DIR/launch.sh" stop >/dev/null 2>&1
lib set_setting extra_up_args "--login-server=http://127.0.0.1:18090"
touch "$STUB/up_prints_url"
echo "http://127.0.0.1:18090/register/hskey-authreq-Ab12Cd34" >"$STUB/up_url"
rm -f "$R/mnt/us/kindle-tailscale/login-url.txt"
echo NeedsLogin >"$STUB/state"
KTS_NO_AUTO_UPDATE=1 sh "$PKG_DIR/launch.sh" start >"$R/out" 2>&1
check "Headscale: start shows the login link of the configured login server" 'grep -qx "http://127.0.0.1:18090/register/hskey-authreq-Ab12Cd34" "$R/out" && grep -qx "http://127.0.0.1:18090/register/hskey-authreq-Ab12Cd34" "$R/mnt/us/kindle-tailscale/login-url.txt"'
echo "http://198.51.100.9/register/hskey-authreq-x" >"$STUB/up_url"
rm -f "$R/mnt/us/kindle-tailscale/login-url.txt"
sh "$PKG_DIR/launch.sh" stop >/dev/null 2>&1
KTS_NO_AUTO_UPDATE=1 sh "$PKG_DIR/launch.sh" start >"$R/out" 2>&1
check "a link of another server is not shown" 'grep -q "No login link" "$R/out" && [ ! -e "$R/mnt/us/kindle-tailscale/login-url.txt" ]'
rm -f "$STUB/up_prints_url" "$STUB/up_url"
lib set_setting extra_up_args ""
sh "$PKG_DIR/launch.sh" stop >/dev/null 2>&1

# The disconnect glitch: while "launch.sh stop" ends tailscaled, the status
# said Starting (tailscale status answers nothing then) and showed the
# login link of the last login.
sleep 600 &
echo $! >"$R/tmp/kindle-tailscale/tailscaled.pid"
touch "$STUB/daemon" "$STUB/status_fails"
echo "$LOGIN" >"$R/mnt/us/kindle-tailscale/login-url.txt"
check "a tailscaled that answers nothing yet: Starting, without the old login link" 'req "/api/status?t=$AK_TOKEN" | tail -n 1 | grep -q "\"state\":\"Starting\",.*\"login_url\":\"\""'
# The cause in the emulator (frames of Disconnect): "launch.sh stop" runs
# "tailscaled -cleanup" after the daemon ended, and daemon_pid took it for
# the daemon (pidof): state "" -> "Starting".
kill "$(cat "$R/tmp/kindle-tailscale/tailscaled.pid")"
rm -f "$R/tmp/kindle-tailscale/tailscaled.pid" "$STUB/status_fails"
mkdir -p "$R/cl"
printf '#!/bin/sh\ntrap "exit 0" TERM\nwhile :; do sleep 1; done\n' >"$R/cl/tailscaled"
chmod 755 "$R/cl/tailscaled"
sh "$R/cl/tailscaled" -cleanup &
CLEAN=$!
sleep 1
printf '#!/bin/sh\necho %s\n' "$CLEAN" >"$R/stubs/pidof"
check "tailscaled -cleanup is not the daemon: Stopped, not Starting" '! lib daemon_pid && req "/api/status?t=$AK_TOKEN" | tail -n 1 | grep -q "\"running\":false,\"state\":\"Stopped\""'
kill "$CLEAN"
printf '#!/bin/sh\necho "pidof $*" >>"$STUB/calls"\nexit 1\n' >"$R/stubs/pidof"
sleep 600 &
echo $! >"$R/tmp/kindle-tailscale/tailscaled.pid"
touch "$STUB/status_fails"
# The marker of "launch.sh stop": its PID, and that process is launch.sh
# (a PID that was used again by another program is no marker).
sleep 600 &
echo $! >"$R/tmp/kindle-tailscale/stopping"
check "a marker whose PID is another program is ignored" 'req "/api/status?t=$AK_TOKEN" | tail -n 1 | grep -q "\"state\":\"Starting\""'
kill "$(cat "$R/tmp/kindle-tailscale/stopping")"; sleep 2
sh -c 'trap "exit 0" TERM; while :; do sleep 1; done' launch.sh &
echo $! >"$R/tmp/kindle-tailscale/stopping"
check "while stop ends it: Stopping, no login link" 'req "/api/status?t=$AK_TOKEN" | tail -n 1 | grep -q "\"state\":\"Stopping\",.*\"login_url\":\"\""'
kill "$(cat "$R/tmp/kindle-tailscale/stopping")"; sleep 2
rm -f "$STUB/status_fails"
echo Running >"$STUB/state"
check "connected: the login link of the last login is deleted" 'req "/api/status?t=$AK_TOKEN" | tail -n 1 | grep -q "\"state\":\"Running\",.*\"login_url\":\"\"" && [ ! -e "$R/mnt/us/kindle-tailscale/login-url.txt" ]'
echo "$LOGIN" >"$R/mnt/us/kindle-tailscale/login-url.txt"
sh "$PKG_DIR/launch.sh" stop >"$R/out" 2>&1
check "stop removes the login link and its marker" '[ ! -e "$R/mnt/us/kindle-tailscale/login-url.txt" ] && [ ! -e "$R/tmp/kindle-tailscale/stopping" ] && grep -q "Tailscale stopped" "$R/out"'
# stop_order: the lines of do_stop that write the marker, remove the
# login link and end tailscaled, in this order.
stop_order() { lfun do_stop | awk '$0 == "    echo $$ >\"$RUN_DIR/stopping\"" { printf "marker " } $0 == "    rm -f \"$LOGIN_URL_FILE\"" { printf "url " } $0 == "    kill_daemon" { printf "kill " }'; }
check "stop writes its marker and removes the login link before it ends tailscaled" '[ "$(stop_order)" = "marker url kill " ]'
unset AK_TOKEN AK_PORT AK_API

# ---------------------------------------------------------------- app launch

setup app
echo io.github.rorar.kindletailscale >"$STUB/active_app"
sh "$PKG_DIR/launch.sh" app >"$R/out" 2>&1
# shellcheck disable=SC2034 # used inside check strings
SESSION=$R/var/local/mesquite/kindle-tailscale/session.js
check "app writes a session with port and 32-digit token" 'grep -Eq "\"port\": 4[0-9]{4}, \"token\": \"[0-9a-f]{32}\"" "$SESSION"'
check "app server listens on 127.0.0.1 only" 'grep -q "tcpsvd -c 4 -E 127.0.0.1 " "$STUB/calls"'
check "app asks the Kindle to open the app" 'grep -q "lipc-set-prop com.lab126.appmgrd start app://io.github.rorar.kindletailscale" "$STUB/calls"'
OLD_PID=$(cat "$R/tmp/kindle-tailscale/app-server.pid")
OLD_PORT=$(sed -n 's/.*"port": \([0-9]*\).*/\1/p' "$SESSION")
echo com.lab126.booklet.home >"$STUB/active_app"
AK_WATCH_WAIT=1 sh "$PKG_DIR/launch.sh" app-watch "$OLD_PID" "$OLD_PORT" >/dev/null 2>&1
check "leaving the app removes the session" '[ ! -e "$SESSION" ]'
check "leaving the app stops the server" '! kill -0 "$OLD_PID" 2>/dev/null'
echo io.github.rorar.kindletailscale >"$STUB/active_app"
sh "$PKG_DIR/launch.sh" app >/dev/null 2>&1
NEW_PID=$(cat "$R/tmp/kindle-tailscale/app-server.pid")
echo com.lab126.booklet.home >"$STUB/active_app"
AK_WATCH_WAIT=1 sh "$PKG_DIR/launch.sh" app-watch "$OLD_PID" "$OLD_PORT" >/dev/null 2>&1
check "an old watcher leaves a newer session alone" '[ -f "$SESSION" ] && kill -0 "$NEW_PID" 2>/dev/null'
kill "$NEW_PID" 2>/dev/null

# ---------------------------------------------------------------- app page

if command -v node >/dev/null 2>&1; then
    check "app.js is valid JavaScript" 'node -e "new Function(require(\"fs\").readFileSync(process.argv[1],\"utf8\"))" "$REPO/package/app/waf/app.js"'
    # The kit's own tests of appkit.js: touch, buttons, loading screen,
    # dialogs, folder picker (tests/kit-web.js, from kindle-devkit).
    node "$HERE/kit-web.js" "$REPO/package/appkit/web/appkit.js" >"$TMP_BASE/kit.out" 2>&1
    rc=$?
    while IFS= read -r line; do
        case "$line" in
            "ok   - "*) ok "${line#ok   - }" ;;
            "FAIL - "*) not_ok "${line#FAIL - }" ;;
        esac
    done <"$TMP_BASE/kit.out"
    [ "$rc" = 0 ] || [ "$(grep -c "^FAIL " "$TMP_BASE/kit.out")" != 0 ] || not_ok "tests/kit-web.js ran"
    # The Tailscale page on top of the kit (tests/app-web.js).
    node "$HERE/app-web.js" >"$TMP_BASE/app.out" 2>&1
    rc=$?
    while IFS= read -r line; do
        case "$line" in
            "ok   - "*) ok "${line#ok   - }" ;;
            "FAIL - "*) not_ok "${line#FAIL - }" ;;
        esac
    done <"$TMP_BASE/app.out"
    [ "$rc" = 0 ] || [ "$(grep -c "^FAIL " "$TMP_BASE/app.out")" != 0 ] || { cat "$TMP_BASE/app.out"; not_ok "tests/app-web.js ran"; }
else
    skip "app page: app.js, tests/kit-web.js, tests/app-web.js" "node"
fi
check "the vendored app kit matches tools/appkit.sha256" 'sh "$REPO/tools/sync-appkit.sh" --check >/dev/null 2>&1'
check "the page loads the kit before app.js" 'grep -n "src=\"appkit.js\"\|src=\"app.js\"" "$REPO/package/app/waf/index.html" | head -n 1 | grep -q appkit.js && grep -q "href=\"appkit.css\"" "$REPO/package/app/waf/index.html"'
check "app.js has no own touch handling" '! grep -qE "addEventListener|function bindPress|function bindTouch" "$REPO/package/app/waf/app.js"'
check "the setup assistant has the step mode after login" 'grep -q "var OB_STEPS = \[\"lang\", \"check\", \"programs\", \"login\", \"mode\"," "$REPO/package/app/waf/app.js"'
check "the loading screen shows the app icon" 'grep -q "icon: \"icons/app.png\"" "$REPO/package/app/waf/app.js" && [ -s "$REPO/package/app/waf/icons/app.png" ]'
check "the device name and the Taildrop folder have the pencil icon" '[ "$(grep -c "pencil()" "$REPO/package/app/waf/app.js")" -ge 4 ] && grep -q "obButton(\"pick-host\", .*pencil()" "$REPO/package/app/waf/app.js" && [ -f "$REPO/package/appkit/web/icons/edit.svg" ]'
if command -v python3 >/dev/null 2>&1 && python3 -I -c "import PIL" 2>/dev/null; then
    check "the library tile is a 477 x 729 PNG and the app icon 240 x 240" 'sed -n "s/^# Icon: data:image\/png;base64,//p" "$REPO/package/scriptlets/kts-app.sh" | base64 -d >"$TMP_BASE/tile.png" && python3 -I -c "
import sys
from PIL import Image
t = Image.open(sys.argv[1]); a = Image.open(sys.argv[2])
assert t.size == (477, 729) and a.size == (240, 240) and t.mode == \"L\" and a.mode == \"L\"
" "$TMP_BASE/tile.png" "$REPO/package/app/waf/icons/app.png"'
    if command -v rsvg-convert >/dev/null 2>&1 && fc-match -f "%{file}" "DejaVu Serif:bold" 2>/dev/null | grep -q DejaVuSerif-Bold; then
        sh "$REPO/tools/icons.sh" "$TMP_BASE/icons" >/dev/null 2>&1
        check "tile and app icon are made from tools/icons/tailscale.svg" 'cmp -s "$TMP_BASE/icons/kts-app.sh" "$REPO/package/scriptlets/kts-app.sh" && cmp -s "$TMP_BASE/icons/app.png" "$REPO/package/app/waf/icons/app.png"'
        check "every quick action tile is made by tools/icons.sh from its symbol with the app badge" 'for _q in start stop status taildrop update autostart-on autostart-off; do cmp -s "$TMP_BASE/icons/kts-$_q.sh" "$REPO/package/scriptlets/kts-$_q.sh" || exit 1; done'
        check "the update badges of the app tile are made by tools/icons.sh" 'for _b in available running failed updated attention; do cmp -s "$TMP_BASE/icons/badges/$_b.icon" "$REPO/package/scriptlets/badges/$_b.icon" || exit 1; done'
    else
        skip "app page: icons made from tools/icons/" "rsvg-convert and DejaVu Serif Bold"
    fi
    check "every quick action tile is a 477 x 729 PNG with its own symbol" 'for _q in start stop status taildrop update autostart-on autostart-off; do
        sed -n "s/^# Icon: data:image\/png;base64,//p" "$REPO/package/scriptlets/kts-$_q.sh" | base64 -d >"$TMP_BASE/q-$_q.png" || exit 1
        [ -f "$REPO/tools/icons/qa-$_q.svg" ] || exit 1
    done; python3 -I -c "
import sys
from PIL import Image
ims = [Image.open(f) for f in sys.argv[1:]]
assert all(i.size == (477, 729) and i.mode == \"L\" for i in ims)
assert len(set(i.tobytes() for i in ims)) == len(ims)
" "$TMP_BASE"/q-*.png'
    check "the quick action tiles keep the places of the library marks white" 'python3 -I -c "
import sys
from PIL import Image
for f in sys.argv[1:]:
    im = Image.open(f)
    # check mark x 19-105 y 624-710, menu dots x 425-456 y 629-711: white
    for box in ((19, 624, 105, 710), (425, 629, 456, 711)):
        assert im.crop(box).getextrema()[0] >= 240, (f, box)
    # the badge at x 329-459, y 480-610 is drawn
    assert im.crop((329, 480, 459, 610)).getextrema()[0] < 64, f
" "$TMP_BASE"/q-*.png'
else
    skip "app page: library tile and quick action tiles" "python3 with Pillow"
fi
# The package archive: member names without "./" (KPM 0.2.2 of jb.sh 2.2.1
# refuses "./manifest.json"), owner 0/0, the same bytes on a second build.
if command -v python3 >/dev/null 2>&1 && tar --version 2>/dev/null | grep -q GNU; then
    B=$TMP_BASE/build
    DIST=$B/1 sh "$REPO/tools/build.sh" >/dev/null 2>&1
    DIST=$B/2 sh "$REPO/tools/build.sh" >/dev/null 2>&1
    KP=$(find "$B/1" -maxdepth 1 -name "kindle-tailscale_*.kpkg" | head -n 1)
    check "tools/build.sh builds a package and a repository" '[ -s "$KP" ] && [ -s "$B/1/repo/manifest.v2.json" ] && [ -s "$B/1/kts-install.sh" ]'
    check "no archive member starts with ./ or /" '[ -n "$(tar -tzf "$KP")" ] && ! tar -tzf "$KP" | grep -q "^\.\{0,1\}/"'
    check "manifest.json and the hooks are members without a folder in front" 'tar -tzf "$KP" | grep -qx manifest.json && tar -tzf "$KP" | grep -qx install.sh && tar -tzf "$KP" | grep -qx launch.sh && tar -tzf "$KP" | grep -qx kmod/4.1.15-lab126_a45d9def/tun.ko'
    check "every member has owner 0/0" '! tar -tvzf "$KP" | awk "{print \$2}" | grep -qv "^0/0$"'
    check "two builds give the same archive" 'cmp -s "$KP" "$B/2/${KP##*/}"'
    check "the package version is the one of manifest.json" 'v=$(python3 -I -c "import json,sys; print(\".\".join(map(str, json.load(open(sys.argv[1]))[\"version\"])))" "$REPO/package/manifest.json"); [ "${KP##*/}" = "kindle-tailscale_$v.kpkg" ]'
    check "the release files: manifest, package, what is new and SHA256SUMS that match" 'v=${KP##*/kindle-tailscale_}; v=${v%.kpkg}; [ -s "$B/1/repo/changes-$v.txt" ] && (cd "$B/1/repo" && sha256sum -c SHA256SUMS >/dev/null 2>&1) && [ "$(wc -l <"$B/1/repo/SHA256SUMS")" = 3 ] && ! grep -q "\*\*\|\`" "$B/1/repo/changes-$v.txt"'
    check "the kit reads the version of the release manifest" 'v=${KP##*/kindle-tailscale_}; v=${v%.kpkg}; ( . "$PKG_DIR/lib.sh" 2>/dev/null; ak_repo_versions "$B/1/repo/manifest.v2.json" kindle-tailscale ) | grep -qx "$v"'
else
    skip "app page: package archive" "python3 and GNU tar"
fi
check "the GPL text ships next to tun.ko" 'grep -q "GNU GENERAL PUBLIC LICENSE" "$REPO/package/kmod/LICENSE-GPL-2.0" && grep -q "Version 2, June 1991" "$REPO/package/kmod/LICENSE-GPL-2.0"'
check "the build adds the legal files to the package" '[ -f "$REPO/LICENSE" ] && [ -f "$REPO/NOTICE.md" ] && [ -f "$REPO/THIRD_PARTY.md" ] && grep -qF "cp \"\$REPO/LICENSE\" \"\$REPO/NOTICE.md\" \"\$REPO/THIRD_PARTY.md\" \"\$STAGE/\"" "$REPO/tools/build.sh"'
check "the app config turns on no Kindle gestures" '! grep -q "<kindle:gestures" "$REPO/package/app/waf/config.xml"'
check "app.js uses no disabled attribute" '! grep -qE "\\.disabled|disabled=|\"disabled\"\\)" "$REPO/package/app/waf/app.js"'

# ---------------------------------------------------------------- tools/kindle-tap.sh

# The development tap: every ABS_MT_TRACKING_ID (type 3, code 57) it writes
# is -1 (finger up) or 0..15. Amazon's multitouch.so indexes arrays of 16
# entries with it without a range check; the id 4242 it sent before wrote
# into the X server heap. 32-bit struct input_event: words 5-8 are type,
# code and the value (low, high).
T=$TMP_BASE/tap
mkdir -p "$T"
: >"$T/event"
KTS_TOUCH_DEV=$T/event sh "$REPO/tools/kindle-tap.sh" 541 786
check "kindle-tap.sh writes one finger down with a tracking id of 0-15 and one finger up" 'od -An -v -tu2 -w16 "$T/event" | awk "\$5 == 3 && \$6 == 57 { if (\$7 == 65535 && \$8 == 65535) up++; else if (\$8 == 0 && \$7 <= 15) down++; else bad++ } END { exit !(bad == 0 && down == 1 && up == 1) }"'
check "kindle-tap.sh taps at the given point" 'od -An -v -tu2 -w16 "$T/event" | awk "\$5 == 3 && (\$6 == 53 || \$6 == 54) { printf \"%s \", \$7 }" | grep -qx "541 786 "'

# ---------------------------------------------------------------- end

# Stub daemons and jobs ran in the background (62 stub tailscaled were
# found after earlier runs). None may outlive the suite.
kill_leftovers
check "no process of the suite is left over" '[ -z "$(leftover_pids)" ]'
finish
trap - EXIT
echo
echo "$PASS passed, $FAIL failed, $SKIP skipped"
[ "$FAIL" -eq 0 ]
