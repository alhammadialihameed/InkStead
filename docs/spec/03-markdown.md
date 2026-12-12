# 03 Markdown and knowledge base

The text side of Inkstead: the markdown editor, links between notes, tags, properties, templates, daily notes, rich blocks (math, diagrams, code, callouts, columns, handwriting), database views and presentations. The goal is a full knowledge base that opens an existing Obsidian vault without conversion.

Most of it follows Obsidian, Niman, Noteful and Notability (each feature names its source). Handwriting blocks inside markdown are new; none of the apps we looked at combine the two.

Three rules apply throughout:

1. **The `.md` file stays readable.** Everything Inkstead stores is plain markdown in the file or in an open-format file next to it. Obsidian, a text editor or GitHub shows the same file sensibly.
2. **One parser, in the core.** Only `inkstead-core` (Rust) parses markdown. The apps get a ready-made render structure (blocks, style ranges, links), so a note looks the same on iPad, Android and HarmonyOS.
3. **Text is a CRDT.** Each note is a Yrs document. The `.md` file is written from that document, and outside changes are merged back into it (MD-04).

Performance targets apply to the reference tablets in [00-overview.md](00-overview.md#reference-tablets) unless stated otherwise.

## Contents

| ID | Feature | Milestone |
|---|---|---|
| [MD-01](#md-01-markdown-editor-with-source-and-live-views) | Markdown editor with source and live views | M2 |
| [MD-02](#md-02-markdown-dialect-and-parser) | Markdown dialect and parser | M2 |
| [MD-03](#md-03-large-files) | Large files (250 MB) | M2 |
| [MD-04](#md-04-text-sync-as-a-crdt-with-a-readable-md-file) | Text sync as a CRDT with a readable `.md` file | M2b |
| [MD-05](#md-05-wikilinks) | Wikilinks | M2 |
| [MD-06](#md-06-embeds) | Embeds | M2 |
| [MD-07](#md-07-updating-links-on-rename-and-move) | Updating links on rename and move | M2 |
| [MD-08](#md-08-backlinks-and-unlinked-mentions) | Backlinks and unlinked mentions | M2 |
| [MD-09](#md-09-tags-including-nested-tags) | Tags, including nested tags | M2 |
| [MD-10](#md-10-yaml-properties) | YAML properties | M2 |
| [MD-11](#md-11-templates-with-variables) | Templates with variables | M6 |
| [MD-12](#md-12-daily-notes) | Daily notes | M6 |
| [MD-13](#md-13-math-with-katex) | Math with KaTeX | M6 |
| [MD-14](#md-14-mermaid-diagrams) | Mermaid diagrams | M6 |
| [MD-15](#md-15-code-blocks-with-highlighting) | Code blocks with highlighting | M6 |
| [MD-16](#md-16-callouts) | Callouts | M6 |
| [MD-17](#md-17-columns-with-pandoc-syntax) | Columns with Pandoc syntax | M6 |
| [MD-18](#md-18-handwriting-blocks-in-markdown) | Handwriting blocks in markdown | M4 |
| [MD-19](#md-19-database-views-table-and-kanban) | Database views: table and kanban | M6 |
| [MD-20](#md-20-presentations-from-markdown) | Presentations from markdown | M6 |
| [MD-21](#md-21-compatibility-with-an-existing-obsidian-vault) | Compatibility with an existing Obsidian vault | M2 (additions in M6) |
| [MD-22](#md-22-local-graph) | Local graph | M9 |

---

### MD-01 Markdown editor with source and live views

**Goal:** write markdown the way Obsidian does it: source view shows every character, live view shows formatted text that you edit in place. From Obsidian (source and Live Preview) and Niman.
**Milestone:** M2

**Behavior**
1. A file opens in the view last used for it, otherwise the default (live).
2. Three views, switched with a toolbar button or `Cmd/Ctrl+E`:
   - **Source:** plain text with syntax highlighting. Headings are larger and `**bold**` is bold, but all markdown characters stay visible.
   - **Live:** markdown characters are hidden except in the block that holds the cursor (like Obsidian's Live Preview). Rich blocks (table, math, Mermaid, callout, handwriting, embed) are rendered; tap one to edit its source.
   - **Reading:** fully formatted and read-only. Links and checkboxes still work.
3. A formatting bar above the keyboard (floating when a hardware keyboard is attached): heading 1 to 3, bold, italic, strikethrough, highlight (`==text==`), code, link, wikilink, task list, bullet list, numbered list, quote, callout, table, math, handwriting block.
4. Typing `[[` opens a fuzzy note picker (titles and aliases). Typing `#` at the start of a word lists existing tags.
5. Typing helpers: Enter in a list adds an item, Enter on an empty item ends the list, Tab and Shift+Tab indent and outdent. Brackets, `**` and backticks auto-close (configurable).
6. Paste: HTML from a web page is converted to markdown in the core. Pasting a URL over selected text makes `[text](url)` (as in Obsidian 1.11). Pasting an image saves it to the attachments folder and inserts `![[image.png]]`.
7. Writing with the pen on a line of text converts handwriting to typed text through the system (Scribble, Android stylus handwriting, HarmonyOS Pen Kit). Drawing with the pen in empty space below the text starts a handwriting block (MD-18).
8. An outline in the sidebar lists all headings as a tree; tap to jump. Headings can be folded in the editor. Fold state is stored per device in `.inkstead/` and never changes the file.
9. Undo and redo are unlimited within the session, per note. Undo only reverts your own edits, never incoming sync changes from other devices (Yrs `UndoManager` with its own origin).

**Settings:**
- Default view: live (source, live, reading).
- Editor font and size: system font, 17 pt (12 to 28 pt).
- Readable line width: on, max 720 pt.
- Auto-close brackets and formatting characters: on.
- Line numbers in source view: off.
- Spell check: on. Language follows the system language or the note's `lang` property.
- Text direction: automatic per paragraph (see edge cases).

**Edge cases:**
- Empty file: the editor shows a placeholder ("Start writing, or type / for blocks"). Nothing is written to disk until the first edit.
- File not in UTF-8: the core detects it (`chardetng`) and opens the note read-only with an offer to convert to UTF-8. BOM, line endings (LF or CRLF) and a missing final newline are preserved as they were.
- File deleted outside Inkstead while open: a bar says "File deleted outside Inkstead" with "Save again" and "Close".
- Right to left: direction is set per paragraph by the first strong character (Unicode bidi, like `dir="auto"`). A `direction: rtl` or `ltr` property overrides it. Code blocks and math are always LTR. Bullets and indentation mirror. Wikilinks, tags and inline code are shown with bidi isolation (FSI/PDI) so they don't jump around inside Arabic text.
- The cursor moves by grapheme cluster (`unicode-segmentation`), so emoji and Arabic ligatures are never half-selected.
- Accessibility: in reading and live views, headings, links and checkboxes are exposed as headings, links and toggles to VoiceOver, TalkBack and the HarmonyOS screen reader.

**Data:** the text lives in the `.md` file and in the note's Yrs document (MD-04). Per-file view, scroll position and folded headings are in `.inkstead/state/<doc-id>.json` (per device). Scroll position and open note sync as "pick up where you left off" (SYN). Editor settings sync as settings (SYN).

**Platform notes**
- iPad: custom editor on TextKit 2 (`NSTextLayoutManager`, `NSTextContentStorage`) in a `UITextView` subclass, embedded in SwiftUI via `UIViewRepresentable`. Rich blocks via `NSTextAttachmentViewProvider`, Scribble via `UIScribbleInteraction`, shortcuts via `UIKeyCommand`. Only the visible window of the document is in text storage (MD-03).
- Android: block-virtualized editor in Jetpack Compose: a `LazyColumn` with one `BasicTextField` on `TextFieldState` per block, and a cross-block selection model in the core. Stylus handwriting in text fields via the Android 14 handwriting input (`handwritingDetector`). S Pen conversion goes through the system.
- HarmonyOS: block-virtualized editor with ArkUI `List` and `LazyForEach`. Each block is a `RichEditor` with spans; rich blocks are `CustomBuilder` spans. Handwriting to text via Pen Kit.

**Done when:**
- All three views render a test note with every element from MD-02 identically on all three platforms (per-block screenshot diff, max 2% pixel difference from font rendering).
- Keystroke to visible character: ≤ 16 ms in a 1 MB note, measured with a per-key timestamp (p95).
- Switching between source and live in a 1 MB note: ≤ 100 ms.
- A note with 1,000 lines of Arabic shows every paragraph in the right direction and the cursor never jumps to the wrong place (manual test with 20 fixed test sentences).
- Undo never reverts a change from another device (automated test with two cores).

---

### MD-02 Markdown dialect and parser

**Goal:** pin down exactly which markdown Inkstead understands so notes read the same everywhere: full CommonMark and GFM plus the Obsidian extensions. From Niman and Obsidian.
**Milestone:** M2

**Behavior**
1. The core parses with **comrak** (CommonMark and GFM, with source positions via `sourcepos`). Enabled extensions: `table`, `strikethrough`, `autolink`, `tasklist`, `tagfilter`, `footnotes`, `front_matter_delimiter = "---"`, `math_dollars`, `wikilinks_title_after_pipe` and `alerts`.
2. The core adds its own AST passes for `![[embed]]`, `#tag`, `^block-id`, `==highlight==`, `%%comment%%`, inline footnotes `^[text]`, callouts with type, title and folding (MD-16), and Pandoc fenced divs for columns (MD-17, as a line-level preprocessing step).
3. Precedence when rules conflict: Obsidian extensions (wikilinks, embeds, tags, comments, highlights, callouts) first, then GFM, then CommonMark. So `[[foo]]` is always a wikilink even if a `[foo]: url` reference exists, `www.example.com` becomes a link (GFM autolink) even though CommonMark wouldn't, and `<script>` is escaped (GFM tagfilter).
4. A single line break is shown as a line break, like Obsidian and Bear. With strict line breaks on, it counts as a space (CommonMark and GFM). In an Obsidian vault the core follows `strictLineBreaks` from `.obsidian/app.json`. The file is valid markdown either way. See Q-MD-2.
5. Per block, the core hands the apps a render structure: block type, source range (UTF-16 offsets), style ranges (bold, italic, link, tag, code) and references to rich content (math, diagram, embed). The apps parse nothing themselves.
6. Task lists: `- [ ]` is open, `- [x]` or `- [X]` is done. Other markers (`- [/]`, `- [-]`, `- [>]`) are preserved and shown as "other" with the character in the box, as many Obsidian themes do. Tapping only toggles between open and done.

**Settings:**
- Strict line breaks (CommonMark): off. In a vault this follows `strictLineBreaks` in `.obsidian/app.json`.
- Show raw HTML: on (with GFM tagfilter). Off shows HTML as text.

**Edge cases:**
- Invalid or half-typed syntax (an unclosed `**`, a code block with no closing fence) renders as CommonMark specifies. An unclosed code block runs to the end of the file, and the editor shows a subtle warning in the margin.
- Unknown HTML elements are shown as text. JavaScript from a note never runs.
- `---` directly under a line of text is a setext heading (CommonMark), not a rule. MD-20 accounts for this.
- The parser is direction-neutral; direction comes from MD-01.

**Data:** no storage of its own. The parser is a pure function in `inkstead-core::markdown`. Parsed blocks are cached in memory per document, keyed by a per-block hash.

**Platform notes**
- iPad and Android: no parser; the render structure arrives via UniFFI (Swift, Kotlin).
- HarmonyOS: same, via N-API (ohos-rs).

**Done when:**
- With strict line breaks on, 100% of the CommonMark spec tests (0.31.2) pass, except where the GFM spec differs; there the GFM tests pass.
- 100% of the GFM spec tests for tables, strikethrough, autolinks, task lists and tagfilter pass.
- An in-house suite of at least 300 cases for the Obsidian extensions passes, using Obsidian 1.15 rendering as the reference.
- Parsing 10 MB of markdown takes ≤ 150 ms on a reference tablet; reparsing after an edit in one block takes ≤ 2 ms.

---

### MD-03 Large files

**Goal:** a very large markdown file opens fast and stays smooth to edit. From Niman (250 MB in 3 seconds).
**Milestone:** M2

**Behavior**
1. The core memory-maps the file (`memmap2`) and puts a **piece table** on top. The original stays untouched in the mapped file and edits go into a separate buffer, so opening costs almost no memory.
2. A fast line scanner builds an index of line starts and "safe block boundaries" (an empty line outside a code block, followed by a line that starts a new top-level block). It runs in parallel 4 MB chunks (`rayon`).
3. The app requests only the visible window plus two screens above and below. Only those blocks are parsed and shown. The scrollbar uses the line index, so jumping to 80% is instant.
4. From 20 MB (configurable), **large-file mode** applies:
   - Live rendering covers only the window; off-screen embeds and rich blocks are not prepared.
   - Backlinks and tags from the file are indexed in the background, with progress in the status bar.
   - Saving happens after 10 seconds without typing (instead of 1 second) and on close.
   - Sync works in segments (MD-04).
5. Find in file (`Cmd/Ctrl+F`) scans the piece table with `memchr` and shows the first hit as soon as it's found; the total keeps counting in the background.

**Settings:**
- Large-file mode threshold: 20 MB (5 to 200 MB).
- Files over 1 GB: ask whether to open read-only (default: yes).

**Edge cases:**
- Low memory: the core releases off-screen windows. The app never holds the whole file as a string.
- Android file from the Storage Access Framework without a file descriptor (cloud provider): it is copied to the app cache first, with a progress bar, and then behaves the same.
- Extremely long line (say 50 MB without a newline): split into 10,000-character pieces for display, with syntax highlighting off for that line.
- Saving 250 MB: the core writes to a temp file and atomically replaces the original. If the write fails (disk full), the original stays, the app shows an error, and the edits remain in the CRDT.
- Offline and sync conflicts: see MD-04.

**Data:** no extra files. The line index is memory-only; the piece table is flushed into the `.md` file on save.

**Platform notes**
- iPad: TextKit storage holds only the window. On scroll, the core moves the window and the editor swaps the content without the scroll position jumping. `NSFileCoordinator` coordinates reads and writes.
- Android: the `LazyColumn` gets blocks by index from the core. File access passes a `ParcelFileDescriptor` fd to the core (no copy).
- HarmonyOS: `LazyForEach` with an `IDataSource` that pulls blocks from the core. File access via `@ohos.file.fs`, passing the fd to the core.

**Done when:**
- A 250 MB markdown file (test file: 2.5 million lines of mixed markdown) shows the first screen within 3 seconds and is scrollable, on all three reference tablets.
- Jumping to the end of that file: ≤ 300 ms until text is visible.
- Typing in that file: ≤ 33 ms key to character (p95).
- App memory after opening 250 MB: ≤ 400 MB extra.
- Saving after an edit: ≤ 2 seconds, with no frame over 50 ms.

---

### MD-04 Text sync as a CRDT with a readable `.md` file

**Goal:** edit one note on iPad, Android and HarmonyOS at the same time, offline too, and merge without conflicts, while the `.md` file stays plain markdown that Obsidian or a text editor can read and change.
**Milestone:** M2b

**Behavior**
1. Each note has a Yrs `Doc` with one `Y.Text` named `content`. It holds the full file text, frontmatter included, exactly as in the file.
2. Every keystroke is a Yrs transaction with origin `local`. It goes straight to the sync layer (SYN) and reaches other devices within a second.
3. **Writing the file:** after 1 second idle (large file: 10 seconds), on close, and when the app goes to the background, the core writes `content` to the `.md` file atomically (temp file, then rename). It records path, size, mtime, SHA-256 and the Yrs state vector at that moment.
4. **Outside changes** (Obsidian, a text editor, git, a cloud folder):
   1. The core notices the change through a file watcher or on app launch (different mtime or size, then a hash comparison).
   2. It diffs the last written text against the new text with the `similar` crate (by line first, then by character inside changed lines).
   3. The diff is applied to `content` as edits with origin `external`, then syncs like any other change.
   4. If there were unwritten local edits at that moment, the core applies the diff to a copy of the document as it was at the last write (kept as `base.yrs`) and merges the result as a concurrent change. Neither side is lost.
5. **New notes and renames:** each document has a fixed `doc-id` (UUIDv7). The path to `doc-id` mapping lives in `.inkstead/`, not in the file. A rename inside Inkstead only moves the mapping. For a rename outside Inkstead, the core recognizes the file by its hash within 10 seconds of the old path disappearing.
6. **The same new note created offline on two devices** (same path): both are kept. The second becomes `Title (conflict <device name>).md` and the user gets a notice. Daily notes (MD-12) are the exception: they are created deterministically and merge.
7. **Large files** (above the MD-03 threshold): on first import the text is split into segments of about 4 MB, each ending on a newline. Each segment is a Yrs subdocument with its own `Y.Text`, loaded only when viewed or edited. Segments are only re-split (compaction) once all known devices share the same state vector.
8. History: the core keeps updates and takes a snapshot every 500 updates or 10 minutes. Per-note version history (ORG) builds on this.

**Settings:**
- Write delay: 1 second (0.5 to 10 s).
- Merge outside changes automatically: on. Off means the app asks first.

**Edge cases:**
- Obsidian and Inkstead edit the same file on the same device at once: Inkstead merges the outside change (step 4) before writing again. It never writes within 500 ms of a detected outside write, to avoid a write race.
- An outside change that replaces the whole file (a formatter, say): the diff is still computed per line, so concurrent edits on other devices survive as far as possible.
- Corrupt CRDT history in `.inkstead/`: the core rebuilds the document from the `.md` file. The file is always the last resort.
- No `.inkstead/` yet (vault just opened): a document is created per file on its first edit. Nothing is created up front for the whole vault.
- File in a cloud folder (iCloud Drive, Google Drive) changed there by a device without Inkstead: a normal outside change (step 4).
- Offsets: the core uses UTF-8 internally and gives the apps UTF-16 offsets (`OffsetKind::Utf16` in Yrs), because Swift (NSString), Kotlin and ArkTS count in UTF-16.
- File names: paths are compared after NFC normalization. iPadOS sometimes returns NFD, so the same Arabic or accented Dutch name is still recognized as one file.

**Data:**
- `.md` file: the readable text.
- `.inkstead/crdt/<doc-id>/snapshot.yrs` and `updates.log`: Yrs history.
- `.inkstead/crdt/<doc-id>/base.yrs`: only present while there are unwritten edits.
- `index.sqlite` (app-private storage, ORG-08), table `files(path, doc_id, size, mtime, sha256, statevector)`.
- Updates sync through inkstead-sync or directly over Wi-Fi (SYN), end-to-end encrypted.

**Platform notes**
- iPad: file watching via `NSFilePresenter` and `DispatchSource` on the folder; in iCloud Drive folders via `NSMetadataQuery`.
- Android: there is no reliable watcher for SAF folders, so the core checks on app launch and every 30 seconds while in the foreground. `FileObserver` for app-private storage.
- HarmonyOS: `@ohos.file.fs` `createWatcher` on the library folder; otherwise the same check on launch.

**Done when:**
- Two tablets (iPad and Android) edit the same paragraph at once for 5 minutes via the test robot; afterwards both texts are byte-identical and no typed sentence is lost.
- An edit on the iPad shows up on Android and HarmonyOS within 1 second (p95, same Wi-Fi, through the server).
- After 1 hour offline on two devices and then reconnecting: merge without a prompt, both sets of changes present.
- An edit in Obsidian (same device or via a cloud folder) appears in the open editor within 2 seconds, then on other devices.
- After every edit in Inkstead the `.md` file is updated within 2 seconds and is valid markdown that Obsidian renders without difference.
- The `.md` file never contains Inkstead IDs or metadata the user didn't add.

---

### MD-05 Wikilinks

**Goal:** link notes with exactly Obsidian's syntax, so links in an existing vault just work. From Obsidian and Niman.
**Milestone:** M2

**Behavior**
1. Supported forms:

   | Syntax | Meaning |
   |---|---|
   | `[[Note]]` | Link to `Note.md` |
   | `[[Note\|alias]]` | Link with different display text |
   | `[[Note#Heading]]` | Link to a heading |
   | `[[Note#Heading#Subheading]]` | Link to a subheading under a heading |
   | `[[Note#^block-id]]` | Link to a block marked `^block-id` |
   | `[[#Heading]]` and `[[#^block-id]]` | Link within the same note |
   | `[[folder/Note]]` | Link with a (partial) path |
   | `[[File.pdf]]`, `[[File.pdf#page=12]]` | Link to an attachment; PDF at page 12 |
   | `[text](Note.md)`, `[text](My%20note.md#Heading)` | Plain markdown link to a note (URL-encoded too) |

2. **Resolution order:**
   1. Target contains `/`: path from the library root, then relative to the note's folder.
   2. Otherwise: file name without `.md`, case-insensitive, after NFC normalization.
   3. Several candidates: same folder first, then shortest path, then alphabetical. The editor marks such an ambiguous link with a small warning sign.
   4. No extension and no `.md` match: look for an attachment with that exact name.
3. Heading anchors are compared after normalization (inline formatting stripped, whitespace collapsed, case-insensitive). With duplicate headings, the first wins.
4. Tapping a link opens the note (long press or `Cmd/Ctrl`-tap opens it in a new tab or beside the current note). For a heading or block, the editor scrolls to it and highlights the target for 1 second.
5. A link to a missing note is dimmed. Tapping it creates the note in the new-notes folder, applying the default template if one is set.
6. **Creating a block ID:** "Copy link to block" in a block's context menu. The core appends ` ^abc123` (6 characters, `a-z0-9`) to the end of the block. For lists, quotes, callouts and tables the ID goes on its own line after the block, as Obsidian requires. `[[Note#^abc123]]` is then on the clipboard.
7. After `[[` the picker lists notes; after `#` it lists the chosen note's headings, after `#^` its blocks, and after `|` nothing (free alias).
8. New links use the library's format: wikilink or markdown link, and shortest, relative or absolute path (see settings).

**Settings:**
- Link format on insert: wikilinks (wikilinks, markdown links). In an Obsidian vault: follows `useMarkdownLinks` in `.obsidian/app.json`.
- Path form: shortest possible (shortest, relative, from library root). In a vault: follows `newLinkFormat`.
- Folder for notes created from a link: same folder as the current note. In a vault: follows `newFileFolderPath`.

**Edge cases:**
- Characters not allowed in a link target (`#`, `|`, `^`, `[`, `]`) in a file name: that file is only reachable through a URL-encoded markdown link. Inkstead warns about these characters when creating a file.
- Links inside a code block or inline code are not links.
- Arabic note names (`[[ملاحظة]]`) just work; bidi mirroring shows the brackets correctly.
- Link to a note whose file hasn't arrived on this device yet (sync in progress): shown as "loading" instead of "missing", as long as the server's file list knows the path.
- Note deleted: the link is dimmed and the backlink index updates within 1 second.

**Data:** links are text in the `.md` file. The core keeps an index in `index.sqlite` (app-private storage, ORG-08), table `links(source_doc, target_raw, target_doc, kind, heading, block, alias, embed, line, col)`. The index can always be rebuilt from the files and does not sync; each device builds its own.

**Platform notes**
- iPad: links as attributes (no `NSTextAttachment`) with custom tap handling; context menu via `UIContextMenuInteraction`.
- Android: links as `LinkAnnotation` in an `AnnotatedString`; context menu via Compose `DropdownMenu`.
- HarmonyOS: links as spans with `onClick` in `RichEditor`; context menu via `bindContextMenu`.

**Done when:**
- Every form in the table resolves to the same target as Obsidian 1.15 in a 2,000-note test vault (compared against a recorded reference list, 100% match).
- Creating a link via `[[` and the picker takes ≤ 4 taps or keys for a note in the top 5.
- After a note is created, a previously dead link becomes live within 1 second.

---

### MD-06 Embeds

**Goal:** show the content of another note, heading, block, image, PDF or audio file inside a note with `![[...]]`, as in Obsidian.
**Milestone:** M2 (notes, headings, blocks, images), M3 (PDF), M5 (audio and video)

**Behavior**
1. Supported embeds:

   | Syntax | Result |
   |---|---|
   | `![[Note]]` | Whole note (without frontmatter) |
   | `![[Note#Heading]]` | Section from that heading to the next heading of the same or higher level |
   | `![[Note#^block-id]]` | Just that block |
   | `![[photo.png]]`, `![[photo.png\|300]]`, `![[photo.png\|300x200]]` | Image (avif, bmp, gif, jpeg, jpg, png, svg, webp, heic), with width or width x height in points |
   | `![[Chapter3.pdf#page=12]]`, `#height=400` | PDF preview at page 12 |
   | `![[recording.m4a]]` | Audio player (mp3, m4a, wav, ogg, flac, webm) |
   | `![[video.mp4]]` | Video player (mp4, mov, webm) |
   | `![[Books.base]]`, `![[Books.base#View]]` | Database view (MD-19) |
   | `![[_ink/Note-k7f3a2.svg]]` | Handwriting block (MD-18) |
   | `![alt](path/photo.png)` | Plain markdown image |

2. An embedded note is drawn with a border and a title header. Tapping the header opens the source. Edits happen in the source, not the embed (as in Obsidian); an "Edit here" button opens the source in a side panel.
3. Nested embeds render up to 3 levels deep, then become a link.
4. An embed that points to itself or forms a cycle shows "Circular reference" instead of content.
5. Dragging an image's corner updates `|width` in the text (as in Obsidian 1.12).

**Settings:**
- Nested embed depth: 3 (1 to 5).
- Images full width by default: on.

**Edge cases:**
- Missing target: a gray box with "Not found: Note#Heading" and a button to create it.
- Large file embedded: only the first 200 lines, with a "Show all" button.
- Image not downloaded yet (on-demand sync): placeholder with a download button.
- Offline: local embeds always work. Remote images (`![](https://...)`) don't load without a network, and by default only load after per-library permission (privacy).
- Right to left: an embed takes the direction of its own content.

**Data:** only text in the `.md` file. Index table `links` with `embed = 1`. Thumbnails of images and PDF pages are in `.inkstead/cache/` and don't sync.

**Platform notes**
- iPad: embeds as `NSTextAttachment` with `NSTextAttachmentViewProvider`; images via `ImageIO` with downsampling; audio and video via `AVPlayer`.
- Android: embeds as their own block composable in the `LazyColumn`; images via `ImageDecoder` with a target size; audio and video via Media3 ExoPlayer.
- HarmonyOS: embeds as a `CustomBuilder` span or their own block; images via `@kit.ImageKit` with `desiredSize`; audio and video via Media Kit `AVPlayer`.

**Done when:**
- Every embed in the table shows the same fragment as Obsidian 1.15 in a test vault (manual comparison of 50 fixed cases).
- A note with 100 image embeds scrolls at 60 fps (120 fps on iPad Pro) with no stall over 50 ms.
- A cycle of three notes embedding each other doesn't hang the app and shows "Circular reference".

---

### MD-07 Updating links on rename and move

**Goal:** renaming or moving a note never breaks links. From Obsidian ("Automatically update internal links").
**Milestone:** M2

**Behavior**
1. The user renames or moves a note, folder or attachment in Inkstead.
2. The core looks up every link to the old path in the index, including heading and block anchors and embeds.
3. If fewer than 10 notes are affected, it happens right away. Otherwise the app asks "Update 12 links in 9 notes?" with "Update" and "Don't update".
4. Each affected note gets a normal CRDT edit with origin `rename`. The link form is kept: aliases and anchors stay, a wikilink stays a wikilink, a markdown link is URL-encoded again.
5. The whole rename undoes as one step ("Undo rename" in the notice, visible for 10 seconds; after that through version history).
6. Renaming a heading in the editor: the core offers to update links to `#Old heading` (same prompt as step 3).

**Settings:**
- Update links automatically: on. In a vault this follows `alwaysUpdateLinks` in `.obsidian/app.json`; if that is off, Inkstead asks every time.

**Edge cases:**
- Renamed outside Inkstead (Finder, Files, Obsidian): Inkstead updates nothing. Obsidian handles its own renames. For other tools, Inkstead shows a "Broken links" list in the library with a suggestion per link ("Did you mean Note (new).md?").
- Two devices rename the same note differently while offline: the sync layer picks one name (SYN, last writer wins on path). The losing side's link edits are not reverted; the core re-resolves them and points them at the winning name.
- A note with the same name already exists in the target folder: the rename is refused with a clear message.
- Links in `.pdf.md` and `.epub.md` files (DOC-07) are updated too.

**Data:** edits to the `.md` files of the linking notes; the path to `doc-id` mapping in `index.sqlite` (app-private storage, ORG-08).

**Platform notes**
- iPad: rename from the library and from `UIDocumentBrowser` actions; file operations via `NSFileCoordinator`.
- Android: from the library; for SAF folders, `DocumentsContract.renameDocument` and `moveDocument`.
- HarmonyOS: from the library; `fs.rename` and `fs.moveFile`.

**Done when:**
- Renaming a note with 500 incoming links in a 10,000-note vault takes ≤ 5 seconds and leaves 0 broken links.
- After undo, every affected note is byte-identical to its previous state.

---

### MD-08 Backlinks and unlinked mentions

**Goal:** for every note, see which notes link to it and where its title is mentioned without a link. From Obsidian and Niman.
**Milestone:** M2

**Behavior**
1. Below the note (or in the right panel) is a **Backlinks** panel with two lists:
   - Linked mentions: every note with a link or embed to this note, or to a heading or block in it. Count per note, and each mention with one line of context before and after.
   - Unlinked mentions: places where the title or an alias (`aliases` property) appears literally without a link.
2. Tapping a mention opens the source at that spot.
3. An unlinked mention has a **Link** button. It replaces the text with `[[Title]]`, or `[[Title|text]]` if the text differs (other casing, an alias). "Link all" does this for every mention in one note.
4. Backlinks also come from annotation files (`.pdf.md`, `.epub.md`), link objects in notebooks (PAG) and flashcards (LRN), since they all share one index.
5. A second tab, **Outgoing links**, lists links from this note with dead links on top.
6. A third tab, **Graph**, shows the local graph (MD-22, M9).

**Settings:**
- Panel position: below the note (below the note, right panel, hidden).
- Show unlinked mentions: on.
- Context per mention: 1 line (0 to 3).

**Edge cases:**
- Unlinked mentions are computed only while the panel is open.
- Skipped for unlinked mentions: code blocks, inline code, frontmatter, existing links, URLs and the note itself.
- Titles under 3 characters, or made of digits only, get no unlinked mentions (too noisy).
- Word boundaries follow Unicode word segmentation (`unicode-segmentation`). Arabic prefixes attached to the title (such as `ال`, `و`, `ب`) are not recognized in 1.0 (see Q-MD-8).
- Index not ready (vault just opened): the panel shows "Building index (43%)" and fills in as it goes.

**Data:** only the index. Linked mentions come from the `links` table. Unlinked mentions come from the SQLite FTS5 index (table `text_fts`, ORG) with a phrase query on title and aliases, then an exact word-boundary check in the core.

**Platform notes**
- iPad: SwiftUI `List` below the editor or in a `NavigationSplitView` column.
- Android: `LazyColumn` below the editor or in a `ListDetailPaneScaffold`.
- HarmonyOS: `List` below the editor or in a `SideBarContainer`.

**Done when:**
- A newly typed link appears in the target note's panel within 1 second.
- In a 10,000-note vault the panel shows linked mentions within 100 ms and unlinked mentions within 500 ms of opening.
- For a test vault the lists match Obsidian 1.15 (linked: 100%; unlinked: at least 95%, with differences documented).

---

### MD-09 Tags, including nested tags

**Goal:** organize notes with `#tags` in the text and in properties, including hierarchies like `#course/biology`. From Noteful (nested tags), Obsidian and Niman.
**Milestone:** M2

**Behavior**
1. A tag in text is `#` followed by at least one non-digit character. Allowed: letters (any Unicode letter, Arabic included), digits, `_`, `-` and `/`. A tag starts a line or follows whitespace.
2. Tags in properties: `tags: [biology, course/chapter]` or a YAML list. The legacy `tag:` key is read, but Inkstead always writes `tags:`.
3. Nested tags: `#course/biology/cell` counts as `course/biology/cell`, and the note also shows up under `course/biology` and `course`.
4. Tags are case-insensitive. Display uses the most common spelling.
5. A **tag panel** in the sidebar shows a tree of all tags with counts. Tapping a tag lists all notes with it (and its child tags). Tags can be pinned.
6. **Renaming a tag:** long press in the tag panel, "Rename". The core updates every occurrence in text and properties, child tags included (`course/` becomes `school/`). Undo is one step.
7. Tags also work in notebooks (PAG), flashcards (LRN) and annotation files (DOC-07).

**Settings:**
- Tag panel sort: by name (name, count).
- Include child tags in counts: on.

**Edge cases:**
- `# Heading` (with a space) is a heading. `#123` is not a tag. `#` in a URL (`site.com/#anchor`) is not a tag.
- Tags in code blocks and inline code don't count.
- Arabic tags (`#ملاحظات`) work and are shown with bidi isolation in text.
- Renaming to an existing tag merges the two after confirmation.
- A tag with a space in properties (`tags: [my tag]`) is read as `my tag`, with a warning that Obsidian doesn't treat it as a valid tag.

**Data:** tags are text in the note. Index: `index.sqlite` (app-private storage, ORG-08), table `tags(doc_id, tag, source)` where `source` is `text` or `property`. Pinned tags live in settings and sync (SYN).

**Platform notes**
- iPad: tag tree as an `OutlineGroup` in the sidebar.
- Android: tag tree as a custom collapsible `LazyColumn` in the navigation drawer.
- HarmonyOS: tag tree as a `List` with `ListItemGroup` in the sidebar.

**Done when:**
- The tag tree for a test vault matches Obsidian 1.15's tag pane 100%.
- Renaming a tag used in 1,000 notes takes ≤ 5 seconds and undoes in one step.
- A new tag appears in the tree within 1 second.

---

### MD-10 YAML properties

**Goal:** structured data per note (status, date, author, aliases) in YAML frontmatter, editable from a clean panel. This is the basis for database views. From Obsidian (Properties) and Niman.
**Milestone:** M2

**Behavior**
1. Frontmatter sits at the top of the file between two `---` lines.
2. In live and reading views the editor shows a **properties panel**: one row per property with name, type icon and editable value. Source view shows the YAML.
3. Types: text, list, number, checkbox, date (`YYYY-MM-DD`), date and time (`YYYY-MM-DDTHH:mm:ss`), plus the built-in properties `tags`, `aliases` and `cssclasses`.
4. A property's type applies to the whole library. It is taken from, in order: `.inkstead/properties.json`, then `.obsidian/types.json` (read-only), then a guess from the first value.
5. Adding a property: "+ property", type a name (with suggestions from existing names), pick a type.
6. **Minimal edits:** when the user changes one value, the core replaces only that key's lines in the frontmatter. Comments, order and formatting of other lines stay the same.
7. Values that are links (`source: "[[Note]]"`) count as links in the index and as backlinks (as in Obsidian 1.11, markdown links in properties included).
8. Inkstead-specific properties, which other tools treat as plain text: `direction` (`rtl`/`ltr`), `lang`, `presentation` (MD-20).

**Settings:**
- Show properties panel: on (on, collapsed, hidden).
- Date display follows the system locale; storage is always ISO 8601.

**Edge cases:**
- Invalid YAML: the panel shows "Can't read properties" with the line of the error. The text is left alone, and editing is only possible in source view.
- Nested YAML (objects in objects): the panel shows the value as "complex, edit in source" and never changes it.
- Two devices change different properties at once: the text CRDT merges both lines. If both change the same property, both edits land in the text and the YAML may become invalid (duplicate key). The core detects this and asks "Which value do you want to keep?".
- Arabic names and values are stored as UTF-8, quoted where needed.
- A date like `2026-10-25` stays a date; the core doesn't add quotes.

**Data:**
- The `.md` file: frontmatter.
- `.inkstead/properties.json`: types per property name for this library. Syncs as a regular file (SYN, last writer wins per key).
- Index: `index.sqlite` (app-private storage, ORG-08), table `props(doc_id, key, value_json, type)`.
- Read with `saphyr` (YAML 1.2). Written with a small patcher in the core for scalars and lists.

**Platform notes**
- iPad: SwiftUI `Grid` above the editor; dates with `DatePicker`.
- Android: Compose column with `OutlinedTextField`, `Checkbox` and `DatePickerDialog` (Material 3).
- HarmonyOS: `TextInput`, `Toggle` and `DatePickerDialog`.

**Done when:**
- Changing a property through the panel changes only that key's lines in the file (diff test on 200 test files with comments and unusual formatting).
- Every type in a test vault's `.obsidian/types.json` is shown correctly.
- A note with 50 properties opens with its panel within 100 ms.

---

### MD-11 Templates with variables

**Goal:** start new notes from a template with variables like date and title, compatible with Obsidian's core Templates. From Obsidian (Templates) and Niman (extended template syntax).
**Milestone:** M6

**Behavior**
1. A template is a regular `.md` note in the templates folder.
2. The user picks "New note from template" or, in an open note, "Insert template" (`Cmd/Ctrl+T`). On insert, the text goes at the cursor and properties are merged into the existing frontmatter.
3. Variables compatible with Obsidian Templates:

   | Variable | Result |
   |---|---|
   | `{{title}}` | Title of the new note |
   | `{{date}}`, `{{time}}` | Date and time in the default format |
   | `{{date:FORMAT}}`, `{{time:FORMAT}}` | Moment.js format, e.g. `{{date:dddd D MMMM YYYY}}` |

4. Inkstead extensions (Obsidian leaves these as literal text):

   | Variable | Result |
   |---|---|
   | `{{date+7d:FORMAT}}`, `{{date-1w:FORMAT}}` | Date with an offset (`d`, `w`, `M`, `y`) |
   | `{{folder}}` | Name of the note's folder |
   | `{{cursor}}` | Cursor position after insert |
   | `{{prompt:Question}}` | Asks the user for text |
   | `{{select:Question\|option1,option2}}` | Asks the user to pick |
   | `{{clipboard}}` | Clipboard contents |
   | `{{uuid}}` | Unique ID |

5. Format tokens (our own Rust implementation on `chrono`): `YYYY`, `YY`, `M`, `MM`, `MMM`, `MMMM`, `D`, `DD`, `Do`, `d`, `dd`, `ddd`, `dddd`, `H`, `HH`, `h`, `hh`, `m`, `mm`, `s`, `ss`, `A`, `a`, `W`, `WW`, `gggg`, `Q`, `X`, and literal text in `[ ]`. Month and day names follow the app language (Dutch, English, Arabic).
6. A template can contain a handwriting block (MD-18), which is copied on insert.
7. A folder can have a default template that every new note in it starts from.

**Settings:**
- Templates folder: `Templates/`. In a vault this follows `folder` in `.obsidian/templates.json`.
- Default date format `YYYY-MM-DD`, time format `HH:mm`. In a vault these follow `dateFormat` and `timeFormat` in `.obsidian/templates.json`.
- Digits in Arabic: Western (Western 0-9, Eastern Arabic ٠-٩).
- Default template per folder: none.

**Edge cases:**
- Templater syntax (`<% tp.date.now() %>`) is not executed. It stays as literal text, and inserting shows "This template contains Templater code that Inkstead doesn't run."
- Unknown variable (`{{foo}}`) stays as literal text.
- For a literal `{{`, write `\{{`.
- Missing templates folder: the list is empty with a "Create templates folder" button.
- `{{prompt}}` cancelled by the user cancels the whole insert.
- Right to left: template text keeps its own direction; Arabic dates use Arabic month names.

**Data:** templates are notes and sync as notes. Settings (folder, default template per folder) are in the synced `settings` document (SYN-10) and sync (SYN). Variable expansion lives in `inkstead-core::templates`.

**Platform notes**
- iPad: template picker as a `.sheet` with a search field; prompts via `alert` with a `TextField`.
- Android: template picker as a `ModalBottomSheet`; prompts via `AlertDialog`.
- HarmonyOS: template picker via `bindSheet`; prompts via `CustomDialog`.

**Done when:**
- Each template in a set of 30 Obsidian templates (core Templates syntax only) produces the same text in Inkstead as in Obsidian 1.15 at the same date and time.
- Every format token has unit tests in three languages.
- Creating a note from a template takes ≤ 3 taps from the library.

---

### MD-12 Daily notes

**Goal:** open today's note in one tap, built from a template, and page through the days. From Obsidian (Daily notes, formats as of 1.11).
**Milestone:** M6

**Behavior**
1. Entry points: a "Today" button in the sidebar, a shortcut (`Cmd/Ctrl+D`), a home screen widget and a quick action on the app icon.
2. If today's note doesn't exist, the core creates it in the daily notes folder, named by the format and filled from the template (MD-11).
3. A daily note has "previous day" and "next day" arrows at the top and a small month calendar to jump to a date. Days with a note have a dot.
4. Optionally a daily note starts with a handwriting block at the top, so you can begin with the pen.
5. **Deterministic creation:** two devices may create the same daily note offline, so its `doc-id` is derived from the library ID and path (UUIDv5). The initial content is created as a Yrs update with a fixed client ID (0) and only date-dependent variables. Both devices produce the exact same update, and after merging the template appears once.

**Settings:**
- Folder: `Daily notes/`. In a vault this follows `folder` in `.obsidian/daily-notes.json`.
- File name format: `YYYY-MM-DD` (subfolders allowed, e.g. `YYYY/MM/YYYY-MM-DD`). In a vault this follows `format`.
- Template: none. In a vault this follows `template`.
- Day starts at: 00:00 (up to 06:00, for people who work past midnight).
- Open daily note on app launch: off.
- Handwriting block at the top: off.

**Edge cases:**
- A template with `{{time}}` used for a daily note gets the start of the day (e.g. `00:00`), so the content matches on both devices. The settings screen warns about this.
- Time zone change (travel): the date follows the device's local time when the note is opened.
- Missing folder is created; with no template the note starts empty.
- A file name format with characters that aren't allowed (`/` outside subfolders, `:`) is rejected with an explanation.
- Right to left: the calendar mirrors (week starts on the right) when the app is in Arabic; the first day of the week follows the locale.

**Data:** daily notes are regular notes. Settings are in the synced `settings` document (SYN-10) (SYN). A vault's `.obsidian/daily-notes.json` is read only.

**Platform notes**
- iPad: widget via WidgetKit, quick action via `UIApplicationShortcutItem`, calendar as a SwiftUI `Grid`.
- Android: widget via Jetpack Glance, quick action via `ShortcutManager`, calendar in Compose.
- HarmonyOS: service card (Form Kit, ArkTS widget), quick action via `shortcuts` in `module.json5`, calendar with `Grid`.

**Done when:**
- "Today" opens or creates the daily note in ≤ 300 ms.
- Two devices create the same daily note offline and each types a line; after reconnecting the template appears exactly once, with both lines (automated test).
- In a vault with `.obsidian/daily-notes.json`, Inkstead creates the note in the same place with the same name as Obsidian.

---

### MD-13 Math with KaTeX

**Goal:** write formulas in LaTeX syntax, inline and as blocks. From Niman (KaTeX), Obsidian (MathJax 4) and Notability.
**Milestone:** M6

**Behavior**
1. Inline: `$E = mc^2$`. Block: `$$ ... $$` on their own lines. A code block with language `math` also renders as a block.
2. In live view the formula is rendered. Tapping it shows the source below, with a live preview while typing.
3. Rendering uses **KaTeX** (pinned version, bundled, works offline). The core passes the LaTeX source to the platform render service and caches the result by a hash of source, font size and theme.
4. For screen readers, a formula gets KaTeX's MathML output as accessible text. The LaTeX source is always available as well.
5. The formula bar has a small set of common symbols (fraction, root, sum, integral, Greek letters).
6. Converting handwritten math to LaTeX: see AUD (math recognition).

**Settings:**
- Render formulas: on.
- Custom macros: empty. A per-library macro list (`\R: \mathbb{R}`) stored in `.inkstead/katex-macros.json`.

**Edge cases:**
- MathJax-only commands (Obsidian uses MathJax): KaTeX shows the source in red with the error. Inkstead keeps a list of the most common MathJax commands and rewrites simple cases first (dropping `\require{...}`, for example).
- `$` as currency (`€5 and $10`): follows comrak's `math_dollars` rule, so no formula if a space follows the opening `$` or precedes the closing one.
- Invalid LaTeX while typing: the last valid render stays until the source is valid again.
- Offline: always works; KaTeX and its fonts are bundled.
- Right to left: formulas are always LTR, even in an Arabic paragraph.

**Data:** the formula is text in the `.md` file. Rendered formulas are cached in `.inkstead/cache/render/` (not synced, always rebuildable). Macros sync as a setting.

**Platform notes**
- iPad: render service on a hidden `WKWebView` with KaTeX; output captured with `takeSnapshot` at screen resolution and shown as an attachment.
- Android: render service on a hidden `android.webkit.WebView` with KaTeX; output drawn to a `Bitmap`.
- HarmonyOS: render service on a hidden ArkWeb `Web` component with KaTeX; output via the `WebviewController` snapshot function.

**Done when:**
- At least 98% of a 1,000-formula test set taken from real Obsidian vaults renders without error; the rest shows a readable error.
- A new formula appears within 50 ms; a cached one within 5 ms.
- The same formula looks the same on all three platforms (max 2% pixel difference).

---

### MD-14 Mermaid diagrams

**Goal:** diagrams (flowchart, sequence, Gantt, class, mindmap) as text in the note. From Niman and Obsidian (theme-styled Mermaid since 1.15).
**Milestone:** M6

**Behavior**
1. A code block with language `mermaid` renders as a diagram.
2. Tapping the diagram shows the source below with a live preview (re-rendered 300 ms after the last keystroke).
3. Rendering uses **Mermaid** (pinned version, bundled, offline) in the same render service as KaTeX. Output is SVG, drawn by the app as vector and cached.
4. Colors follow the app theme (light, dark, eye comfort) through Mermaid theme variables.
5. Pinch to zoom on a large diagram; double tap opens it full screen.
6. Export a diagram as SVG or PNG from the context menu.

**Settings:**
- Render diagrams: on.
- Theme follows app: on.

**Edge cases:**
- Syntax error: Mermaid's error appears under the source and the last valid diagram stays visible, grayed out.
- Very large diagram (over 500 nodes): rendered in the background with a progress indicator, and aborted after 5 seconds with "Diagram too large to render".
- No JavaScript from the note: Mermaid runs with `securityLevel: 'strict'`; click actions and HTML labels are off.
- Right to left: Arabic labels render correctly; diagram direction (`LR`, `RL`) follows the source.
- Accessibility: screen readers get the title (`title`/`accTitle`) and description (`accDescr`) from the source; without those, "Mermaid diagram" plus the diagram type.

**Data:** source in the `.md` file; SVG cache in `.inkstead/cache/render/` (not synced).

**Platform notes**
- iPad: render service `WKWebView`; SVG drawn to a bitmap at the right scale by an SVG renderer in the core (`resvg`).
- Android: render service `WebView`; drawn with `resvg` via the core.
- HarmonyOS: render service ArkWeb; drawn with `resvg` via the core.

**Done when:**
- Every diagram type from the Mermaid docs that Obsidian 1.15 supports renders without error (test set of 60 diagrams).
- A 50-node flowchart appears within 500 ms; from cache within 20 ms.
- No network traffic during rendering (checked with a network monitor).

---

### MD-15 Code blocks with highlighting

**Goal:** readable code with syntax highlighting, line numbers and a copy button. From Notability (code blocks, Aug 2026), Niman and Obsidian.
**Milestone:** M6

**Behavior**
1. A fenced code block (backticks or tildes) with a language (```` ```python ````) is highlighted. Without a language it is plain monospace.
2. Highlighting runs in the core with **syntect** (Sublime grammars, using the pure-Rust `fancy-regex` backend) and a fixed set of at least 60 languages, plus `two-face` for extra languages.
3. The core returns style ranges; the app draws them in a monospace font with a color theme that matches the app theme.
4. A "Copy" button in the top-right corner. Line numbers are optional.
5. Long lines scroll horizontally inside the block (default) or wrap (setting).
6. Inline code (`` `code` ``) gets a background but no highlighting.

**Settings:**
- Line numbers: off.
- Wrap long lines: off.
- Tab width: 4.
- Color theme: follows app theme (light "InspiredGitHub", dark "base16-ocean.dark").

**Edge cases:**
- Unknown language: no highlighting; the language name stays visible.
- Code block over 10,000 lines: only the visible part is highlighted.
- Right to left: code blocks are always LTR, even in an Arabic note.
- Code blocks with language `mermaid`, `math`, `base` or `dataview` are handled by other features (MD-14, MD-13, MD-19, MD-21).

**Data:** only text in the `.md` file. No cache needed.

**Platform notes**
- iPad: monospace via `UIFont.monospacedSystemFont`; horizontal scrolling via a nested `UIScrollView` in the attachment.
- Android: monospace via `FontFamily.Monospace`; `horizontalScroll` on the block.
- HarmonyOS: the system monospace font; `Scroll` with `scrollable(ScrollDirection.Horizontal)`.

**Done when:**
- Highlighting a 1,000-line code block takes ≤ 30 ms.
- The 20 most used languages (per the 2026 Stack Overflow survey) have a grammar and a highlighting test.
- Copy returns exactly the code, without line numbers.

---

### MD-16 Callouts

**Goal:** colored boxes for tips, warnings and summaries, with the same syntax as Obsidian and GitHub. From Obsidian and Niman.
**Milestone:** M6

**Behavior**
1. Syntax: a blockquote whose first line contains `[!type]`.

   ```markdown
   > [!tip] Custom title
   > Callout content.

   > [!warning]- Collapsed
   > Visible after tapping.
   ```

2. Types and aliases (as in Obsidian): `note`; `abstract`/`summary`/`tldr`; `info`; `todo`; `tip`/`hint`/`important`; `success`/`check`/`done`; `question`/`help`/`faq`; `warning`/`caution`/`attention`; `failure`/`fail`/`missing`; `danger`/`error`; `bug`; `example`; `quote`/`cite`. Case doesn't matter, so GitHub alerts (`[!NOTE]`, `[!TIP]`, `[!IMPORTANT]`, `[!WARNING]`, `[!CAUTION]`) work too.
3. `+` after the type makes it foldable and open by default; `-` makes it foldable and closed. Folding in the editor doesn't change the file.
4. Metadata after `|` (`[!note|yellow]`) is preserved, and used as the color if it's a known color name.
5. Nested callouts (`> > [!info]`) work.
6. Insert from the formatting bar by picking a type from a list with icon and color.
7. Unknown type: shown as `note`, with the type name as title.

**Settings:**
- Custom callout types: empty. Per library in `.inkstead/callouts.json`, with name, icon (SF Symbol, Material Symbol and HarmonyOS symbol) and color.

**Edge cases:**
- Callout without content: title bar only.
- Callout inside a list: works, as in Obsidian.
- Right to left: icon and border sit on the right; title and content follow paragraph direction.
- Accessibility: the screen reader says "Warning: Custom title" and announces whether the callout is collapsed.

**Data:** only text in the `.md` file. Custom types in `.inkstead/callouts.json` (SYN).

**Platform notes**
- iPad: drawn with a custom `NSTextLayoutFragment` (background and border) in TextKit 2.
- Android: custom block composable with `Surface` and an icon.
- HarmonyOS: custom block with `Column`, `SymbolGlyph` and a background.

**Done when:**
- Every type and alias shows with the right icon and color (test note with each type).
- 50 callouts from real vaults match Obsidian 1.15 in substance (same type, title, fold state, content).

---

### MD-17 Columns with Pandoc syntax

**Goal:** put text side by side in columns using Pandoc's syntax. From Niman.
**Milestone:** M6

**Behavior**
1. Syntax (Pandoc fenced divs):

   ```markdown
   :::: {.columns}
   ::: {.column width="40%"}
   Left column
   :::
   ::: {.column width="60%"}
   Right column
   :::
   ::::
   ```

2. The short form `::: columns` and `::: column` is read too. Inkstead writes the long form with braces, since that is what Pandoc uses.
3. Without `width`, columns share the width equally.
4. In live view each column behaves as its own text area. Dragging the divider updates `width`.
5. Insert from the formatting bar ("2 columns", "3 columns").
6. Other fenced divs (`::: {.warning}`) are recognized and shown as a neutral box so they don't look broken.

**Settings:**
- Stack columns on narrow screens: on, below 600 pt width.

**Edge cases:**
- Missing closing `::::`: the div runs to the end of the note, with a margin warning.
- Widths adding up to more than 100% are scaled down proportionally.
- Obsidian shows the `:::` lines as plain text; the content stays readable there.
- Right to left: in an Arabic note the first column is on the right.
- Embeds, callouts, math and handwriting blocks work inside a column.

**Data:** only text in the `.md` file. Preprocessed in the core (`inkstead-core::markdown::divs`) because comrak has no fenced divs.

**Platform notes**
- iPad: an `HStack` of small editors in an attachment; a `VStack` below 600 pt.
- Android: `Row` with `Modifier.weight` per column; `Column` below 600 dp.
- HarmonyOS: `Row` with `layoutWeight`; `Column` below 600 vp.

**Done when:**
- 20 test notes with columns match Pandoc 3's HTML output (same column layout and width ratios).
- Typing in a column has the same latency as in a normal paragraph (≤ 16 ms).

---

### MD-18 Handwriting blocks in markdown

**Goal:** draw or write with the pen in the middle of a markdown note, between typed paragraphs. The block stays visible in Obsidian and on GitHub. This is new: it combines the pen apps with Obsidian.
**Milestone:** M4

**Behavior**
1. The user starts writing with the pen on an empty line or below the last line, or picks "Handwriting block" in the formatting bar.
2. A canvas appears across the full width of the text column, 200 pt tall. All PEN tools work (pens, eraser, lasso, shape recognition). A finger scrolls the note; only the pen draws.
3. The block grows downward when the user writes near the bottom edge (like StarNote's automatic pages). A handle at the bottom resizes it.
4. In the markdown the block is an embed of an SVG file:

   ```markdown
   ![[_ink/Biology-k7f3a2.svg]]
   ```

   Next to it is the ink file `_ink/Biology-k7f3a2.inkj` (the open ink format from PEN). Inkstead treats any `.svg` with a matching `.inkj` as editable handwriting.
5. The SVG is regenerated 1 second after the last stroke, so other apps always show a recent image.
6. A finger tap selects the block (move, delete, copy, convert to text). "Convert to text" uses the local handwriting recognition from AUD and puts the text below the block or in its place.
7. The block's recognized text is indexed for search (AUD, ORG) without changing the `.md` file.
8. In an Obsidian vault with `useMarkdownLinks` on, the block is written as `![Handwriting](_ink/Biology-k7f3a2.svg)`.

**Settings:**
- Handwriting block folder: `_ink/` next to the note. In a vault this follows `attachmentFolderPath` in `.obsidian/app.json`.
- Default height: 200 pt.
- Background: blank (blank, lines, grid, dots).
- Start a block automatically when the pen touches the text: on.

**Edge cases:**
- `.inkj` missing but `.svg` present (e.g. copied without attachments): shown as a plain image with "Ink data missing; read-only".
- Embed line deleted: the block disappears from the note. The files stay until attachment cleanup (ORG) marks them unused.
- Two devices draw in the same note at once: the `.inkj` file has its own Yrs document (like ink pages in PEN), so strokes merge.
- Note renamed: the block's files are renamed with it and the embed is updated (MD-07).
- Large block (over 10,000 strokes): drawn in tiles; the SVG is simplified (points merged within 0.25 pt).
- Note opened on a narrower phone: the block scales to the width and keeps its aspect ratio.

**Data:**
- `.md` file: the embed line.
- `_ink/<note>-<id>.inkj`: strokes (format in `docs/ink-format.md`), coordinates in points from the block's top-left corner, plus the block's `width` and `height` at drawing time.
- `_ink/<note>-<id>.svg`: derived rendering.
- Yrs document for the `.inkj` file in `.inkstead/crdt/<doc-id>/`. Syncs like ink pages (SYN).

**Platform notes**
- iPad: canvas as a `UIView` with the Metal ink renderer from PEN, embedded via `NSTextAttachmentViewProvider`. Apple Pencil hover shows a preview dot.
- Android: canvas with androidx.ink and front-buffer rendering (`GLFrontBufferedRenderer`) as a block in the `LazyColumn`.
- HarmonyOS: canvas as an `XComponent` with the native renderer from PEN, as a block in the `List`.

**Done when:**
- Pen latency in a handwriting block matches a notebook (same PEN measurement, max 2 ms difference).
- A note with a handwriting block shows the drawing in the right place in Obsidian 1.15 and on GitHub.
- Writing on the iPad appears on Android and HarmonyOS within 1 second.
- A note with 20 handwriting blocks scrolls at 60 fps.

---

### MD-19 Database views: table and kanban

**Goal:** view and edit notes as a database: a table of properties, or a kanban board grouped by status. Compatible with Obsidian Bases (1.10 to 1.15, kanban since 1.14).
**Milestone:** M6

**Behavior**
1. A database view is a `.base` file (YAML, the Obsidian Bases format) or a `base` code block in a note.

   ```yaml
   filters:
     and:
       - file.hasTag("book")
       - 'status != "read"'
   formulas:
     price_per_page: "price / pages"
   properties:
     status:
       displayName: Status
   views:
     - type: table
       name: Reading list
       order: [file.name, author, status, formula.price_per_page]
       limit: 100
   ```

2. Views:
   - **Table:** columns are properties or formulas. Tapping a cell edits the property in the note (MD-10). Sort by column, drag column widths, reorder columns.
   - **Kanban:** columns are the values of one property (e.g. `status`). Dragging a card to another column updates that property in the note. A new card in a column creates a new note with that value.
   - **List** and **cards** (with a cover image from a property) are read and shown too, since Obsidian has them.
3. Filters and formulas use a fixed subset of the Bases expression language:
   - File fields: `file.name`, `file.path`, `file.folder`, `file.ext`, `file.size`, `file.ctime`, `file.mtime`, `file.tags`, `file.links`.
   - Functions: `file.hasTag()`, `file.inFolder()`, `file.hasLink()`, `file.hasProperty()`, `contains()`, `if()`, `now()`, `today()`, `date()`, `number()`, `list()`.
   - Operators: `==`, `!=`, `>`, `>=`, `<`, `<=`, `&&`, `||`, `!`, `+`, `-`, `*`, `/`, `%`, and date arithmetic with `"1d"`, `"1w"`.
   - Groups: `and`, `or`, `not`.
4. "New database view" asks for a source (folder, tag or all notes); columns are added from a list of existing properties. A simple filter builder writes the YAML.
5. The core runs the query on the index (`props`, `tags`, `links`, `files`) and refreshes the view live as notes change.

**Settings:**
- Rows per page: 100.
- Kanban column for notes with no value: on ("No status").

**Edge cases:**
- An expression Inkstead doesn't know: the view shows "This filter uses `x()`, which Inkstead doesn't support yet" at the top and does not silently drop the filter. The user sees no rows rather than wrong rows.
- Unknown fields in the `.base` file are preserved on save (the core only writes changed keys, same patcher as MD-10).
- Inkstead follows Obsidian 1.14+ key names for kanban. A kanban view from a later Obsidian version that stores things differently opens read-only with a notice.
- Tens of thousands of notes: the table virtualizes rows; sorting and filtering run in SQLite.
- Two devices drag the same card to different columns: the last edit in the note's text CRDT wins and the other side sees the card jump.
- Right to left: table and board columns run right to left when the app is in Arabic.
- Dataview code blocks (```` ```dataview ````, a plugin) don't run; see MD-21.

**Data:**
- `.base` files and `base` code blocks as YAML text, compatible with Obsidian.
- Column widths per device in `.inkstead/state/`.
- A `.base` file has its own text CRDT, like any text file (MD-04).
- Query engine in `inkstead-core::bases`. Expressions are translated to SQL on `index.sqlite` where possible, otherwise evaluated in Rust.

**Platform notes**
- iPad: table with SwiftUI `Table` (multi-column on iPad); kanban as a horizontal `ScrollView` of `LazyVStack` columns with `draggable`/`dropDestination`.
- Android: table as a `LazyColumn` with a sticky header and horizontal scroll; kanban as a `LazyRow` of `LazyColumn` columns with Compose drag and drop (`dragAndDropSource`/`dragAndDropTarget`).
- HarmonyOS: table with `List` and a fixed header; kanban with a horizontal `List` and `onDragStart`/`onDrop`.

**Done when:**
- 30 `.base` files from the Obsidian docs and community return the same rows as Obsidian 1.15 where they use supported expressions; the rest show the notice from the edge cases.
- A table over 10,000 notes with a filter and sort appears within 300 ms.
- Dragging a kanban card updates the note's property within 200 ms, and Obsidian shows it right away.
- A `.base` file edited by Inkstead opens without errors in Obsidian 1.15.

---

### MD-20 Presentations from markdown

> **Related to LRN-11 and LRN-12.** This feature owns creating presentations; LRN-11 and LRN-12 cover presenting. Speaker notes: Inkstead reads all three forms (`%% ... %%`, a `note:` line and `<!-- ... -->`) and writes `%% ... %%`.

**Goal:** turn a regular note into a presentation without a separate app. From Niman (presentations from markdown) and Obsidian (Slides). Presenting while screen sharing and the laser pointer are in LRN and PEN.
**Milestone:** M6

**Behavior**
1. Slides are separated by a `---` line with an empty line before and after (as in Obsidian Slides). Frontmatter at the top is not a slide.
2. "Present" in the note menu shows the first slide full screen.
3. Each slide uses the normal rendering (MD-02) with larger type. Text that doesn't fit shrinks automatically (down to 50%), then gets a scrollbar.
4. Speaker notes: text between `%%` and `%%` in a slide. Obsidian hides that text in reading view as well.
5. Controls: swipe, tap the left or right edge, arrow keys, space bar, and Bluetooth clickers (which send Page Up/Page Down). Double tap on the Apple Pencil (or the pen's side button) goes to the next slide (configurable).
6. With an external display or screen sharing, the external screen shows the slide and the tablet shows presenter view: current slide, next slide, speaker notes and a timer.
7. Drawing on a slide with the pen leaves temporary ink that fades after 3 seconds (default), or permanent ink per slide (setting). Permanent ink is stored in `<note>.slides/slide-003.inkj`.
8. Export to PDF: one page per slide, 16:9 or 4:3 (via the DOC-06 pipeline in the core).

**Settings:** per note in frontmatter, with these defaults:
- `presentation: true`: the note opens in presentation-editing mode (slide breaks shown in the editor).
- `aspect: 16:9` (16:9, 4:3).
- `theme: default` (default, dark, contrast).
- `slides: breaks` (breaks, h1, h2, scroll): where a new slide starts. `breaks` uses the `---` lines, `h1` and `h2` start a slide at each heading of that level outside quotes, lists and code, and `scroll` keeps the note as one slide. Without this property the rules above apply. Inkstead leaves any other value as it is.
- Ink on slides: temporary (temporary, permanent).

**Edge cases:**
- `---` directly under a line of text is a heading (CommonMark setext), not a slide break. In presentation mode the editor shows a hint when that's probably not what the user meant.
- A slide with only an image: the image fills the slide, keeping its aspect ratio.
- Mermaid, KaTeX, callouts, columns and handwriting blocks work on slides.
- Marp and Advanced Slides syntax (`<!-- _class: -->`, `note:`): not supported; those lines show as plain text or comments.
- Right to left: in Arabic, swiping right goes to the next slide; arrow keys stay the same (right is next).
- No slide breaks: the whole note is one scrolling slide.

**Data:** the presentation is the note itself. Permanent ink per slide in `<note>.slides/` (ink format, one Yrs document per file). The current slide doesn't sync; the ink does.

**Platform notes**
- iPad: external display via a `UIWindowScene` with role `windowExternalDisplayNonInteractive`; presenter view on the iPad; clickers via `UIKeyCommand`.
- Android: external display via `android.app.Presentation` on a `Display` from `DisplayManager`; clickers via `onKeyDown`.
- HarmonyOS: external display via `@ohos.display` (`getAllDisplays`) and a window on that display (`window.createWindow` with `displayId`); clickers via `onKeyEvent`.

**Done when:**
- A 30-slide note opens in presentation mode within 1 second; next slide ≤ 100 ms.
- Presenter view works with an external display over USB-C on all three reference tablets.
- PDF export gives exactly one page per slide with the same layout as on screen.

---

### MD-21 Compatibility with an existing Obsidian vault

**Goal:** open an existing Obsidian vault and have everything work, with no import or conversion, while Obsidian keeps working on the same folder. Follows Obsidian's "your files, your format".
**Milestone:** M2 (basics), M6 (Bases, templates, daily notes)

**Behavior**
1. The user picks "Open folder as library" and selects the vault. Inkstead detects `.obsidian/` and says: "This is an Obsidian vault. Inkstead reads your settings for links, attachments, templates and daily notes, and doesn't change anything in `.obsidian/`."
2. Inkstead creates its own `.inkstead/` folder. Nothing else in the vault changes until the user edits something.
3. The index builds in the background; the library is usable right away.
4. **Read from `.obsidian/` (read-only):**

   | File | Keys |
   |---|---|
   | `app.json` | `attachmentFolderPath`, `newFileLocation`, `newFileFolderPath`, `newLinkFormat`, `useMarkdownLinks`, `alwaysUpdateLinks`, `strictLineBreaks`, `userIgnoreFilters` |
   | `types.json` | property types |
   | `templates.json` | `folder`, `dateFormat`, `timeFormat` |
   | `daily-notes.json` | `folder`, `format`, `template` |

5. **Supported:**

   | Feature | Support |
   |---|---|
   | Wikilinks, all forms (MD-05) | full |
   | Embeds of notes, headings, blocks, images, PDF, audio, video (MD-06) | full |
   | Block IDs `^id` | full |
   | Properties, `tags`, `aliases`, `cssclasses` (MD-10) | full; `cssclasses` is kept but has no effect |
   | Tags, including nested (MD-09) | full |
   | Callouts, including foldable and nested (MD-16) | full |
   | `==highlight==`, `%%comment%%`, footnotes, inline footnotes | full |
   | Math (MathJax in Obsidian) | via KaTeX (MD-13), at least 98% |
   | Mermaid (MD-14), code blocks (MD-15), tables, task lists | full |
   | Templates (core), daily notes (core) | full (MD-11, MD-12) |
   | Bases (`.base`, `base` code block) | subset of expressions (MD-19) |
   | Canvas (`.canvas`, JSON Canvas) | opened by the whiteboard feature (PAG); not edited here |
   | Color highlights (Obsidian 1.14) | shown as highlight; color preserved |

6. **Ignored (left alone, not executed):**
   - Community plugins and their data in `.obsidian/plugins/`.
   - Dataview queries (```` ```dataview ```` and inline `= this.x`): shown as a code block with the hint "Dataview is an Obsidian plugin. Use a database view (MD-19)."
   - Templater syntax `<% ... %>` (see MD-11).
   - Themes and CSS snippets.
   - Workspace layout (`workspace.json`), graph settings, hotkeys.
   - Excalidraw files (`.excalidraw.md`): shown as plain markdown; the drawing itself is not rendered (see Q-MD-6).
7. **Inkstead never changes `.obsidian/`:**
   - Inkstead never edits, moves or deletes anything in `.obsidian/`. The only writes there are synced copies of the same files from your other devices.
   - `.obsidian/` is not indexed and never appears in search results.
   - `.obsidian/` syncs with Inkstead Sync by default as regular files (last writer wins per file), so settings follow you to the next device. Excluded: `workspace*.json`, caches and plugin data (`.obsidian/plugins/*/data.json`, which may hold secrets). See Q-MD-5.
   - Obsidian's `.trash/` folder is not indexed.
   - Paths in `userIgnoreFilters` are kept out of Inkstead's index too.
8. Hidden files and folders (starting with `.`) are not shown or indexed.

**Settings:**
- Follow Obsidian settings: on. Off means Inkstead uses its own settings in the synced `settings` document (SYN-10).
- Include `.obsidian/` in sync: on (per library; exclusions can be changed in `.inksteadignore`).

**Edge cases:**
- Obsidian open at the same time on the same device (Android) or via a cloud folder: outside changes are merged per MD-04. Inkstead never writes within 500 ms of an outside write.
- Obsidian Sync and Inkstead Sync on the same vault: technically works, but both then sync the same files. Turning on Inkstead Sync shows a warning recommending one or the other.
- Vault with 50,000 notes: the index builds in the background with progress; search and links already work for notes that are done.
- Invalid JSON in `.obsidian/app.json`: Inkstead uses its own defaults and says so once.
- File names with characters not allowed on Android or HarmonyOS (such as `:` from macOS): shown with a warning and a suggested rename.
- Right to left: Obsidian 1.14 has an RTL workspace; Inkstead sets direction per paragraph (MD-01), so Arabic vaults work without extra settings.

**Data:** Inkstead only writes to `.inkstead/` (index, CRDT history, cache, its own settings) and to notes the user edits. The vault stays a valid Obsidian vault.

**Platform notes**
- iPad: open the vault with `UIDocumentPickerViewController` (folder) and keep access with a security-scoped bookmark. Vaults in iCloud Drive (Obsidian's default location on iOS) are supported.
- Android: open with `ACTION_OPEN_DOCUMENT_TREE` and persistent permission (`takePersistableUriPermission`). Shared-storage folders used by Obsidian work too.
- HarmonyOS: open with `DocumentViewPicker` (folder) and persistent permission via `fileShare.persistPermission`.

**Done when:**
- Three real test vaults (500, 5,000 and 20,000 notes, with callouts, Bases, templates, daily notes and Arabic notes) open without errors.
- After an hour of editing in Inkstead on one device, `.obsidian/` is byte-identical to before (automated checksum test).
- Obsidian 1.15 then opens the vault without errors and shows all links, tags and properties as before, plus the edits.
- Indexing a 5,000-note vault (500 MB) finishes within 60 seconds on a reference tablet.

---

### MD-22 Local graph

**Goal:** see at a glance how the current note connects to others and jump between them. Obsidian users expect a graph; a local one stays readable on a tablet. From Obsidian (local graph).
**Milestone:** M9

**Behavior**
1. A **Graph** tab in the Backlinks panel (MD-08) shows the current note in the center with its outgoing links and backlinks around it.
2. One hop by default; a toggle shows two hops.
3. Tapping a node opens that note and recenters the graph on it. Long-press shows the title and its link count.
4. Outgoing links and backlinks have different arrowheads. Dead links are hollow nodes. Linked notebooks, PDFs and EPUBs show their file-type icon.
5. Pinch to zoom, drag to pan. The core computes a force-directed layout, so the graph looks the same on every platform.
6. A global vault graph comes after 1.0.

**Settings:**
- Depth: 1 hop (1, 2).
- Show dead links: on.
- Show attachments (images, PDFs, audio): off.

**Edge cases:**
- A note without links shows only itself, with "No links yet".
- More than 200 nodes at two hops: the 200 most-linked are shown with a count of hidden ones.
- Index still building: the graph fills in as notes are indexed.
- Right to left: the layout is direction-neutral; each label follows its title's direction.

**Data:** no storage of its own. Nodes and edges come from the `links` table in the index, same as MD-08. Settings are in the synced `settings` document (SYN-10). Obsidian's `graph.json` is not read.

**Platform notes**
- iPad: SwiftUI `Canvas` in the Backlinks panel; a sheet on phones.
- Android: Compose `Canvas`.
- HarmonyOS: ArkUI `Canvas`.

**Done when:**
- In a 10,000-note vault, a note with 50 neighbors draws its graph within 200 ms on a reference tablet.
- Panning and zooming 200 nodes runs at 60 fps on a reference tablet.
- A newly typed link appears in the graph within 1 second.
- For a test vault, nodes and edges match MD-08's linked mentions and outgoing links exactly.

---

## Decisions

**Q-MD-1 Which parser: comrak, pulldown-cmark or both?**
comrak passes all CommonMark and GFM tests and has wikilinks, math, alerts and footnotes. pulldown-cmark is faster and uses less memory but lacks parts of GFM (extended autolinks, tagfilter). Two parsers risk differences between editor and index.
Decision: comrak only, parsed per block (MD-03). Benchmark in M2. If comrak is more than twice too slow for index building, use pulldown-cmark for the index only, with an equivalence test on 10,000 notes.

**Q-MD-2 Soft line breaks: CommonMark or Obsidian behavior?**
Obsidian shows a single Enter as a line break by default; CommonMark and GFM show it as a space.
Decision: a single line break is shown as a line break by default, like Obsidian and Bear. Strict CommonMark is a setting, and an Obsidian vault follows its `strictLineBreaks` (MD-02). On a tablet people expect Enter to start a new line, and the file stays valid markdown either way.

**Q-MD-3 KaTeX and Mermaid through a hidden web view or native?**
Native math renderers exist (SwiftMath, for example), but not on all three platforms, and none for Mermaid.
Decision: one render service per platform on the system web view (WKWebView, Android WebView, ArkWeb) with bundled KaTeX and Mermaid, no network, and a cache. Formulas and diagrams then look the same everywhere.

**Q-MD-4 Where do handwriting blocks and attachments go?**
Options: an `_ink/` folder next to the note, one central attachments folder, or Obsidian's setting.
Decision: in a vault, follow Obsidian's attachment folder; in an Inkstead library, `_ink/` next to the note. Always keep the SVG next to the `.inkj` file so other apps show the drawing.

**Q-MD-5 Should `.obsidian/` sync with Inkstead Sync?**
Including it helps people who use Obsidian on several devices, but clashes with Obsidian Sync and with per-device settings.
Decision: `.obsidian/` syncs by default as regular files (last writer wins per file), minus `workspace*.json`, caches and plugin data, same as Q-SYN-7. Settings should follow you to the next device. A per-library switch turns it off, and turning on Inkstead Sync in a vault that uses Obsidian Sync shows a warning (MD-21).

**Q-MD-6 Show Excalidraw drawings from Obsidian?**
Many vault users draw with the Excalidraw plugin. The format is documented JSON inside a `.excalidraw.md`.
Decision: not in 1.0. After 1.0, show them read-only; it's a good bridge for Obsidian users moving to a pen app.

**Q-MD-7 Should Inkstead have a graph view?**
Obsidian has one; Niman deliberately doesn't. The feature list doesn't mention it.
Decision: a local graph in 1.0 (MD-22, M9): the current note with its outgoing links and backlinks, one or two hops, tap to open. A global vault graph after 1.0. Obsidian users expect some graph, the local one is cheap and useful, and the global one rarely is.

**Q-MD-8 Recognize Arabic prefixes in unlinked mentions?**
In Arabic, `ال`, `و` and `ب` attach to words, so a literal search misses the title.
Decision: not in 1.0 (same as Obsidian). After 1.0, an optional light Arabic stemmer in the core, with a test set from a native speaker.

**Q-MD-9 At what size do large-file mode and the segmented CRDT kick in?**
A single 250 MB Yrs text uses a lot of memory and makes the first sync large. Segments make merging more complex.
Decision: 20 MB threshold, 4 MB segments as Yrs subdocuments, re-split only when all devices are caught up. Test with 25, 100 and 250 MB files in M2b before fixing the threshold.

**Q-MD-10 How far do we go with the Bases expression language?**
Obsidian extends Bases every release, so full parity is a moving target.
Decision: fix the MD-19 subset for 1.0 with a clear notice for unknown expressions, and update quarterly based on the functions most used in community examples.
