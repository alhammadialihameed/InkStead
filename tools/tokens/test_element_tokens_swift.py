# SPDX-License-Identifier: GPL-3.0-or-later
"""The tokens in the InkDesign package for iPad and iPhone. Run: python3 -m unittest discover -s tools/tokens"""

import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "tokens"))
sys.path.insert(0, str(ROOT / "tools" / "elements"))

import generate as g  # noqa: E402
import swift as elements  # noqa: E402


class SharedTokensInThePackage(unittest.TestCase):
    def test_they_are_written_into_inkdesign(self):
        self.assertEqual(g.SWIFT_OUT, Path("apple/InkDesign/Sources/InkDesign/Tokens.swift"))

    def test_every_declaration_is_public(self):
        text = g.generate()[g.SWIFT_OUT]
        loose = re.findall(r"^\s*(?:enum|struct|let|static let|static var|var|func|init\()", text, re.MULTILINE)
        self.assertEqual(loose, [], "declarations the app could not read")
        self.assertIn("public enum Tokens {", text)
        self.assertIn("public init(hex: UInt32", text)


class ElementTokens(unittest.TestCase):
    def setUp(self):
        self.text = elements.swift(ROOT)

    def test_each_element_token_reads_its_shared_color(self):
        self.assertIn("public enum ButtonTokens {", self.text)
        self.assertIn("public static func primaryFill(_ c: Tokens.Color) -> SwiftUI.Color { c.accentFill }", self.text)
        self.assertIn("public static func disabledLabel(_ c: Tokens.Color) -> SwiftUI.Color { c.onSurfaceDisabled }", self.text)

    def test_keywords_are_escaped(self):
        self.assertIn("func `import`(", self.text)
        self.assertNotRegex(self.text, r"func (import|open|default|case)\(")

    def test_the_file_is_up_to_date(self):
        path = ROOT / elements.OUT
        self.assertTrue(path.exists())
        self.assertEqual(path.read_text(encoding="utf-8"), self.text, "run python3 tools/elements/swift.py")


if __name__ == "__main__":
    unittest.main()
