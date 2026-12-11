#!/bin/bash
# run.sh <outDir> [pair.js options]: all boards, 10 parallel workers.
cd "$(dirname "$0")/../.." || exit 1
OUT=$1; shift; mkdir -p "$OUT"
split -n r/10 -d png/par/boards.txt "$OUT/.grp"
for g in "$OUT"/.grp*; do node i18n/par/pair.js "$OUT" "$(paste -sd, "$g")" "$@" > "$g.log" 2>&1 & done
wait; cat "$OUT"/.grp*.log | grep -v ' errors 0$' ; ls "$OUT"/*.json | wc -l
