#!/bin/bash
# fin.sh <device> <Area> <name> '<steps json>' [light|dark|more|reduced|darkmore]
# Renders a board (optionally with dark / Increase Contrast / Reduce Motion forced on), then tiles a contact sheet.
P=/tmp/claude-1000/-home-aliha-Dev-InkStead/5316d28f-4c28-49a3-b7e3-3cd852c9ae40/scratchpad/proto/lumen
R=$P/../../render
dev=$1; area=$2; name=$3; steps=${4:-[]}; mode=${5:-light}
if [ $dev = ipad ]; then W=1180; H=820; G=590x410; T=3x; else W=402; H=874; G=268x583; T=6x; fi
src=$P/project/$dev/$area.dc.html
if [ $mode != light ]; then
  T2=$P/png/final/_tmp/$dev; mkdir -p $T2; cp $src $T2/$area.dc.html; src=$T2/$area.dc.html
  case $mode in *dark*) sed -i 's/"dark":{"editor":"boolean","default":false}/"dark":{"editor":"boolean","default":true}/' $src;; esac
  case $mode in *more*) sed -i 's/this.state = {"theme":null,"run":true/this.state = {"theme":null,"run":true,"moreContrast":true/' $src;; esac
  case $mode in reduced) sed -i 's/this.state = {"theme":null,"run":true/this.state = {"theme":null,"run":true,"reduceMotion":true/' $src;; esac
fi
rm -f $P/png/final/$name-*.png
(cd $R && node play.js $src $P/png/final/$name $W $H "$steps")
montage $P/png/final/$name-[0-9]*.png -geometry $G+4+4 -tile $T -background '#888' $P/png/final/$name-sheet.png 2>/dev/null
