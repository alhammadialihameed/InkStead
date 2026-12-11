#!/bin/bash
# Regenerates the design system boards only.
cd "$(dirname "$0")/.." || exit 1
for f in foundation/system1 foundation/system2 foundation/patterns foundation/glow foundation/languages coverage/build; do
  [ -f gen/$f.js ] || continue
  out=$(node gen/$f.js 2>&1) || { echo "FAIL $f"; echo "$out" | tail -5; continue; }
  echo "$out" | grep -E "^(ERROR|warn|ok)" | sed "s|^|$f: |"
done
