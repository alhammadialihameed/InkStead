#!/bin/bash
# Contact sheets for the DS language and device pass.
#   ds-<LANG>-canvas.png   before (top row) and after (bottom row), every board on the canvas
#   ds-<LANG>-devices.png  after, one row per board, one column per device (first screen of each)
cd "$(dirname "$0")/../png/dsi18n" || exit 1
mkdir -p sheets tmp
BOARDS="Overview Colors Type Components Icons Ink Patterns Glow Languages Coverage"
DEVS="ipad-l ipad-p iphone-p iphone-l duo-o duo-i duo-h"
find_after() { ls after/part-*/"$1" 2>/dev/null | head -1; }
for L in NL AR; do
  B=(); A=()
  for b in $BOARDS; do
    if [ -f before/system-$b-$L.png ]; then convert before/system-$b-$L.png -resize 260x -gravity north -extent 260x1640 -background white tmp/b-$b-$L.png
    else convert -size 260x1640 xc:white -gravity center -pointsize 18 -annotate 0 "new board" tmp/b-$b-$L.png; fi
    f=$(find_after $b-canvas-$L.png); convert "$f" -resize 260x -gravity north -extent 260x1640 -background white tmp/a-$b-$L.png
    B+=(tmp/b-$b-$L.png); A+=(tmp/a-$b-$L.png)
  done
  montage "${B[@]}" "${A[@]}" -tile 10x2 -geometry +8+8 -background '#d8d8de' sheets/ds-$L-canvas.png
  R=()
  for b in $BOARDS; do
    for d in $DEVS; do
      f=$(find_after $b-$d-$L.png)
      if [ -n "$f" ]; then convert "$f" -resize 220x -gravity north -crop 220x420+0+0 +repage -extent 220x420 -background white tmp/d-$b-$d-$L.png
      else convert -size 220x420 xc:white tmp/d-$b-$d-$L.png; fi
      R+=(tmp/d-$b-$d-$L.png)
    done
  done
  montage "${R[@]}" -tile 7x -geometry +6+6 -background '#d8d8de' sheets/ds-$L-devices.png
done
ls -la sheets
