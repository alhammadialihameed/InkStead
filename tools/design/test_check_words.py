# SPDX-License-Identifier: GPL-3.0-or-later
"""Tests for check_words.py."""

import json
import pathlib
import tempfile
import unittest
from unittest import mock

import check_words as check


def write(root: pathlib.Path, path: str, text: str) -> None:
    file = root / path
    file.parent.mkdir(parents=True, exist_ok=True)
    file.write_text(text, encoding="utf-8")


class Words(unittest.TestCase):
    def test_each_platform_refuses_the_others_words(self):
        self.assertEqual(check.hits("apple", "Turn on TalkBack, then press Ctrl+Z"), ["TalkBack", "Ctrl"])
        self.assertEqual(check.hits("android", "Ask Siri, or press ⌘Z"), ["⌘", "Siri"])
        self.assertEqual(check.hits("harmony", "Get it on Google Play"), ["Google Play"])

    def test_each_platform_keeps_its_own(self):
        self.assertEqual(check.hits("apple", "VoiceOver reads it; iCloud Drive keeps it; ⌘Z undoes"), [])
        self.assertEqual(check.hits("android", "TalkBack reads it; Ctrl+Z undoes; from Google Play"), [])
        self.assertEqual(check.hits("harmony", "Screen Reader reads it; HUAWEI ID; AppGallery; Ctrl+Z"), [])

    def test_whole_words_only(self):
        # Inside a longer word, or a different word with the same start, it is not the name.
        self.assertEqual(check.hits("android", "iClouds of dust"), [])
        self.assertEqual(check.hits("apple", "Celiac"), [])
        self.assertEqual(check.hits("android", "Send to (iCloud)."), ["iCloud"])

    def test_every_language_and_kind_is_read(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            write(root, "apple/App/Resources/A.xcstrings", json.dumps({"sourceLanguage": "en", "strings": {
                "Undo": {"localizations": {
                    "en": {"stringUnit": {"state": "translated", "value": "Undo"}},
                    "nl": {"stringUnit": {"state": "translated", "value": "Ongedaan maken (Ctrl+Z)"}},
                }},
                "%lld pages": {"localizations": {"ar": {"variations": {"plural": {
                    "one": {"stringUnit": {"state": "translated", "value": "صفحة"}},
                    "other": {"stringUnit": {"state": "translated", "value": "صفحات في TalkBack"}},
                }}}}},
            }}))
            write(root, "android/app/src/main/res/values-nl/strings.xml",
                  '<resources><string name="a">Met VoiceOver</string>'
                  '<plurals name="b"><item quantity="one">een</item><item quantity="other">%d in iCloud</item></plurals>'
                  '<string-array name="c"><item>Siri</item></string-array></resources>')
            write(root, "harmony/entry/src/main/resources/ar/element/string.json", json.dumps({
                "string": [{"name": "a", "value": "TalkBack"}],
                "plural": [{"name": "b", "value": [{"quantity": "other", "value": "App Store"}]}],
            }))
            self.assertEqual(sorted((k, lang, w) for _, k, lang, w in check.problems(root, "apple")),
                             [("%lld pages", "ar", "TalkBack"), ("Undo", "nl", "Ctrl")])
            self.assertEqual(sorted((k, lang, w) for _, k, lang, w in check.problems(root, "android")),
                             [("a", "nl", "VoiceOver"), ("b", "nl", "iCloud"), ("c", "nl", "Siri")])
            self.assertEqual(sorted((k, lang, w) for _, k, lang, w in check.problems(root, "harmony")),
                             [("a", "ar", "TalkBack"), ("b", "ar", "App Store")])

    def test_a_string_named_on_purpose_is_allowed(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            write(root, "android/app/src/main/res/values/strings.xml",
                  '<resources><string name="from_ipad">Join a library made on an iPad with iCloud</string></resources>')
            self.assertEqual(len(check.problems(root, "android")), 1)
            with mock.patch.dict(check.ALLOWED, {("android", "from_ipad"): "names the other device's sync"}):
                self.assertEqual(check.problems(root, "android"), [])


if __name__ == "__main__":
    unittest.main()
