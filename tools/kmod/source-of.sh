#!/bin/sh
# tools/kmod/source-of.sh - look up a source archive in sources.tsv.
#
# usage: tools/kmod/source-of.sh KEY
#
# Prints one line "URL<TAB>MD5<TAB>SIZE<TAB>FIRMWARE" for KEY and exits 0.
# Exits 1 if KEY is not in the table or its line is malformed.

set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
KEY=${1:?usage: source-of.sh KEY}

awk -F '\t' -v key="$KEY" '
    /^#/ || NF == 0 { next }
    $1 == key {
        if (NF < 5 || $3 !~ /^https:\/\/[^ ]+$/ || length($4) != 32 || $4 ~ /[^0-9a-f]/ || $5 !~ /^[0-9]+$/) {
            print "malformed line for " key " in sources.tsv" > "/dev/stderr"; bad = 1; exit 1
        }
        printf "%s\t%s\t%s\t%s\n", $3, $4, $5, $2; found = 1; exit 0
    }
    END {
        if (bad) exit 1
        if (!found) { print "unknown source key: " key " (see tools/kmod/sources.tsv)" > "/dev/stderr"; exit 1 }
    }' "$HERE/sources.tsv"
