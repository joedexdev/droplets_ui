#!/bin/bash
set -eu
d=$(mktemp -d)
trap 'rm -f "$d/o" "$d/e"; rmdir "$d"' EXIT
touch "$d/o" "$d/e"
rc=0
/usr/bin/open -n -W --stdout "$d/o" --stderr "$d/e" "$1" || rc=$?
cat "$d/o"; cat "$d/e" >&2; exit $rc
