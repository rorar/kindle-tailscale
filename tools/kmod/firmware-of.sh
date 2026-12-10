#!/bin/sh
# tools/kmod/firmware-of.sh - look up a firmware package in firmware.tsv.
#
# usage: tools/kmod/firmware-of.sh KEY
#
# Prints one line "URL<TAB>SHA256<TAB>SIZE<TAB>SOURCE_KEY<TAB>FIRMWARE" for
# KEY and exits 0. Exits 1 if KEY is not in the table or its line is
# malformed (SOURCE_KEY must also be a line of sources.tsv).

set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
KEY=${1:?usage: firmware-of.sh KEY}

LINE=$(awk -F '\t' -v key="$KEY" '
    /^#/ || NF == 0 { next }
    $1 == key {
        if (NF != 7 || $4 !~ /^https:\/\/[^ ]+\.bin$/ || length($5) != 64 || $5 ~ /[^0-9a-f]/ ||
            $6 !~ /^[0-9]+$/ || $7 !~ /^[A-Za-z0-9._-]+$/) {
            print "malformed line for " key " in firmware.tsv" > "/dev/stderr"; bad = 1; exit 1
        }
        printf "%s\t%s\t%s\t%s\t%s\n", $4, $5, $6, $7, $3; found = 1; exit 0
    }
    END {
        if (bad) exit 1
        if (!found) { print "unknown firmware key: " key " (see tools/kmod/firmware.tsv)" > "/dev/stderr"; exit 1 }
    }' "$HERE/firmware.tsv")
sh "$HERE/source-of.sh" "$(printf '%s' "$LINE" | cut -f4)" >/dev/null
printf '%s\n' "$LINE"
