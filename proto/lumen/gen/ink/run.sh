#!/bin/bash
# run.sh <device> <Area> <name> <stepsJSON>  -> renders, then tiles the shots into <name>-sheet.png
P=/tmp/claude-1000/-home-aliha-Dev-InkStead/5316d28f-4c28-49a3-b7e3-3cd852c9ae40/scratchpad/proto/lumen
R=$P/../../render
dev=$1; area=$2; name=$3; steps=$4
if [ $dev = ipad ]; then W=1180; H=820; G=590x410; T=2x; else W=402; H=874; G=268x583; T=4x; fi
rm -f $P/png/ink/$name-*.png
(cd $R && node play.js $P/project/$dev/$area.dc.html $P/png/ink/$name $W $H "$steps")
montage $P/png/ink/$name-[0-9]*.png -geometry $G+4+4 -tile $T -background '#888' $P/png/ink/$name-sheet.png 2>/dev/null
