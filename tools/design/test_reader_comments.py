# SPDX-License-Identifier: GPL-3.0-or-later

from pathlib import Path
import re
import unittest


READERS = Path(__file__).resolve().parents[2] / "harmony/entry/src/main/ets/document"


def reader_method(reader: str, name: str) -> str:
    source = (READERS / f"{reader}Reader.ets").read_text(encoding="utf-8")
    match = re.search(
        rf"^  (?:private )?{name}\([^\n]*\)[^\n]*\{{\n(.*?)^  \}}",
        source,
        flags=re.MULTILINE | re.DOTALL,
    )
    if match is None:
        raise AssertionError(f"{reader}Reader.{name} is missing")
    return match.group(1)


class ReaderCommentsTest(unittest.TestCase):
    def test_changing_mark_kind_keeps_the_pdf_editors_note_baseline(self):
        switch = reader_method("Pdf", "switchKind")
        self.assertIn("this.editing = withNote(fresh, h.note);", switch)
        self.assertIn("this.editColor = fresh.color;", switch)

    def test_background_save_advances_the_editors_own_values_and_clears_the_conflict(self):
        for reader in ("Pdf", "Epub"):
            with self.subTest(reader=reader):
                background = reader_method(reader, "onBackground")
                self.assertIn("if (this.keepComment() === 'saved')", background)
                self.assertIn("const updated = withNote(h, this.noteText);", background)
                self.assertIn("updated.color = this.editColor;", background)
                self.assertIn("this.editing = updated;", background)
                self.assertIn("this.clearCommentConflict();", background)
                self.assertNotIn("freshHighlight", background)
                clear = reader_method(reader, "clearCommentConflict")
                self.assertIn("this.commentConflictNote = undefined;", clear)
                self.assertIn("this.showOtherComment = false;", clear)

    def test_conflict_actions_wrap_to_the_popup_width_in_both_readers(self):
        labels = ("comment_show_other", "comment_replace", "comment_copy_mine")
        for reader in ("Pdf", "Epub"):
            with self.subTest(reader=reader):
                choices = reader_method(reader, "conflictChoices")
                wrapping_actions = re.search(
                    r"Flex\(\{ wrap: FlexWrap\.Wrap, .*\}\) \{\n(.*?)^      \}"
                    r"\n      \.width\('100%'\)",
                    choices,
                    flags=re.MULTILINE | re.DOTALL,
                )
                self.assertIsNotNone(wrapping_actions)
                for label in labels:
                    self.assertIn(f"app.string.{label}", wrapping_actions.group(1))
                other_text = choices.split("Text(this.commentConflictNote", 1)[1]
                self.assertIn(".width('100%')", other_text.split("Flex(", 1)[0])

    def test_closing_a_comment_keeps_only_unsaved_text_and_resets_the_conflict(self):
        closing_methods = {
            "Pdf": ("aboutToDisappear", "closePanels", "replaceComment", "leaveOpenComment",
                    "saveHighlightEdit", "deleteHighlight", "dismissPopup"),
            "Epub": ("aboutToDisappear", "wireHost", "saveEdit", "replaceComment", "dismiss"),
        }
        for reader, methods in closing_methods.items():
            with self.subTest(reader=reader):
                leave = reader_method(reader, "leaveComment")
                self.assertRegex(leave, r"this\.noteText !== h\.note\) \{\n\s+PendingComments\.keep\(")
                self.assertIn("this.clearCommentConflict();", reader_method(reader, "clearCommentEditor"))
                for method in methods:
                    self.assertIn("this.clearCommentEditor();", reader_method(reader, method), method)

    def test_epub_popup_exposes_comment_editor_and_conflict_controls(self):
        popup = reader_method("Epub", "popupMenu")
        self.assertIn("controlId: 'docNoteInput'", popup)
        self.assertIn("'hlDone'", popup)
        choices = reader_method("Epub", "conflictChoices")
        for control in ("cmtOtherText", "cmtShowOther", "cmtReplace", "cmtCopyMine"):
            self.assertIn(f"'{control}'", choices)
        self.assertIn("controlId: id", reader_method("Epub", "menuButton"))
