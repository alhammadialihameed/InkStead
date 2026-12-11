# SPDX-License-Identifier: GPL-3.0-or-later
"""The tokens in the inkdesign library for HarmonyOS. Run: python3 -m unittest discover -s tools/tokens"""

import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "tokens"))
sys.path.insert(0, str(ROOT / "tools" / "elements"))

import arkts as elements  # noqa: E402


class ElementTokens(unittest.TestCase):
    def setUp(self):
        self.text = elements.arkts(ROOT)

    def test_each_element_token_reads_its_shared_color(self):
        self.assertIn("export class ButtonTokens {", self.text)
        self.assertIn("  static primaryFill(c: ThemeColors): string {\n    return c.accentFill;\n  }", self.text)
        self.assertIn("import { ThemeColors } from './Tokens';", self.text)

    def test_reserved_words_get_a_suffix(self):
        self.assertIn("static importColor(", self.text)
        self.assertNotRegex(self.text, r"static (import|new|default|delete|in)\(")

    def test_the_built_in_statics_of_a_class_get_a_suffix(self):
        self.assertIn("static nameColor(", self.text)
        self.assertNotRegex(self.text, r"static (name|length|prototype|caller|arguments|call|apply|bind|toString)\(")

    def test_the_library_exports_them(self):
        index = (ROOT / "harmony/inkdesign/Index.ets").read_text(encoding="utf-8")
        self.assertIn("export * from './src/main/ets/Tokens';", index)
        self.assertIn("export * from './src/main/ets/ElementTokens';", index)

    def test_the_file_is_up_to_date(self):
        path = ROOT / elements.OUT
        self.assertTrue(path.exists())
        self.assertEqual(path.read_text(encoding="utf-8"), self.text, "run python3 tools/elements/arkts.py")


if __name__ == "__main__":
    unittest.main()
