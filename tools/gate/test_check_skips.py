#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Tests of check_skips.py. Run: python3 tools/gate/test_check_skips.py"""
import os
import pathlib
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import check_skips  # noqa: E402


def write(root: pathlib.Path, path: str, text: str) -> None:
    file = root / path
    file.parent.mkdir(parents=True, exist_ok=True)
    file.write_text(text, encoding="utf-8")


class Skips(unittest.TestCase):
    def found(self, path: str, text: str) -> list[str]:
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            write(root, path, text)
            return check_skips.problems(root)

    def test_a_bare_ignore_in_the_core_is_found(self):
        self.assertEqual(len(self.found("core/src/a.rs", "#[test]\n#[ignore]\nfn slow() {}\n")), 1)
        self.assertEqual(self.found("core/src/a.rs", '#[test]\n#[ignore = "release timing"]\nfn slow() {}\n'), [])

    def test_android_needs_the_reason(self):
        self.assertEqual(len(self.found("android/app/T.kt", "@Ignore\n@Test fun a() {}\n")), 1)
        self.assertEqual(self.found("android/app/T.kt", '@Ignore("#123")\n@Test fun a() {}\n'), [])

    def test_apple_needs_the_message(self):
        self.assertEqual(len(self.found("apple/T.swift", "throw XCTSkip()\n")), 1)
        self.assertEqual(len(self.found("apple/T.swift", "try XCTSkipIf(isPhone)\n")), 1)
        self.assertEqual(len(self.found("apple/T.swift", "try XCTSkipUnless(UIDevice.current.isPad())\n")), 1)
        self.assertEqual(self.found("apple/T.swift", 'try XCTSkipIf(isPhone, "the iPad editor")\n'), [])
        self.assertEqual(self.found("apple/T.swift",
                                    'try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the iPad")\n'), [])
        self.assertEqual(self.found("apple/T.swift", 'throw XCTSkip("no PDF engine")\n'), [])

    def test_harmony_skips_nothing(self):
        self.assertEqual(len(self.found("harmony/entry/src/test/A.test.ets", "xit('a', 0, () => {})\n")), 1)
        self.assertEqual(len(self.found("harmony/entry/src/test/A.test.ets", "it.skip('a', 0, () => {})\n")), 1)
        self.assertEqual(self.found("harmony/entry/src/test/A.test.ets", "it('a', 0, () => {})\n"), [])


if __name__ == "__main__":
    unittest.main()
