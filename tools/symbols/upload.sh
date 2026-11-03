#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Uploads one release's symbols, as collected by apple/scripts/collect-symbols.sh,
# android/scripts/collect-symbols.sh or harmony/scripts/collect-symbols.sh, to the crash server
# (GlitchTip, or any server with the Sentry API that sentry-cli talks to). See
# docs/formats/crash-reports.md, "Symbols per release".
#
# Usage: tools/symbols/upload.sh <release folder>
#
# The folder holds what the collect scripts wrote:
#   release.txt      the release name the app's reports carry ("inkstead@0.1.0")
#   debug-files/     dSYM bundles, ELF libraries with debug info, native-debug-symbols.zip
#   proguard/        mapping.txt from R8
#   sourcemaps/      ArkTS source maps, as <debug id>.map
#   debug-ids.txt    the debug id of each file, as the app's reports name them (debug_id.py)
#
# The server, from the environment; with any of them unset nothing is uploaded and the folder
# stays as it is, so a development machine never sends anything by accident:
#   INKSTEAD_SYMBOLS_URL       e.g. https://crash.example.eu (no trailing /api)
#   INKSTEAD_SYMBOLS_TOKEN     an auth token with project:write (GlitchTip: Profile > Auth Tokens)
#   INKSTEAD_SYMBOLS_ORG       the organization slug
#   INKSTEAD_SYMBOLS_PROJECT   the project slug
#
# Needs curl, zip and python3, nothing else (no sentry-cli). The endpoints are the ones
# sentry-cli's older commands use, which GlitchTip implements:
#   POST /api/0/projects/<org>/<project>/files/dsyms/                    debug files, in a zip
#   POST /api/0/organizations/<org>/releases/                            the release
#   POST /api/0/organizations/<org>/releases/<release>/files/            a source map

set -euo pipefail

folder="${1:?usage: upload.sh <release folder>}"
[[ -d "$folder" ]] || { echo "No folder $folder" >&2; exit 1; }
folder="$(cd "$folder" && pwd)"
here="$(cd "$(dirname "$0")" && pwd)"

missing=()
for var in INKSTEAD_SYMBOLS_URL INKSTEAD_SYMBOLS_TOKEN INKSTEAD_SYMBOLS_ORG INKSTEAD_SYMBOLS_PROJECT; do
  [[ -n "${!var:-}" ]] || missing+=("$var")
done
if (( ${#missing[@]} )); then
  echo "Symbols kept in $folder, not uploaded (not set: ${missing[*]})."
  exit 0
fi

# The ids the server will file them under, the same the reports carry in debug_meta.
[[ -f "$folder/debug-ids.txt" ]] && sed 's/^/  /' "$folder/debug-ids.txt"

url="${INKSTEAD_SYMBOLS_URL%/}"
org="$INKSTEAD_SYMBOLS_ORG"
project="$INKSTEAD_SYMBOLS_PROJECT"
release="$(cat "$folder/release.txt" 2>/dev/null || true)"
[[ -n "$release" ]] || { echo "No release.txt in $folder" >&2; exit 1; }

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

# The token goes through a file, so it never shows in the process list.
auth="$work/auth"
printf 'header = "Authorization: Bearer %s"\n' "$INKSTEAD_SYMBOLS_TOKEN" > "$auth"

post() {
  # post <path> <curl args...>: fails on any answer that isn't 2xx.
  local path="$1"
  shift
  local code
  code="$(curl -sS -o "$work/answer" -w '%{http_code}' -K "$auth" "$@" "$url$path")"
  if [[ "$code" != 2* ]]; then
    echo "  $path answered $code: $(head -c 300 "$work/answer")" >&2
    return 1
  fi
}

uploaded=0

# Debug files: one zip each, as sentry-cli's legacy upload does.
if [[ -d "$folder/debug-files" ]]; then
  while IFS= read -r -d '' item; do
    name="$(basename "$item")"
    zip_file="$work/$name.zip"
    case "$item" in
      *.zip) cp "$item" "$zip_file" ;;
      *) (cd "$(dirname "$item")" && zip -qr "$zip_file" "$name") ;;
    esac
    echo "debug file  ${item#"$folder/"}"
    post "/api/0/projects/$org/$project/files/dsyms/" -F "file=@$zip_file"
    uploaded=$((uploaded + 1))
  done < <(find "$folder/debug-files" -mindepth 1 \( -name '*.dSYM' -prune -o -type f \) -print0 | sort -z)
fi

# R8 mappings: a zip with proguard/<uuid>.txt, the UUID as sentry-cli derives it (version 5,
# from the file's content), which the app's reports name in their proguard image.
if [[ -d "$folder/proguard" ]]; then
  for mapping in "$folder"/proguard/*.txt; do
    [[ -f "$mapping" ]] || continue
    uuid="$(python3 -I "$here/debug_id.py" proguard "$mapping" | sed 's/.*uuid=//')"
    mkdir -p "$work/proguard-$uuid/proguard"
    cp "$mapping" "$work/proguard-$uuid/proguard/$uuid.txt"
    (cd "$work/proguard-$uuid" && zip -qr "$work/proguard-$uuid.zip" proguard)
    echo "R8 mapping  $(basename "$mapping") as $uuid"
    post "/api/0/projects/$org/$project/files/dsyms/" -F "file=@$work/proguard-$uuid.zip"
    uploaded=$((uploaded + 1))
  done
fi

# Source maps belong to a release; creating one that exists already is fine.
if compgen -G "$folder/sourcemaps/*" >/dev/null; then
  body="$(python3 -I -c 'import json, sys; print(json.dumps({"version": sys.argv[1], "projects": [sys.argv[2]]}))' "$release" "$project")"
  post "/api/0/organizations/$org/releases/" -H 'Content-Type: application/json' -d "$body" || true
  encoded="$(python3 -I -c 'import sys, urllib.parse; print(urllib.parse.quote(sys.argv[1], safe=""))' "$release")"
  for map in "$folder"/sourcemaps/*; do
    echo "source map  $(basename "$map") for $release"
    post "/api/0/organizations/$org/releases/$encoded/files/" \
      -F "file=@$map" -F "name=~/$(basename "$map")"
    uploaded=$((uploaded + 1))
  done
fi

echo "Uploaded $uploaded file(s) for $release to $url."
