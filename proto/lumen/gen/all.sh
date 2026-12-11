#!/bin/bash
# Regenerates every Lumen board (kit css is embedded in each board, so a kit change needs all of them).
cd "$(dirname "$0")/.." || exit 1
for f in foundation/system1 foundation/system2 foundation/motion foundation/glow foundation/patterns foundation/languages foundation/kitproof ink/notebook ink/whiteboard ink/scan ink/math ink/slides read/markdown read/study read/voice read/knowledge read/pdf read/epub places/all coverage/build; do
  out=$(node gen/$f.js 2>&1) || { echo "FAIL $f"; echo "$out" | tail -5; continue; }
  echo "$out" | grep -E "^(ERROR|warn|ok)" | grep -v "> 400 KB" | sed "s|^|$f: |"
  echo "$out" | grep -E "^(ERROR)" >/dev/null && echo "ERRORS in $f"
done
