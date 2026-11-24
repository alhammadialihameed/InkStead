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

    def test_a_text_call_over_several_lines(self):
        # The attributes come after the call's closing bracket, not on the line after Text(.
        self.assertEqual(rules("Text(getContext(this).resourceManager.getStringSync($r('app.string.page').id,\n"
                               "  i + 1))\n  .fontSize(13)\n  .height(32)\n"), ["fixed-text-size"])
        self.assertEqual(rules("Text(\n  label\n)\n  .maxLines(1)\n"), ["bare-max-lines"])
        self.assertEqual(rules("Text(\n  label\n)\n  .constraintSize({ minHeight: 32 })\n"), [])

    def test_a_size_from_a_token_is_fixed_too(self):
        self.assertEqual(rules("Text(label)\n  .height(Size.hitTarget)\n"), ["fixed-text-size"])
        self.assertEqual(rules("Text(label)\n  .width(Spacing.s10)\n"), ["fixed-text-size"])
        self.assertEqual(rules("Text(label)\n  .height(ROW_HEIGHT)\n"), ["fixed-text-size"])
        # Percentages and the layout's own numbers are not.
        self.assertEqual(rules("Text(label)\n  .width('100%')\n  .height(this.rowHeight())\n"), [])

    def test_a_comment_inside_the_attributes(self):
        self.assertEqual(rules("Text(label)\n  .fontSize(13)\n  // keeps one line\n  .height(32)\n"), ["fixed-text-size"])

    def test_a_hidden_text_is_not_read(self):
        # A debug text the tests read: invisible, not for the screen reader, so its size doesn't matter.
        self.assertEqual(rules("Text(this.debugBuilds)\n  .opacity(0)\n  .width(1)\n  .height(1)\n"), [])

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
