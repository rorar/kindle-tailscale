#!/bin/sh
# tools/kindle-tap.sh X Y - simulate one finger tap on a Kindle touch screen.
#
# Development tool for tests on a real device, run on the Kindle as root.
# It writes Linux input events (multi-touch protocol B) to the touch screen
# device. X and Y are screen pixels in portrait orientation.
# Default device: the first input device whose name contains "ts" or "touch".

X=${1:?x}
Y=${2:?y}
DEV=${KTS_TOUCH_DEV:-}
if [ -z "$DEV" ]; then
    n=$(awk '/^N:/ { name = tolower($0) } /^H:/ && (name ~ /-ts|touch|cyttsp|goodix|elan/) { for (i = 1; i <= NF; i++) { f = $i; sub(/.*=/, "", f); if (f ~ /^event[0-9]+$/) { print f; exit } } }' /proc/bus/input/devices)
    DEV=/dev/input/$n
fi

le() {
    # le VALUE BYTES prints VALUE as little-endian binary
    _v=$1
    _i=0
    while [ "$_i" -lt "$2" ]; do
        # shellcheck disable=SC2059 # the format is an octal escape on purpose
        printf "\\$(printf '%03o' $((_v & 255)))"
        _v=$((_v >> 8))
        _i=$((_i + 1))
    done
}

ev() {
    # 32-bit struct input_event: timeval (8 bytes), type, code, value
    printf '\000\000\000\000\000\000\000\000'
    le "$1" 2
    le "$2" 2
    le "$(( $3 & 0xffffffff ))" 4
}

{
    ev 3 47 0          # ABS_MT_SLOT 0
    ev 3 57 4242       # ABS_MT_TRACKING_ID
    ev 3 53 "$X"       # ABS_MT_POSITION_X
    ev 3 54 "$Y"       # ABS_MT_POSITION_Y
    ev 3 48 30         # ABS_MT_TOUCH_MAJOR
    ev 3 50 30         # ABS_MT_WIDTH_MAJOR
    ev 3 58 60         # ABS_MT_PRESSURE
    ev 1 330 1         # BTN_TOUCH down
    ev 0 0 0           # SYN_REPORT
} >"$DEV"
sleep 1
{
    ev 3 47 0
    ev 3 57 -1         # finger up
    ev 1 330 0         # BTN_TOUCH up
    ev 0 0 0
} >"$DEV"
