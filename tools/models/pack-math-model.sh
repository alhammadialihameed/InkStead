#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Packs the on-device math model (AUD-18) for the signed model list: downloads pix2text-mfr 1.5
# (MIT, by Breezedeus) at a fixed revision, checks every file, zips them uncompressed with the
# model card (which names the licence; the core reads the files straight from the zip), and prints
# the model list entry for it.
#
#   tools/models/pack-math-model.sh [out-dir]
#
# Then add the entry to manifest.json, publish the zip next to it, and sign the list
# (tools/models/README.md).
set -eu

REV=1cef9f0bdcd6a4c63df7de1311fb0894593340cc
BASE="https://huggingface.co/breezedeus/pix2text-mfr-1.5/resolve/$REV"
OUT="${1:-.}"
NAME=pix2text-mfr-1.5.zip

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

fetch() {
  curl -fsSL -o "$WORK/$1" "$BASE/$1"
  got=$(shasum -a 256 "$WORK/$1" | cut -d' ' -f1)
  if [ "$got" != "$2" ]; then
    echo "$1: SHA-256 $got, expected $2" >&2
    exit 1
  fi
}

fetch encoder_model.onnx 080a3f660f08bc9ebcacdd96e34be6b6400f8c7e62d7cd0dd8251badc37f610b
fetch decoder_model.onnx 917deb98e91a0453c5f234f58a0f32f9fb037de8527c7eb4ed394daf9e692f2a
fetch tokenizer.json 4ffbeb2143e6a38324bb6111b7a8109530d38a076a8439aa5777535f0a32758a
curl -fsSL -o "$WORK/README.md" "https://huggingface.co/breezedeus/pix2text-mfr-1.5/raw/$REV/README.md"

mkdir -p "$OUT"
rm -f "$OUT/$NAME"
# -0: stored, -X: no extra attributes, so the zip is the same on every machine for the same files.
(cd "$WORK" && touch -t 202507250831 encoder_model.onnx decoder_model.onnx tokenizer.json README.md \
  && zip -0 -X -q "$NAME" encoder_model.onnx decoder_model.onnx tokenizer.json README.md)
mv "$WORK/$NAME" "$OUT/$NAME"

SIZE=$(wc -c < "$OUT/$NAME" | tr -d ' ')
SHA=$(shasum -a 256 "$OUT/$NAME" | cut -d' ' -f1)
cat <<JSON
{
  "id": "pix2text-mfr-1.5",
  "kind": "math",
  "version": "1.5",
  "file": "$NAME",
  "size": $SIZE,
  "sha256": "$SHA",
  "license": "MIT",
  "urls": ["https://github.com/alhammadialihameed/inkstead/releases/download/speech-models/$NAME"]
}
JSON
