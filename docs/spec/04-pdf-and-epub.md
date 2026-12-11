# 04 PDF and ePub

How Inkstead opens, reads and annotates PDFs and ePubs: writing on PDF pages with the pen, highlighting text, navigation, an ePub reader with its own typography, clipping with the Excerpt Pen, converting Office files and web pages to PDF, OCR on scans, and smooth handling of PDFs over 1,000 pages.

Three rules apply throughout:

1. **The original is never touched.** Inkstead never modifies a PDF or ePub, except through an explicit export to a new file.
2. **Annotations live next to the file in readable form.** Highlights and notes go in `File.pdf.md` or `Book.epub.md`. Pen strokes go in the open ink format in `File.pdf.ink/`. Obsidian and any text editor can read the markdown.
3. **Positions are platform-independent.** A highlight made on iPad lands in exactly the same place on Android and HarmonyOS. PDF positions are in PDF points; ePub positions are an EPUB CFI plus a text quote.

Performance targets apply to the reference tablets in [00-overview.md](00-overview.md#reference-tablets) unless stated otherwise.

## Contents

| ID | Feature | Milestone |
|---|---|---|
| [DOC-01](#doc-01-importing-and-opening-pdfs) | Importing and opening PDFs | M3 |
| [DOC-02](#doc-02-annotating-pdfs-with-the-pen) | Annotating PDFs with the pen | M3 |
| [DOC-03](#doc-03-selecting-and-highlighting-text-in-a-pdf) | Selecting and highlighting text in a PDF | M3 |
| [DOC-04](#doc-04-outline-navigation-and-search-in-a-pdf) | Outline, navigation and search in a PDF | M3 |
| [DOC-05](#doc-05-extra-margin) | Extra margin | M3 |
| [DOC-06](#doc-06-pdf-export-flattened-or-with-annotation-layers) | PDF export: flattened or with annotation layers | M3 |
| [DOC-07](#doc-07-annotations-as-markdown-next-to-the-file) | Annotations as markdown next to the file (format) | M3 |
| [DOC-08](#doc-08-epub-reader) | ePub reader: reflowable text, font size, themes, progress | M3 |
| [DOC-09](#doc-09-highlights-and-notes-in-epub) | Highlights and notes in ePub | M3 |
| [DOC-10](#doc-10-excerpt-pen) | Excerpt Pen | M3 |
| [DOC-11](#doc-11-importing-office-files-as-pdf) | Importing Office files as PDF | M3 |
| [DOC-12](#doc-12-saving-web-pages-as-pdf) | Saving web pages as PDF | M3 |
| [DOC-13](#doc-13-ocr-on-scanned-pdfs) | OCR on scanned PDFs | M5 |
| [DOC-14](#doc-14-large-pdfs-1000-pages) | Large PDFs (1,000+ pages) | M3 |
| [DOC-15](#doc-15-filling-in-pdf-forms) | Filling in PDF forms | M3 |
| [DOC-16](#doc-16-web-page-as-a-note) | Web page as a note | M12 |

## Libraries at a glance

| Task | iPad | Android | HarmonyOS | Core (Rust) |
|---|---|---|---|---|
| Display PDF and select text | PDFKit (`PDFView`, `PDFDocument`, `PDFSelection`) | pdfium through the core (`pdfium-render`), tiles in a custom view; `PdfRenderer` as fallback | PDF Kit (`pdfService`, `PdfView` component) | `pdfium-render` (PDFium) |
| Write and export PDF | via the core | via the core | via the core | `pdfium-render` (page objects, annotations, save) |
| Display ePub | Readium Swift Toolkit (navigator on `WKWebView`) | Readium Kotlin Toolkit (navigator on `WebView`) | custom navigator on ArkWeb with readium-css | `epub` crate for OPF, spine and content; `zip` for files; `html5ever` for text |
| OCR | Vision (`VNRecognizeTextRequest`) | see AUD | Core Vision Kit (`textRecognition`) | see AUD |

Export lives in the core so an exported PDF is built byte for byte the same way on all three platforms. See Q-DOC-2.

---

### DOC-01 Importing and opening PDFs

**Goal:** get a PDF from any source into the library and open it right away. Every pen app does this.
**Milestone:** M3

**Behavior**
1. Sources:
   - "Import" in the library (system picker).
   - "Open in Inkstead" or "Share to Inkstead" from another app.
   - Drag and drop from another app (split screen).
   - Scanning a document with the camera (becomes a PDF; DOC-13 then handles text recognition).
   - A new blank PDF with a paper template (via PAG).
2. The core copies the file into the current library folder. A name clash gets ` (2)` appended.
3. The core computes the SHA-256. If the exact same file is already in the library, the app asks: "This file is already in Biology/. Open it, or copy anyway?"
4. The document opens at page 1, or at the last reading position if it was opened before. Thumbnails, outline and text are prepared in the background (DOC-14).
5. Existing annotations in the PDF (from Acrobat or Goodnotes, for example) are shown as they are. "Take over annotations" converts `/Ink`, `/Highlight`, `/Underline`, `/StrikeOut`, `/Text` and `/FreeText` into editable Inkstead annotations and hides them in the original's rendering.
6. Reading modes: continuous vertical (default), single page with horizontal paging, two pages side by side (landscape). Zoom 25% to 800%.

**Settings:**
- Import folder: current folder (current folder, fixed `PDF/` folder).
- Reading mode: continuous vertical.
- Open at last reading position: on.
- Take over existing annotations automatically: off (ask on the first pen stroke on a page with annotations).

**Edge cases:**
- Password-protected PDF: the app asks for the password. "Remember on this device" stores it in the Keychain, Android Keystore or HUKS, tied to the file hash. The password never syncs.
- PDF with restrictions (no modifying or annotating): annotating in Inkstead still works because the original doesn't change. Export with annotations (DOC-06) is refused with an explanation; exporting just the annotations as markdown is allowed.
- Corrupt PDF: the core tries to recover it (PDFium reads many damaged files). If that fails, the app shows "This file is damaged" and leaves the file in the folder untouched.
- PDF forms (AcroForm): text fields, checkboxes and radio buttons can be filled in (DOC-15). XFA-only forms are displayed but not fillable.
- Pages with `/Rotate` and a `CropBox` that differs from the `MediaBox`: all positions are measured in the visible, rotated page (see DOC-02, Data).
- Right to left: a PDF with `/ViewerPreferences /Direction /R2L` (an Arabic book, say) pages right to left in horizontal mode, and the two-page view puts the first page on the right.
- Offline: always works. Large files not yet downloaded (on-demand sync, SYN) show a download button with the size.

**Data:**
- The PDF file in the library folder, unchanged.
- `File.pdf.md` is only created on the first annotation, bookmark or reading position worth keeping (DOC-07).
- Reading position per document in the annotation CRDT (DOC-07) and in `.inkstead/state/`.
- The PDF syncs as a blob (chunked, resumable, SYN).

**Platform notes**
- iPad: `UIDocumentPickerViewController`, `UIDropInteraction`, Share Extension, scanning with VisionKit `VNDocumentCameraViewController`.
- Android: `ACTION_OPEN_DOCUMENT`, `ACTION_SEND` and `ACTION_VIEW` intent filters, Compose `dragAndDropTarget`; scanning with Inkstead's own camera screen (CameraX), crop fixed in review: the one Android build has no Google Play services (PLT-03), so no system document scanner.
- HarmonyOS: `DocumentViewPicker`, share target via `want` filters, drag via `onDrop`; scanning with Vision Kit `DocumentScanner`.

**Done when:**
- A 20 MB PDF is open at page 1 within 2 seconds of import.
- Import works from every listed source on all three platforms (manual checklist).
- A password-protected PDF, a restricted one, a rotated one and an Arabic RTL PDF from the test set all open correctly.

---

### DOC-02 Annotating PDFs with the pen

**Goal:** write, draw and highlight on PDF pages with the same pens as in a notebook. Every pen app does this.
**Milestone:** M3

**Behavior**
1. The PDF view has the same pen toolbar as a notebook (PEN): pens, highlighter, eraser, lasso, shapes, colors and presets. Layers (PEN, M4) work on PDF pages too.
2. Only the pen draws; a finger scrolls and zooms. Finger drawing can be turned on.
3. Ink is drawn on top of the PDF view by PEN's native ink renderer. The PDF underneath stays a rendered layer; ink is never baked into the PDF bitmap.
4. When zooming, the renderer redraws ink as vectors, so lines stay sharp up to 800%.
5. On pen-up, the stroke is saved to that page's ink file (`File.pdf.ink/p0012.inkj`).
6. The eraser only affects Inkstead ink, never PDF content.
7. Undo and redo: unlimited per document within the session.
8. Inserting a page between PDF pages (blank or with a paper template) for your own working: the extra page exists only in Inkstead (`File.pdf.ink/book.json`) and only becomes part of a PDF on export.

**Settings:**
- Draw with finger: off.
- Highlighter draws behind text (multiply): on.
- Straight highlighter that snaps to text lines: see DOC-03.

**Edge cases:**
- Ink outside the page (in the extra margin, DOC-05) is allowed; coordinates may fall outside page bounds.
- Page with `/Rotate 90`: ink is stored in the rotated, visible orientation, so it lines up on every platform.
- Two devices writing on the same page at once: each ink file is a Yrs document (like a notebook page), so strokes merge.
- PDF replaced by a new version with a different hash: ink is kept per page number. The app warns "The PDF has changed; check that your notes still line up" and offers to restore the old version (version history, ORG).

**Data:**
- `File.pdf.ink/book.json`: mapping between PDF pages and ink pages, extra pages, layers, margin settings (DOC-05) and the PDF's SHA-256.
- `File.pdf.ink/p0012.inkj` and `p0012.svg`: strokes for PDF page 12 and an SVG preview. Format in `docs/ink-format.md`.
- **Coordinates:** PDF points (1/72 inch), origin at the top left of the visible page (`CropBox`, after applying `/Rotate`), y pointing down. The position is the same on every platform and at every zoom level.
- Each `.inkj` file has a Yrs document in `.inkstead/crdt/` and syncs like ink pages (SYN).

**Platform notes**
- iPad: a transparent Metal layer (PEN's ink renderer) above `PDFView`, mapped per page with `PDFView.convert(_:from:)`; Apple Pencil hover, double tap and squeeze as in PEN.
- Android: custom page view with pdfium tiles, with androidx.ink and front-buffer rendering (`GLFrontBufferedRenderer`) on top.
- HarmonyOS: PDF Kit `PdfView` with an `XComponent` running the native ink renderer on top; coordinates from the page size in `pdfService`.

**Done when:**
- Pen latency on a PDF page matches a notebook (same PEN measurement, max 2 ms difference).
- A stroke made on iPad lands in the same place on Android and HarmonyOS, within 0.5 PDF points (test set of 10 PDFs with varied `CropBox` and `/Rotate`).
- Ink stays sharp at 800% zoom (no visible pixels in a screenshot diff against a vector reference).

---

### DOC-03 Selecting and highlighting text in a PDF

**Goal:** select, copy and highlight PDF text, with highlights that sit exactly on the text. From Notability, Goodnotes (highlighting typed text) and StarNote (straight highlighter).
**Milestone:** M3

**Behavior**
1. With a finger: long press selects a word and handles extend the selection. A menu offers Highlight (5 colors), Underline, Strikethrough, Copy, Add note, Look up, Clip to note (DOC-10) and Make flashcard (LRN).
2. With the pen in text-highlighter mode, the highlighter snaps to the text lines the pen passes over. The result is a text highlight, not a freehand stroke.
3. A highlight consists of quads per line, the selected text, and a bit of text before and after it (the quote anchor).
4. Tapping a highlight lets you change color, add or edit a note, copy or delete.
5. A note on a highlight shows as a small margin icon. Tapping it opens the note in a popover; notes can be typed or handwritten (a small ink note).
6. Every highlight and note appears in `File.pdf.md` right away (DOC-07).

**Settings:**
- Highlight colors: yellow, green, blue, pink, orange (customizable, synced as a setting).
- Text highlighter snaps to text: on. Without a text layer the highlighter always draws freehand.

**Edge cases:**
- PDF without a text layer (a scan): selection needs OCR first (DOC-13). The app shows "No text found. Recognize text?".
- Multi-column text: selection follows the text layer's reading order. If that order is wrong, the user can select with a rectangle (hold the pen's side button).
- Arabic text: many PDFs store Arabic as presentation forms or in reversed order. Before copying or saving, the core normalizes the selected text (NFKC for presentation forms, logical order via the Unicode bidi algorithm with the `unicode-bidi` crate).
- Ligatures (`ﬁ`) are expanded on copy (`fi`).
- Two devices highlight the same text at once: both highlights are kept (different IDs) and shown overlapping.
- Right to left: the selection menu and note popover mirror; quads stay in PDF coordinates.

**Data:** highlights live in the document's annotation CRDT (DOC-07, `Y.Map annotations`) and in `File.pdf.md`. Fields per highlight: `id`, `kind` (highlight, underline, strikethrough, note), `color`, `page`, `quads` (8 numbers per line in PDF points, same origin as DOC-02), `text`, `before`, `after`, `note` (Y.Text), `created`, `modified`.

**Platform notes**
- iPad: selection via `PDFView` and `PDFSelection` (`selectionsByLine()` for quads). Highlights are drawn as our own layer, not as `PDFAnnotation` objects in the document.
- Android: character positions and text from pdfium (`FPDFText_GetCharBox`, `FPDFText_GetText` via `pdfium-render`); custom selection handles in Compose.
- HarmonyOS: selection and text via `PdfView` and `pdfService` (per-page text with positions); custom highlight layer.

**Done when:**
- A highlight made on iPad covers the same characters on Android and HarmonyOS (test set of 20 PDFs including two-column and Arabic; 100% match at character level).
- Arabic text copied from the test set is in logical order with no presentation forms.
- The text highlighter snaps to the right line in 95% of 200 manual test strokes.

---

### DOC-04 Outline, navigation and search in a PDF

**Goal:** move through a PDF quickly using the outline, thumbnails, bookmarks, internal links and search. From Goodnotes, Notability (outlines for PDF chapters, studying with large PDFs) and Noteful (bookmarks, overview).
**Milestone:** M3

**Behavior**
1. A sidebar with four tabs:
   - **Contents:** the PDF outline as a collapsible tree with page numbers; the current section is highlighted.
   - **Pages:** a thumbnail grid; pages with annotations have a dot.
   - **Bookmarks:** your own bookmarks with name and color. Tap the ribbon icon at the top right of a page to add one.
   - **Annotations:** every highlight and note, grouped by page, filterable by color and kind.
2. **Custom outline:** if the PDF has no outline, the user can add entries ("Start chapter here") nested up to three levels. An existing outline can be extended too; the original isn't changed.
3. **Internal links** (link annotations and named destinations) jump to the right page, and a "Back" button shows at the bottom left for 10 seconds. External links open the browser after confirmation.
4. **Go to page:** tap the page number at the bottom and type a number, or use the PDF's page label (e.g. "xii").
5. **Search:** `Cmd/Ctrl+F` or the magnifier. Results list page and context per hit, and all hits are highlighted on the pages. Search also covers your notes on highlights and OCR text (DOC-13).
6. An edge scrubber with page numbers for fast paging through hundreds of pages.

**Settings:**
- Sidebar open by default: on in landscape, off in portrait.
- Search ignores case and accents: on.

**Edge cases:**
- Broken outline entries (pointing to a page that doesn't exist) are grayed out.
- Very large outlines (over 5,000 entries) load one level at a time.
- Searching a PDF without text: "No text in this document. Recognize text?" (DOC-13).
- Arabic search terms: the core normalizes the query too (NFKC, optionally ignoring tashkeel), so hits in Arabic PDFs are found.
- Right to left: the sidebar is on the right when the app is in Arabic; thumbnails run right to left for an RTL PDF.

**Data:** custom bookmarks and outline live in the annotation CRDT (`Y.Array bookmarks`, `Y.Array custom_toc`) and in `File.pdf.md` (DOC-07). Thumbnails are in `<app-data>/libraries/<id>/thumbs/<sha256>/` (not synced). PDF text goes into the search index (ORG, SQLite FTS5).

**Platform notes**
- iPad: outline via `PDFDocument.outlineRoot` (`PDFOutline`), thumbnails via `PDFPage.thumbnail(of:for:)`, search via `PDFDocument.findString(_:withOptions:)` in the background (`beginFindString`).
- Android: outline via pdfium (`FPDFBookmark_GetFirstChild`/`GetNextSibling` via `pdfium-render`), thumbnails via pdfium or `PdfRenderer`, search via the core.
- HarmonyOS: outline and search via PDF Kit (`pdfService`, the `PdfView` controller's search), thumbnails by rendering pages to `PixelMap`.

**Done when:**
- Tapping an outline entry shows the target page within 300 ms, even in a 2,000-page PDF.
- Searching a 1,000-page PDF shows the first hit within 500 ms and all hits within 3 seconds.
- Custom bookmarks and outline are on every device after sync, and in `File.pdf.md`.

---

### DOC-05 Extra margin

**Goal:** extra space next to a PDF page for notes, without changing the PDF. From Notability and Goodnotes.
**Milestone:** M3

**Behavior**
1. "Add margin" in the page or document menu. The user picks the side (right, left, bottom, or left and right) and sets the width with a slider.
2. The page gets wider in the view. The PDF stays where it was, with an area next to it showing the chosen paper template (blank, lines, grid).
3. Every pen works in the margin, and ink can cross the page edge.
4. The margin applies to one page, a selection of pages or the whole document.
5. On export (DOC-06) the user chooses: enlarge the page to include the margin, shrink the page within the original size so the margin fits, or drop the margin.

**Settings:**
- Default side: right (left in Arabic, since reading direction is reversed).
- Default width: 40% of page width (10 to 100%).
- Paper in the margin: lines.

**Edge cases:**
- Removing a margin that contains ink: the app asks "Ink in the margin will be hidden, not deleted. Continue?" The ink stays in the ink file and comes back with the margin.
- Two-page view: the left page's margin is on the left, the right page's on the right ("outward" setting).
- Very large page (A0 poster): percentage margins still work, capped at 2,000 points wide.
- Right to left: the default side mirrors; the PDF itself does not.

**Data:** per page in `File.pdf.ink/book.json`: `margin: { left, right, top, bottom, paper }` in PDF points. Ink in the margin has coordinates outside page bounds (negative or larger than the width). Syncs through the `book.json` CRDT.

**Platform notes**
- iPad: the page view becomes a custom container around the `PDFPage` view (`PDFView` with `pageBreakMargins` and a custom background layer); the ink layer covers page plus margin.
- Android: the custom page view gets a larger canvas; pdfium tiles are drawn at an offset.
- HarmonyOS: the `PdfView` sits in a `Stack` with the margin area; the ink `XComponent` covers both.

**Done when:**
- Adding a margin to 500 pages at once takes ≤ 1 second.
- After export with "enlarge page", ink in the margin is in the right place (max 0.5 point off).
- The PDF has the same SHA-256 after adding a margin as before.

---

### DOC-06 PDF export: flattened or with annotation layers

**Goal:** share a PDF with your notes in it so anyone can see them in any PDF reader. Two variants: flattened (everything baked into the page) or with annotations (editable in other apps, with layers). From the pen apps and StarNote (PDF export).
**Milestone:** M3

**Behavior**
1. "Export as PDF" opens a dialog with options:
   - Type:
     - *Flattened:* ink, highlights and notes become part of the page content. They can't be edited in other apps but look the same everywhere.
     - *With annotation layers:* ink becomes `/Ink` annotations, highlights become `/Highlight`, `/Underline` and `/StrikeOut` with `/QuadPoints`, notes become `/Text` (note icon) with the text. Each Inkstead layer becomes an Optional Content Group (OCG), so readers like Acrobat can toggle layers.
     - *Original only:* the source PDF without notes.
   - Pages: all, current, range, only pages with notes.
   - Include extra pages (DOC-02): on.
   - Margin (DOC-05): enlarge page, shrink page, drop.
   - Notes as appendix: a summary of all highlights and notes as extra pages at the end (from `File.pdf.md`, laid out by the markdown renderer).
   - Add searchable text (only when OCR exists, DOC-13).
2. The core builds the new file with `pdfium-render`:
   - Flattened: ink as filled paths (the stroke outline, with pressure variation) via page objects, then `FPDFPage_GenerateContent`.
   - With annotations: one `/Ink` annotation per stroke with `/InkList` (the centerline, so other apps can edit it) and our own appearance stream (`/AP`) with the filled outline so pressure variation stays visible. Each annotation gets `/NM` set to the Inkstead ID.
3. The result is saved next to the original as `File (annotated).pdf`, shared through the share sheet, or both.
4. A PDF that Inkstead exported with annotation layers can be imported again. Thanks to `/NM`, Inkstead recognizes its own annotations and restores them losslessly with "Take over annotations" (DOC-01).

**Settings:**
- Default type: flattened.
- Save next to the original by default: on.
- Image quality in extra pages: high (300 dpi).

**Edge cases:**
- PDF with restrictions (no modifying): export with notes is refused. "Notes only as PDF" (blank pages with just ink and highlights) and markdown export remain available.
- Very large export (2,000 pages): runs in the background with progress while the user keeps working. If the app is closed, the export resumes (iPad: `BGProcessingTask`; Android: WorkManager; HarmonyOS: `backgroundTaskManager` with a long-running task).
- Low storage: the core checks up front that at least 1.5 times the file size is free.
- Encrypted source PDF: the export has no password unless the user picks "Protect with password" (AES-256).
- Arabic notes in appendix pages are set in a bundled Arabic font (Noto Naskh Arabic) with correct shaping (in the core, `rustybuzz`).

**Data:** the export is a new file in the library (or only shared); original and annotations are unchanged. The last chosen options are in the synced `settings` document (SYN-10) (SYN).

**Platform notes**
- iPad: export dialog as a SwiftUI `sheet`; sharing via `UIActivityViewController`; the PDF is built in the core.
- Android: export dialog as a `ModalBottomSheet`; sharing via `Intent.ACTION_SEND` with a `FileProvider` URI; built in the core.
- HarmonyOS: export dialog via `bindSheet`; sharing via Share Kit (`systemShare`); built in the core.

**Done when:**
- An exported PDF (both types) opens without errors in Adobe Acrobat Reader, Apple Preview, Chrome's PDF viewer and pdf.js, and `qpdf --check` reports no errors.
- An export with annotation layers shows the Inkstead layers as toggleable layers in Acrobat Reader.
- Exporting a 1,000-page PDF with notes on 100 pages takes ≤ 20 seconds.
- The same document produces a PDF with the same page content on iPad, Android and HarmonyOS (rendered page diff, max 1% pixel difference).
- Re-importing our own export with annotation layers returns 100% of the annotations with the same IDs.

---

### DOC-07 Annotations as markdown next to the file

**Goal:** store every highlight, note, bookmark and excerpt for a PDF or ePub as readable markdown next to the file, so it shows in Obsidian, is searchable and linkable, and stays the user's. From Niman (everything as markdown, annotations included).
**Milestone:** M3

**Behavior**
1. On the first annotation the core creates `File.pdf.md` (or `Book.epub.md`) next to the file.
2. The core tracks annotations in a Yrs document and rewrites the markdown file 1 second after the last change (as in MD-04).
3. **Format** (version 1):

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
   - [[Chapter3.pdf#page=40|p. 40]] Summary

   ## Page 12

   <!-- inkstead:anchor {"id":"a1b2c3","kind":"highlight","color":"yellow","page":12,"quads":[[72.1,540.2,310.5,540.2,72.1,552.0,310.5,552.0]],"before":"Research shows: ","after":" This applies to","created":"2026-10-25T10:01:55Z"} -->
   > [!quote|yellow] [[Chapter3.pdf#page=12|p. 12]]
   > The cell is the smallest unit of life.

   ^a1b2c3

   My note on this highlight. I can write freely here, including [[links]] and #tags.

   ![[Chapter3.pdf.ink/p0012.svg]]

   ## Excerpts

   - [[Cell biology]] ← excerpt from p. 12 ^k9x2p1
   ```

4. **Format rules:**
   - Frontmatter has the fixed keys `inkstead-type` (`pdf-annotations` or `epub-annotations`), `inkstead-format`, `source`, `source-sha256`, plus `source-pages` for PDFs, and `position`, `progress` (percent), `created`, `modified`. Users may add their own properties and `tags`; those are preserved.
   - Everything above the first level-2 heading is the user's free text and the core never changes it.
   - One heading per page (PDF) or per chapter (ePub, using the title from the table of contents): `## Page N` or `## Chapter title`, in document order.
   - Each annotation is a **unit**: an anchor comment (`<!-- inkstead:anchor {JSON} -->`), a callout with the quote and a link to the location, a block ID `^id` on its own line, then the user's note up to the next anchor or the next `##`.
   - The anchor is single-line JSON inside an HTML comment, which Obsidian, GitHub and Pandoc don't display. A `--` inside a JSON string is written as `--` so the comment can't close early.
   - A page with ink gets an embed of the SVG from `File.pdf.ink/`, so the ink is visible in Obsidian (configurable).
   - Callout type per kind: highlight `quote`, underline `quote`, strikethrough `failure`, standalone note `note`. The color goes in the metadata after `|`.
   - Location links: `[[File.pdf#page=N]]`, which Obsidian opens at that page. For ePub: `[[Book.epub]]` plus the CFI in the anchor.
   - Order within a page: top to bottom; at equal height, left to right (right to left for an RTL document).
5. **Editing outside Inkstead** (in Obsidian, for example):
   - Changing the note text under an anchor updates that annotation's note.
   - Changing the quote in the callout is ignored and restored on the next write (the document is the source of truth).
   - Deleting a whole unit (anchor included) deletes the annotation. Version history (ORG) can bring it back.
   - Deleting only the anchor leaves the rest as free text under that page; the highlight disappears from the document.
   - Free text under a page heading, outside any unit, stays where it is.
   - The block ID `^a1b2c3` lets any note link to a single annotation: `[[Chapter3.pdf.md#^a1b2c3]]`. Tapping such a link in Inkstead opens the PDF at the highlight.
6. "Export annotations" creates a clean copy without anchors (just quotes, notes and links) as a new note, for people who want to share the markdown.

**Settings:**
- Embed page ink in the markdown file: on.
- Skip pages without annotations: on.
- Hide annotation files in the library (reachable only through the document): on. On disk the file is always there.

**Edge cases:**
- PDF renamed or moved inside Inkstead: `.pdf.md` and `.pdf.ink/` move with it and links are updated (MD-07).
- PDF renamed outside Inkstead: the core finds the matching `.pdf.md` through `source-sha256` and offers to rename it as well.
- PDF replaced by another version (different hash): the core relocates each highlight in the new text using the quote anchor (`before`, `text`, `after`). Annotations it can't place go under a `## Not found` heading.
- Invalid anchor (broken JSON, e.g. after hand editing): the unit is treated as free text and the app shows a warning with the line.
- Two devices edit the note on the same highlight at once: the note is a `Y.Text`, so both edits merge.
- Reading position changes with every page: `position` and `progress` are not written on every page turn, only when the document closes and at most every 5 minutes. That keeps the file quiet for Obsidian and git. The live position still syncs through the CRDT.
- Right to left: Arabic quotes and notes are stored as-is; headings use the app language ("الصفحة 12" in Arabic). The core recognizes headings in all three languages.

**Data:**
- `File.pdf.md` and `Book.epub.md`: the readable markdown.
- One Yrs document per source document in `.inkstead/crdt/<doc-id>/` with `Y.Map annotations` (one `Y.Map` per ID with the fields from DOC-03 and DOC-09, note as `Y.Text`), `Y.Array bookmarks`, `Y.Array custom_toc`, `Y.Map reader` (position and progress per device, with timestamp) and `Y.Text free_text`.
- The Yrs document syncs via SYN; each device writes the markdown file locally.
- The format is specified, with a version number, in `docs/annotation-format.md`.

**Platform notes**
- All platforms: the core reads and writes the format. The annotation panel is a SwiftUI `List` on iPad, a `LazyColumn` on Android and a `List` on HarmonyOS.

**Done when:**
- After every annotation, `File.pdf.md` is updated within 2 seconds and is valid markdown that Obsidian 1.15 shows without the anchors.
- Changing a note under a highlight in Obsidian shows up on that highlight in Inkstead within 2 seconds.
- A round trip (Inkstead writes, Obsidian edits the note texts, Inkstead reads) loses no characters in a test with 500 annotations.
- After replacing a PDF with a version that has one extra page at the front, at least 95% of highlights are relocated automatically to the right spot.

---

### DOC-08 ePub reader

**Goal:** comfortable ePub reading on a tablet: reflowable text, your own font and size, themes, and progress that follows you to your other devices. From Niman (ePub reader) and StarNote (ePub import).
**Milestone:** M3

**Behavior**
1. Opening an `.epub` from the library goes to the last reading position, even if that was on another device.
2. **Paging:** paginated by default. Tap the left or right edge, or swipe. Two columns side by side in landscape. Continuous scrolling is the alternative.
3. **Typography panel** ("Aa"):
   - Font size: 50% to 300% in 10% steps.
   - Font: Publisher, Serif (Charis SIL), Sans (system), Dyslexia-friendly (OpenDyslexic), Arabic (Noto Naskh Arabic or Amiri). All bundled fonts are under an open license (OFL).
   - Line spacing (1.2 to 2.0), margins (narrow, normal, wide), justification (on/off), hyphenation (on/off, by the book's language).
   - Theme: Light, Sepia, Dark, Black (for OLED and e-ink), plus custom text and background colors.
   - "Keep publisher styles": on or off.
4. **Progress:** at the bottom, "Page 112 of 340 · 33% · 2 h 10 min left in book". Page numbers are stable positions (computed like Readium: one per 1,024 characters of each chapter), so they match on every device and at every font size. If the book has real print page numbers (`page-list`), the user can switch to those.
5. **Table of contents** from `nav.xhtml` (EPUB 3) or `toc.ncx` (EPUB 2), as a tree in the sidebar. Bookmarks and annotations (DOC-09) are in the sidebar too.
6. **Footnotes:** a footnote link (`epub:type="noteref"`) opens the footnote in a popover instead of jumping.
7. **Search** across the whole book, with results grouped by chapter.
8. Images: double tap opens an image full screen with zoom.
9. Fixed-layout ePubs (`rendition:layout pre-paginated`, such as comics and children's books) are shown as pages like a PDF, and you can write on them with the pen (same as DOC-02).

**Settings:** per book, with a default for all books.
- View: paginated (paginated, scroll).
- Font size: 100%. Font: Publisher. Theme: follows the app theme (light or dark).
- Two columns in landscape: on.
- Volume buttons turn pages (Android only): off.
- Status line (page, time, battery): on.

**Edge cases:**
- ePub with DRM (Adobe ADEPT, Apple FairPlay, Readium LCP): not opened. Message: "This book is DRM-protected. Inkstead can't open it."
- Invalid XHTML: the core uses a forgiving HTML parser (`html5ever`) and opens the book as well as it can.
- JavaScript in the book is off by default. Remote resources (images or fonts from the web) are not loaded.
- Large book (500 MB with images): files are read straight from the zip, never extracted.
- Right to left: a book with `page-progression-direction="rtl"` or Arabic as its language pages right to left (swipe and tap zones mirror). Vertical scripts (Japanese) are shown as the publisher laid them out, with no extra settings in 1.0.
- Offline: always works.
- Accessibility: the web view exposes the text to screen readers; the system's read-aloud works.

**Data:**
- The `.epub` file stays unchanged.
- Reading position and progress in the annotation CRDT (`Y.Map reader`) and in `Book.epub.md` (DOC-07).
- Typography settings per book in `.inkstead/state/<doc-id>.json`; the all-books default syncs as a setting (SYN).
- Reading speed (words per minute, for "x min left") is local only, in `.inkstead/state/`.
- Book text goes into the search index (ORG, SQLite FTS5).

**Platform notes**
- iPad: Readium Swift Toolkit (`EPUBNavigatorViewController` on `WKWebView`, readium-css for themes and fonts); resources served by a custom `WKURLSchemeHandler` that reads from the zip.
- Android: Readium Kotlin Toolkit (`EpubNavigatorFragment`, embedded in Compose via `AndroidFragment`); resources via `shouldInterceptRequest`.
- HarmonyOS: custom navigator on the ArkWeb `Web` component with readium-css and the same pagination through CSS columns; resources via `onInterceptRequest` from the core. Locators follow the Readium model so positions match on all three platforms.

**Done when:**
- A 5 MB ePub opens at the last reading position within 1.5 seconds.
- Page turn ≤ 100 ms, even in a 2,000-page book.
- The reading position from the iPad lands on the same sentence on Android and HarmonyOS within 2 seconds (test set of 20 ePubs, ePub 2 and 3, Arabic included).
- Page numbers ("page x of y") match on all three platforms at every font size.
- A test set of 20 ePubs (novels, textbooks, fixed layout, Arabic) shows no broken layout (manual check).

---

### DOC-09 Highlights and notes in ePub

**Goal:** highlight text and add notes in an ePub, by keyboard or pen, and have them sit in the same place on every device and at every font size. From Niman (ePub highlighting and annotation) and StarNote.
**Milestone:** M3

**Behavior**
1. Long press selects a word; handles extend the selection. Menu: Highlight (5 colors), Underline, Note, Copy, Look up, Clip to note (DOC-10, text only), Make flashcard (LRN).
2. Swiping the pen over text in highlight mode creates a text highlight (same as DOC-03, step 2).
3. A note can be typed or handwritten in a small ink area (popover). An ink note becomes its own `.inkj` file.
4. Highlights are drawn as decorations over the text and move with it when font size or theme changes.
5. All highlights are listed in the sidebar (Annotations tab) and in `Book.epub.md` (DOC-07), by chapter.
6. Freehand drawing over reflowable text isn't possible, since the layout changes. It is possible on fixed-layout ePubs (DOC-08, step 9).

**Settings:**
- Highlight colors: same as for PDF (DOC-03).
- Show note icon in margin: on.

**Edge cases:**
- Selection across two chapters (two XHTML files): split into two highlights with a shared group ID.
- New version of the same book (different hash): the core relocates each highlight through the quote anchor. Anything not found goes under `## Not found` in `Book.epub.md`.
- Two devices highlight at the same time: both highlights are kept.
- Right to left: selection handles and the menu follow text direction; Arabic text is stored in logical order.

**Data:** in the annotation CRDT (`Y.Map annotations`) and in `Book.epub.md`. Fields per highlight: `id`, `kind`, `color`, `chapter` (href in the spine), `cfi` (EPUB CFI range, e.g. `epubcfi(/6/14!/4/2/1:0,/1:120)`), `locator` (Readium Locator as JSON, with `progression` and `position`), `text`, `before`, `after` (quote anchor, like the W3C Web Annotation `TextQuoteSelector`), `note` (Y.Text) or `ink_note` (path to `Book.epub.ink/n-<id>.inkj`), `created`, `modified`.

**Platform notes**
- iPad: highlights via the Readium navigator's Decoration API; ink notes with the Metal ink renderer in a popover.
- Android: highlights via the Readium Kotlin navigator's Decoration API; ink notes with androidx.ink in a `Popup`.
- HarmonyOS: highlights via our own JavaScript in ArkWeb (same logic as Readium decorations, shared script); ink notes in an `XComponent` inside a `Popup`.

**Done when:**
- A highlight made on iPad covers the same words on Android and HarmonyOS at every font size and font (test set of 20 ePubs; 100% match).
- Creating a highlight takes ≤ 2 taps after selecting.
- After changing font size from 100% to 200%, every highlight still covers the right words.

---

### DOC-10 Excerpt Pen

**Goal:** circle a piece of a PDF (text, figure, formula) and drop it into a note with a link back to the source. From StarNote (Excerpt Pen).
**Milestone:** M3

**Behavior**
1. The user picks the Excerpt Pen in the PDF toolbar (scissors icon).
2. They drag a rectangle or draw a freehand loop around the area. The selection lights up with a dashed border.
3. A menu appears:
   - **Drag to note:** in split screen (PDF on one side, note or notebook on the other) the user drags the excerpt to where they want it.
   - **Copy:** to the clipboard as image plus text plus source link.
   - **Send to...:** pick a note or notebook; the excerpt goes at the end.
   - **Send to collection note:** goes to `Excerpts - Chapter3.md` (created if needed).
4. The excerpt contains:
   - An image of the area, with or without your own ink (setting).
   - The text in the area, if the PDF has a text layer or OCR.
   - The source: file, SHA-256, page and rectangle in PDF points.
5. **In a notebook** (PAG): an image object with vector content (a one-page cropped PDF with its `CropBox` set to the area), sharp at any zoom. A small "p. 12" source label sits under the object.
6. **In a markdown note:**

   ```markdown
   ![[_excerpts/Chapter3-p12-k9x2p1.png]]
   > The cell is the smallest unit of life.
   > Source: [[Chapter3.pdf#page=12|Chapter3, p. 12]]
   ```

   The PNG is 300 dpi (max 2,400 pixels on the long side). The text goes below as a quote (configurable).
7. Tapping the source label or link opens the PDF at that page and highlights the area for 1 second.
8. The excerpt is also listed in `File.pdf.md` under `## Excerpts`, linking to the note it went into, so the PDF shows where its pieces were used.
9. In ePub the Excerpt Pen only works with text and images (no freehand loop): the excerpt is the quote with a link to the book and the CFI anchor.

**Settings:**
- Include your own ink in the excerpt: on.
- Add text as a quote in markdown: on.
- Excerpt folder: `_excerpts/` next to the note. In an Obsidian vault: the attachment folder from `.obsidian/app.json`.

**Edge cases:**
- Area with no text (figure only): just the image and the source link.
- Area spanning two pages (continuous view): refused with "Pick an area on a single page".
- PDF with copy restrictions: the Excerpt Pen still makes images for personal use but copies no text (see Q-DOC-6).
- Source PDF deleted: the excerpt stays (image and text were copied); the source label turns gray with "Source not found".
- Sync: the excerpt file syncs as an attachment; the source link works on every device that has the PDF.
- Right to left: in Arabic, split screen puts the PDF on the right and the note on the left; dragging works both ways.

**Data:**
- Markdown: PNG in `_excerpts/<pdfname>-p<page>-<id>.png`, plus the text in the note.
- Notebook: cropped PDF in `<book>.ink/assets/<id>.pdf` and an object on the ink page with `source: { file, sha256, page, rect }`.
- The list of excerpts in the PDF's annotation CRDT (`Y.Map excerpts`) and in `File.pdf.md`.

**Platform notes**
- iPad: split screen with two scenes or a custom two-pane view; drag via `UIDragInteraction` with an `NSItemProvider` (PNG, text and a custom type `app.inkstead.excerpt` carrying the source); image rendered by the core.
- Android: drag via Compose `dragAndDropSource` with `ClipData` (image URI via `FileProvider`, text, and the source as an extra); also works between two Inkstead windows (multi-window).
- HarmonyOS: drag via `onDragStart` with `unifiedDataChannel` (`UnifiedData` holding image, text and a custom data type for the source).

**Done when:**
- From picking the Excerpt Pen to the excerpt sitting in a note: ≤ 3 actions (pick pen, draw area, drag).
- Tapping the source label opens the PDF at the right page with the area visible within 500 ms.
- The vector excerpt in a notebook is sharp at 400% zoom; the markdown PNG is 300 dpi.
- An excerpt made on iPad works on Android and HarmonyOS, with a working source link.

---

### DOC-11 Importing Office files as PDF

**Goal:** import a Word, Excel or PowerPoint file (or OpenDocument) and write on it as a PDF. From Noteful (PDF and Office import) and StarNote (Word import).
**Milestone:** M3

**Behavior**
1. The user imports a `.docx`, `.xlsx`, `.pptx`, `.odt`, `.ods`, `.odp`, `.rtf` or `.txt` (same sources as DOC-01).
2. Inkstead converts it to PDF, in this order of preference:
   1. **Native conversion** where the platform does it well (iPad: OOXML and iWork files).
   2. **Conversion in the core:** the core translates the file to HTML (text, headings, lists, tables, images; one page per slide), and the system web view prints it to PDF on A4 or Letter. The result reads well but isn't pixel-identical to Word.
   3. **Your own server (optional):** people who self-host an inkstead-sync server can enable a LibreOffice conversion service there (Gotenberg in Docker, for example). The file then travels encrypted to their own server for conversion. Never to our hosted Inkstead Sync, which is end-to-end encrypted and must not see content.
3. Before converting, the app shows which method it will use and, for method 2, warns "Layout may differ from the original".
4. The result is `Report.pdf` in the same folder. The original is kept (setting) and recorded in `Report.pdf.md` as `source-original: "[[Report.docx]]"`.
5. From then on it behaves like any PDF (DOC-02 to DOC-06).

**Settings:**
- Keep original next to the PDF: on.
- Paper size for conversion: follows the locale (A4 in the Netherlands and the Arab world, Letter in the US).
- Conversion service on own server: off (only visible with a self-hosted server).

**Edge cases:**
- Legacy binary formats (`.doc`, `.xls`, `.ppt`): only through native conversion (iPad) or your own server; otherwise "Save this file as .docx or PDF first".
- Encrypted Office file: the app asks for the password with native conversion; method 2 can't open it.
- Conversion fails: the original stays in the library with "Try again" and "Open in another app".
- Very large spreadsheet (over 10,000 rows): only the first sheet, with a notice; or all sheets through your own server.
- Missing fonts are replaced with metric-compatible ones (Liberation fonts, Carlito for Calibri, Caladea for Cambria).
- Arabic documents: text direction is taken from the document (`w:bidi` in docx); the bundled Arabic font is used if the original font is missing.
- Offline: methods 1 and 2 work offline; method 3 doesn't.

**Data:** the PDF and the original in the library folder; `source-original` and `conversion-method` in the frontmatter of `Report.pdf.md`. Both files sync as blobs (SYN).

**Platform notes**
- iPad: native conversion loads the file in a hidden `WKWebView` (which renders OOXML and iWork) and calls `WKWebView.createPDF(configuration:)`, paginated with `UIPrintPageRenderer`; method 2 for ODF.
- Android: no native Office rendering; method 2 with `WebView`, printing to a file through `PrintDocumentAdapter` (`onLayout`/`onWrite` to a `ParcelFileDescriptor`) so text stays vector.
- HarmonyOS: method 2 with ArkWeb, printing to PDF through the `WebviewController` PDF function (or the print API where that's missing).

**Done when:**
- A test set of 30 Office files (Dutch, English, Arabic; text, tables, images, slides) converts without errors on all three platforms, with all text present and selectable.
- A 20-page Word file becomes a PDF within 10 seconds on a reference tablet.
- No file goes to any server without an explicit user choice (checked with a network monitor).

---

### DOC-12 Saving web pages as PDF

**Goal:** send a web page from the browser to Inkstead and keep it as a PDF to read and annotate, optionally as markdown too. From Noteful (web pages as PDF) and Niman (saving web pages).
**Milestone:** M3

**Behavior**
1. The user shares a URL from the browser to Inkstead, or pastes one into "Import → Web page".
2. Inkstead loads the page in a hidden web view and shows a preview with two choices:
   - **Reader view:** just the main text, images and title, without menus or ads (using Mozilla's Readability.js, bundled).
   - **Full page:** as the site shows it, laid out for print.
3. Options: paper size (A4, Letter, or one long page), margins, and "Also save as markdown".
4. Inkstead makes the PDF with the web view's print function (vector, selectable text) and saves it as `<page title>.pdf` in the "Web" folder (configurable).
5. `Page title.pdf.md` gets `source-url`, `saved` (date and time) and, when available, `author` and `published` in its frontmatter.
6. With "Also save as markdown" the core also creates `Page title.md` from the reader view (HTML to markdown in the core), with images in the attachments folder.

**Settings:**
- Default choice: reader view.
- Folder: `Web/`.
- Also save as markdown: off.
- Using the browser's cookies and logins isn't possible; the hidden web view has its own empty session (privacy).

**Edge cases:**
- Page behind a login or paywall: the hidden web view can't see it. Inkstead says "This page asks you to sign in" and offers to open it visibly so the user can sign in inside Inkstead's web view (cookies stay in that web view only and can be cleared in settings).
- Reader view finds no main text: falls back to full page, with a notice.
- Very long page (over 200 PDF pages): a notice with the option to continue.
- Page that keeps loading (infinite scroll): the PDF captures whatever loaded within 15 seconds.
- Offline: not possible. The URL is queued and processed once there's a connection (with a notice).
- Right to left: Arabic pages keep their direction; reader view sets `dir="rtl"`.

**Data:** the PDF (and optional markdown) in the library folder; metadata in `Page title.pdf.md`. The offline URL queue is in `.inkstead/state/web-queue.json` and doesn't sync.

**Platform notes**
- iPad: Share Extension; hidden `WKWebView` with a non-persistent `WKWebsiteDataStore`; PDF via `UIPrintPageRenderer` with `viewPrintFormatter()` (paginated) or `createPDF` (one long page).
- Android: share target via `ACTION_SEND` with `text/plain`; hidden `WebView` with its own profile; PDF via `createPrintDocumentAdapter`, written to a file without a print dialog.
- HarmonyOS: share target via a `want` filter; hidden ArkWeb `Web` in incognito mode; PDF via the `WebviewController` PDF function.

**Done when:**
- A news article is saved as a reader-view PDF with selectable text within 5 seconds of sharing.
- In a test set of 30 web pages (news, Wikipedia, blogs, Arabic sites), reader view produces a readable PDF without menus for at least 27.
- `source-url` and `saved` are in the frontmatter.

---

### DOC-13 OCR on scanned PDFs

**Goal:** make scanned PDFs searchable and selectable with on-device text recognition. From Niman (PDF OCR), StarNote (OCR in 11 languages), Goodnotes and OneNote.
**Milestone:** M5 (the OCR engine itself is in AUD). **Android: deferred** until the core's OCR engine exists: the one Android build carries no ML Kit (PLT-03, 11 December 2026), so the "Recognize text?" bar and Recognize stay hidden there.

**Behavior**
1. On open or import the core checks each page: fewer than 20 characters of text plus an image covering more than 80% of the page means "scanned".
2. If at least half the pages are scanned, the app shows a bar: "This looks like a scan. Recognize text?" with "Recognize" and "Not now".
3. Recognition runs in the background page by page with the local OCR engine from AUD. Language follows the setting (Dutch, English, Arabic, or automatic).
4. Per page the engine returns words with a rectangle (in PDF points, same coordinates as DOC-02) and a confidence score.
5. After that everything works as if the PDF had text: selecting and highlighting (DOC-03), search in the document (DOC-04), library search (ORG), excerpts with text (DOC-10).
6. On export (DOC-06) the user can pick "Add searchable text": the core writes the recognized text as an invisible text layer (render mode 3) over the scan with `pdfium-render`, so the PDF is searchable in other apps too.
7. Low-confidence words (under 60%) get a dotted underline when selected, so the user knows they may be wrong.

**Settings:**
- Recognize scanned PDFs automatically: ask (automatic, ask, never).
- Only recognize while charging: off.
- OCR languages: the app language plus English.

**Edge cases:**
- Very large scan (1,000 pages): progress in the status bar, and recognized pages are usable right away. If the app closes, recognition resumes from the last page next time.
- Battery under 20% and not charging: recognition pauses, with a notice.
- Mixed document (some text, some scans): only scanned pages are recognized.
- Skewed or rotated scan: the engine corrects the angle and maps the rectangles back to the original page.
- Arabic scans: words are stored in logical order; selection runs right to left.
- Handwriting in a scan falls under handwriting recognition (AUD); quality may be lower.
- Two devices recognizing the same document at once: the first result to arrive through sync wins and the other device stops.

**Data:**
- The original stays unchanged.
- OCR output in `.inkstead/derived/ocr/<sha256>.json.zst` (words, rectangles, confidence, engine and version, per page). It can always be regenerated but still syncs as a blob (SYN) so other devices don't have to recognize again.
- Recognized text goes into the search index (ORG, SQLite FTS5).

**Platform notes**
- iPad: Vision (`VNRecognizeTextRequest`, accurate mode) through the AUD adapter; pages rendered at 300 dpi via PDFKit.
- Android: the local OCR engine from AUD (deferred until it exists; no ML Kit, PLT-03); pages rendered at 300 dpi via pdfium.
- HarmonyOS: Core Vision Kit (`textRecognition`) or the AUD engine; pages rendered via PDF Kit to `PixelMap`.

**Done when:**
- A 100-page scanned PDF (300 dpi, Dutch text) is recognized within 2 minutes on a reference tablet (at least 1 page per 1.2 seconds).
- Character error rate on the clean test scans is within the AUD target (proposed: ≤ 3% for Latin script, ≤ 8% for Arabic).
- After recognition, document and library search find words from the scan.
- An exported searchable PDF is searchable in Adobe Acrobat Reader and Apple Preview.

---

### DOC-14 Large PDFs (1,000+ pages)

**Goal:** open, page through, search and annotate textbooks, legal codes and manuals with thousands of pages without waiting or stutter. From Notability (studying with large PDFs, faster search in large PDFs) and Goodnotes.
**Milestone:** M3

**Behavior**
1. **Opening:** only the cross-reference table (xref) and the first visible pages are read. Page sizes are determined in a quick first pass so the scrollbar is accurate.
2. **Tiles:** pages are drawn in 512 x 512 pixel tiles, first a fast low-resolution pass, then sharp. When zooming, only visible tiles are redrawn at higher resolution.
3. **Memory:** an LRU cache of rendered tiles with a fixed cap (configurable, default 25% of available RAM, max 512 MB). Pages far off screen are released.
4. **Thumbnails:** generated on demand (only those visible in the grid) and stored on disk as WebP.
5. **Annotations:** only ink files and highlights for visible pages are loaded. The index knows which pages have annotations, so the sidebar can show them without loading.
6. **Text and index:** text from all pages is extracted in the background for search (DOC-04) and the library index (ORG), 50 pages at a time, at low priority.
7. **Jumping:** going to page 1,500 shows low resolution first, then sharp.
8. **Fast paging:** the scrubber shows the page number and the chapter name from the outline.

**Settings:**
- Max memory for the page cache: automatic (25% of RAM, max 512 MB).
- Extract text in the background only while charging: off.
- Pre-generate thumbnails for the whole document: off.

**Edge cases:**
- 1 GB PDF: opens. On Android with a SAF source without a file descriptor, it's copied to the app cache first, with progress.
- Linearized PDF ("fast web view"): the core uses the linearization hints to show the first page even faster.
- A page that takes very long to render (complex vector map): after 2 seconds a "Rendering page..." notice; scrolling on cancels the render.
- Low memory (system warning): the cache is halved immediately; no crash.
- Syncing a large file: chunked and resumable; other devices can opt for "download on demand only" (SYN).

**Data:** no extra files next to the original. Thumbnail cache in `<app-data>/libraries/<id>/thumbs/<sha256>/p0001.webp` (not synced). Table `pdf_pages(doc_id, page, has_ink, has_highlight, text_indexed)` in `index.sqlite` (app-private storage, ORG-08).

**Platform notes**
- iPad: `PDFView` with `CATiledLayer` (PDFKit's default) and `displaysPageBreaks`; thumbnails via `PDFThumbnailView` or a custom grid. Text extraction runs in the core via pdfium, separate from PDFKit, to keep the main thread free.
- Android: custom page view with pdfium tiles (through the core) on a background pool; `PdfRenderer` only as a fallback if pdfium fails to load. Tiles are `Bitmap`s reused via `inBitmap`.
- HarmonyOS: PDF Kit `PdfView` for display; tiles and extraction move to the core if PDF Kit turns out too slow (to be decided in M3).

**Done when:**
- A 2,000-page, 300 MB PDF shows its first page within 1.5 seconds on all three reference tablets.
- Jumping to page 1,500: low resolution within 300 ms, sharp within 800 ms.
- Scrolling holds 60 fps (120 fps on iPad with ProMotion) with no frame over 50 ms.
- Memory stays under 600 MB during 5 minutes of fast scrolling and zooming.
- Searching that document after text extraction: first hit within 500 ms, all hits within 3 seconds.

---

### DOC-15 Filling in PDF forms

**Goal:** fill in worksheets, applications and other PDF forms by typing into their fields, then share the filled PDF. Students and office users get these every week. From Goodnotes and Notability (form filling).
**Milestone:** M3

**Behavior**
1. On opening, the core reads the AcroForm field tree with pdfium. If the PDF has fillable fields, a bar says "This PDF has a form" with a **Highlight fields** toggle.
2. Tapping a text field puts the cursor in it and opens the keyboard (or system handwriting input such as Scribble). Multi-line, maximum length and comb fields are respected. Font size and alignment come from the field (`/DA`, `/Q`); auto size shrinks text to fit.
3. Tapping a checkbox toggles it. Tapping a radio button selects it and clears the others in its group.
4. **Next** and **Previous** move through the fields in the PDF's tab order.
5. Values are stored next to the file; the original stays unchanged (rule 1). Export (DOC-06) writes them into the new PDF: with annotation layers the fields stay fillable with `/V` set and new appearance streams; flattened bakes the values into the page.
6. Not supported in 1.0: form JavaScript (calculations, validation and format actions are ignored), digital signature fields (shown, not signable), choice fields (lists and combo boxes, shown with their current value) and XFA-only forms (shown with a notice).

**Settings:**
- Highlight fillable fields: on.

**Edge cases:**
- Writing over a field with the pen is normal ink (DOC-02) and doesn't change the field.
- Fields that share a name share a value (AcroForm rule), so filling one fills all.
- The PDF already contains values: they are shown and can be changed; Inkstead's values win on export.
- A permission that forbids filling forms: filling in Inkstead still works because the original doesn't change; export with values is refused, as in DOC-06.
- Arabic text: a field without set alignment aligns to the text direction. On export the core shapes the text with `rustybuzz` and embeds Noto Naskh Arabic when the field's font lacks the glyphs.
- The PDF is replaced by a new version (different SHA-256): values are kept by field name, with a notice listing fields that no longer exist.

**Data:** values live in the annotation CRDT (DOC-07) as `Y.Map form`, keyed by fully qualified field name: text as a string, checkbox as `true` or `false`, radio as the export value of the chosen button. The core also writes them to `File.pdf.ink/form.json` (`inkstead-format`, `source-sha256`, `fields`) so they stay readable outside Inkstead. Syncs with the other annotations (SYN).

**Platform notes**
- iPad: the field list comes from the core; the app places native SwiftUI controls over the field rectangles, converted with `PDFView.convert(_:from:)`. PDFKit's own widget editing is turned off so values have one source.
- Android: Compose `BasicTextField`, `Checkbox` and `RadioButton` over the pdfium tile view.
- HarmonyOS: ArkUI `TextInput`, `Checkbox` and `Radio` over the PDF Kit `PdfView`.

**Done when:**
- In a test set of 20 AcroForm PDFs (school worksheets, tax and application forms in Dutch, English and Arabic), every text field, checkbox and radio button can be filled on all three platforms.
- An exported filled PDF shows the same values in Adobe Acrobat Reader, Apple Preview, Chrome's PDF viewer and pdf.js, and `qpdf --check` reports no errors.
- Values filled on one tablet appear in the same fields on the other two after sync.
- The original PDF's SHA-256 is unchanged after filling.

---

### DOC-16 Web page as a note

**Goal:** keep an article as clean, searchable text instead of a PDF snapshot, and use it as a source for notes and note views (AUD-23).
**Milestone:** M12

**Behavior**
1. Sharing a link to Inkstead, pasting a link in the library, or "Add a web page" in a note's sources offers two choices: "Save as note" (this feature) and "Save as PDF" (DOC-12).
2. "Save as note" fetches the page once and keeps its readable part (title, author, date, text, headings, lists, tables, pictures) as a Markdown note. Menus, ads and comments are left out.
3. The note starts with the page's title and a properties block with its address, site and date saved. Pictures go into `_media/`.
4. The note can be highlighted and written in like any Markdown note (MD-01, MD-18). "Refresh from the web" fetches it again and shows what changed (ORG-12) before replacing.

**Settings:** download pictures: **on**. Synced.

**Edge cases:**
- Pages behind a login or a paywall: only what an anonymous visitor sees is saved; the app says so.
- Pages that are mostly script: if no readable part is found, the app offers "Save as PDF" instead.
- No network: the link is kept and saved when the device is online again.
- Arabic pages keep their direction (`dir` from the page).

**Data:** a normal `.md` note with properties `source: <url>`, `site`, `saved: <date>`. Nothing about the page is stored elsewhere.

**Platform notes**
- All three: fetching and the readable part are in the core (a Rust readability parser), so every platform saves the same note. The apps only hand over the link (share sheet, Share target, `want` on HarmonyOS).

**Done when:**
- 45 of the 50 pages in the web test set give a note a reader would accept (title, text, pictures in order).

---

## Decisions

**Q-DOC-1 Where do pen strokes on a PDF go?**
Ink can't be stored as readable markdown. Options: a `File.pdf.ink/` folder (like notebooks), embedded data in the `.pdf.md`, or `.inkstead/`.
Decision: a `File.pdf.ink/` folder with one `.inkj` and one `.svg` per page, in the same format as notebooks. The `.pdf.md` embeds the SVGs so the ink is visible in Obsidian too. `ARCHITECTURE.md` then needs this folder added to its overview.

**Q-DOC-2 One PDF engine everywhere (pdfium) or native per platform?**
PDFKit and HarmonyOS PDF Kit are fast and well integrated but differ in text extraction and export. pdfium behaves the same everywhere but adds about 5 to 7 MB to the app and has to be built ourselves for HarmonyOS (musl).
Decision: native display and selection on iPad (PDFKit) and HarmonyOS (PDF Kit), pdfium on Android. Export, text extraction for the index and OCR text layers always in the core with pdfium, for identical results. In M3, first check whether pdfium builds for HarmonyOS; if not, export on HarmonyOS goes through PDF Kit, validated against the same test set.

**Q-DOC-3 Readium for ePub, or our own reader?**
Readium is mature on iPad and Android (pagination, locators, decorations, accessibility) but doesn't exist for HarmonyOS.
Decision: Readium Swift and Kotlin Toolkits on iPad and Android. On HarmonyOS, a custom navigator on ArkWeb that reuses readium-css and Readium's JavaScript (BSD-3 license). A shared test set of 20 ePubs checks that positions and page numbers match.

**Q-DOC-4 How do we convert Office files on Android and HarmonyOS?**
There's no system Office support there. LibreOffice on the device is heavy (over 100 MB) and doesn't exist for HarmonyOS. A cloud service conflicts with privacy.
Decision: the three-tier approach from DOC-11: native where possible (iPad), conversion through HTML in the core by default, and an optional LibreOffice service (Gotenberg) on the user's self-hosted server. Never through our hosted Inkstead Sync.

**Q-DOC-5 Compatibility with the link format of the Obsidian PDF++ plugin?**
PDF++ uses links like `[[File.pdf#page=12&selection=4,0,4,11&color=yellow]]`. The selection is based on pdf.js's text layer and doesn't match PDFKit or pdfium.
Decision: in 1.0, write only `#page=N` (which Obsidian understands without plugins) and follow PDF++ links at page level when reading. After 1.0, look into whether the selection can be converted reliably.

**Q-DOC-6 Do we respect a PDF's copy restrictions?**
A PDF can forbid copying text. The Excerpt Pen and text selection could bypass that.
Decision: yes, for text: with a copy restriction, no text is copied, neither into excerpts nor to the clipboard. Image excerpts for personal notes stay allowed, since that's equivalent to a screenshot.

**Q-DOC-7 Fill in PDF forms in 1.0?**
Students and freelancers fill in forms often. AcroForm is doable with PDFKit and pdfium; XFA is not.
Decision: fill in AcroForm text fields, checkboxes and radio buttons in 1.0 (DOC-15, M3). No form scripts and no digital signatures; XFA-only forms are displayed. Students and office users get worksheets and forms as PDFs every week.

**Q-DOC-8 Should the reading position be in the markdown file?**
`position` and `progress` in frontmatter are handy in Obsidian (for a reading list in Bases, say), but every change touches the file.
Decision: yes, but only on document close and at most every 5 minutes (DOC-07). The live position goes through the CRDT. A reading list using `progress` in a database view (MD-19) then works without churning the file.

**Q-DOC-9 Web pages as Markdown or as PDF?**
Decision: both (DOC-16 and DOC-12). Markdown is searchable, light and can feed note views; PDF keeps the page's look. The share sheet asks, and remembers the last choice.
