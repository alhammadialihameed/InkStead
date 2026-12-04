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
