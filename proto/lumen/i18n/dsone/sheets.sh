#!/bin/bash
# Contact sheets for the one-system pass: one row per board, one column per device (top of each render).
#   sheets/<LANG>-devices.png   canvas + seven devices
cd "$(dirname "$0")/../../png/dsone" || exit 1
mkdir -p sheets tmp
BOARDS="Overview Colors Type Components Icons Ink Patterns Glow Languages Coverage"
DEVS="canvas ipad-l ipad-p iphone-p iphone-l duo-o duo-i duo-h"
for L in EN NL AR; do
  R=()
  for b in $BOARDS; do for d in $DEVS; do
    f=$(ls r2/part-*/$b-$d-$L.png 2>/dev/null | head -1)
    if [ "$d" = canvas ]; then convert "$f" -resize 420x -gravity north -crop 420x900+0+0 +repage -background white -extent 420x900 tmp/$b-$d-$L.png
    else convert "$f" -resize 300x -gravity north -crop 300x900+0+0 +repage -background white -extent 300x900 tmp/$b-$d-$L.png; fi
    R+=(tmp/$b-$d-$L.png)
  done; done
  montage "${R[@]}" -tile 8x -geometry +6+6 -background '#d8d8de' sheets/$L-devices.png
done
# AR dark, three devices
R=(); for b in $BOARDS; do for d in canvas ipad-l iphone-p; do f=r2/dark/$b-$d-AR-dark.png; convert "$f" -resize 380x -gravity north -crop 380x900+0+0 +repage -background black -extent 380x900 tmp/dk-$b-$d.png; R+=(tmp/dk-$b-$d.png); done; done
montage "${R[@]}" -tile 6x -geometry +6+6 -background '#d8d8de' sheets/AR-dark.png
ls -la sheets
