#!/bin/bash
# Runs ds-check in parallel groups and merges the reports into <out>/check.json.
cd "$(dirname "$0")/.." || exit 1
OUT=$1; shift
mkdir -p "$OUT"
G1=Overview,Colors G2=Type,Components G3=Icons,Ink G4=Patterns G5=Glow,Languages G6=Coverage
for g in "$G1" "$G2" "$G3" "$G4" "$G5" "$G6"; do
  node i18n/ds-check.js "$OUT/part-${g%%,*}" --boards "$g" "$@" > "$OUT/log-${g%%,*}.txt" 2>&1 &
done
wait
node -e "
const fs=require('fs'),p=require('path');const o=process.argv[1];const all={};
for(const d of fs.readdirSync(o)) if(d.startsWith('part-')){ try{Object.assign(all,JSON.parse(fs.readFileSync(p.join(o,d,'check.json'),'utf8')))}catch(e){} }
fs.writeFileSync(p.join(o,'check.json'),JSON.stringify(all));console.log('merged',Object.keys(all).length);" "$OUT"
