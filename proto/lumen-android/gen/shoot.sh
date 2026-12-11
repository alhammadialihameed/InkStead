#!/bin/sh
# Render boards with render/play.js and write half-size previews to out/png.
# usage: gen/shoot.sh [Board ...]   (Board = file stem without DS-, e.g. Colors)
cd "$(dirname "$0")/.." || exit 1
PLAY=../../render/play.js
for f in ${@:-Overview Colors Type Components Icons Ink Glow Navigation Patterns Motion}; do
  h=$(node -e "const h=require('./out/heights.json');console.log(h['DS-$f.dc.html']||2000)")
  echo "$f $h: $(node $PLAY out/project/DS-$f.dc.html out/png/$f 1440 $h 2>&1 | tail -3)"
  convert out/png/$f-00.png -resize 50% out/png/$f-s.png
done
