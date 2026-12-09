#!/bin/sh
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

# setup builds a fresh fake Kindle and exports the stub environment.
setup() {
    R=$TMP_BASE/$1
    rm -rf "$R"
    mkdir -p "$R/pkg" "$R/stubs" "$R/stubstate" "$R/mnt/us/documents" \
        "$R/var/local" "$R/tmp" "$R/etc/upstart" "$R/var/run"
    cp -R "$REPO/package/." "$R/pkg/"
    export KT_ROOT="$R" PKG_DIR="$R/pkg" STUB="$R/stubstate" KT_STUBS="$R/stubs"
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
case "\$1" in
    version) echo "$2"; echo "  tailscale commit: test" ;;
    status)
        [ -f "\$STUB/daemon" ] || exit 1
        tags=""
        [ -f "\$STUB/tagged" ] && tags=', "Tags": ["tag:kindle"]'
        exp=""
        [ -f "\$STUB/expiry" ] && exp=', "Self": {"KeyExpiry": "2027-06-01T10:00:00Z"}'
        echo "{\"BackendState\": \"\$(cat "\$STUB/state" 2>/dev/null || echo NeedsLogin)\"\$tags\$exp}" ;;
    ip) echo 100.64.0.1 ;;
    logout) echo NeedsLogin >"\$STUB/state"; echo logout >>"\$STUB/calls" ;;
    up)
        shift
        echo "\$*" >"\$STUB/up_args"
        case "\$*" in *--auth-key=file:*)
            all="\$*"; k=\${all##*--auth-key=file:}; k=\${k%% *}
            cat "\$k" >"\$STUB/key_seen" ;;
        esac
        if [ -f "\$STUB/up_prints_url" ]; then
            echo "To authenticate, visit:"
            echo "	https://login.tailscale.com/a/0123456789abcdef"
            sleep 30
            exit 1
        fi
        [ -f "\$STUB/up_fails" ] && exit 1
        echo Running >"\$STUB/state" ;;
    file) shift; echo "file \$*" >>"\$STUB/calls"; [ -f "\$STUB/taildrop_slow" ] && sleep 30 ;;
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
while :; do sleep 1; done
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

sh "$PKG_DIR/launch.sh" stop >"$R/out" 2>&1
sleep 1
check "stop ends tailscaled" '[ ! -e "$STUB/daemon" ]'
check "stop does not run tailscale down" '! grep -q " down" "$STUB/calls" 2>/dev/null'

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

touch "$R/mnt/us/kindle-tailscale/NO_AUTOSTART"
sh "$PKG_DIR/launch.sh" autostart-run >/dev/null 2>&1
check "the kill switch stops autostart-run" '[ ! -e "$STUB/daemon" ]'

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
sh "$PKG_DIR/uninstall.sh" upgrade >/dev/null 2>&1
check "an upgrade stops a running Tailscale" '[ ! -e "$STUB/daemon" ]'
sh "$PKG_DIR/install.sh" upgrade >"$R/out" 2>&1
check "the upgrade starts Tailscale again" '[ -e "$STUB/daemon" ] && grep -q "runs again" "$R/out"'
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
kill "$LIVE" 2>/dev/null
wait "$LIVE" 2>/dev/null

# ---------------------------------------------------------------- TUN module and DNS

# ko_load runs load_bundled_tun from launch.sh in a subshell.
ko_load() {
    ( . "$PKG_DIR/lib.sh"; eval "$(sed -n '/^load_bundled_tun()/,/^}/p' "$PKG_DIR/launch.sh")"; load_bundled_tun )
}

setup tunmod
make_ts_stubs "$R/mnt/us/kindle-tailscale/bin" "$PIN"
mkdir -p "$R/proc" "$PKG_DIR/kmod/testkernel" "$R/var/run" "$R/dev/net"
echo "Linux version 9.9.9-test #1 SMP" >"$R/proc/version"
echo "fake module" >"$PKG_DIR/kmod/testkernel/tun.ko"
echo "Linux version 9.9.9-test #1 SMP" >"$PKG_DIR/kmod/testkernel/proc_version"
sha "$PKG_DIR/kmod/testkernel/tun.ko" >"$PKG_DIR/kmod/testkernel/sha256"
# insmod stand-in: "loads" the module by creating the device node and /proc/misc entry
printf '#!/bin/sh\necho "insmod $*" >>"$STUB/calls"\necho "200 tun" >"$KT_ROOT/proc/misc"\nexit 0\n' >"$R/stubs/insmod"
printf '#!/bin/sh\necho "mknod $*" >>"$STUB/calls"\n: >"$KT_ROOT/dev/net/tun.fake"\nexit 1\n' >"$R/stubs/mknod"
chmod 755 "$R/stubs/insmod" "$R/stubs/mknod"
check "a module for this exact kernel is loaded" 'ko_load && grep -q "insmod .*kmod/testkernel/tun.ko" "$STUB/calls"'
: >"$STUB/calls"; rm -f "$R/proc/misc"
echo "Linux version 9.9.9-test #2 SMP" >"$R/proc/version"
check "a module for another kernel build is not loaded" '! ko_load && ! grep -q insmod "$STUB/calls"'
echo "Linux version 9.9.9-test #1 SMP" >"$R/proc/version"
echo "0000" >"$PKG_DIR/kmod/testkernel/sha256"
check "a module with a wrong checksum is not loaded" '! ko_load && ! grep -q insmod "$STUB/calls"'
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
    fi
    mkdir -p "$KI/bad" && cp -R "$REPO/package/kmod/4.1.15-lab126_a45d9def" "$KI/bad/"
    echo 0000 >"$KI/bad/4.1.15-lab126_a45d9def/sha256"
    check "make-index.sh stops on a wrong checksum" '! bash "$REPO/tools/kmod/make-index.sh" "$KI/bad" >/dev/null 2>&1'
    sha "$KI/bad/4.1.15-lab126_a45d9def/tun.ko" >"$KI/bad/4.1.15-lab126_a45d9def/sha256"
    mv "$KI/bad/4.1.15-lab126_a45d9def" "$KI/bad/4.1.15-lab126_2025-03-14"
    check "make-index.sh stops on a folder name that does not fit proc_version" '! bash "$REPO/tools/kmod/make-index.sh" "$KI/bad" >/dev/null 2>&1'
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
        check "report-from-firmware.sh writes the same bytes twice" 'cmp -s "$KF/r1.tar.gz" "$KF/r2.tar.gz"'
        check "report-from-firmware.sh leaves no work folder behind" '[ -z "$(find "$KF" -maxdepth 1 -name "kmod-fw.*")" ]'
        KMOD_WORK="$KF/w" sh "$REPO/tools/kmod/build-tun.sh" "$KF/r1.tar.gz" file:///nonexistent/src.tar.gz 00000000000000000000000000000000 >"$KF/w.out" 2>&1
        check "build-tun.sh accepts a report from report-from-firmware.sh" '! grep -q "unexpected files" "$KF/w.out" && grep -qx "build: 9.9.9_1234560025" "$KF/w.out"'
        rm "$KF/pkg/imx6sll_rex/boot.img"
        check "report-from-firmware.sh stops on a package without boot.img" '! KINDLETOOL="$KF/kindletool" TMPDIR=$KF sh "$REPO/tools/kmod/report-from-firmware.sh" "$KF/update.bin" "$KF/r3.tar.gz" 2>/dev/null && [ ! -e "$KF/r3.tar.gz" ]'
    fi
fi

printf 'nameserver 192.0.2.1\n' >"$R/var/run/resolv.conf"
echo Running >"$STUB/state"
( . "$PKG_DIR/lib.sh"; eval "$(sed -n "/^dns_apply()/,/^}/p;/^dns_restore()/,/^}/p" "$PKG_DIR/launch.sh")"; RESOLV=$R/var/run/resolv.conf; RESOLV_SAVED=$R/tmp/kindle-tailscale/resolv.wifi; mkdir -p "$R/tmp/kindle-tailscale"; dns_apply )
check "DNS puts the tailnet resolver first and keeps the Wi-Fi server" '[ "$(sed -n 1p "$R/var/run/resolv.conf")" = "nameserver 100.100.100.100" ] && grep -q "^nameserver 192.0.2.1" "$R/var/run/resolv.conf"'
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

# ---------------------------------------------------------------- taildrop and device name

setup taildrop
make_ts_stubs "$R/mnt/us/kindle-tailscale/bin" "$PIN"
echo Running >"$STUB/state"
KTS_NO_AUTO_UPDATE=1 sh "$PKG_DIR/launch.sh" start >/dev/null 2>&1
sh "$PKG_DIR/launch.sh" taildrop >"$R/out" 2>&1
check "taildrop waits for files" 'grep -q "file get --wait --conflict=rename" "$STUB/calls" && grep -q "Waiting for files" "$R/out"'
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
    echo "skip - KOReader proxy tests need luajit"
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
check "i18n.js defines KTS_I18N with all languages" 'grep -q "^var KTS_I18N = {\"de\":{" "$R/i18n.js" && grep -q ",\"en\":{" "$R/i18n.js"'
if command -v node >/dev/null 2>&1; then
    check "i18n.js is valid JavaScript" 'node -e "eval(require(\"fs\").readFileSync(process.argv[1],\"utf8\"))" "$R/i18n.js"'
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
export KTS_TOKEN=0123456789abcdef KTS_PORT=45000
req() {
    # req TARGET [EXTRA HEADER] prints the response of server.sh
    { printf 'GET %s HTTP/1.1\r\nHost: %s\r\n' "$1" "${HOST_HDR:-127.0.0.1:45000}"
      [ -n "${2:-}" ] && printf '%s\r\n' "$2"
      printf '\r\n'; } | sh "$PKG_DIR/app/server.sh"
}
code() { req "$@" | head -n 1 | cut -d" " -f2; }
check "status with token answers 200" '[ "$(code "/api/status?t=$KTS_TOKEN")" = 200 ]'
req "/api/status?t=$KTS_TOKEN" | tail -n 1 >"$R/status.json"
check "status is JSON with the fields of the app" 'grep -q "^{\"ok\":true,\"package\":" "$R/status.json" && grep -q "\"quick_actions\":\"\"" "$R/status.json" && grep -q "\"state\":\"Stopped\"" "$R/status.json"'
if command -v python3 >/dev/null 2>&1; then
    check "status parses as JSON" 'python3 -I -c "import json,sys; json.load(open(sys.argv[1]))" "$R/status.json"'
fi
check "a wrong token is refused" '[ "$(code "/api/status?t=ffff")" = 403 ]'
check "a missing token is refused" '[ "$(code "/api/status")" = 403 ]'
check "a request with an Origin header is refused" '[ "$(code "/api/status?t=$KTS_TOKEN" "Origin: http://evil.example")" = 403 ]'
HOST_HDR=evil.example:45000
check "a foreign Host header is refused" '[ "$(code "/api/status?t=$KTS_TOKEN")" = 403 ]'
HOST_HDR=""
check "POST is refused" '[ "$(printf "POST /api/start?t=%s HTTP/1.1\r\nHost: 127.0.0.1:45000\r\n\r\n" "$KTS_TOKEN" | sh "$PKG_DIR/app/server.sh" | head -n 1 | cut -d" " -f2)" = 405 ]'
check "an unknown action is refused" '[ "$(code "/api/reboot?t=$KTS_TOKEN")" = 404 ]'
check "a path outside /api is refused" '[ "$(code "/etc/passwd?t=$KTS_TOKEN")" = 404 ]'
check "set lang=de works" '[ "$(code "/api/set?k=lang&v=de&t=$KTS_TOKEN")" = 200 ] && grep -q "^lang=de" "$R/mnt/us/kindle-tailscale/settings.txt"'
check "set of another key is refused" '[ "$(code "/api/set?k=proxy&v=x&t=$KTS_TOKEN")" = 400 ]'
check "set of an invalid value is refused" '[ "$(code "/api/set?k=ssh&v=maybe&t=$KTS_TOKEN")" = 400 ]'
check "quick on via the app adds the entries" '[ "$(code "/api/quick?v=on&t=$KTS_TOKEN")" = 200 ] && [ -f "$R/mnt/us/documents/kts-start.sh" ]'
check "quick list via the app" '[ "$(code "/api/quick?v=stop,update&t=$KTS_TOKEN")" = 200 ] && [ -f "$R/mnt/us/documents/kts-stop.sh" ] && [ ! -e "$R/mnt/us/documents/kts-start.sh" ]'
check "quick with a bad list is refused" '[ "$(code "/api/quick?v=stop,reboot&t=$KTS_TOKEN")" = 400 ]'
sleep 30 &
echo $! >"$R/tmp/kindle-tailscale/job.pid"
check "a second action while one runs answers 409" '[ "$(code "/api/stop?t=$KTS_TOKEN")" = 409 ]'
kill "$(cat "$R/tmp/kindle-tailscale/job.pid")" 2>/dev/null
wait 2>/dev/null
check "an action starts as a job" '[ "$(code "/api/taildrop?t=$KTS_TOKEN")" = 202 ] && [ "$(cat "$R/tmp/kindle-tailscale/job.name")" = taildrop ]'
check "probe refuses a URL that is not hex" '[ "$(code "/api/probe?u=http://x&t=$KTS_TOKEN")" = 400 ]'
check "probe refuses a non-http URL" '[ "$(code "/api/probe?u=$(printf "ftp://x" | od -An -tx1 | tr -d " \n")&t=$KTS_TOKEN")" = 400 ]'
check "probe refuses shell characters" '[ "$(code "/api/probe?u=$(printf "http://x;reboot" | od -An -tx1 | tr -d " \n")&t=$KTS_TOKEN")" = 400 ]'
printf '#!/bin/sh\necho "curl $*" >>"$STUB/calls"\nprintf 401\n' >"$R/stubs/curl"
check "probe fetches through the local proxy" '[ "$(code "/api/probe?u=$(printf "http://bookserver:25600/opds" | od -An -tx1 | tr -d " \n")&t=$KTS_TOKEN")" = 200 ] && grep -q "curl .*-x http://127.0.0.1:1055 .*http://bookserver:25600/opds" "$STUB/calls"'
check "done marks the assistant as finished" '[ "$(code "/api/done?t=$KTS_TOKEN")" = 200 ] && grep -q "^onboarding=done" "$R/mnt/us/kindle-tailscale/settings.txt"'
check "catalogs without KOReader is an empty list" 'req "/api/catalogs?t=$KTS_TOKEN" | tail -n 1 | grep -q "\"catalogs\":\[\]"'
check "set hostname via the app" '[ "$(code "/api/set?k=hostname&v=kindle-MaxMustermann&t=$KTS_TOKEN")" = 200 ] && grep -q "^hostname=kindle-MaxMustermann" "$R/mnt/us/kindle-tailscale/settings.txt"'
check "logout runs as a job" '[ "$(code "/api/logout?t=$KTS_TOKEN")" = 202 ] && [ "$(cat "$R/tmp/kindle-tailscale/job.name")" = logout ]'
n=0
while kill -0 "$(cat "$R/tmp/kindle-tailscale/job.pid")" 2>/dev/null && [ "$n" -lt 40 ]; do sleep 1; n=$((n + 1)); done
echo Running >"$STUB/state"; touch "$STUB/expiry"
check "status reports the key expiry" 'lib key_expiry | grep -qx "2027-06-01T10:00:00Z"'
rm -f "$STUB/expiry"
check "closing the expiry note stores the date" '[ "$(code "/api/set?k=expiry_note&v=2027-06-01&t=$KTS_TOKEN")" = 200 ] && grep -q "^expiry_note=2027-06-01" "$R/mnt/us/kindle-tailscale/settings.txt"'
check "a bad expiry_note value is refused" '[ "$(code "/api/set?k=expiry_note&v=x;y&t=$KTS_TOKEN")" = 400 ]'
check "no key expiry is reported when it is off" '[ -z "$(lib key_expiry)" ]'
check "set of an invalid hostname is refused" '[ "$(code "/api/set?k=hostname&v=-bad&t=$KTS_TOKEN")" = 400 ]'
check "status reports the mode setting" 'req "/api/status?t=$KTS_TOKEN" | tail -n 1 | grep -q "\"mode_setting\":\"auto\""'
for m in tun userspace auto; do
    check "set mode=$m via the app" '[ "$(code "/api/set?k=mode&v='"$m"'&t=$KTS_TOKEN")" = 200 ] && grep -q "^mode='"$m"'\$" "$R/mnt/us/kindle-tailscale/settings.txt" && req "/api/status?t=$KTS_TOKEN" | tail -n 1 | grep -q "\"mode_setting\":\"'"$m"'\""'
done
for bad in kernel TUN ""; do
    check "set mode='$bad' is refused" '[ "$(code "/api/set?k=mode&v='"$bad"'&t=$KTS_TOKEN")" = 400 ] && grep -q "^mode=auto\$" "$R/mnt/us/kindle-tailscale/settings.txt"'
done
check "a mode value with shell characters stops at the first one" '[ "$(code "/api/set?k=mode&v=userspace;reboot&t=$KTS_TOKEN")" = 200 ] && grep -q "^mode=userspace\$" "$R/mnt/us/kindle-tailscale/settings.txt" && lib set_setting mode auto'
echo Running >"$STUB/state"
touch "$STUB/taildrop_slow" "$STUB/daemon"
echo 999999 >"$R/tmp/kindle-tailscale/tailscaled.pid"
sleep 60 &
echo $! >"$R/tmp/kindle-tailscale/tailscaled.pid"
DAEMON_STUB=$!
code "/api/taildrop?t=$KTS_TOKEN" >/dev/null
sleep 2
JOB=$(cat "$R/tmp/kindle-tailscale/job.pid")
check "the taildrop job runs" 'kill -0 "$JOB" 2>/dev/null'
code "/api/cancel?t=$KTS_TOKEN" >/dev/null
sleep 2
check "cancel ends the taildrop job" '! kill -0 "$JOB" 2>/dev/null'
check "cancel says so" 'grep -q "abgebrochen" "$R/tmp/kindle-tailscale/job.out"'
kill "$DAEMON_STUB" 2>/dev/null
rm -f "$STUB/taildrop_slow"
unset KTS_TOKEN KTS_PORT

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
KTS_WATCH_WAIT=1 sh "$PKG_DIR/launch.sh" app-watch "$OLD_PID" "$OLD_PORT" >/dev/null 2>&1
check "leaving the app removes the session" '[ ! -e "$SESSION" ]'
check "leaving the app stops the server" '! kill -0 "$OLD_PID" 2>/dev/null'
echo io.github.rorar.kindletailscale >"$STUB/active_app"
sh "$PKG_DIR/launch.sh" app >/dev/null 2>&1
NEW_PID=$(cat "$R/tmp/kindle-tailscale/app-server.pid")
echo com.lab126.booklet.home >"$STUB/active_app"
KTS_WATCH_WAIT=1 sh "$PKG_DIR/launch.sh" app-watch "$OLD_PID" "$OLD_PORT" >/dev/null 2>&1
check "an old watcher leaves a newer session alone" '[ -f "$SESSION" ] && kill -0 "$NEW_PID" 2>/dev/null'
kill "$NEW_PID" 2>/dev/null

# ---------------------------------------------------------------- app page

# viewState (app.js) decides between the loading screen, the status, and the
# message "no connection". node runs the function on its own.
if command -v node >/dev/null 2>&1; then
    VS=$TMP_BASE/viewstate.js
    { echo 'var LOST_AFTER = 10000;'
      sed -n '/^    function viewState(/,/^    }/p' "$REPO/package/app/waf/app.js"
      echo 'var r = [viewState(false, false, 0, 0), viewState(false, false, 0, 9999), viewState(false, false, 0, 10000),'
      echo '         viewState(true, false, 0, 1), viewState(false, true, 0, 1), viewState(true, true, 0, 50000)];'
      echo 'process.stdout.write(r.join(" "));'; } >"$VS"
    check "the app loads for 10 s, then says it has no connection" '[ "$(node "$VS")" = "loading loading lost lost status status" ]'
    check "app.js is valid JavaScript" 'node -e "new Function(require(\"fs\").readFileSync(process.argv[1],\"utf8\"))" "$REPO/package/app/waf/app.js"'
fi
check "the setup assistant has the step mode after login" 'grep -q "var OB_STEPS = \[\"lang\", \"check\", \"programs\", \"login\", \"mode\"," "$REPO/package/app/waf/app.js"'
check "the loading screen has the app icon" 'grep -q "src=\"icons/app.png\"" "$REPO/package/app/waf/index.html" && [ -s "$REPO/package/app/waf/icons/app.png" ]'
check "the app icon equals the icon of the library entry" '[ "$(sed -n "s/^# Icon: data:image\/png;base64,//p" "$REPO/package/scriptlets/kts-app.sh")" = "$(base64 <"$REPO/package/app/waf/icons/app.png" | tr -d "\n")" ]'
check "the GPL text ships next to tun.ko" 'grep -q "GNU GENERAL PUBLIC LICENSE" "$REPO/package/kmod/LICENSE-GPL-2.0" && grep -q "Version 2, June 1991" "$REPO/package/kmod/LICENSE-GPL-2.0"'
check "the build adds the legal files to the package" '[ -f "$REPO/LICENSE" ] && [ -f "$REPO/NOTICE.md" ] && [ -f "$REPO/THIRD_PARTY.md" ] && grep -qF "cp \"\$REPO/LICENSE\" \"\$REPO/NOTICE.md\" \"\$REPO/THIRD_PARTY.md\" \"\$STAGE/\"" "$REPO/tools/build.sh"'
check "the app config turns on no Kindle gestures" '! grep -q "<kindle:gestures" "$REPO/package/app/waf/config.xml"'
check "app.js uses no disabled attribute" '! grep -qE "\\.disabled|disabled=|\"disabled\"\\)" "$REPO/package/app/waf/app.js"'

# ---------------------------------------------------------------- end

rm -rf "$TMP_BASE"
echo
echo "$PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
