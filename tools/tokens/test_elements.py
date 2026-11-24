# SPDX-License-Identifier: GPL-3.0-or-later
"""Contrast of every element, part by part and state by state (#237).

Reads `design/elements/*.json`. Each check row names a part, its element token, what it sits on and its kind:
text 4.5:1, parts, disabled parts and the focus ring 3:1; in the high-contrast and e-ink themes 7:1 and 4.5:1.
Decoration has no minimum. "surfaces" means every surface the element may sit on.
Run: python3 -m unittest discover -s tools/tokens
"""

import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "elements"))

import model as m  # noqa: E402


class Elements(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tokens = m.load_tokens()
        cls.elements = m.load_elements()

    def test_there_are_elements(self):
        self.assertTrue(self.elements, "design/elements has no element files")

    def test_names_and_references(self):
        problems = [p for e in self.elements for p in m.validate(e, self.tokens)]
        self.assertEqual(problems, [], "\n".join(problems))

    def test_every_part_in_every_state_and_theme(self):
        failures = [f for e in self.elements for f in m.failures(e, self.tokens)]
        self.assertEqual(failures, [], "\n".join(failures))

    def test_element_tokens_are_unique(self):
        seen = {}
        clashes = []
        for e in self.elements:
            for name in e["tokens"]:
                if name in seen:
                    clashes.append(f"{name} in {seen[name]} and {e['id']}")
                seen[name] = e["id"]
        self.assertEqual(clashes, [], "\n".join(clashes))

    def test_disabled_is_never_opacity(self):
        # #237: no opacity on tokens. Element files say so by not having an opacity field at all.
        bad = [e["id"] for e in self.elements if "opacity" in str(e["tokens"]).lower()]
        self.assertEqual(bad, [])


if __name__ == "__main__":
    unittest.main()
