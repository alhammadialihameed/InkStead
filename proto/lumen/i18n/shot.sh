#!/bin/bash
# shot.sh <device> <Area> <lang EN|NL|AR|Pseudo> <name> [steps] [dark]
P=/tmp/claude-1000/-home-aliha-Dev-InkStead/5316d28f-4c28-49a3-b7e3-3cd852c9ae40/scratchpad/proto/lumen
R=$P/../../render
dev=$1; area=$2; lang=$3; name=$4; steps=${5:-[]}; mode=${6:-light}
if [ $dev = ipad ]; then W=1180; H=820; else W=402; H=874; fi
T=$P/png/i18n/_tmp/$dev-$lang-$mode; mkdir -p $T
sed "s/\"language\":{\"editor\":\"enum\",\"options\":\[\"EN\",\"NL\",\"AR\",\"Pseudo\"\],\"default\":\"EN\"}/\"language\":{\"editor\":\"enum\",\"options\":[\"EN\",\"NL\",\"AR\",\"Pseudo\"],\"default\":\"$lang\"}/" $P/project/$dev/$area.dc.html > $T/$area.dc.html
[ $mode = dark ] && sed -i 's/"dark":{"editor":"boolean","default":false}/"dark":{"editor":"boolean","default":true}/' $T/$area.dc.html
rm -f $P/png/i18n/$name-*.png
(cd $R && node play.js $T/$area.dc.html $P/png/i18n/$name $W $H "$steps")
