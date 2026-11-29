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
    /// Links on the page (link areas, [[links]] in text boxes) as PDF link annotations; links to
    /// pages of the same notebook go to those pages, others to their inkstead:// or web address.
    pub links: bool,                 // default true
    /// An invisible text layer from the handwriting index (the recognized words with their
    /// boxes, as the search index has them), so the PDF can be searched and copied from.
    pub recognized_text: bool,       // default false
}
```

- **Bookmarks:** an `/Outlines` tree from `Notebook::outline()` (the headings the outline view shows), one entry
  per page reference. Pages left out by `pages` drop their entries.
- **Links:** `/Annots` with `/Link` per link area or text-box link. The page targets map through the exported
  page order, so a link to a page that was left out turns into a plain `inkstead://` link.
- **Recognized text:** per page, the words from the recognition index (`recognize`, the same data search uses)
  drawn in text render mode 3 (invisible) with a standard font, scaled to each word's box. Pages never recognized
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

`export_pdf(dest, page_ids, layer_ids, tape)` stays (template, bookmarks and links on, no text), so the apps move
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
