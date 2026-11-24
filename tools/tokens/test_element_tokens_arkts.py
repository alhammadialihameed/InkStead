# SPDX-License-Identifier: GPL-3.0-or-later
"""The tokens in the InkDesign library for HarmonyOS. Run: python3 -m unittest discover -s tools/tokens"""

import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "tokens"))
sys.path.insert(0, str(ROOT / "tools" / "elements"))

import generate as g  # noqa: E402
import arkts as elements  # noqa: E402


class SharedTokensInTheLibrary(unittest.TestCase):
    def test_they_are_written_into_inkdesign(self):
        self.assertEqual(g.ARKTS_OUT, Path("harmony/inkdesign/src/main/ets/Tokens.ets"))


class ElementTokens(unittest.TestCase):
    def setUp(self):
        self.text = elements.arkts(ROOT)

    def test_each_element_token_reads_its_shared_color(self):
        self.assertIn("export class ButtonTokens {", self.text)
        self.assertIn("  static primaryFill(c: ThemeColors): string {\n    return c.accent;\n  }", self.text)
        self.assertIn("  static disabledLabel(c: ThemeColors): string {\n    return c.onSurfaceDisabled;\n  }", self.text)

    def test_a_class_s_own_members_are_not_overwritten(self):
        # Font picker's "name" would be Function.name.
        self.assertIn("static nameColor(c: ThemeColors)", self.text)
        self.assertNotRegex(self.text, r"static (name|length|prototype)\(")

    def test_the_file_is_up_to_date(self):
        path = ROOT / elements.OUT
        self.assertTrue(path.exists())
        self.assertEqual(path.read_text(encoding="utf-8"), self.text, "run python3 tools/elements/arkts.py")


if __name__ == "__main__":
    unittest.main()
