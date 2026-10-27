# PDF and EPUB annotations (format version 1)

This file describes what the core writes next to a PDF or EPUB in the library (M3): the annotation file `File.pdf.md` / `Book.epub.md` (DOC-07), the ink notebook `File.pdf.ink/` (DOC-02, DOC-05, DOC-15) and the CRDT document behind them. The spec is `docs/spec/04-pdf-and-epub.md`.

## Conventions shared with the apps

- **Pages count from 0** in the whole API: `page_size`, `page_text`, `render_page`, `render_tile`, `open_ink_page`, `margin`, highlights, form fields, `DocHit.page`, `OutlineEntry.page`, bookmarks. Only human-facing text counts from 1: `#page=N` links in notes, `## Page N` headings, `page` in anchors and `position` in the front matter.
- **Rectangles** are PDF points (1/72 inch) with the origin at the top left of the visible page (the crop box after `/Rotate`), y pointing down. Ink uses the same space (ink-format.md, 1/100 pt per unit).
- **EPUB hrefs** (`OutlineEntry.href`, `epub_resource`, `EpubLocation.href`, `DocHit.href`, a highlight's chapter) are paths from the root of the zip, such as `OEBPS/text/ch1.xhtml`, maybe with a `#fragment`. A leading `/` is accepted.
- **EPUB locations**: the `cfi` field of `Highlight` and `EpubLocation` carries a Readium Locator as JSON (`href`, `type`, `locations.progression`, `totalProgression`, `position`, `text.highlight`, `before`, `after`), because Readium on iOS gives no CFI. A real CFI (`epubcfi(...)`) is accepted too. The core keeps the string as it is and only reads `href`, the progressions, `position`, `locations.cfi` and the `text` fields.
- **Colors** are `#RRGGBBAA`; `#RRGGBB` and the palette names (`yellow`, `green`, `blue`, `pink`, `orange`, `red`, `purple`) are accepted on input.

## `File.pdf.md` and `Book.epub.md`

The core creates the file on the first annotation, bookmark, excerpt, form value or import note, and rewrites it right after every change made in Inkstead (the apps also call `save()` on pause and `close()` on close). Changes made to it elsewhere are read back on open and on `save()`.

```markdown
---
inkstead-type: pdf-annotations
inkstead-format: 1
source: "[[Chapter3.pdf]]"
source-sha256: 9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08
source-pages: 412
position: 37
progress: 9
created: 2026-10-25T09:14:03Z
modified: 2026-10-25T10:02:11Z
tags:
  - biology
---

# Chapter3.pdf

The user's own text. Everything above the first ## is always kept.

## Bookmarks

- [[Chapter3.pdf#page=12|p. 12]] Cell membrane

## Page 12

![[Chapter3.pdf.ink/p-doc-01JBX4Q8RW3KZ5V7N2M4C6T8E0-00012.svg]]

Free text under the page heading stays here.

<!-- inkstead:anchor {"id":"h01jbx4q8r","kind":"highlight","color":"#FFD60080","page":12,"quads":[[72.1,540.2,310.5,540.2,72.1,552.0,310.5,552.0]],"before":"Research shows: ","after":" This applies to","created":"2026-10-25T10:01:55Z"} -->
> [!quote|yellow] [[Chapter3.pdf#page=12|p. 12]]
> The cell is the smallest unit of life.

^h01jbx4q8r

My note on this highlight.

## Excerpts

- [[Cell biology]] ← excerpt from p. 12 ^k9x2p1qa7c
```

### Front matter

| Key | Written | Meaning |
|---|---|---|
| `inkstead-type` | always | `pdf-annotations` or `epub-annotations`. A file without it is not read back. |
| `inkstead-format` | always | `1`. |
| `source` | always | Wiki link to the file, as a quoted string. |
| `source-sha256` | always | SHA-256 of the file, lowercase hex. |
| `source-pages` | PDF | Page count (left out when the build reads PDFs without PDFium). |
| `position`, `progress` | after a reading position exists | PDF: page from 1. EPUB: the Locator's `position`, else the CFI or href. `progress` is a percentage. Written on `close()` and by `save()` at most every 5 minutes (Q-DOC-8); in between the previous values stay. |
| `source-url`, `saved`, `author`, `published` | web pages (DOC-12) | Quoted strings; `saved` is UTC. |
| `source-original`, `conversion-method` | Office files (DOC-11) | Quoted strings, set by the app. |
| `created`, `modified` | always | UTC. `modified` is the newest annotation, bookmark or excerpt time. |

Every other key (with its indented lines) belongs to the user and is written back as it was, after the fixed keys.

### Body

- Everything between the front matter and the first `## ` line is free text that the core never changes. When it is empty the core writes `# <file name>`.
- `## Bookmarks`: one line per bookmark, a location link and the title.
- One section per page (PDF, `## Page N`, page from 1) or per chapter (EPUB, `## <title from the table of contents>`), in document order. A page has a section when it has annotations, ink, or free text kept from an earlier edit. Pages whose ink preview has strokes get an embed of the ink SVG first.
- `## Not found`: annotations whose page or chapter is not in the document (for example after the file was replaced by a shorter version).
- `## Excerpts`: one line per excerpt (DOC-10) with a link to the note it went into and a block id.
- Headings are written in the app language (`set_language`: `en`, `nl`, `ar`; `Page`/`Pagina`/`الصفحة`, `Bookmarks`/`Bladwijzers`/`الإشارات المرجعية`, `Excerpts`/`Fragmenten`/`المقتطفات`, `Not found`/`Niet gevonden`/`غير موجود`); all three are recognized when reading.

### Annotation units

A unit is, in this order:

1. The anchor: `<!-- inkstead:anchor {JSON} -->` on one line. Keys: `id`, `kind` (`highlight`, `underline`, `strikethrough`, `note`), `color` (`#RRGGBBAA`), `page` (from 1, PDF), `quads` (per line 8 numbers: top left, top right, bottom left, bottom right, in the point space above, rounded to 0.01), `cfi`, `chapter` (EPUB href), `locator` (the Readium Locator, as a JSON object when it is JSON), `before`, `after` (quote anchor, up to 32 characters), `created` (UTC). A `--` inside the JSON is written as `--` so the comment cannot end early.
2. The callout: `> [!type|color] link`, then the quote on `> ` lines. The type is `quote` for highlight and underline, `failure` for strikethrough and `note` for a standalone note. The color word is the palette name closest in hue; the exact color is in the anchor. The link is `[[File.pdf#page=N|p. N]]` for a PDF and `[[Book.epub|Chapter title]]` for an EPUB.
3. A blank line and the block id `^id` on its own line, so `[[File.pdf.md#^id]]` links to the annotation.
4. The note: everything up to the next anchor or `## ` line, blank lines at both ends trimmed. Ink embeds (`![[...ink/...]]`) are not part of a note.

Within a PDF page, units go from top to bottom, and at equal height (within 2 pt) left to right, or right to left for a right-to-left document. Within an EPUB chapter they follow the Locator's progression, else the CFI, then creation time.

### Reading changes made elsewhere

- Only what changed in the file since the core last wrote (or read) it counts as an edit. The core remembers that text in the cache (`mat_files`, like note files, moved along with the PDF or EPUB); a file equal to it is not read back at all. Each value (note, free text, section text, front matter) is merged three-way: it is taken from the file when the file differs from that base and the document still holds the base's value. When the document changed since (in the app, or from another device), the document wins. So a file the core wrote from an older state (for example before an update from another device arrived) never undoes newer changes. Read-back and writing are serialized per document.
- A changed note becomes the annotation's note (a `Y.Text`, changed with the smallest edit).
- Changed quote, link, callout or anchor fields are ignored and rewritten.
- A unit removed together with its anchor deletes the annotation when the unit was in the base and its note was not changed elsewhere since. A unit that was never in a file this device wrote is never deleted by its absence.
- When nothing is remembered about the file (written by an older build, or the cache was rebuilt), a read-back only fills in values that are empty in the document; it never clears a note or deletes an annotation.
- A conflict (the same note changed in the file and elsewhere since the base) keeps the document's version.
- Text under a heading before the first unit is kept per section (`page:N`, `chapter:<href>`, `notfound`); text above the first `##` is the free text; extra front matter keys are kept.
- An anchor whose JSON cannot be read is treated as text and reported (`Parsed::broken_anchors`, line numbers from 1).
- Not done yet: relocating highlights by their quote anchor after the PDF is replaced (the `## Not found` section is written, the search is not).

"Export annotations" (`annotations_markdown()`) gives the same body without front matter, anchors and block ids.

## `File.pdf.ink/`

A notebook (ink-format.md, library-format.md) owned by the PDF:

- Notebook id `b-doc-<ULID of the PDF's item id>`; the ink page for PDF page N (from 0) has id `p-doc-<ULID>-NNNNN` with N + 1 in five digits, so every device that writes on the same page uses the same document. (The spec's `p0012.inkj` is not a valid page id; the page number is at the end of the id instead.)
- Page entries in `book.json` have `size: "custom"`, order key `c` plus three base-62 digits of the page index, and in `extra`: `width`, `height` (visible page size in pt), `pdf-page` (from 1) and, with an extra margin (DOC-05), `margin: {left, right, top, bottom, paper}` in points. Pages are added when the app first opens the ink page.
- `form.json` (DOC-15): `{"inkstead-format": 1, "source-sha256": "...", "fields": {"<fully qualified name>": "<value>"}}`; text as is, checkboxes `true`/`false`, radio groups the export value of the chosen button. A radio button's field id in the API is `<name>#<export value>`.

The companions are hidden from listings and move along when the PDF or EPUB is renamed or moved through Inkstead, on this device and when the move arrives from another one. They are also hidden while the PDF or EPUB is a library item whose file has not arrived from sync yet (files travel as blobs, apart from the CRDT documents). Annotation, ink and import changes that arrive before the file are kept in the log only; the core writes `File.pdf.md`, `form.json` and `File.pdf.ink/` when the file is written. An annotation change that arrives after the file writes `File.pdf.md` too, also when there was none yet (the file can arrive before its first annotation), and a missing or unreadable file never stops the rest of a sync batch.

## CRDT document `ann:<item id>`

| Root | Type | Content |
|---|---|---|
| `meta` | map | `schema` (1), `kind` (`pdf`, `epub`), `created`, `frontmatter` (the user's own front matter lines), `md-position`, `md-progress` (last values written to the file) and the import keys above. |
| `annotations` | map | id → map `kind`, `color`, `page` (from 0), `quads` (JSON), `cfi`, `chapter`, `locator`, `text`, `before`, `after`, `note` (`Y.Text`), `created`, `modified`. |
| `bookmarks` | map | id → `{page, href, title, created}`. |
| `reader` | map | device id → `{page, href, cfi, progression, at}`; the newest wins for `epub_position` and `reading_page`. |
| `form` | map | field name → value. |
| `excerpts` | map | id → `{page, target, created}`. |
| `free_text` | text | Everything above the first `##`. |
| `sections` | map | section key → free text under that heading. |

The spec names `Y.Array` for bookmarks; a map keyed by id is used instead so that two devices adding and removing bookmarks merge without duplicates. The document syncs like every other one; each device writes the Markdown file from it.
