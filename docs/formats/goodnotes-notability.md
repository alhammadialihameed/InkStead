# Goodnotes and Notability notebooks

How `inkstead-core` reads notebooks from Goodnotes 5/6 (`.goodnotes`) and Notability (`.note`) and what it makes of them (M8, `core/crates/inkstead-core/src/import/`). Neither format is documented by its maker. What follows was put together from open-source readers and their notes (see [Sources](#sources)) and checked, for Goodnotes, against thirteen notebooks written by Goodnotes itself. Those notebooks belong to other people and are not in this repository; the tests build their own files byte by byte.

## What an import makes

| In the source | In Inkstead |
|---|---|
| Pages on paper (Goodnotes' own papers, Notability's plain pages) | One notebook, `Title.ink`, in the folder the import was started from. Page sizes are kept: A4, A5 and Letter by name, other sizes as `custom` with `width` and `height` (see [library-format.md](library-format.md)). |
| Pages written on an imported PDF | That PDF, `Title.pdf`, with the ink on its pages in `Title.pdf.ink/` exactly as if it had been annotated in Inkstead. Several PDFs become `Title 1.pdf`, `Title 2.pdf`, ... |
| Pen strokes | Strokes with their points, color, width and pen. Ball pen becomes `ballpoint`, fountain and brush pens `fountain`, highlighters `highlighter`, pencils `pencil`. Smoothing is 0 and there is no taper, because the points already are the line as drawn. |
| Width that changes along a stroke | The mean width becomes the stroke width, and each point's width becomes its pressure under the fountain pen's formula (0.4 to 1.6 times the width, see [ink-format.md](ink-format.md)). Points without such data get pressure 0.5, which draws them at exactly the stroke width. |
| Shapes (Goodnotes' automatic shapes) | Strokes along the outline. |
| Pictures | `image` objects, the picture stored once as an asset. |
| Typed text | `text` objects with the plain text, the first font size and the first color. |
| A paper's ruling | The nearest template: `lined`, `grid`, `dotted` or `blank`. |

A notebook that mixes paper and PDF pages becomes a notebook and one or more PDFs; the report says which pages went where.

Nothing is written when the file cannot be read. Everything that could not be taken over is counted in the report, per kind and with page numbers:

| Code | Meaning |
|---|---|
| `shape-as-ink` | A shape was imported as strokes along its outline. |
| `shape-fill` | The fill of a shape; its outline is kept. |
| `unknown-element` | An element of a kind this version cannot read. |
| `unreadable-stroke` | Stroke data that could not be decoded. |
| `image-format` | A picture in a format Inkstead does not show (for example a PDF sticker). |
| `missing-attachment` | A picture or PDF the file refers to but does not contain. |
| `audio` | A recording; recordings are not imported. |
| `text-style` | Formatting inside typed text (bold, other sizes or colors, rotation); the text is kept. |
| `template` | A colored paper or cover; Inkstead pages are white. |
| `pdf-split` | Pages on a PDF went into that PDF, apart from the paper pages. |
| `pdf-page-repeated` | Two pages on the same PDF page; their ink was put together. |

## Goodnotes (`.goodnotes`)

### Container

A zip. The members Inkstead reads:

| Member | Content |
|---|---|
| `index.notes.pb` | One record per page (deleted pages included): `#1` the notes id `N`, `#2` the member with the page's elements, `notes/N`. The order means nothing. |
| `index.events.pb` | The history of the notebook as event records. Page order, templates, titles and deletions come from here. |
| `index.attachments.pb` | One record per attachment: `#1` its id, `#2` its member, usually `attachments/<id>` but not always. |
| `attachments/<id>` | Raw bytes without an extension: PDF (papers, imported documents, stickers), PNG, JPEG, or M4A audio. |
| `notes/<N>` | The page's elements. Empty when the page is empty. |
| `schema.pb` | `#1`, a version: 24, 25 (files with pencil strokes) or 35 (files with the newer text). The layout below holds for all three. |

`index.search.pb`, `search/`, `document.info.pb` and `thumbnail.jpg` are not needed.

### Records

The `.pb` members and the page files are streams of protobuf messages, each preceded by its length as a varint. There is no schema; fields are known by number. Wire types 0, 1, 2 and 5 occur. Floats are 32-bit little-endian (`fixed32`).

### Events, page order and size

An event record has two fields: `#1` the id of the thing it is about, and one more field whose **number is the kind of event** and whose value is the event's body. The kinds used:

| Kind | Body |
|---|---|
| 2, template | `#2` template id, `#4` attachment id of its PDF, `#5` the PDF page (from 1), `#8` `{#1 width, #2 height}` in canvas units, `#9` a name |
| 54, page created | `#2` page id, `#3 {#1 template id}`, `#4 {#1 order key}` |
| 3, page moved to another template | `#2` page id, `#3 {#1 template id}`; the last one counts |
| 55, page moved | `#2` page id, `#3 {#1 order key}` (described by others, not seen) |
| 56, page deleted | `#2` page id |
| 6, attachment added | `#1` attachment id, `#2` the id it is stored under (`attachments/<#2>`) |
| 30, 31, created and renamed | `#2 {#1 title}` |

The page id is the notes id minus one, as a 128-bit number: notes `…E450` belongs to page `…E44F`. Pages are sorted by their order key, compared byte by byte.

All geometry is in **canvas units, 6/11 pt** (a canvas is the page size in pt times 11/6), with the origin at the top left and y pointing down.

### Paper

Every Goodnotes page is drawn on a PDF: the template's attachment. The papers Goodnotes ships have names like `9FE8F365-…_standard_1_2 - White`; for those the reader looks at the PDF's drawing commands instead of keeping the PDF. Rulings are drawn as thin filled rectangles across the page and dots as small circles, so: horizontal and vertical lines make `grid`, horizontal lines only `lined`, many small marks `dotted`, nothing `blank`. The name does not tell the ruling (the same `_1_2` name was seen with a grid and with dots). Any other PDF is a document the user imported, and its page is kept as a PDF page.

### Page elements

A page file is a stream of pairs: a metadata record, then a content record, one pair per element, in drawing order. The file holds the current state; there is nothing to replay. An element whose metadata has `#3 = 1` was erased and is skipped.

The content record has one field, and **its number is the kind of element**:

| Kind | Element |
|---|---|
| 7 | stroke, or an automatic shape when `#9` is set |
| 1 | picture |
| 8 | text box (RTF) |
| 21 | text (schema 35) |
| 9 | the fill of a shape |

### Strokes

```
#2  geometry: Apple LZ4 frame holding a tpl image
#3  1 for fountain and brush pens, 4 for one rare form, 5 for pencils
#4  color {#1 r, #2 g, #3 b, #4 a}, floats 0 to 1; a component that is 0 is left out
#5  1 = highlighter
#6  {#1 dx, #2 dy}: a move after drawing, added to every point
#9  shape (see below)
```

**Apple LZ4 frame.** Blocks, then the end marker `bv4$`. A block is `bv41`, the decoded size and the stored size (both u32 little-endian), then a raw LZ4 block; or `bv4-`, the size, then the bytes as they are. Blocks are at most 32 KiB decoded; a match may reach back into earlier blocks.

**tpl image** (the format of Troy Hanson's tpl library). `tpl`, a flag byte (0: little endian), the total size as u32, a format string ending in a NUL byte, then the values in that order without padding. `v` is u16, `u` u32 (Goodnotes stores floats in them), `A(x)` a u32 count followed by that many `x`, `S(...)` a struct.

The formats seen and how they turn into points:

| Format | Pen |
|---|---|
| `vuA(v)A(S(uu))A(S(uuuu))vA(f)` and the same without `vA(f)` | Ball pen, highlighter and shapes. Value 1 is `W`; value 2 the flags; value 3 the start points `(x, y)`; value 4 the segments `(cx, cy, x, y)`. Flag 0 starts a line at the next start point, flag 1 adds the next segment, a quadratic Bezier with control point `(cx, cy)`. The line is `W / 2` pt wide. |
| `vA(v)A(u)A(u)A(v)A(v)A(u)A(u)A(u)A(u)A(v)` | Fountain and brush pens. Value 1 the flags, value 2 a pool of start values, value 3 a pool of segment values. Flag 0: a new line at `(x, y, r)`; flag 1: two more points `(x, y, r), (x, y, r)`. `r` is half the width there, in canvas units. The marker form uses flag 4 `(x, y, r, 0)` and flag 5 `(x, y, r, x, y, r, 0, 0, 0.1)`. The rest of the values are an outline Goodnotes computed for drawing, not needed. |
| `vuA(v)A(u)A(u)A(v)A(v)A(u)A(u)A(u)A(u)A(v)` | The same with a width word first and segments `(x1, y1, x2, y2, r1, r2)`. Seen once. |
| `vuA(v)A(S(uuuuu))A(S(uuuuuuuuuuu))…` | Pencil. Starts `(x, y, a, b, c)`, segments `(seed, x1, y1, a, b, c, x2, y2, a, b, c)`; the line runs through `(x1, y1)` and `(x2, y2)`. Drawn `W / 2` pt wide. |

Several flag-0 entries in one stroke are separate lines (what is left after erasing part of a stroke); each becomes its own Inkstead stroke.

**Shapes**: `#9` holds `#1` points (a line or polyline), `#2 {#1 start, #2 control, #3 end}` (a curve), `#3 {#1 center, #2 size}` (a rectangle) or `#4 {#1 center, #2 radii, #3 rotation in radians}` (an ellipse), and `#15` the width word `W`.

### Pictures and text

Picture (`#1`): `#2 {#1 {x, y}, #2 {w, h}}` the box on the page, `#4` the attachment id.

Text box (`#8`): `#3` the box the text starts in, same layout, and `#6` the text as Cocoa RTF. The font size `\fsN` is in half canvas units: `N / 2 × 6/11` pt.

Text (`#21`, schema 35): `#20 {#1 origin, #2 rotation, #3 scale}`, `#21 {#2 {w, h}}` the box, `#32 {#1 {#2 runs}, #5 {#1 default style}, #10 insets}`. The runs are an Apple LZ4 frame holding a message with one `#1 {#1 text, #2 style}` per run; a style has `#3` color and `#40` size (−404 means "as the default").

## Notability (`.note`)

There is no Notability note in the material this was built from, and none could be made for this work. The reader follows the description of 21 real notes in the notes of `notability-goodnotes` (Notability 4 to 16) and is tested on notes built to that description. Expect differences on real files; the report will show them as unknown elements or missing ink.

### Container

A zip with one top folder. `Session.plist` in it is the note; its folder is the root for every other path. `metadata.plist` has the title (`noteName`), `Images/` the pictures, `PDFs/<UUID>.pdf` the PDFs, `Recordings/*.m4a` the recordings.

### Keyed archives

`Session.plist` and `metadata.plist` are binary property lists written by `NSKeyedArchiver`: `$objects` holds every object, and values that refer to another object are UIDs, indexes into `$objects`. The root is `$top.$0` or `$top.root`. Arrays are `NS.objects` or `NS.object.0`, `NS.object.1`, ...; dictionaries `NS.keys` and `NS.objects`, or `NS.key.i` and `NS.object.i`. Strings may be plain, `NS.string` or UTF-8 `NS.bytes`. Points and sizes are strings: `"{x, y}"`, `"{w, h}"`.

### Ink

`root.richText["Handwriting Overlay"].SpatialHash` holds the strokes as packed arrays:

| Key | Layout |
|---|---|
| `curvesnumpoints` | i32 per stroke: points in it, `1 + 3k` |
| `curvespoints` | f32 `(x, y)` pairs: the first point, then `(control 1, control 2, point)` per cubic Bezier piece |
| `curveswidth` | f32 per stroke: the width |
| `curvesfractionalwidths` | f32 per point on the line (`k + 1` per stroke): the width there, as a multiple of the stroke width |
| `curvescolors` | 4 bytes per stroke: R, G, B, A |
| `curvesstyles` | 1 byte per stroke: 3 pen, 4 highlighter, 5 pencil; may be shorter or missing (then alpha below 255 means highlighter) |

### Pages

The note is one long page in document units. `richText.reflowState.pageWidthInDocumentCoordsKey` is the page width `W` (565 when missing); a plain page is `1.3125 × W` high. `pageLayoutArray` lists the pages from the top: an entry with a PDF page number and file name is a page of that PDF, as high as the PDF page scaled to `W`; others are plain pages. Content below the last entry is on more plain pages. A stroke belongs to the page its first point is on. To pt: `612 / W`; the paper's left edge is at `x = −W × 20/768`.

### Pictures and text boxes

`richText.mediaObjects`, by class: `ImageMediaObject` with `documentOrigin`, `unscaledContentSize`, `rotationDegrees` (in radians, despite the name) and the file at `figure.FigureBackgroundObjectKey.kImageObjectSnapshotKey.relativePath`; `TextBlockMediaObject` with the text at `textStore.attributedString.stringKey`. Text typed on the page itself is `richText.attributedString.stringKey` and starts at the top of the first page.

## Sources

| Source | License | Used for |
|---|---|---|
| [jakubfabrici/notability-goodnotes](https://github.com/jakubfabrici/notability-goodnotes), `docs/` | MIT | Goodnotes container, events, elements and stroke formats; everything on Notability |
| [Kaih1825/parser-for-goodnotes](https://github.com/Kaih1825/parser-for-goodnotes) and its wiki | MIT | Apple LZ4 framing, tpl, stroke formats, text |
| [franzthiemann/goodparse](https://github.com/franzthiemann/goodparse) | GPL-3.0 | Sample notebooks with Goodnotes' own PDF exports, to compare with |
| [Reverse engineering the Notability file format](https://jvns.ca/blog/2018/03/31/reverse-engineering-notability-format/) | blog post | Background on `Session.plist` |

No code was taken from these projects; the readers in `import/` were written from the descriptions above. The notebooks in the projects' sample folders were made by other people and contain Goodnotes' papers, so they are used for checking on a developer's machine only (`read_local_samples` in `import/tests.rs`) and are not in this repository.
