#!/bin/bash
# vplay.sh <device> <Area> <name> '<steps json>' [dark] : play.js run into png/pen2, light or dark (temp copy), plus a contact sheet.
P=/tmp/claude-1000/-home-aliha-Dev-InkStead/5316d28f-4c28-49a3-b7e3-3cd852c9ae40/scratchpad/proto/lumen
S=$P/../..
if [ "$1" = ipad ]; then W=1180; H=820; G=590x410; TL=3x; else W=402; H=874; G=268x583; TL=6x; fi
F=$P/project/$1/$2.dc.html
if [ "$5" = dark ]; then T=$P/png/pen2/_dark/$1; mkdir -p $T
  sed 's/"dark":{"editor":"boolean","default":false}/"dark":{"editor":"boolean","default":true}/' $F > $T/$2.dc.html
  grep -q '"dark":{"editor":"boolean","default":true}' $T/$2.dc.html || echo "warn: dark default not switched"; F=$T/$2.dc.html; fi
mkdir -p $P/png/pen2; rm -f $P/png/pen2/$3-*.png
node $S/render/play.js $F $P/png/pen2/$3 $W $H "$4"
montage $P/png/pen2/$3-[0-9]*.png -geometry $G+4+4 -tile $TL -background '#888' $P/png/pen2/$3-sheet.png 2>/dev/null
