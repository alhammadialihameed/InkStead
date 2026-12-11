#!/bin/bash
# play.sh <device> <Area> <name> '<steps json>'
P=/tmp/claude-1000/-home-aliha-Dev-InkStead/5316d28f-4c28-49a3-b7e3-3cd852c9ae40/scratchpad/proto/lumen
S=/tmp/claude-1000/-home-aliha-Dev-InkStead/5316d28f-4c28-49a3-b7e3-3cd852c9ae40/scratchpad
if [ "$1" = ipad ]; then W=1180; H=820; else W=402; H=874; fi
mkdir -p $P/png/read
rm -f $P/png/read/$3-*.png
node $S/render/play.js $P/project/$1/$2.dc.html $P/png/read/$3 $W $H "$4"
