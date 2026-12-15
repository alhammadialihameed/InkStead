# SPDX-License-Identifier: GPL-3.0-or-later
"""Makes the small PDF and EPUB fixtures for the M3 document tests.

Run with Python 3 and reportlab 4 from this folder:
    python3 make_fixtures.py
The output is checked in; rerun only to change the fixtures.
"""

import zipfile

from reportlab.lib.pagesizes import A4
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.pdfgen import canvas
from reportlab.lib import pdfencrypt

W, H = A4


def text_pdf():
    """Three pages, an outline, page labels, and a second page rotated."""
    c = canvas.Canvas("text.pdf", pagesize=A4, invariant=1)
    c.setTitle("Cell biology")
    for n, body in enumerate(
        [
            ["Chapter 1", "The cell is the smallest unit of life.", "Every cell comes from another cell."],
            ["Chapter 2", "The membrane keeps the cell together.", "Cafe and naive words: café naïve."],
            ["Chapter 3", "Summary of the cell theory.", "The cell is small."],
        ]
    ):
        c.bookmarkPage(f"p{n}")
        c.addOutlineEntry(body[0], f"p{n}", level=0)
        if n == 0:
            c.bookmarkPage("s11")
            c.addOutlineEntry("Section 1.1", "s11", level=1)
        c.setFont("Helvetica-Bold", 18)
        c.drawString(72, H - 72, body[0])
        c.setFont("Helvetica", 12)
        y = H - 110
        for line in body[1:]:
            c.drawString(72, y, line)
            y -= 18
        if n == 1:
            c.setPageRotation(90)
        c.showPage()
    c.save()


def form_pdf():
    """One page with a text field, a checkbox and a radio group."""
    c = canvas.Canvas("form.pdf", pagesize=A4, invariant=1)
    c.setFont("Helvetica", 12)
    c.drawString(72, H - 72, "Name:")
    form = c.acroForm
    form.textfield(name="name", x=130, y=H - 80, width=200, height=18, value="", borderWidth=1)
    c.drawString(72, H - 120, "Agree:")
    form.checkbox(name="agree", x=130, y=H - 124, size=14, checked=False)
    c.drawString(72, H - 160, "Size:")
    form.radio(name="size", value="small", x=130, y=H - 164, size=14, selected=False)
    form.radio(name="size", value="large", x=170, y=H - 164, size=14, selected=False)
    c.showPage()
    c.save()


def locked_pdf():
    """Copying text not allowed (owner password only)."""
    enc = pdfencrypt.StandardEncryption("", ownerPassword="owner", canCopy=0, canPrint=1, canModify=0, canAnnotate=0, strength=128)
    c = canvas.Canvas("locked.pdf", pagesize=A4, encrypt=enc, invariant=1)
    c.setFont("Helvetica", 12)
    c.drawString(72, H - 72, "Secret text that may not be copied.")
    c.showPage()
    c.save()


def protected_pdf():
    """A synthetic user password, distinct from owner-only restrictions."""
    enc = pdfencrypt.StandardEncryption(" test reader ", ownerPassword="test owner", strength=128)
    c = canvas.Canvas("protected.pdf", pagesize=A4, encrypt=enc, invariant=1)
    c.drawString(72, H - 72, "Protected fixture content")
    c.showPage()
    c.save()


def arabic_pdf():
    """Right-to-left text, unshaped. Like real PDF producers, the glyphs are
    placed in visual order (right to left), so the text reads back in
    logical order."""
    pdfmetrics.registerFont(TTFont("DejaVu", "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"))
    c = canvas.Canvas("arabic.pdf", pagesize=A4, invariant=1)
    c.setFont("DejaVu", 14)
    c.drawRightString(W - 72, H - 72, "الخلية هي أصغر وحدة في الحياة"[::-1])
    c.drawRightString(W - 72, H - 100, "كل خلية تأتي من خلية أخرى"[::-1])
    c.showPage()
    c.save()


CONTAINER = """<?xml version="1.0"?>
<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
  <rootfiles><rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/></rootfiles>
</container>"""

OPF = """<?xml version="1.0" encoding="UTF-8"?>
<package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="id">
  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
    <dc:identifier id="id">urn:uuid:7f0c6c2e-0000-4000-8000-000000000001</dc:identifier>
    <dc:title>A Small Book</dc:title><dc:creator>A. Writer</dc:creator><dc:language>en</dc:language>
  </metadata>
  <manifest>
    <item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/>
    <item id="c1" href="text/ch1.xhtml" media-type="application/xhtml+xml"/>
    <item id="c2" href="text/ch2.xhtml" media-type="application/xhtml+xml"/>
    <item id="css" href="style.css" media-type="text/css"/>
  </manifest>
  <spine><itemref idref="c1"/><itemref idref="c2"/></spine>
</package>"""

NAV = """<?xml version="1.0" encoding="UTF-8"?>
<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops"><head><title>Contents</title></head>
<body><nav epub:type="toc"><ol>
<li><a href="text/ch1.xhtml">The Cell</a></li>
<li><a href="text/ch2.xhtml">The Membrane</a><ol><li><a href="text/ch2.xhtml#s1">Lipids</a></li></ol></li>
</ol></nav></body></html>"""

CH = """<?xml version="1.0" encoding="UTF-8"?>
<html xmlns="http://www.w3.org/1999/xhtml"><head><title>{t}</title><link rel="stylesheet" href="../style.css"/></head>
<body><h1>{t}</h1><p>{p}</p><p id="s1">{q}</p></body></html>"""


def epub():
    with zipfile.ZipFile("book.epub", "w") as z:
        z.writestr(zipfile.ZipInfo("mimetype"), "application/epub+zip", compress_type=zipfile.ZIP_STORED)
        z.writestr("META-INF/container.xml", CONTAINER, compress_type=zipfile.ZIP_DEFLATED)
        z.writestr("OEBPS/content.opf", OPF, compress_type=zipfile.ZIP_DEFLATED)
        z.writestr("OEBPS/nav.xhtml", NAV, compress_type=zipfile.ZIP_DEFLATED)
        z.writestr("OEBPS/style.css", "body { font-family: serif; }", compress_type=zipfile.ZIP_DEFLATED)
        z.writestr("OEBPS/text/ch1.xhtml", CH.format(t="The Cell", p="The cell is the smallest unit of life.", q="Cells divide."), compress_type=zipfile.ZIP_DEFLATED)
        z.writestr("OEBPS/text/ch2.xhtml", CH.format(t="The Membrane", p="The membrane is made of lipids &amp; proteins.", q="Lipids form a double layer."), compress_type=zipfile.ZIP_DEFLATED)


if __name__ == "__main__":
    text_pdf()
    form_pdf()
    locked_pdf()
    protected_pdf()
    arabic_pdf()
    epub()
