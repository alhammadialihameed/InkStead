# SPDX-License-Identifier: GPL-3.0-or-later
"""Tests for check_share_sheets.py."""

import unittest

import check_share_sheets as check


def lines(text: str) -> list[int]:
    return [number for number, _ in check.problems(text)]


class ShareSheets(unittest.TestCase):
    def test_the_systems_own_ways_out(self):
        for text in [
            "ShareLink(item: url) { Text(title) }", "ShareLink<Text, Image, Label>(item: url)", "SwiftUI.ShareLink(item: url)",
            "ShareLink(", "struct Copy: Transferable {", "struct Copy: Sendable, Transferable {",
            ".fileExporter(isPresented: $shows)", "view.fileMover(isPresented: $shows)",
            "UIPrintInteractionController.shared", "UIDocumentInteractionController(url: url)",
            "UIDocumentPickerViewController(forExporting: [url])", "MFMailComposeViewController()",
            "UIActivityViewController(activityItems: [url])", "UIActivityViewController.init(activityItems: [url])",
        ]:
            self.assertEqual(lines(text), [1], text)

    def test_what_is_allowed(self):
        for text in [
            "// ShareLink(item: url) was the old way", "shareAnchor.share(.file(url))", "var sheet: UIActivityViewController?",
            "try? await item.loadTransferable(type: Data.self)", "UIPrintPageRenderer()",
            "struct ShareSheet: UIViewControllerRepresentable {",
        ]:
            self.assertEqual(lines(text), [], text)

    def test_drags(self):
        for text in [
            ".draggable(page.id)", ".draggable(page.id) {", "NSItemProvider()", "NSItemProvider(contentsOf: url)",
            "NSItemProvider.init(object: text)", "UIDragItem(itemProvider: provider)", "UIDragInteraction(delegate: self)",
            "view.textDragDelegate = self", ".dragContainer(for: Page.self) {",
        ]:
            self.assertEqual(lines(text), [1], text)
        for text in [
            ".onDrag { UnlockedDrag.text(id, in: window.id) }", "func drop(_ providers: [NSItemProvider]) {",
            "func item() -> UIDragItem? {", "field.textDragDelegate == nil",
        ]:
            self.assertEqual(lines(text), [], text)

    def test_an_exception_needs_a_reason_on_its_line(self):
        self.assertEqual(lines("ShareLink(item: url) // ink-share: only in the widget's own preview"), [])
        self.assertEqual(lines("ShareLink(item: url) // ink-share: ok"), [1])
        self.assertEqual(lines("// ink-share: only in the widget's own preview\nShareLink(item: url)"), [2])

    def test_a_share_sheet_needs_unlocked_sheet(self):
        self.assertEqual(lines(".unlockedSheet(item: $file) { file in\n  ShareSheet(items: [file.url])\n}"), [])
        self.assertEqual(lines(".sheet(item: $file) { file in\n  ShareSheet(items: [file.url])\n}"), [2])
        self.assertEqual(lines("ShareSheet(items: [url])"), [1])
        # The nearest presenter counts, not one above it.
        self.assertEqual(lines(".unlockedSheet(item: $a) { _ in Text(a) }\n.sheet(item: $b) { _ in ShareSheet(items: b) }"), [2])
        self.assertEqual(lines(".unlockedSheet(item: $a) { _ in A() }\n" + "\n" * 20 + "ShareSheet(items: a)"), [22])


if __name__ == "__main__":
    unittest.main()
