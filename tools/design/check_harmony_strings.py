#!/usr/bin/env python3
"""HarmonyOS strings: every key the app uses has an entry (2026-11-28).

Twice a commit rewrote a whole `resources/base/element/string_*.json` with only its new strings, dropping keys the
screens still used; only a full hvigor build would have said so. This check reads the working tree and fails when:

1. a key used in `harmony/entry/src/main/ets` has no entry in `resources/base/element/*.json`:
   `$r('app.string.x')`, `$r('app.plural.x')`, `getStringByNameSync('x', …)` and `getPluralStringByNameSync('x', …)`;
2. a name is defined twice in one language (the resource compiler refuses it);
3. a resource file is not valid JSON.

Keys missing in nl or ar fall back to English; they are counted, not failed.

    python3 tools/design/check_harmony_strings.py
"""
import collections
import json
import pathlib
import re
import sys

ETS = "harmony/entry/src/main/ets"
RES = "harmony/entry/src/main/resources"
USES = [
    re.compile(r"\$r\(\s*'app\.(string|plural)\.([A-Za-z0-9_]+)'"),
    re.compile(r"getStringByNameSync\(\s*'([A-Za-z0-9_]+)'"),
    re.compile(r"getPluralStringByNameSync\(\s*'([A-Za-z0-9_]+)'"),
]


def defined(repo: pathlib.Path, lang: str, failures: list) -> dict:
    names = collections.defaultdict(collections.Counter)
    for path in sorted((repo / RES / lang / "element").glob("*.json")):
        try:
            data = json.loads(path.read_text(encoding="utf-8"))
        except ValueError as e:
            failures.append(f"{path.relative_to(repo)}: not valid JSON ({e})")
            continue
        for kind, entries in data.items():
            if not isinstance(entries, list):
                continue
            for entry in entries:
                names[kind][entry.get("name")] += 1
    return names


def main() -> int:
    repo = pathlib.Path(__file__).resolve().parents[2]
    failures = []
    langs = {lang: defined(repo, lang, failures) for lang in ("base", "nl", "ar")}
    for lang, kinds in langs.items():
        for kind, counts in kinds.items():
            for name, n in counts.items():
                if n > 1:
                    failures.append(f"{RES}/{lang}: {kind} '{name}' is defined {n} times")
    base = langs["base"]
    strings = set(base.get("string", {})) | set(base.get("plural", {}))
    for path in sorted((repo / ETS).rglob("*.ets")):
        for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
            for pattern in USES:
                for m in pattern.finditer(line):
                    if pattern is USES[0]:
                        kind, name = m.group(1), m.group(2)
                        ok = name in base.get(kind, {})
                    else:
                        name = m.group(1)
                        ok = name in strings
                    if not ok:
                        failures.append(f"{path.relative_to(repo)}:{number}: '{name}' has no entry in {RES}/base")
    if failures:
        print("HarmonyOS strings:")
        print("\n".join(failures))
        return 1
    gaps = {lang: len(set(base.get("string", {})) - set(langs[lang].get("string", {}))) for lang in ("nl", "ar")}
    print(f"every string the app uses has an entry (English only: nl {gaps['nl']}, ar {gaps['ar']})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
