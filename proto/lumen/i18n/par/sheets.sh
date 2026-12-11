#!/bin/bash
# sheets.sh <pairDir> <outDir> : side-by-side EN | AR mirrored | difference of the two, one row per state.
#   <outDir>/<dev>-<Board>.png      every state of one board
#   <outDir>/all-<dev>.png          first frame of every board of a device (EN | AR mirrored)
# Mirroring the Arabic render makes composition differences jump out: in a correct mirror only the words differ.
IN=$1; OUT=$2; mkdir -p "$OUT/tmp"
for j in "$IN"/*.json; do
  b=$(basename "$j" .json); dev=${b%%-*}
  case $dev in ipad) S=560;; iphone) S=260;; motion) S=$(identify -format %w "$IN/$b-EN-t0.png" 2>/dev/null | awk '{print ($1>600)?560:260}');; system) S=620;; esac
  rows=()
  for en in "$IN/$b"-EN-t*.png; do
    t=${en##*-EN-}; t=${t%.png}; ar="$IN/$b-AR-$t.png"; [ -f "$ar" ] || continue
    convert "$en" -resize ${S}x "$OUT/tmp/$b-$t-en.png"
    convert "$ar" -flop -resize ${S}x "$OUT/tmp/$b-$t-ar.png"
    convert "$OUT/tmp/$b-$t-en.png" "$OUT/tmp/$b-$t-ar.png" -compose difference -composite -negate -level 30%,100% "$OUT/tmp/$b-$t-df.png"
    montage -label "EN $t" "$OUT/tmp/$b-$t-en.png" -label "AR mirrored $t" "$OUT/tmp/$b-$t-ar.png" -label "difference" "$OUT/tmp/$b-$t-df.png" -tile 3x -geometry +4+4 -pointsize 14 -background '#9a9aa2' "$OUT/tmp/$b-$t-row.png"
    rows+=("$OUT/tmp/$b-$t-row.png")
  done
  [ ${#rows[@]} -gt 0 ] && convert "${rows[@]}" -append -gravity north -background '#55555c' -splice 0x26 -fill white -pointsize 18 -annotate +0+3 "$b" "$OUT/$b.png"
done
for dev in ipad iphone motion system; do
  L=(); for j in "$IN"/$dev-*.json; do b=$(basename "$j" .json); [ -f "$OUT/tmp/$b-t0-en.png" ] || continue
    convert "$OUT/tmp/$b-t0-en.png" "$OUT/tmp/$b-t0-ar.png" +append -gravity north -background '#55555c' -splice 0x22 -fill white -pointsize 15 -annotate +0+2 "${b#*-}  EN | AR mirrored" "$OUT/tmp/$b-pair.png"; L+=("$OUT/tmp/$b-pair.png"); done
  [ ${#L[@]} -gt 0 ] && montage "${L[@]}" -tile $([ $dev = iphone ] && echo 4x || echo 2x) -geometry +6+6 -background '#9a9aa2' "$OUT/all-$dev.png"
done
ls "$OUT" | grep -c png
