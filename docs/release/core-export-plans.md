# Core plans: notebook export options (flows 2 and 13, owner-kept rows)

Apple's flow 13 work (#981) and the editor's export (flow 2) need options the core's notebook export doesn't have.
This is the plan for the core part: the API in `inkstead-core` and the surface the apps call (UniFFI for Apple
and Android, the napi twin for HarmonyOS). Nothing here is built yet. The `.zip` password is already in this
branch: `export_encrypted` and `decrypt_export` (see the PR).

Today: `PdfOptions { pages, layers, tape }` (`core/crates/inkstead-core/src/pdf/notebook.rs:35`), passed through
`InkNotebook.export_pdf(dest, page_ids, layer_ids, tape)` (`inkstead-ffi/src/planner.rs:239`, the same in
`inkstead-ohos/src/planner.rs:258`). Images come from `page_pngs` (`exchange/export.rs`) for every page with
visible layers only.

## 1. PdfOptions grows, behind one options record

```rust
pub struct PdfOptions {
    pub pages: Vec<PageId>,          // as today
    pub layers: Vec<LayerId>,        // as today
    pub tape: bool,                  // as today
    /// Draw the page template (lines, grid, dots, a PDF page under the ink). Off: ink on white.
    pub template: bool,              // default true
    /// The notebook's outline (its headings and bookmarked pages) as PDF bookmarks.
    pub bookmarks: bool,             // default true
    /// Link objects and link cards as PDF link annotations: web and mail addresses, and links to
    /// a page of this export. Never another note, notebook, file or scheme.
    pub links: bool,                 // default false, as before there was a choice
    /// An invisible text layer from the handwriting index, so the PDF can be searched and copied
    /// from: only the words that can be seen in this export.
    pub recognized_text: bool,       // default false
}
```

- **Bookmarks:** an `/Outlines` tree from `Notebook::outline()` (the headings the outline view shows), one entry
  per page reference. Pages left out by `pages` drop their entries.
- **Links:** `/Annots` with `/Link` per link object or link card. Only `http`, `https` and `mailto` addresses (in
  any case, without spaces, control characters or invisible ones) are written as addresses. A link to a page goes to
  that page (`/Dest`) when it is in the export. Every other link is left out, also an `inkstead://` one: it would
  carry the name or path of a note. A link box without a title shows its address only when it is one of the above.
- **Recognized text:** per page, the words from the recognition index (`recognize`, the same data search uses)
  drawn in text render mode 3 (invisible) with a standard font, scaled to each word's box. A page has
  it only when **all** the ink that was read can be seen in this export (`pdf/shown.rs`): which strokes make up which
  word is an estimate, so one hidden stroke anywhere means none for that page. The result must be up to date with the
  page's ink. Every stroke must be in the export, on the page and in a color that shows on what is under it, and tape,
  filled shapes, objects or much other ink must not cover it. Pages never recognized
  have none; `recognized_text_coverage(pages) -> (recognized, total)` lets the app say so before the export.
- **Template:** a flag on the page renderer that skips the paper layer.

**FFI:** one record instead of more positional parameters, so later options don't break the call again:

```rust
#[derive(uniffi::Record)]
pub struct PdfExportOptions {
    pub page_ids: Vec<String>, pub layer_ids: Vec<String>, pub tape: bool,
    pub template: bool, pub bookmarks: bool, pub links: bool, pub recognized_text: bool,
}
impl InkNotebook {
    pub fn export_pdf_with(&self, dest: String, options: PdfExportOptions) -> Result<(), InksteadError>;
}
```

`export_pdf(dest, page_ids, layer_ids, tape)` stays (template and bookmarks on, no links or text), so the apps move
over one at a time. HarmonyOS gets `exportPdfWith(dest, options)` with a `#[napi(object)]` of the same fields.

## 2. The same choices for images

`export_pngs(dest_dir, options: ImageExportOptions { page_ids, layer_ids, tape, template, dpi }) -> Vec<String>`
on the notebook: only the chosen pages are rendered (today the whole notebook is), with hidden layers when chosen.

## 3. A size estimate

`estimate_export_size(format, options) -> u64` on the notebook: the PDF written to memory (`Vec<u8>`, no file), or
for images the PNG bytes of the first chosen page times the page count. A large notebook takes a moment, so the
apps call it off the main thread and show "About 12 MB" beside Make; the estimate is redone when an option changes,
cancelled by a newer one (a generation counter in the app).

## 4. A notebook as one file (.inkstead)

A per-notebook archive another Inkstead opens as the same notebook:

```rust
pub struct NotebookArchiveOptions {
    pub recordings: bool,      // the notebook's audio and their transcripts
    pub named_history: bool,   // the versions with a name (not every edit)
}
impl Library {
    pub fn export_notebook_archive(&self, path: &str, dest_dir: &Path, options: &NotebookArchiveOptions)
        -> Result<PathBuf>; // "Name.inkstead"
}
```

- It is a zip with the export marker (`inkstead-export`, `kind: "notebook"`) and the `Name.ink/` folder as it is on
  disk: book.json, the `.inkj` pages and their `.svg`, assets.
- `recordings` adds the notebook's recordings folder; without it, the pages' audio marks are kept but point at
  nothing.
- `named_history` adds, from the CRDT log, the documents of the notebook trimmed to the named versions. This is
  the same trim the history view uses to keep named versions (`history/mod.rs`, "the oldest unnamed versions go
  first"), so the import can show them.
- An `encrypt: Option<String>` passphrase writes `.inkstead.age`, with the same streamed age writer as
  `export_encrypted`.
- Import: `import_archive` already reads export markers. It learns `kind: "notebook"` and opens the notebook
  under its own id; if that id is taken, it gets a new one.
- **FFI:** `export_notebook_archive(path, dest_dir, recordings, named_history, passphrase: Option<String>)`, and
  `exportNotebookArchive` on HarmonyOS.

## Order and size

1 (bookmarks and links, then template, then recognized text) is M. 2 is S once 1 is in. 3 is S. 4 is L.
Recognized text and the archive's named history are the two parts with real core work. The others are writer
flags.

Tests per part:
- a PDF with an `/Outlines` entry per heading
- a `/Link` to a page in the export, and one left out
- the invisible words found by a text extraction (the core's own PDF reader)
- no template drawn
- PNGs only for the chosen pages
- an estimate within a few percent of the written file
- an archive that imports as the same notebook, with and without recordings and named history

## 5. A PDF document's export (flow 4), the same API family as plan 1

**Status:** written in `Document::export_pdf_with` (`document/mod.rs`, `pdf/export.rs`), not compiled yet. What differs
from the plan below:

- **Pages:** every page in its own place keeps the PDF itself, with its outline and its form. Some of the pages, or
  another order, make a new PDF without them, so no page that was left out stays in the file.
- **Inserted pages:** `export_pdf(dest, flatten)` has always left them out, and still does. The new call puts each one
  behind the PDF page it was inserted after, drawn by the notebook's PDF writer. They keep their own ink when the
  ink on the PDF's pages is left out.
- **Fit:** the page is scaled in place (`FPDFPage_TransFormWithClip`), not drawn as a form XObject, so its own
  annotations stay. PDFium moves the rectangle of another app's annotation, but not its quad points or ink lines.
- **LeaveOut:** ink that is only in the margin is dropped. Ink that crosses the edge stays whole in the file, and the
  page's edge cuts it off.
- **Searchable text:** the core writes the words itself, with the bundled font so Arabic works too. PDFium draws them
  over the page as a form XObject.
- **HarmonyOS:** `exportPdfWith` throws, as `exportPdf` does. Its core has no PDFium.

Apple's flow 4 (#986) builds Pages and File name in the app. Include, Extra margins and Add searchable text change
what the core draws, and `InkDocument.export_pdf(dest, flatten)` (`document/mod.rs:1331`) takes no options. This
is plan 1 for documents: one options record beside the notebook's.

```rust
pub enum MarginExport { Keep, Fit, LeaveOut }
pub struct DocumentExportOptions {
    pub pages: Vec<u32>,          // 0-based, in order; empty for all (the app works out the chapter, With notes, Range…)
    pub highlights: bool,         // highlights, underlines, strike-throughs and their notes; default true
    pub ink: bool,                // the strokes written on the pages; default true
    pub inserted_pages: bool,     // pages added in Inkstead; default true
    pub notes_appendix: bool,     // the notes again at the end, each with its page and highlighted text; default false
    pub margins: MarginExport,    // Keep (as today: the page grows), Fit (page and margin scaled to the page's size),
                                  // LeaveOut (the margin and the ink in it dropped); default Keep
    pub searchable_text: bool,    // scanned pages get the recognized words as invisible text; default false
    pub flatten: bool,            // as today
}
impl Document { pub fn export_pdf_with(&self, dest: &Path, options: &DocumentExportOptions) -> Result<()>; }
```

- **Include:** `export_request` builds the `ExportPage` list from the document's ink and marks today. The flags filter
  marks, strokes and the inserted pages (`page_of_ink_id`) before it is written. `pages` picks and orders the pages
  through PDFium's page import into a new document, so the original is never changed.
- **Notes appendix:** after the last page, pages from the core's text PDF writer (`pdf::text_pdf`, the note export's).
  Each note gets its page number, the highlighted text quoted, and the note.
- **Extra margins:** `Fit` draws each page as a form XObject scaled into the original media box, with its margin
  (DOC-05). `LeaveOut` writes the page without the margin and clips the ink at the page edge.
- **Searchable text:** the words of `ocr_path(file)` (`OcrFile`, page by page, the scan bar's recognition) written as
  text objects in render mode 3 through PDFium (`FPDFPageObj_NewTextObj`, `FPDFText_SetText`), on scanned pages only.
  Pages with their own text keep it. This is the document twin of plan 1's `recognized_text`: a page
  with tape, or with a word that is off it or under much other ink of the export, has no hidden text (`pdf/shown.rs`).
- **Protect with a password:** Apple sets it with PDFKit. PDFium can't write encryption, so for Android and HarmonyOS
  the core would need its own AES-256 writer (a PDF 2.0 security handler over the finished bytes). That's L, and a
  separate item, so it is left out here.
- **FFI:** a `DocumentExportOptions` record (margins as an enum), `export_pdf_with(dest, options)` on `InkDocument`,
  and `exportPdfWith` on HarmonyOS. `export_pdf(dest, flatten)` stays.
- **Tests:**
  - each flag on a fixture PDF with a highlight, a note, ink and an inserted page
  - the appendix text
  - Fit keeping the media box
  - LeaveOut dropping the margin's ink
  - invisible words found by the core's own text extraction on a scanned page
- **Size:** M, the searchable text included.

## 6. Office documents as a Markdown note

`import_office(source, parent)` (`document/mod.rs:477`) reads the file (`office::read_office`) and always writes a PDF.

- **Core:** `import_office_as(source, parent, target: OfficeTarget { Pdf, Markdown })`. Markdown is built from the
  same reading: headings, paragraphs with bold and italic, lists (nested), tables as Markdown tables (merged cells
  repeated), and pictures written to the note's attachments folder as `![[picture.png]]`. A file that has nothing
  but pictures stays a PDF. The PDF path keeps today's code.
- **FFI:** `import_office_as(source, parent, target)`; HarmonyOS `importOfficeAs`.
- **Tests:** a .docx with two heading levels, a nested list, a table and a picture; a .pptx as one heading per slide.
- **Size:** M.

## 7. "Already here": find_same_file for Import a copy

**Status:** written in `samefile.rs`, not compiled yet. What differs from the plan below: the core already keeps each
file's size, time and BLAKE3 hash (`mat_files`), so there is no new table. A hash counts while the file's size and
time are the recorded ones. Otherwise the file is read, and nothing is stored, because the scan finds changes made
outside Inkstead by comparing files with these records. An empty file is never "already here".

- **Core:** `find_same_file(source_path) -> Vec<LibraryItem>`.
  1. Candidates are items of the same size (the index has every file's size).
  2. Then it streams a BLAKE3 hash of the source and of each candidate. `blake3` is already in the lock file
     (MIT/Apache-2.0).
  3. The hash is kept in the index by path and mtime, so the next lookup is quick.
  4. The library is searched with the same name first, so the common case (the same download again) is one hash.
- **App:** before `importFile`, "“Mechanics.pdf” is already here" with Open it and Import a copy (flow 1's import
  code, coordinated with that session).
- **FFI:** `find_same_file(source_path) -> Vec<LibraryItem>`; HarmonyOS `findSameFile`.
- **Tests:** a byte-identical copy under another name is found; the same name with other bytes isn't; a second
  lookup uses the stored hash.
- **Size:** S to M.

## 8. Another app's PDF annotations: Take over

A PDF from Goodnotes, Acrobat or Preview carries its own annotations. Inkstead shows them as part of the page, but
can't edit them.

- **Core, reading:** `foreign_annotations(page) -> Vec<ForeignAnnot>` through PDFium (`FPDFPage_GetAnnotCount`,
  `FPDFPage_GetAnnot`, subtype, `QuadPoints`, `InkList`, color, contents, author). It covers Highlight, Underline,
  StrikeOut, Ink, Text (sticky note) and FreeText. Others are listed as "kept as they are".
- **Core, taking over:** `take_over_annotations(pages: Option<Vec<u32>>) -> TakeOverReport`.
  - Text marks become Inkstead marks (the same kinds and colors, the note kept).
  - Ink becomes strokes on a layer named after the app.
  - Notes become margin notes.
  - The originals are hidden in Inkstead's view and dropped from Inkstead's exports, but stay in the file, so
    another app still sees them.
  - Each page is one undo step.
  - "Ask again for other pages" is the app's: it remembers the pages already answered.
- **FFI:** `foreign_annotations(page)` and `take_over_annotations(pages)`, plus the HarmonyOS twins.
- **Tests:** a fixture PDF with one of each kind (written by the test through PDFium's annotation API); the counts
  in the report; the marks and strokes made; the original untouched on disk.
- **Size:** L.

## Order after plans 1–3

5 (it shares plan 1's ideas and unblocks flow 4's three rows), then 7 (small), then 6, then 8. Plan 4 (the
`.inkstead` archive) stays after them unless the coordinator moves it.
