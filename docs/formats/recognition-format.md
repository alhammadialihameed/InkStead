# Recognized text (`.text.json`, `.ocr.json`), version 1

Handwriting recognition (AUD-12) and OCR (AUD-13) write their results next to the file they describe. Both files are derived: the core can always recompute them, and deleting one only means the page or file is recognized again. This document describes them as `inkstead-core` reads and writes them (`core/crates/inkstead-core/src/recognize/`).

## Handwriting: `p-<ULID>.text.json`

One file per handwritten page, next to `p-<ULID>.inkj` in the notebook folder.

```json
{
  "format": "inkstead-text/1",
  "engine": "apple-vision",
  "engineVersion": "3",
  "lang": ["nl", "en"],
  "inkHash": "c41a9e…",
  "words": [
    { "text": "celkern", "alt": ["celkem", "cel kern"], "conf": 0.91,
      "bbox": [120.5, 340.0, 210.2, 372.8], "line": 0,
      "strokes": ["s-01JB…", "s-01JC…"] }
  ]
}
```

| Field | Meaning |
|---|---|
| `format` | Always `inkstead-text/1`. A reader skips files with another value. |
| `engine`, `engineVersion` | Which recognizer produced the result. See [Engines](#engines). |
| `lang` | The languages the recognizer was asked for, as BCP 47 tags, in order of preference. |
| `inkHash` | Hash of the strokes that were recognized (see [Ink hash](#ink-hash)). When it no longer matches the page, the result is stale. |
| `words` | Words in reading order: lines top to bottom, and within a line in the line's direction. |

A word:

| Field | Meaning |
|---|---|
| `text` | The best reading. |
| `alt` | Other readings, best first. Omitted when empty. Search uses them at a lower weight. |
| `conf` | Confidence from 0 to 1, rounded to two decimals. Words under 0.6 are shown underlined in the preview. |
| `bbox` | `[min_x, min_y, max_x, max_y]` in pt on the page, rounded to 1/100 pt. When strokes are assigned, this is the box of those strokes; otherwise the box the engine reported. |
| `line` | Line number, from 0, in reading order. |
| `strokes` | Ids of the strokes that make up the word, sorted. A stroke belongs to at most one word: the word whose box covers most of the stroke's box. Engines that report no boxes (ML Kit Digital Ink) get the strokes split into words at gaps wider than half the line height; when that gives a different number of words, the words get no strokes and the box of the whole selection. Omitted when empty. |

### Which strokes are recognized

All strokes on the page except highlighter strokes, tape and shapes (strokes with a `shape` field), unless the setting "Ignore highlighter and shapes when recognizing" is off. Strokes on hidden layers are recognized too: hiding a layer does not remove its text from search.

### Ink hash

The hash is BLAKE3 over the recognized strokes sorted by id. For each stroke, in order: the id as UTF-8, a 0 byte, the transform as six little-endian `f64` (or nothing when the stroke has none), then for each point `x`, `y` as little-endian `i32`. Pressure, tilt and time do not change the shape the recognizer sees, so they are left out. The hash is written as 64 lowercase hex digits.

### Lines and direction

The core groups words into lines by vertical overlap; for handwriting it does this in the picture, after tilted writing was turned level. When the engine numbers the lines itself, its numbering is kept. A line reads right to left when more of its words start with a right-to-left letter (Arabic, Hebrew) than with a left-to-right one, using the Unicode bidi classes. Within a line, words are ordered by `bbox` in that direction. The plain text of a page is the words of each line joined by spaces, and lines joined by newlines.

## OCR: `<file>.ocr.json`

One file per PDF or image, next to it: `Chapter3.pdf.ocr.json`, `assets/<hash>.png.ocr.json`.

```json
{
  "format": "inkstead-ocr/1",
  "engine": "apple-vision",
  "engineVersion": "3",
  "lang": ["nl", "en", "ar"],
  "pages": [
    { "page": 0, "unit": "pt", "width": 595.28, "height": 841.89,
      "imageHash": "9b03…",
      "words": [ { "text": "Inleiding", "conf": 0.99, "bbox": [72.0, 80.1, 160.4, 98.0], "line": 0 } ] }
  ]
}
```

| Field | Meaning |
|---|---|
| `pages` | Recognized pages, sorted by `page`. Pages that have their own text layer, or are not done yet, are absent. |
| `page` | Page index from 0. Always 0 for an image. |
| `unit` | `pt` for a PDF page (PDF user space with the origin at the top left), `px` for an image. |
| `width`, `height` | Size of the page in `unit`. |
| `imageHash` | BLAKE3 of the decoded page image the engine saw (see below). Recognizing the same page image again gives the same hash, so a changed rendering is detected. |
| `words` | As in `.text.json`, without `strokes`. |

The image hash covers the width and height as little-endian `u32` followed by the pixels as 8-bit gray, row by row.

When the top-level `engine` differs between pages (for example after "Recognize again" on another device), each page carries its own `engine` and `engineVersion`.

## Engines

| `engine` | Where |
|---|---|
| `apple-vision` | iPad, Vision `VNRecognizeTextRequest` on the rasterized strokes |
| `mlkit-digital-ink` | Android before 11 December 2026, ML Kit Digital Ink on the stroke points (no longer written: PLT-03; existing files stay valid) |
| `mlkit-text` | Android before 11 December 2026, ML Kit Text Recognition v2 (OCR) (no longer written; existing files stay valid) |
| `harmony-vision` | HarmonyOS, Core Vision Kit `textRecognition` |
| `paddleocr` | Core engine, the same result on every platform |

The engine id is whatever the adapter reports; the list above is what the apps use.

## Rasterizing strokes

Image engines get the strokes drawn by the core, so every platform feeds the same picture to its engine:

- Black strokes on white, 8-bit gray, 2 pixels per pt, with a 16 pt white margin.
- Every stroke is filled with its outline as described in [ink-format.md](ink-format.md#stroke-geometry-formulas-1-and-2), at full opacity, with its transform applied.
- When the dominant writing direction is tilted by 3 to 30 degrees, the core rotates the strokes level first and maps the engine's boxes back to the page.
- The image is limited to 16 megapixels; a larger selection is drawn at a smaller scale.

## Sync

Both files travel as blobs, like notebook assets (see [sync-client.md](sync-client.md)), so other devices do not have to recognize the same page again. They do not go into the notebook CRDT.

## Search

The search index (AUD-14) reads these files, the text of PDFs and the WebVTT transcripts of AUD-08 and keeps nothing else, so it can always be rebuilt without recognizing again (`core/crates/inkstead-core/src/index/sources.rs`):

| Source | Read from | A hit has |
|---|---|---|
| `handwriting` | `Name.ink/p-<ULID>.text.json`; handwriting on a PDF from `File.pdf.ink/p-doc-…-NNNNN.text.json` | the page (from 0) and page id, the boxes of the matched words |
| `scan` | `File.pdf.ocr.json`, `photo.jpg.ocr.json`, `Name.ink/assets/<file>.ocr.json` | the PDF page or the image, the word boxes (pt for a PDF, px for an image) |
| `pdf` | the PDF's own text, in builds with PDFium | the page, the word boxes |
| `transcript` | `Name.ink/audio/r_<ULID>.vtt`; `<stem>.vtt` next to an audio file (voice notes) | the recording id (in a notebook), when the first matched word was said, the cue's end and speaker |

Each page, scanned page, PDF page or transcript cue is one piece of text. Words are compared folded (case, accents, Arabic harakat and letter variants, as for typed text). A word's `alt` readings are searched too, at a lower weight; a hit found that way, or through a word inside a longer word ("kern" in "celkern"), is marked as a likely reading. Word times in a transcript come from its inline timestamps (`<00:12:34.300>`); without them every word has the cue's start. Speakers come from `<v Name>`.

A notebook page counts as "still being recognized" while it has ink and no `.text.json`, or one older than the page whose `inkHash` no longer matches.
