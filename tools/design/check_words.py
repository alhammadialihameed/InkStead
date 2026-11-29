#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Every string uses its own platform's words (docs/release/ready-for-1.0.md, section 3).

Each app names its own platform's things: VoiceOver, App Store, iCloud and ⌘ on Apple; TalkBack, Google Play and
Ctrl on Android; Screen Reader, AppGallery, Huawei Cloud Drive and HUAWEI ID on HarmonyOS. This check reads every
language of each app's string catalogs and fails on another platform's word:

- Apple: `apple/**/*.xcstrings` (every localization of every key);
- Android: `android/**/src/main/res/values*/strings*.xml` (strings, plurals and string arrays);
- HarmonyOS: `harmony/**/src/main/resources/*/element/*.json` (string and plural values).

A string that names another platform on purpose (Join a library from another device, an import from another
platform's app) is listed in ALLOWED with its key and the reason. The list is short and only for such texts.

    python3 tools/design/check_words.py                    # all three
    python3 tools/design/check_words.py --platform apple   # one platform
"""
import argparse
import json
import pathlib
import re
import sys
import xml.etree.ElementTree as ET

# The words each platform's strings may not use: the other platforms' own names. Matched as whole words, case as
# written (the names are proper nouns), except where noted.
FOREIGN = {
    "apple": [
        "TalkBack", "Google Play", "Play Store", "Ctrl", "Gemini", "Google Assistant",
        "AppGallery", "HUAWEI ID", "Huawei ID", "Huawei Cloud Drive", "Celia", "M-Pencil", "ScreenReader",
    ],
    "android": [
        "VoiceOver", "App Store", "iCloud", "⌘", "Apple Pencil", "Siri", "Face ID", "Touch ID",
        "AppGallery", "HUAWEI ID", "Huawei ID", "Huawei Cloud Drive", "Celia", "M-Pencil", "ScreenReader",
    ],
    "harmony": [
        "VoiceOver", "TalkBack", "App Store", "iCloud", "⌘", "Apple Pencil", "Siri", "Face ID", "Touch ID",
        "Google Play", "Play Store", "Gemini", "Google Assistant",
    ],
}

# (platform, key) -> why the string names another platform on purpose.
ALLOWED: dict[tuple[str, str], str] = {}


def pattern(word: str) -> re.Pattern:
    # A symbol is matched as it is; a name as a whole word (not "iCloudy", not inside "ScreenReaders").
    if not word[0].isalnum():
        return re.compile(re.escape(word))
    return re.compile(r"(?<![\w-])" + re.escape(word) + r"(?![\w])")


PATTERNS = {platform: [(word, pattern(word)) for word in words] for platform, words in FOREIGN.items()}


def hits(platform: str, text: str) -> list[str]:
    """The foreign words in one string of `platform`."""
    return [word for word, regex in PATTERNS[platform] if regex.search(text)]


def apple_strings(repo: pathlib.Path):
    for path in sorted(repo.glob("apple/**/*.xcstrings")):
        data = json.loads(path.read_text(encoding="utf-8"))
        for key, entry in data.get("strings", {}).items():
            texts = {"(key)": key}
            for lang, loc in entry.get("localizations", {}).items():
                for text in _xcstrings_values(loc):
                    texts.setdefault(lang, "")
                    texts[lang] += " " + text
            for lang, text in texts.items():
                yield path, key, lang, text


def _xcstrings_values(loc: dict):
    unit = loc.get("stringUnit")
    if unit and "value" in unit:
        yield unit["value"]
    for variations in loc.get("variations", {}).values():
        for variant in variations.values():
            yield from _xcstrings_values(variant)
    for sub in loc.get("substitutions", {}).values():
        yield from _xcstrings_values(sub)


def android_strings(repo: pathlib.Path):
    for path in sorted(repo.glob("android/**/src/main/res/values*/strings*.xml")):
        lang = path.parent.name.removeprefix("values").lstrip("-") or "en"
        root = ET.parse(path).getroot()
        for element in root:
            name = element.get("name", "")
            if element.tag == "string":
                yield path, name, lang, "".join(element.itertext())
            elif element.tag in ("plurals", "string-array"):
                yield path, name, lang, " ".join("".join(item.itertext()) for item in element)


def harmony_strings(repo: pathlib.Path):
    for path in sorted(repo.glob("harmony/**/src/main/resources/*/element/*.json")):
        lang = path.parent.parent.name
        data = json.loads(path.read_text(encoding="utf-8"))
        for kind in ("string", "plural"):
            for entry in data.get(kind, []) or []:
                value = entry.get("value")
                if isinstance(value, list):
                    value = " ".join(v.get("value", "") if isinstance(v, dict) else str(v) for v in value)
                yield path, entry.get("name", ""), lang, str(value or "")


READERS = {"apple": apple_strings, "android": android_strings, "harmony": harmony_strings}


def problems(repo: pathlib.Path, platform: str) -> list[tuple[str, str, str, str]]:
    """(file, key, language, word) for every foreign word in `platform`'s strings."""
    found = []
    for path, key, lang, text in READERS[platform](repo):
        if (platform, key) in ALLOWED:
            continue
        for word in hits(platform, text):
            found.append((str(path.relative_to(repo)), key, lang, word))
    return found


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--platform", choices=sorted(READERS), action="append",
                        help="check only this platform (may be given more than once)")
    args = parser.parse_args(argv)
    repo = pathlib.Path(__file__).resolve().parents[2]
    failed = 0
    for platform in args.platform or sorted(READERS):
        found = problems(repo, platform)
        for path, key, lang, word in found:
            print(f"{path}: {lang}: '{key}' uses {word}")
        failed += len(found)
        print(f"{platform}: {len(found)} strings use another platform's words")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
