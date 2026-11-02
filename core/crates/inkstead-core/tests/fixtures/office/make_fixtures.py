#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Writes the small Office files the core's Office import tests read (DOC-11).

The files are built by hand from the format specifications, so the tests do
not depend on an office suite: Office Open XML packages for `.docx`, `.xlsx`
and `.pptx`, compound files for `.xls`, `.ppt` and a password protected
package, and an OpenDocument text that must be refused. `word-textutil.doc`
and `word-textutil.docx` were written by macOS `textutil` from
`word-textutil.html` (`textutil -convert doc|docx word-textutil.html`), as
files from a real writer.

Run it from this folder: `python3 make_fixtures.py`. The output is
deterministic.
"""

import math
import struct
import zipfile

FIXED_TIME = (2026, 11, 1, 12, 0, 0)

# MARK: Zip packages


def package(path, parts):
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as z:
        for name, text in parts:
            info = zipfile.ZipInfo(name, FIXED_TIME)
            info.compress_type = zipfile.ZIP_DEFLATED
            z.writestr(info, text.encode("utf-8"))


W = 'xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" ' \
    'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" ' \
    'xmlns:mc="http://schemas.openxmlformats.org/markup-compatibility/2006" ' \
    'xmlns:wps="http://schemas.microsoft.com/office/word/2010/wordprocessingShape"'
REL = 'xmlns="http://schemas.openxmlformats.org/package/2006/relationships"'
OD = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
CORE = '<?xml version="1.0" encoding="UTF-8"?><cp:coreProperties ' \
    'xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties" ' \
    'xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:title>{}</dc:title></cp:coreProperties>'


def root_rels(main):
    return f'<?xml version="1.0"?><Relationships {REL}>' \
        f'<Relationship Id="rId1" Type="{OD}/officeDocument" Target="{main}"/>' \
        f'<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" Target="docProps/core.xml"/>' \
        '</Relationships>'


def p(text, style=None, num=False):
    ppr = ""
    if style or num:
        ppr = "<w:pPr>"
        if style:
            ppr += f'<w:pStyle w:val="{style}"/>'
        if num:
            ppr += '<w:numPr><w:ilvl w:val="0"/><w:numId w:val="1"/></w:numPr>'
        ppr += "</w:pPr>"
    return f'<w:p>{ppr}<w:r><w:t xml:space="preserve">{text}</w:t></w:r></w:p>'


def docx(path):
    styles = f'<?xml version="1.0"?><w:styles {W}>' \
        '<w:style w:type="paragraph" w:styleId="Normal"><w:name w:val="Normal"/></w:style>' \
        '<w:style w:type="paragraph" w:styleId="Titel"><w:name w:val="Title"/></w:style>' \
        '<w:style w:type="paragraph" w:styleId="berschrift1"><w:name w:val="heading 1"/></w:style>' \
        '<w:style w:type="paragraph" w:styleId="MyHeading"><w:name w:val="My heading"/><w:basedOn w:val="berschrift1"/></w:style>' \
        '<w:style w:type="paragraph" w:styleId="Zitat"><w:name w:val="Quote"/></w:style>' \
        '</w:styles>'
    body = "".join([
        p("Field trip plan", "Titel"),
        '<w:p><w:r><w:t xml:space="preserve">We visit the </w:t></w:r><w:r><w:rPr><w:b/></w:rPr>'
        '<w:t>river</w:t></w:r><w:r><w:t xml:space="preserve"> on Friday.</w:t></w:r>'
        '<w:del w:id="1" w:author="A"><w:r><w:delText>DELETED</w:delText></w:r></w:del>'
        '<w:r><w:fldChar w:fldCharType="begin"/></w:r><w:r><w:instrText> PAGE </w:instrText></w:r>'
        '<w:r><w:fldChar w:fldCharType="separate"/></w:r><w:r><w:t>1</w:t></w:r>'
        '<w:r><w:fldChar w:fldCharType="end"/></w:r></w:p>',
        p("What to bring", "MyHeading"),
        p("Boots", num=True),
        p("Lunch", num=True),
        p("Small steps every day.", "Zitat"),
        '<w:tbl><w:tr><w:tc><w:p><w:r><w:t>Time</w:t></w:r></w:p></w:tc><w:tc><w:p><w:r><w:t>Place</w:t></w:r></w:p></w:tc></w:tr>'
        '<w:tr><w:tc><w:p><w:r><w:t>09:00</w:t></w:r></w:p></w:tc><w:tc><w:p><w:r><w:t>School gate</w:t></w:r></w:p>'
        '<w:p><w:r><w:t>(north side)</w:t></w:r></w:p></w:tc></w:tr></w:tbl>',
        # A text box: the drawing and its fallback copy hold the same text.
        '<w:p><w:r><mc:AlternateContent><mc:Choice Requires="wps"><w:drawing><wps:txbx><w:txbxContent>'
        '<w:p><w:r><w:t>Boxed note</w:t></w:r></w:p></w:txbxContent></wps:txbx></w:drawing></mc:Choice>'
        '<mc:Fallback><w:pict><w:txbxContent><w:p><w:r><w:t>Boxed note</w:t></w:r></w:p></w:txbxContent></w:pict></mc:Fallback>'
        '</mc:AlternateContent></w:r></w:p>',
        p("الخلية هي أصغر وحدة في الحياة"),
        p("Café für Grüße"),
    ])
    doc = f'<?xml version="1.0" encoding="UTF-8"?><w:document {W}><w:body>{body}<w:sectPr/></w:body></w:document>'
    rels = f'<?xml version="1.0"?><Relationships {REL}>' \
        f'<Relationship Id="rId1" Type="{OD}/styles" Target="styles.xml"/></Relationships>'
    package(path, [
        ("[Content_Types].xml", '<?xml version="1.0"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"/>'),
        ("_rels/.rels", root_rels("word/document.xml")),
        ("docProps/core.xml", CORE.format("Field trip")),
        ("word/document.xml", doc),
        ("word/styles.xml", styles),
        ("word/_rels/document.xml.rels", rels),
    ])


S = 'xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" ' \
    'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"'


def xlsx(path):
    workbook = f'<?xml version="1.0"?><workbook {S}><workbookPr/><sheets>' \
        '<sheet name="Budget" sheetId="1" r:id="rId1"/>' \
        '<sheet name="Hidden" sheetId="2" state="hidden" r:id="rId2"/>' \
        '<sheet name="Notes" sheetId="3" r:id="rId3"/></sheets></workbook>'
    rels = f'<?xml version="1.0"?><Relationships {REL}>' \
        f'<Relationship Id="rId1" Type="{OD}/worksheet" Target="worksheets/sheet1.xml"/>' \
        f'<Relationship Id="rId2" Type="{OD}/worksheet" Target="worksheets/sheet2.xml"/>' \
        f'<Relationship Id="rId3" Type="{OD}/worksheet" Target="/xl/worksheets/sheet3.xml"/>' \
        f'<Relationship Id="rId4" Type="{OD}/sharedStrings" Target="sharedStrings.xml"/>' \
        f'<Relationship Id="rId5" Type="{OD}/styles" Target="styles.xml"/></Relationships>'
    shared = f'<?xml version="1.0"?><sst {S} count="5" uniqueCount="5">' \
        '<si><t>Item</t></si><si><t>Price</t></si><si><t>Bought</t></si>' \
        '<si><r><t>App</t></r><r><rPr><b/></rPr><t>les</t></r></si>' \
        '<si><t>漢字</t><rPh sb="0" eb="2"><t>かんじ</t></rPh></si></sst>'
    styles = f'<?xml version="1.0"?><styleSheet {S}><numFmts count="1">' \
        '<numFmt numFmtId="164" formatCode="dd/mm/yyyy"/></numFmts>' \
        '<cellXfs count="4"><xf numFmtId="0"/><xf numFmtId="164"/><xf numFmtId="10"/><xf numFmtId="14"/></cellXfs></styleSheet>'
    sheet1 = f'<?xml version="1.0"?><worksheet {S}><sheetData>' \
        '<row r="1"><c r="A1" t="s"><v>0</v></c><c r="B1" t="s"><v>1</v></c><c r="C1" t="s"><v>2</v></c></row>' \
        '<row r="2"><c r="A2" t="s"><v>3</v></c><c r="B2"><v>2.5</v></c><c r="C2" s="1"><v>45000</v></c></row>' \
        '<row r="3"><c r="A3" t="s"><v>4</v></c><c r="C3" s="3"><v>45001.5</v></c></row>' \
        '<row r="5"><c r="A5" t="inlineStr"><is><t>Share</t></is></c><c r="B5" s="2"><v>0.25</v></c>' \
        '<c r="C5" t="b"><v>1</v></c></row>' \
        '<row r="6"><c r="A6" t="str"><f>"To"&amp;"tal"</f><v>Total</v></c><c r="B6"><f>B2*2</f><v>5</v></c></row>' \
        '</sheetData></worksheet>'
    sheet2 = f'<?xml version="1.0"?><worksheet {S}><sheetData><row r="1"><c r="A1" t="inlineStr"><is><t>SECRET</t></is></c></row></sheetData></worksheet>'
    sheet3 = f'<?xml version="1.0"?><worksheet {S}><sheetData><row r="2"><c r="B2" t="inlineStr"><is><t>Remember the receipts</t></is></c></row></sheetData></worksheet>'
    package(path, [
        ("[Content_Types].xml", '<?xml version="1.0"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"/>'),
        ("_rels/.rels", root_rels("xl/workbook.xml")),
        ("xl/workbook.xml", workbook),
        ("xl/_rels/workbook.xml.rels", rels),
        ("xl/sharedStrings.xml", shared),
        ("xl/styles.xml", styles),
        ("xl/worksheets/sheet1.xml", sheet1),
        ("xl/worksheets/sheet2.xml", sheet2),
        ("xl/worksheets/sheet3.xml", sheet3),
    ])


PNS = 'xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" ' \
    'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" ' \
    'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"'


def sp(ph, paras):
    phx = "" if ph is None else ("<p:ph/>" if ph == "" else f'<p:ph type="{ph}"/>')
    body = "".join(f"<a:p><a:r><a:t>{t}</a:t></a:r></a:p>" for t in paras)
    return f'<p:sp><p:nvSpPr><p:cNvPr id="1" name="s"/><p:cNvSpPr/><p:nvPr>{phx}</p:nvPr></p:nvSpPr>' \
        f'<p:txBody><a:bodyPr/>{body}</p:txBody></p:sp>'


def pptx(path):
    pres = f'<?xml version="1.0"?><p:presentation {PNS}><p:sldIdLst>' \
        '<p:sldId id="256" r:id="rId2"/><p:sldId id="257" r:id="rId3"/><p:sldId id="258" r:id="rId4"/>' \
        '</p:sldIdLst></p:presentation>'
    rels = f'<?xml version="1.0"?><Relationships {REL}>' \
        f'<Relationship Id="rId2" Type="{OD}/slide" Target="slides/slide1.xml"/>' \
        f'<Relationship Id="rId3" Type="{OD}/slide" Target="slides/slide2.xml"/>' \
        f'<Relationship Id="rId4" Type="{OD}/slide" Target="slides/slide3.xml"/></Relationships>'
    # The body comes before the title in the tree; the title is still first.
    slide1 = f'<?xml version="1.0"?><p:sld {PNS}><p:cSld><p:spTree>' + \
        sp("", ["Sales up", "Costs down"]) + sp("title", ["Quarterly review"]) + \
        sp("sldNum", ["7"]) + \
        '<p:grpSp>' + sp(None, ["Grouped remark"]) + '</p:grpSp>' + \
        '<p:graphicFrame><a:graphic><a:graphicData><a:tbl>' \
        '<a:tr><a:tc><a:txBody><a:p><a:r><a:t>Region</a:t></a:r></a:p></a:txBody></a:tc>' \
        '<a:tc><a:txBody><a:p><a:r><a:t>Growth</a:t></a:r></a:p></a:txBody></a:tc></a:tr>' \
        '<a:tr><a:tc><a:txBody><a:p><a:r><a:t>North</a:t></a:r></a:p></a:txBody></a:tc>' \
        '<a:tc><a:txBody><a:p><a:r><a:t>12%</a:t></a:r></a:p></a:txBody></a:tc></a:tr>' \
        '</a:tbl></a:graphicData></a:graphic></p:graphicFrame>' + \
        '</p:spTree></p:cSld></p:sld>'
    slide1_rels = f'<?xml version="1.0"?><Relationships {REL}>' \
        f'<Relationship Id="rId1" Type="{OD}/notesSlide" Target="../notesSlides/notesSlide1.xml"/></Relationships>'
    notes1 = f'<?xml version="1.0"?><p:notes {PNS}><p:cSld><p:spTree>' + \
        sp("sldImg", []) + sp("body", ["Mention the new office."]) + '</p:spTree></p:cSld></p:notes>'
    slide2 = f'<?xml version="1.0"?><p:sld {PNS} show="0"><p:cSld><p:spTree>' + \
        sp("title", ["Hidden slide"]) + '</p:spTree></p:cSld></p:sld>'
    slide3 = f'<?xml version="1.0"?><p:sld {PNS}><p:cSld><p:spTree>' + \
        sp("ctrTitle", ["Next steps"]) + sp("subTitle", ["Hire two people"]) + \
        '</p:spTree></p:cSld></p:sld>'
    package(path, [
        ("[Content_Types].xml", '<?xml version="1.0"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"/>'),
        ("_rels/.rels", root_rels("ppt/presentation.xml")),
        ("docProps/core.xml", CORE.format("")),
        ("ppt/presentation.xml", pres),
        ("ppt/_rels/presentation.xml.rels", rels),
        ("ppt/slides/slide1.xml", slide1),
        ("ppt/slides/_rels/slide1.xml.rels", slide1_rels),
        ("ppt/notesSlides/notesSlide1.xml", notes1),
        ("ppt/slides/slide2.xml", slide2),
        ("ppt/slides/slide3.xml", slide3),
    ])


def odt(path):
    package(path, [
        ("mimetype", "application/vnd.oasis.opendocument.text"),
        ("content.xml", '<?xml version="1.0"?><office:document-content xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0"/>'),
    ])


# MARK: Compound files

END, FREE, FATSECT = 0xFFFFFFFE, 0xFFFFFFFF, 0xFFFFFFFD
SS = 512


def cfb(streams):
    """A version 3 compound file with the streams at the top level."""
    sectors, fat = [], []

    def alloc(data):
        n = max(1, math.ceil(len(data) / SS))
        start = len(sectors)
        for i in range(n):
            sectors.append(data[i * SS:(i + 1) * SS].ljust(SS, b"\0"))
            fat.append(start + i + 1 if i < n - 1 else END)
        return start

    mini, minifat, entries = b"", [], []
    for name, data in streams:
        if len(data) < 4096:
            start = len(mini) // 64
            n = max(1, math.ceil(len(data) / 64))
            minifat += [start + i + 1 if i < n - 1 else END for i in range(n)]
            mini += data.ljust(n * 64, b"\0")
        else:
            start = alloc(data)
        entries.append((name, 2, start, len(data)))
    mini_start = alloc(mini) if mini else END
    if minifat:
        raw = b"".join(struct.pack("<I", v) for v in minifat)
        raw = raw.ljust(math.ceil(len(raw) / SS) * SS, b"\xff")
        minifat_start, minifat_count = alloc(raw), len(raw) // SS
    else:
        minifat_start, minifat_count = END, 0

    def entry(name, kind, start, size, child=FREE, right=FREE):
        units = name.encode("utf-16-le")
        return units.ljust(64, b"\0") + struct.pack(
            "<HBBIII16sIQQIII", len(units) + 2, kind, 1, FREE, right, child,
            b"\0" * 16, 0, 0, 0, start, size, 0)

    dir_bytes = entry("Root Entry", 5, mini_start, len(mini), child=1 if entries else FREE)
    for i, (name, kind, start, size) in enumerate(entries):
        right = i + 2 if i + 1 < len(entries) else FREE
        dir_bytes += entry(name, kind, start, size, right=right)
    dir_bytes = dir_bytes.ljust(math.ceil(len(dir_bytes) / SS) * SS, b"\0")
    dir_start = alloc(dir_bytes)

    k = 1
    while len(sectors) + k > k * (SS // 4):
        k += 1
    fat_ids = list(range(len(sectors), len(sectors) + k))
    fat += [FATSECT] * k
    fat += [FREE] * (k * (SS // 4) - len(fat))
    for i in range(k):
        sectors.append(b"".join(struct.pack("<I", v) for v in fat[i * 128:(i + 1) * 128]))

    header = bytes.fromhex("d0cf11e0a1b11ae1") + b"\0" * 16 + struct.pack(
        "<HHHHH6sIIIIIIIII", 0x3E, 3, 0xFFFE, 9, 6, b"\0" * 6, 0, k, dir_start, 0,
        4096, minifat_start, minifat_count, END, 0)
    difat = fat_ids + [FREE] * (109 - len(fat_ids))
    header += b"".join(struct.pack("<I", v) for v in difat)
    assert len(header) == SS
    return header + b"".join(sectors)


def rec(kind, data):
    return struct.pack("<HH", kind, len(data)) + data


def short_str(s):
    return bytes([len(s), 0]) + s.encode("latin-1")


def xls(path):
    globals_ = b""
    globals_ += rec(0x0809, struct.pack("<HHHHII", 0x0600, 0x0005, 0, 1997, 0, 0))
    globals_ += rec(0x0022, struct.pack("<H", 0))
    globals_ += rec(0x041E, struct.pack("<HHB", 164, 10, 0) + b"yyyy-mm-dd")
    for fmt in (0, 164, 10):
        globals_ += rec(0x00E0, struct.pack("<HH", 0, fmt) + b"\0" * 16)
    sheets = [("Budget", 0), ("Secret", 1)]
    bound_at = []
    for name, state in sheets:
        bound_at.append(len(globals_) + 4)
        globals_ += rec(0x0085, struct.pack("<IBB", 0, state, 0) + short_str(name))
    # Shared strings; the last one is split into a CONTINUE record whose
    # characters are 16-bit.
    strings = [b"\x04\x00\x00Item", b"\x05\x00\x00Price", b"\x06\x00\x00Bought",
               b"\x05\x00\x01" + "Émile".encode("utf-16-le")]
    long_text = "Bananas from the island"
    sst = struct.pack("<II", 5, 5) + b"".join(strings) + struct.pack("<HB", len(long_text), 0) + long_text[:7].encode("latin-1")
    cont = b"\x01" + long_text[7:].encode("utf-16-le")
    globals_ += rec(0x00FC, sst) + rec(0x003C, cont)
    globals_ += rec(0x000A, b"")

    def sheet(cells):
        out = rec(0x0809, struct.pack("<HHHHII", 0x0600, 0x0010, 0, 1997, 0, 0))
        out += cells
        return out + rec(0x000A, b"")

    def labelsst(r, c, i):
        return rec(0x00FD, struct.pack("<HHHI", r, c, 0, i))

    budget = sheet(
        labelsst(0, 0, 0) + labelsst(0, 1, 1) + labelsst(0, 2, 2)
        + labelsst(1, 0, 3)
        + rec(0x0203, struct.pack("<HHHd", 1, 1, 0, 2.5))
        + rec(0x0203, struct.pack("<HHHd", 1, 2, 1, 45000.0))
        + labelsst(2, 0, 4)
        + rec(0x027E, struct.pack("<HHHI", 2, 1, 0, (3 << 2) | 2))
        + rec(0x00BD, struct.pack("<HHHIHIH", 3, 1, 0, (7 << 2) | 2, 0, (1234 << 2) | 3, 2))
        + rec(0x0006, struct.pack("<HHH", 4, 0, 0) + bytes([0, 0, 0, 0, 0, 0, 0xFF, 0xFF]) + b"\0" * 6)
        + rec(0x0207, struct.pack("<HB", 5, 0) + b"Total")
        + rec(0x0006, struct.pack("<HHHd", 4, 1, 0, 5.0) + b"\0" * 6)
        + rec(0x0205, struct.pack("<HHHBB", 4, 2, 0, 1, 0))
        + rec(0x0204, struct.pack("<HHHHB", 5, 0, 0, 4, 0) + b"Note")
    )
    secret = sheet(labelsst(0, 0, 0))
    stream = bytearray(globals_ + budget + secret)
    struct.pack_into("<I", stream, bound_at[0], len(globals_))
    struct.pack_into("<I", stream, bound_at[1], len(globals_) + len(budget))
    with open(path, "wb") as f:
        f.write(cfb([("Workbook", bytes(stream))]))


def ppt_rec(kind, body, container=False, instance=0):
    return struct.pack("<HHI", (instance << 4) | (0xF if container else 0), kind, len(body)) + body


def ppt(path):
    header = lambda t: ppt_rec(0x0F9F, struct.pack("<I", t))
    chars = lambda s: ppt_rec(0x0FA0, s.encode("utf-16-le"))
    bytes_ = lambda s: ppt_rec(0x0FA8, s.encode("latin-1"))
    persist = ppt_rec(0x03F3, b"\0" * 20)
    slide_list = ppt_rec(0x0FF0, persist + header(0) + bytes_("Quarterly review") + header(1)
                         + chars("Sales up\rCosts down") + persist + header(6) + bytes_("Next steps")
                         + header(5) + chars("Hire two people"), container=True)
    masters = ppt_rec(0x0FF0, persist + header(0) + bytes_("Click to edit Master title style"),
                      container=True, instance=1)
    document = ppt_rec(0x03E8, ppt_rec(0x03E9, b"\0" * 40) + masters + slide_list, container=True)
    textbox = ppt_rec(0xF00D, header(4) + chars("Footnote box: Ünïcødé"), container=True)
    drawing = ppt_rec(0x040C, ppt_rec(0xF002, textbox, container=True), container=True)
    slide1 = ppt_rec(0x03EE, ppt_rec(0x03EF, b"\0" * 24) + drawing, container=True)
    slide2 = ppt_rec(0x03EE, ppt_rec(0x03EF, b"\0" * 24), container=True)
    master = ppt_rec(0x03F8, header(0) + bytes_("Master text"), container=True)
    stream = document + master + slide1 + slide2
    with open(path, "wb") as f:
        f.write(cfb([("PowerPoint Document", stream), ("Current User", b"\0" * 20)]))


def encrypted(path):
    with open(path, "wb") as f:
        f.write(cfb([("EncryptionInfo", b"\x04\x00\x04\x00" + b"\0" * 60),
                     ("EncryptedPackage", b"\x10" + b"\0" * 5000)]))


if __name__ == "__main__":
    docx("word.docx")
    xlsx("sheets.xlsx")
    pptx("slides.pptx")
    xls("sheets.xls")
    ppt("slides.ppt")
    encrypted("password.docx")
    odt("open-document.odt")
    with open("not-office.docx", "wb") as f:
        f.write(b"This is a text file with the wrong name.\n")
