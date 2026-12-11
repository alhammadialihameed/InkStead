#!/bin/bash
# darkplay.sh <device> <Area> <name> '<steps json>' : same as play.sh but with the dark tweak on (temp copy).
P=/tmp/claude-1000/-home-aliha-Dev-InkStead/5316d28f-4c28-49a3-b7e3-3cd852c9ae40/scratchpad/proto/lumen
S=/tmp/claude-1000/-home-aliha-Dev-InkStead/5316d28f-4c28-49a3-b7e3-3cd852c9ae40/scratchpad
if [ "$1" = ipad ]; then W=1180; H=820; else W=402; H=874; fi
T=$P/png/read/_dark/$1; mkdir -p $T
sed 's/"dark":{"editor":"boolean","default":false}/"dark":{"editor":"boolean","default":true}/' $P/project/$1/$2.dc.html > $T/$2.dc.html
grep -q '"default":true' $T/$2.dc.html || echo "warn: dark default not switched"
rm -f $P/png/read/$3-*.png
node $S/render/play.js $T/$2.dc.html $P/png/read/$3 $W $H "$4"
