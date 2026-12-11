#!/bin/bash
# sweep.sh <device> <mode>: first frame (after 1.5 s) of every board in that mode, one labelled contact sheet.
P=/tmp/claude-1000/-home-aliha-Dev-InkStead/5316d28f-4c28-49a3-b7e3-3cd852c9ae40/scratchpad/proto/lumen
dev=$1; mode=$2; out=$P/png/final/sw-$dev-$mode; mkdir -p $out
ls $P/project/$dev/*.dc.html | xargs -n1 basename | sed 's/.dc.html//' | grep -v '^_' | xargs -P 4 -I{} bash -c "bash $P/gen/fin.sh $dev {} sw_${dev}_${mode}_{} '[{\"wait\":1500}]' $mode >/dev/null 2>&1; f=\$(ls $P/png/final/sw_${dev}_${mode}_{}-*.png | grep -v sheet | tail -1); convert \$f -resize $([ $dev = ipad ] && echo 590x410 || echo 268x583) -gravity north -background '#333' -splice 0x22 -fill white -pointsize 16 -annotate +0+2 {} $out/{}.png"
montage $out/*.png -geometry +4+4 -tile $([ $dev = ipad ] && echo 4x || echo 8x) -background '#888' $P/png/final/sw-$dev-$mode.png
