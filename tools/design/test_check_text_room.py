# SPDX-License-Identifier: GPL-3.0-or-later
"""Tests for check_text_room.py."""

import unittest

import check_text_room as check


def rules(text: str) -> list[str]:
    return [rule for _, rule, _ in check.problems(text)]


class TextRoom(unittest.TestCase):
    def test_a_text_with_a_fixed_size(self):
        self.assertEqual(rules("Text(label)\n  .fontSize(13)\n  .height(32)\n"), ["fixed-text-size"])
        self.assertEqual(rules("Text(label)\n  .width(96)\n"), ["fixed-text-size"])
        # It may grow, and a box around the text is not the text.
        self.assertEqual(rules("Text(label)\n  .constraintSize({ minHeight: 32 })\n"), [])
        self.assertEqual(rules("Text(label)\n  .width('100%')\nRow()\n  .height(32)\n"), [])

    def test_max_lines_needs_an_ellipsis(self):
        self.assertEqual(rules("Text(a)\n  .maxLines(1)\n"), ["bare-max-lines"])
        self.assertEqual(rules("Text(a)\n  .maxLines(1)\n  .textOverflow({ overflow: TextOverflow.Ellipsis })\n"), [])

    def test_edges_that_dont_mirror(self):
        self.assertEqual(rules("  .padding({ left: Spacing.s4, top: 8 })"), ["one-sided-edge"])
        self.assertEqual(rules("  .margin({ right: 4 })"), ["one-sided-edge"])
        self.assertEqual(rules("  .padding({ left: 16, right: 8 })"), ["one-sided-edge"])
        self.assertEqual(rules("  .padding({ left: 6, right: 6, top: 8 })"), [])
        self.assertEqual(rules("  .padding({ start: LengthMetrics.vp(16), end: LengthMetrics.vp(8) })"), [])
        self.assertEqual(rules("  // .padding({ left: 4 }) was the old way"), [])

    def test_a_physical_side_says_so(self):
        self.assertEqual(rules("  .margin({ right: tray === 'right' ? 12 : 0 }) // physical: the side the person chose"), [])

    def test_icons_with_a_direction_mirror(self):
        self.assertEqual(rules("InkIcon({ path: IconPaths.chevronRight, iconSize: 16 })"), ["unmirrored-icon"])
        self.assertEqual(rules("InkIcon({\n  path: IconPaths.undo,\n  color: c\n})"), ["unmirrored-icon"])
        self.assertEqual(rules("InkIcon({ path: IconPaths.chevronRight, directional: true })"), [])
        self.assertEqual(rules("InkIcon({ path: IconPaths.plus, iconSize: 18 })"), [])


if __name__ == "__main__":
    unittest.main()
