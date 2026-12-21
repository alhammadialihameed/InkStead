# Inkstead core

The Rust core shared by the iPadOS, Android and HarmonyOS apps: the library folder, the ink format, the CRDT document model, Markdown parsing and rendering, and search. The file formats are specified in [docs/formats/ink-format.md](../docs/formats/ink-format.md) and [docs/formats/library-format.md](../docs/formats/library-format.md).

## Crates

| Crate | What |
|---|---|
| `crates/inkstead-core` | Library on disk (tree, trash, `.inksteadignore`), `.inkj` and `book.json`, Yrs documents for notebooks, pages and notes, per-device CRDT log, Markdown (comrak), links and tags, the SQLite search index. |
| `crates/inkstead-ffi` | UniFFI bindings (proc-macro style) for Swift and Kotlin. Library name `inkstead_ffi`. |
| `crates/inkstead-ohos` | N-API bindings for ArkTS through ohos-rs (`napi-ohos`). Library name `inkstead_ohos`. |
| `crates/uniffi-bindgen` | The `uniffi-bindgen` command, in its own crate so its dependencies stay out of the app libraries. |

All four are default workspace members. `inkstead-ohos` compiles on Linux and macOS (the N-API symbols are resolved by the HarmonyOS runtime when the library is loaded), so `cargo clippy` checks it everywhere. Its test binary cannot link outside HarmonyOS, so the crate has `test = false`. Building the real `.so` needs the OpenHarmony NDK (see below).

The toolchain is pinned in `rust-toolchain.toml` (Rust 1.97.0); the minimum supported version is 1.89 (comrak and rusqlite need it). Dependencies are pinned with `=` in the workspace `Cargo.toml`, and `Cargo.lock` is committed. M2 added `comrak` 0.59.0 (Markdown, no default features), `rusqlite` 0.41.0 with `bundled` (SQLite with FTS5, compiled from C by the `cc` crate), `unicode-normalization` 0.1.26 (NFC and folding) and `yaml-rust2` 0.13.0 (front matter, no default features). M2b added `dryoc` 2.0.0 (libsodium primitives in Rust), `blake3` 1.8.7 (pure), `zstd` 0.14.0 (no default features), `similar` 3.2.0 (text diffs), `tokio` 1.54.1, `tokio-tungstenite` 0.28.0, `rustls` 0.23.35 and `reqwest` 0.12.28 (all TLS through rustls with the `ring` provider and the webpki root list, no aws-lc and no OpenSSL), `futures-util` 0.3.31, and the path crate `inkstead-sync-proto` from `../proto`. M3 added `rustybuzz` 0.20.1 (text shaping, pure Rust, with `ttf-parser` 0.25.1) and `unicode-bidi` 0.3.18 for the core's text PDFs. M5 speech added `cc` 1.10.0 as a build dependency of `inkstead-core`, used only with the `whisper` and `llama` features to compile the whisper.cpp and llama.cpp shims (it was already in the lock file through the bundled SQLite).

## Checks

```sh
cd core
cargo fmt --all --check
cargo clippy --workspace --all-targets -- -D warnings
cargo test
```

The tests cover stroke outlines (widths per pen, pressure simulation, tilt, loops, transforms, speed), the erasers, lasso, transforms and 1,000-step undo/redo, page operations, templates, bookmarks, SVG previews, the pen box, ids, order keys, point encodings, the `.inkj` and `book.json` round trip (byte for byte), the CRDT log (torn and damaged records), opening a library, listing, creating notebooks and notes, adding, erasing, recoloring and moving strokes, saving and reloading, importing files when the log is missing, keeping unknown fields, and two devices editing apart and merging (strokes, a concurrent move and recolor, new pages, a title change, and a Markdown note), ending with byte-identical files on both.

M2 tests (`crates/inkstead-core/tests/m2.rs` and unit tests in the modules) cover the tree (listing, sorting, hidden and ignored entries, companions), create, rename (case only, notebook titles) and move, link updates in both link forms after renames and moves of notes and folders, the trash (restore to the original folder and to the root when it is gone, purge, entries without JSON), the query syntax, nested tags, NFC names, Markdown spans, HTML, properties, backlinks and unlinked mentions, open notes following a rename, stale CRDT history at a reused path, and that no SQLite file ever appears in the library folder.

M2b tests: `tests/external.rs` (edits, renames, moves, deletes and new files made outside the app, with the app open and closed) and `tests/sync.rs`, which start the real server and cover live sync between two and three devices, offline merges (concurrent edits, rename against move, a move cycle, delete against edit, a file changed outside), pairing, revoking and recovery. `tests/sync.rs` builds the server with `cargo build --locked --manifest-path ../sync-server/Cargo.toml --target-dir target/sync-server` the first time (or uses `SYNC_SERVER_BIN`).

M5 speech tests: `tests/speech.rs` records voice notes (the Markdown blocks, short and cancelled notes, crash repair, one recording at a time), queues and runs transcription with a stand-in engine and diarizer (waiting for a model, decoding first, pieces at pauses, the repetition filter, speakers, pausing, cancelling, the transcript in the message and in the recording's metadata), edits, searches and exports transcripts, and checks the model list against the device's memory; the unit tests in `src/speech/` cover WebVTT in and out, word alignment after edits, speaker turns, the speech detector, the conversation blocks and signed model lists.

Benchmark (ignored by default):

```sh
cargo test --release -p inkstead-core --test m2 -- --ignored --nocapture bench_index_10000_notes
```

On the Linux container: full index of 10,000 notes 1.7 s, reindex with nothing changed 29 ms, a search 19 ms, quick switch 12 ms, backlinks 8 ms, spans of a 70 KB note 0.6 ms.

## API exported to the apps (M0)

Swift (module `InksteadCore`, built on the Clang module `InksteadFFI`) and Kotlin (package `org.inkstead.core`):

| Rust | Swift | Kotlin | Throws |
|---|---|---|---|
| `core_version() -> String` | `coreVersion() -> String` | `coreVersion(): String` | no |
| `open_library(path) -> InkLibrary` | `openLibrary(path:) throws -> InkLibrary` | `openLibrary(path): InkLibrary` | yes |
| `open_library_as_device(path, device_id) -> InkLibrary` | `openLibraryAsDevice(path:deviceId:) throws` | `openLibraryAsDevice(path, deviceId)` | yes |
| `new_device_id() -> String` | `newDeviceId()` | `newDeviceId()` | no |
| `InkLibrary.list_notebooks() -> Vec<NotebookSummary>` | `listNotebooks() throws -> [NotebookSummary]` | `listNotebooks(): List<NotebookSummary>` | yes |
| `InkLibrary.create_notebook(title) -> NotebookSummary` | `createNotebook(title:) throws` | `createNotebook(title)` | yes |
| `InkLibrary.id()`, `name()`, `device_id()` | `id()`, `name()`, `deviceId()` | same | no |

- `NotebookSummary` is a record: `id: String`, `title: String`, `kind: NotebookKind`, `modified_ms: i64` (`modifiedMs` in Swift and Kotlin; Unix milliseconds).
- `NotebookKind` is `ink` (a `Name.ink/` notebook) or `markdown` (a `.md` note). `list_notebooks` returns both kinds, newest first.
- Errors are `InksteadError` in Swift and `InksteadException` in Kotlin, with the cases `Io`, `Format`, `NewerVersion`, `NotFound`, `InvalidArgument` and `Sync`. Each carries `detail: String`, a readable English message. In Kotlin the exception's `message` is the generated `detail=<text>`; show `detail` to people.
- `open_library` throws when the folder cannot be created or read (`Io`), when the path is a file (`Io` or `InvalidArgument`), when `.inkstead/library.json` is damaged (`Format`) or newer (`NewerVersion`). It creates the folder and `.inkstead/` when they are missing.
- `list_notebooks` throws only when a folder in the library cannot be listed (`Io`). Damaged notebooks are skipped, not reported.
- `create_notebook` throws on write errors (`Io`).
- `InkLibrary` is thread-safe. Since M2 it is not one big lock: tree changes are serialized, the index has its own lock, and notes and pages lock themselves.
- Device id: apps should call `new_device_id()` once per installation, keep the value in app-private storage and open with `open_library_as_device`. `open_library` falls back to an id stored in `.inkstead/local/device.json`, which is fine for the M0 shells but wrong once a library syncs through a cloud folder.

ArkTS gets the same API through N-API, with camelCase names; see `crates/inkstead-ohos/index.d.ts`. `kind` is the string `"ink"` or `"markdown"`, `modifiedMs` a number, and failures throw an `Error` whose `message` is the detail text.

## API added in M1

Same naming rules (Swift and Kotlin camelCase; ArkTS through `crates/inkstead-ohos/index.d.ts`). Records: `PenTool` (`ballpoint`, `fountain`, `pencil`, `highlighter`), `InkPoint`, `StrokeStyle`, `StrokeView`, `Rect`, `PageSummary`, `PenPreset`, `PageChange`, `Affine`.

| Call | What it does |
|---|---|
| `stroke_outline(style, points) -> [f32]` | Outline of the stroke being drawn, from the points so far. Equal to the committed stroke's outline for the same points. |
| `builtin_templates() -> [String]` | `blank`, `lined`, `dotted`, `grid`. |
| `InkLibrary.open_notebook(id) -> InkNotebook` | Throws `NotFound` for an unknown id. |
| `InkLibrary.pen_presets()`, `set_pen_presets(list)` | The pen box. Six defaults until it is first saved; at most 24; new presets pass an empty id. |
| `InkNotebook.id()`, `title()`, `pages()` | `pages()` lists the pages that are not deleted, in order. |
| `InkNotebook.add_page(at, template)`, `move_page(from, to)`, `duplicate_page(id)`, `delete_page(id)`, `set_template(id, template)`, `set_bookmark(id, on)` | Page operations; each writes `book.json`. Positions count from 0. |
| `InkNotebook.open_page(id) -> InkPage` | Opening the same page twice gives objects sharing one state. |
| `InkNotebook.page_svg(id) -> String` | The saved SVG preview (written first if missing). |
| `InkPage.summary()`, `strokes()` | Strokes in draw order, highlights first. |
| `InkPage.add_stroke(style, points) -> StrokeView` | Commits a stroke. |
| `InkPage.erase_strokes_at(path, radius)`, `erase_partial(path, radius)` | Whole-stroke and precise eraser for one eraser motion (radius in pt). |
| `InkPage.select_lasso(polygon) -> [String]` | Strokes with at least 60 % of their points inside. |
| `InkPage.transform(ids, m)`, `delete(ids)` | Lasso edits. Call `transform` once when the gesture ends. |
| `InkPage.undo()`, `redo()`, `can_undo()`, `can_redo()` | Per page, in memory, unlimited (oldest steps go above 64 MB). |
| `InkPage.save()` | Writes the CRDT log, the `.inkj` and the `.svg`. Call it debounced, off the main thread, and when the app pauses. |

Conventions:

- `InkPoint`: `x`, `y` in pt from the top left; `pressure` 0 to 1 (negative or NaN when the pen has none); `altitude` in radians, 0 flat to pi/2 upright (negative or NaN when unknown); `azimuth` in radians clockwise from the page's +x axis (NaN when unknown); `t_ms` since the stroke started. The core rounds to the file's units before computing anything, so live and stored strokes match.
- `StrokeView.outline` is a closed polygon `x0, y0, x1, y1, ...` in page pt. Fill it with the nonzero winding rule in `style.color` at `opacity` (on top of the color's alpha). The pencil grain is the app's job.
- Every edit, eraser motion and transform is one undo step and returns a `PageChange`: remove `removed`, then draw `added`. A moved stroke is in both.
- Stroke geometry, template geometry and the SVG preview are specified in [ink-format.md](../docs/formats/ink-format.md#stroke-geometry-formulas-1-and-2) and [library-format.md](../docs/formats/library-format.md#templates).

Errors as in M0. `InkPage` methods other than `add_stroke`, `summary` and `save` do not throw; ids that are not on the page are ignored.

## API added in M2

Same naming rules. Paths are item paths: relative to the library root, `/` between names, `""` for the root, NFC (see [library-format.md](../docs/formats/library-format.md#item-paths-and-names)). Text offsets are UTF-16 code units.

Records and enums: `ItemKind` (`folder`, `notebook`, `note`, `file`), `LibraryItem` (`path`, `name`, `kind`, `parent`, `modified_ms`, `created_ms`, `size`, `child_count`, `notebook_id`), `SortField` (`name`, `modified`, `created`, `size`, `kind`), `SortOrder` (`field`, `ascending`, `folders_first`), `TrashEntry` (`id`, `name`, `kind`, `original_parent`, `trashed_ms`, `days_left`), `IndexStatus` (`indexed`, `total`, `ready`), `SearchHit` (`path`, `title`, `kind`, `snippet`, `line`), `LinkRef` (`source_path`, `source_title`, `line`, `context`), `TagCount` (`tag`, `count`), `NoteProperty` (`key`, `value`), `MdSpanKind`, `MdSpan` (`start`, `end`, `kind`, `level`).

| Call | What it does |
|---|---|
| `InkLibrary.list_folder(path, sort)`, `item(path)` | One folder's visible items, sorted; one item. |
| `create_folder(parent, name)`, `create_note(parent, title)`, `create_notebook_in(parent, title)` | New items; a taken name gets ` (2)`. |
| `rename_item(path, new_name)` | Refused when the name is taken. Updates links. |
| `move_item(path, new_parent)` | A taken name gets ` (2)`. Updates links. |
| `import_file(source_path, parent)` | `.md`, `.markdown`, `.txt` become notes; other files are copied. |
| `trash_item(path)`, `list_trash()`, `restore_trash(id)`, `delete_trash(id)`, `empty_trash()`, `purge_trash(days) -> u32` | The trash. Restore goes to the root when the original folder is gone. Call `purge_trash(30)` at start. |
| `open_note(path) -> InkNote` | One shared instance per path while it is alive; it follows renames and moves (read `path()` again after one). |
| `InkNote.path()`, `title()`, `text()`, `replace(start, len, text)`, `set_text(text)`, `undo()`, `redo()`, `can_undo()`, `can_redo()`, `save()` | Editing. `replace` throws `InvalidArgument` outside the text. `set_text` stores the smallest change. Undo covers only edits made through this object. `save` writes the log and the `.md` and updates the index. |
| `attach_index(cache_dir) -> IndexStatus` | Puts `index.sqlite` in an app-private folder; refused inside the library. Without it the index lives in memory. |
| `reindex() -> IndexStatus`, `index_status()` | Brings the index up to date (reads only changed files). Blocking: call it off the main thread at start and after the app returns to the foreground; `index_status()` can be polled from another thread meanwhile. |
| `search(query, limit) -> [SearchHit]` | Full text. `snippet` marks matches with U+0002 ... U+0003. `line` counts from 0. |
| `quick_switch(query, limit)`, `mark_opened(path)`, `recent(limit)` | Fuzzy name match with a bonus for recent items; an empty query gives the recent list (at most 200 kept). |
| `backlinks(path)`, `unlinked_mentions(path) -> [LinkRef]` | `line` counts from 0; `context` is the line's text. |
| `resolve_link(target, from_path) -> String?` | Obsidian rules; `|label` and `#anchor` are ignored. |
| `tags() -> [TagCount]`, `items_with_tag(tag)` | Parents of nested tags are counted and listed too. |
| `InkLibrary.markdown_html(text, note_path)` | Reading view HTML with links and embeds resolved in this library. |
| `markdown_spans(text) -> [MdSpan]` | Style ranges for the editors. `level` is the heading level, else 0. |
| `markdown_html(text, note_path)` (free function) | Same as the method, for the library opened last (plain rendering when none is open). Prefer the method. |
| `note_properties(text) -> [NoteProperty]` | Front matter properties in order; a list or map value comes as JSON text. Invalid YAML gives none. |

Query syntax: words are ANDed and match whole words without case or accents (`cafe` finds `Café`); `"exact phrase"`; `a OR b`; `-word` excludes; `pre*` is a prefix; `tag:biology` (with its children), `path:Courses` or `folder:Courses`, `kind:note|notebook|file` (also `md`, `markdown`, `ink`), `title:word`. Title matches rank above body matches.

HTML: the core emits `<a href="inkstead://open?path=<path>&anchor=<anchor>">` for links that resolve, `inkstead://open?create=<target>` for ones that do not (class `internal-link unresolved`), `inkstead://tag/<tag>` for tags, `file://` URLs for embedded images, and note embeds inline up to three levels. Raw HTML in notes is shown as text, never run. Obsidian block ids (` ^id` at the end of a paragraph, or a line that is only `^id`) are hidden and become `<a class="block-id" id="^id"></a>`. The apps add their own CSS and intercept the `inkstead:` scheme.

## API added in M2b (sync)

Records and enums: `SyncState` (`off`, `connecting`, `online`, `offline`, `error`), `SyncStatus` (`state`, `server`, `pending`, `last_synced_ms`, `device_count`, `message`), `DeviceInfo` (`id`, `name`, `platform`, `last_seen_ms`, `this_device`), `PairingOffer` (`qr_payload`, `code`, `expires_ms`), `Handoff` (`path`, `page_id`, `device_name`, `at_ms`), `TextEdit` (`start`, `len`, `text`, UTF-16), `ChangeKind` (`tree`, `document`, `status`, `settings`, `handoff`), `LibraryChange` (`kind`, `path`). Callback interface `LibraryObserver.on_change(change)` (in ArkTS a function).

| Call | What it does |
|---|---|
| `open_library_with(path, app_data_dir, device_id?)` | Opens with the cache and sync keys in app-private storage; restarts sync if it was on. Use this from M2b on. |
| `join_library(offer, server_url?, target_dir, app_data_dir, device_name, platform)` | Joins with the QR payload, or the typed code plus `server_url`. Blocking (a Promise in ArkTS). |
| `recover_library(recovery_code, server_url, target_dir, app_data_dir, device_name, platform)` | Brings a library back with its recovery code. Blocking (a Promise in ArkTS). |
| `InkLibrary.set_observer(observer?)` | Changes, on a core thread (the JS thread in ArkTS). |
| `sync_status()`, `enable_sync(server_url, device_name, platform)`, `disable_sync()` | `server_url` may be an invite link. `platform`: `ios`, `ipados`, `android`, `harmonyos`. |
| `pairing_offer()`, `devices()`, `revoke_device(id)`, `recovery_code()` | Adding and removing devices; the recovery code to show once. |
| `set_online(bool)`, `pause()`, `resume()`, `sync_now()` | From reachability and the app lifecycle. `resume()` also reads changes made outside the app. |
| `setting(key)`, `set_setting(key, json)` | Synced settings (JSON strings). The pen box syncs too. |
| `set_position(path, page_id?)`, `handoff()` | Continue where you left off. |
| `InkNote.take_remote_edits() -> [TextEdit]` | After a `document` change: apply in order to the text view. |
| `InkPage.take_remote_change() -> PageChange` | After a `document` change for the notebook: what to redraw. |

`open_notebook` now returns one shared notebook per id while it is open, so changes from other devices reach it. How the client syncs, what it stores and the deviations from the brief: [sync-client.md](../docs/formats/sync-client.md).

## API added in M2b part 2 (LAN and cloud sync)

Records and enums: `Transport` (`server`, `lan`, `googledrive`, `dropbox`, `onedrive`), `CloudProvider` (`googledrive`, `dropbox`, `onedrive`; OneDrive from M8), `CloudAuthRequest` (`url`, `state`), `LanPeer` (`device_id`, `name`, `connected`). `SyncStatus` gains `transports` (connected now) and `lan_peers`. Callback interface `LanAdapter` with `start_advertising(service_name, port, txt)`, `stop_advertising()`, `start_browsing()`, `stop_browsing()` (in ArkTS a plain object with these four methods; `txt` is a plain object). Service type `_inkstead._tcp`.

| Call | What it does |
|---|---|
| `enable_sync("", device_name, platform)` | Sync without a server (LAN and cloud folders). `"lan"` means the same. |
| `InkLibrary.set_lan_adapter(adapter?)` | The app's Bonjour, NSD or mDNS. |
| `lan_service_found(service_name, host, port, txt)`, `lan_service_lost(service_name)` | What browsing found. |
| `set_lan_enabled(bool)`, `lan_enabled()`, `lan_peers()` | LAN sync per device, on by default. |
| `pairing_offer()` | Without a server: a QR code naming this device's addresses (`s=lan`); `start_join` takes it. |
| `cloud_auth_start(provider, client_id, redirect_uri) -> CloudAuthRequest` | Open `url` in the browser. |
| `cloud_auth_finish(redirect_url, device_name, platform) -> SyncStatus` | Syncs through the provider; turns sync on first when it was off. Blocking (a Promise in ArkTS). |
| `disable_cloud_sync(provider)` | Stops on this device; the files stay. |
| `cloud_auth_start_for_join(provider, client_id, redirect_uri)` | Sign-in on a new device. |
| `start_join_from_cloud(provider, client_id, redirect_url, target_dir, app_data_dir, device_name, platform) -> JoinPending` | Leaves a join request in the folder; the other device answers through `pairing_request()` and `answer_pairing(id, accept)`. Blocking (a Promise in ArkTS). |

Formats: [lan-sync.md](../docs/formats/lan-sync.md), [cloud-sync.md](../docs/formats/cloud-sync.md).

### OAuth client ids

The core has no client ids built in; the apps pass them to `cloud_auth_start`, `cloud_auth_start_for_join` and `start_join_from_cloud`, with the redirect URI for each call. When an app build has no id for a provider it shows the option disabled with "Not configured in this build" (the core answers an empty id with "... is not configured in this build"). To get the ids:

- **Google Drive**: a Google Cloud project with the Drive API on, the scope `https://www.googleapis.com/auth/drive.appdata` on the consent screen, and an OAuth client per app (iOS: bundle id; Android: package name and signing certificate SHA-1; HarmonyOS: an installed-app client with a custom-scheme redirect).
- **Dropbox**: an app in the Dropbox App Console with "Scoped access" and "App folder", the permissions `files.content.read` and `files.content.write`, and each app's redirect URI added. PKCE needs no app secret.
- **OneDrive**: an app registration in Microsoft Entra for personal and work or school accounts, a "Mobile and desktop applications" platform with each app's redirect URI, and the delegated Graph permissions `Files.ReadWrite.AppFolder` and `offline_access`. No secret.

Each app keeps its ids in its build settings (see the app's README); they are not secrets, but forks must use their own.

## API added in M3 (PDF and EPUB)

Pages count from 0; rectangles are PDF points from the top left of the visible page; EPUB hrefs are zip paths; for EPUBs `cfi` carries a Readium Locator as JSON. Formats: [annotation-format.md](../docs/formats/annotation-format.md).

| Call | What it does |
|---|---|
| `InkLibrary.open_document(path) -> InkDocument` | A PDF or EPUB; one shared object while it is open. |
| `import_web_page(url, html, parent)`, `set_document_meta(path, keys, values)`, `web_page_markdown(url, html)` | DOC-12: the core's text-PDF route (written by the core itself, so it works without PDFium), or metadata for a PDF the app made itself. |
| `document_thumbnail(path, max_px)` | First PDF page as PNG, or the EPUB cover. |
| `set_pdfium_library_path(path?)`, `pdf_engine_available()` | Where PDFium is, set before anything opens a PDF: it is then loaded only from there, and an error names the path when that fails. Without a path, Android finds its own `libpdfium.so` by name, and iOS only looks in the app bundle. |
| `InkDocument.kind/title/page_count/page_size/is_rtl/can_copy/page_label/outline` | Reading. |
| `page_text(page)`, `search(query, limit)` | Lines with one rect per character (empty when copying is not allowed), hits with `\u{2}..\u{3}` snippets. |
| `render_page(page, scale)`, `render_tile(page, scale, rect)` | PNG through PDFium (Android display, thumbnails). |
| `open_ink_page(page) -> InkPage`, `margin(page)`, `set_margin(page, width)` | Ink in `File.pdf.ink/` and the extra margin. |
| `highlights()`, `add_highlight(...)`, `add_annotation(kind, ...)`, `update_highlight`, `delete_highlight` | DOC-03, DOC-09. |
| `bookmarks()`, `add_bookmark`, `remove_bookmark` | DOC-04. |
| `form_fields(page)`, `set_form_value(id, value)` | DOC-15. |
| `export_pdf(dest, flatten)` | DOC-06: ink, highlights, margins and form values. The margin enlarges the page on each side in `margin` (`left`, `right`, `top`, `bottom`, in visible points, also on pages with `/Rotate`), with its paper (`lines`, `grid`, `dots`; `blank` draws nothing) as page content. |
| `excerpt(page, rect, png, note_path)` | DOC-10. |
| `epub_position`, `set_epub_position`, `reading_page`, `set_reading_page`, `epub_toc`, `epub_resource` | Position and the EPUB's files. |
| `set_language`, `annotations_markdown`, `save`, `close_document` (`close` on HarmonyOS) | The Markdown file. |
| `set_page_size(page, w, h)` | Builds without PDFium (HarmonyOS): page sizes from PDF Kit. |

`set_document_meta(path, keys, values)` (Swift `setDocumentMeta(path:keys:values:) throws`, Kotlin `setDocumentMeta(path, keys, values)`, ArkTS `setDocumentMeta(path: string, keys: string[], values: string[]): void`): for a PDF the app made itself, after `import_file`. Keys `source-url`, `saved`, `author`, `published` (a full-page web save, `saved` in UTC like `2026-10-27T10:00:00Z`) and `source-original`, `conversion-method` (an Office conversion, DOC-11); other keys are ignored. It writes them into the front matter of `File.pdf.md`, creating the file when it does not exist yet; a later call replaces the values it names. Throws `InvalidArgument` when the two lists differ in length, `NotFound` or `InvalidArgument` when the path is not a PDF or EPUB.

`import_office(path, parent)` (Kotlin `importOffice(path, parent)`, ArkTS `importOffice(path: string, parent: string): LibraryItem`), DOC-11 on Android and HarmonyOS: the text of a Word, Excel or PowerPoint file as a text PDF `Name.pdf` in `parent`, with `source-original: Name.docx` and `conversion-method: inkstead-text` in its `.pdf.md`. The original is not copied; the apps import it next to the PDF. `document/office/` reads `.docx`, `.xlsx`, `.pptx` (and the macro and template variants) as zips of XML with `zip` and `roxmltree`, and `.doc`, `.xls`, `.ppt` (Office 97 to 2003) with its own compound file reader. The format comes from the bytes, not the name.

- Word: headings from the paragraph styles (by style name, so localized style ids work, and through `basedOn`) or from short bold paragraphs of 14 pt and more; list items, quotes, tables as rows, text boxes once. Deleted text and field codes are left out. A `.doc` gives paragraphs and table rows, without headings (styles are not read). Footnotes, headers and footers are not converted.
- Excel: one page per visible worksheet with its name as heading; cells keep their columns; dates and percentages follow the number format (dates as `YYYY-MM-DD`); formulas show their saved result. At most 200,000 cells per file.
- PowerPoint: one page per shown slide with `n / total`, the title first, bullets, tables and speaker notes (as quotes). A `.ppt` gives the placeholder text and text boxes.
- Not converted, each with a fixed message after `invalid argument: `: `office: the file is password protected`, `office: this kind of file cannot be converted` (OpenDocument, RTF, Word 95, Excel 95, files over 200 MB), `office: the file is damaged or not an Office file`, `office: the file has no text to convert`.

Why the core: neither Android nor HarmonyOS has a system component that lays out Office files offline, LibreOffice is far too large to ship in an app, and no license-compatible Rust library renders them. Reading the text in the core gives both apps the same, tested result without a network. The price is the layout: fonts, colors, pictures and charts of the original are not in the PDF, which is why the original stays next to it. The iPad keeps its WebKit route, which prints the file's own layout. The tests read the files in `tests/fixtures/office/`, written by `make_fixtures.py` there from the format specifications and by macOS `textutil`.

The text PDF of `import_web_page` and `import_office` (`pdf/layout.rs`, `pdf/font.rs`): A4 pages in Inkstead Text Regular (`assets/fonts/`, the apps' reading font, SIL OFL 1.1; Literata with Markazi Text's Arabic), embedded as a subset CIDFontType2 with `/Identity-H` and a `/ToUnicode` CMap, so the text is searchable and copyable. Lines are laid out with the Unicode bidi algorithm (`unicode-bidi` 0.3.18) and shaped with `rustybuzz` 0.20.1 (HarfBuzz in Rust), so Arabic joins and gets its ligatures; right-to-left paragraphs are right aligned; headings are set in the same font with a stroke instead of a bold file. Table rows are set in equal columns (more than eight cells in a row become one line), and a slide or sheet starts a new page. Text only (no images); characters the font lacks (emoji, CJK) show as empty boxes. PDFium reads a left-to-right run inside an Arabic line back word by word ("42 Cell" for "Cell 42"); searching single words works.

PDFium: `scripts/fetch-pdfium.sh` downloads bblanchon/pdfium-binaries `chromium/7881` (checksums pinned). `build-android.sh` copies `libpdfium.so` into each ABI folder next to `libinkstead_ffi.so`; `build-apple.sh` also writes `target/apple/PDFium.xcframework` (a dynamic framework to embed; the core loads `@rpath/PDFium.framework/PDFium`). The OHOS build leaves the `pdfium` feature off. PDF tests: `scripts/fetch-pdfium.sh && INKSTEAD_PDFIUM=$PWD/target/pdfium/linux-x64/lib/libpdfium.so cargo test --features inkstead-core/pdfium`. Only the core's own unit tests read `INKSTEAD_PDFIUM`; the integration tests pass its path to the core themselves (`tests/common/pdfium.rs`), and shipped code never reads it. Without the variable the PDF tests print SKIPPED (add `-- --nocapture` to see it) unless the core finds PDFium itself. With it, they fail when PDFium can't be loaded.

## API added in M5 (handwriting and OCR)

The platform engine (Vision on iPad, ML Kit on Android) comes in as the callback interface `TextRecognizerAdapter`: `info()` (engine id such as `apple-vision`, version, and whether it reads an `Image` or `Ink`), `languages()`, and `recognize_image(width, height, pixels, langs, context, printed)` (8-bit gray, row by row) or `recognize_ink(traces, langs, context)` (points in pt with Unix milliseconds). Both return `RecognizerOutput { words, error }`; word boxes are image pixels or page pt. The core draws the strokes, turns tilted writing level, maps the words back to page boxes and strokes and orders them per line and direction. Formats: [recognition-format.md](../docs/formats/recognition-format.md).

| Call | What it does |
|---|---|
| `InkPage.recognize_selection(ids, platform, settings) -> RecognizedText` | AUD-12 "To text" on a lasso selection. Nothing is stored. |
| `InkPage.recognize_for_search(platform, settings)` | Background recognition of the whole page; stores `p-<ULID>.text.json` unless the stored result is current. |
| `InkPage.recognized_text(ignore_marks)` | The stored result, with `current` false when the page changed since. |
| `InkNotebook.pages_to_recognize(ignore_marks)` | Pages whose result is missing or stale, for the background queue. |
| `InkLibrary.ocr_page(path, page, unit, width, height, image_width, image_height, pixels, platform, settings)` | AUD-13 OCR of a page the app rendered (`pt` for a PDF page, `px` for an image); stores `<file>.ocr.json`. |
| `ocr_plan(path, page_count, open_page, text_layer)`, `ocr_progress(...)`, `ocr_text(path, page)` | Pages still to do (open page first), "12 of 40 pages", and a page's text. |

`RecognizeSettings { langs, ignore_marks, core_only, context }`. Every call that recognizes blocks until the engine answers: call it off the main thread. Until the core engine (PaddleOCR) is built in with the model download of AUD-09, `core_only` gives `NotFound`, and the platform engine is used even for languages it does not list. `RecognizedText.looks_like_math` says when to offer math recognition (AUD-18); `OcrPageText.handwritten` when a scan should go the handwriting route.

HarmonyOS: Core Vision Kit answers with a promise, so the calls are split. `InkPage.prepareSelection(ids, input, settings)` and `prepareForSearch(input, settings)` (null when current) return a `TextRecognition` with `image()`, `imageWidth`, `imageHeight` or `traces()`; the app runs `textRecognition.recognizeText` and calls `finish(engine, words)`. OCR: `InkLibrary.finishOcrPage(input, pixels, engine, words, langs)`; `ocrPlan`, `ocrProgress` and `ocrText` as above.

Recognized text syncs as blobs (see [sync-client.md](../docs/formats/sync-client.md)); `X.<ext>.ocr.json` is hidden from listings.

## API added in M5 (audio recorded with the pen)

Times are milliseconds within a recording, pauses left out. The app owns the microphone and the AAC encoder (AAC-LC, 48 kHz mono) and writes ADTS frames to the chunk file the core names; the core keeps the clock, stamps new ink and turns the chunks into `r_<ULID>.m4a` on stop. Format: [audio-format.md](../docs/formats/audio-format.md).

| Call | What it does |
|---|---|
| `InkLibrary.start_recording(notebook_id, title, bitrate, page_id?) -> RecordingStart` | AUD-01. `bitrate` 48000, 64000 or 128000. Returns the id, the first chunk path and `chunk_ms` (30 minutes). One recording per device. |
| `pause_recording`, `resume_recording`, `recording_status`, `interrupt_recording(reason)` | The clock; an interruption logs an `interrupted` event and pauses (AUD-04). |
| `mark_recording(label)`, `label_recording_mark(at_ms, label)`, `recording_page(page_id)`, `recording_route_change(to)` | Events. |
| `next_recording_chunk()` | Path of the next chunk, after `chunk_ms` of audio. |
| `stop_recording() -> RecordingInfo`, `cancel_recording()` | Stop joins the chunks into an M4A (frames copied, not re-encoded) and writes the metadata. |
| `repair_recordings() -> [RepairedRecording]` | At launch: leftover chunks up to the last whole frame become recordings. |
| `audio_stamp(notebook_id, duration_ms)` | The stamp an item made now would get; page editors stamp new strokes, shapes and objects by themselves. |
| `start_write_along`, `update_write_along(position_ms, playing, rate)`, `stop_write_along` | AUD-06: new ink gets the playback position of an imported recording. |
| `import_recording(notebook_id, path, title)` | M4A (AAC-LC) or ADTS-AAC, kept as it is. |
| `delete_recording(notebook_id, rec, remove_timestamps) -> TrashEntry` | To the library trash; `restore_trash` brings it back. |
| `audio_usage()`, `playback_position(rec)`, `set_playback_position(rec, at_ms)` | AUD-06 manage, AUD-05 positions (synced with the settings). |
| `InkNotebook.recordings`, `recording_sizes`, `audio_path(rec)`, `rename_recording`, `label_mark` | The notebook's recordings. |
| `audio_replay`, `set_audio_replay(settings)`, `recording_moments(rec)`, `clear_audio_timestamps(rec)` | AUD-03 settings (`audioReplay` in `book.json`), page turns for "Follow page", removing stamps. |
| `InkPage.stamped_items`, `audio_hit(x, y, lead_ms)`, `audio_replay(rec, t_ms, settings)`, `partial_outline(stroke_id, points)` | AUD-02 tap within 12 pt; AUD-03 per-item visibility, opacity, highlight and points to draw, and the outline of a stroke drawn up to that point. |
| `audio_time_link(notebook_path, rec, ext, at_ms)`, `parse_audio_time_link(link)`, `follow_page(moments, t_ms)` | Time links (`[[Biology.ink/audio/r_….m4a#t=754\|12:34]]`) and the page at a time. |

## API added in M5 (speech: voice notes, transcripts, models)

Recordings are named by their library path: `Courses/Biology.ink/audio/r_<ULID>.m4a` for a notebook recording, `Voice notes/audio/2026-10-25 091402.m4a` for a voice note. Times are milliseconds within the recording. Formats: [transcript-format.md](../docs/formats/transcript-format.md).

The speech engine is an adapter (`speech::SpeechEngine`): whisper.cpp built into the core with the `whisper` feature (`src/speech/whisper.rs`, a small C layer in `csrc/whisper_shim.c`), or an engine the app brings as the callback interface `SpeechEngineAdapter` (`engine_id()`, `transcribe(samples, request) -> SpeechEngineOutput`, 16 kHz mono floats, one piece of at most 30 seconds). Speaker diarization is the same: `speech::SpeakerDiarizer`, from the app as `SpeakerDiarizerAdapter` (`diarize(samples, speakers) -> DiarizerOutput` with speaker turns). The core does everything around them: finding speech, cutting at pauses, the prompt from the note, joining tokens into words, dropping repetition loops, labelling cues from turns, writing and reading the files, the queue and the model list. The app builds include whisper.cpp (see below); in a build without it (`INKSTEAD_WHISPER=0`, or plain `cargo build`) and without an adapter a job ends `failed` with "on-device transcription is not part of this build"; `speech_engine_built_in()` tells the apps.

| Call | What it does |
|---|---|
| `voice_inbox()`, `voice_conversations()`, `create_voice_conversation(title)` | AUD-07. Conversations are notes in `Voice notes/`; the Inbox is made the first time. |
| `voice_messages(conversation)` | Messages oldest first: kind (`voice`, `text`, `photo`), time, audio or photo path, length, transcript text and state (`not_started`, `queued`, `running`, `waiting_model`, `paused`, `no_speech`, `done`, `failed`). |
| `start_voice_note(conversation) -> VoiceNoteStart`, `finish_voice_note() -> VoiceMessage?`, `cancel_voice_note()`, `voice_note_recording()` | Record as for a notebook recording (ADTS frames into `chunk_path`); finish makes the M4A and the message, `None` under half a second. One recording per device, notebook or voice note. |
| `repair_voice_notes()` | At launch: voice notes a crash left behind. |
| `add_voice_text`, `add_voice_photo(conversation, source_path, caption)`, `edit_voice_message`, `delete_voice_message`, `move_voice_message(conversation, id, note_path?, new_title)` | Typing, photos, "Edit transcript" (word times stay), delete (the file goes to the trash), "Move to note". |
| `queue_transcription(audio_path, options, user) -> SpeechJob` | AUD-08. `SpeechJobOptions { lang, model, translate, vocabulary, speakers, speaker_count, threads, speakers_only, again }`. A finished transcript is left alone unless `again`. A job waits (`waiting_model`) until its model is downloaded. |
| `speech_jobs()`, `speech_job_for(audio_path)`, `next_speech_job()` | The queue: jobs the user started first, then the oldest; `None` while paused. |
| `speech_job_input(id) -> SpeechJobInput` | Where the app writes the decoded audio: 16 kHz mono signed 16-bit little-endian PCM, no header (`pcm_file`), from `audio_file`. |
| `run_speech_job(id, engine?, diarizer?) -> SpeechJob` | Blocking; off the main thread. Writes the transcript after every piece, goes on from `done_ms` after a pause or a restart, labels speakers when asked, sets `transcript` on the notebook recording or fills in the voice note. Throws only when the job is unknown or the audio was not decoded. |
| `pause_speech_jobs()`, `resume_speech_jobs()`, `speech_jobs_paused()`, `cancel_speech_job(id)` | Heat, battery or the user; the running job stops after its piece. |
| `transcript(audio_path, pause_ms) -> TranscriptInfo?` | AUD-11. Cues with words (time, confidence, `low_confidence` under 0.5), speaker key and name, language, `new_paragraph` after a pause of `pause_ms` or a change of speaker, `complete` and `done_ms` while it is made. |
| `edit_transcript_cue(audio_path, cue, text, pause_ms)`, `rename_transcript_speaker(audio_path, key, name, pause_ms)`, `assign_transcript_speaker(audio_path, cue, key, pause_ms)` | Editing keeps word times; naming a speaker changes every cue; an empty key makes a new speaker. |
| `search_transcript(audio_path, query)`, `export_transcript(audio_path, format, pause_ms)`, `delete_transcript(audio_path)` | Search without case or accents; Markdown with time links, plain text, WebVTT or SRT. |
| `InkPage.transcript_range(ids, rec) -> TimeRange?` | When the lassoed items were written, to highlight what was said meanwhile. |
| `speech_models(ram_mb) -> [SpeechModel]`, `recommended_speech_models(ram_mb)`, `smaller_speech_model(id, ram_mb)` | AUD-09. Every supported model with size, memory, whether it fits the device, is suggested, available (in the verified model list), installed, last used, unused for 90 days, a newer version. |
| `refresh_speech_manifest(base_url?)`, `set_speech_manifest(json, signature)` | The signed model list from the mirror (or a managed address), or one the app fetched. Blocking. |
| `download_speech_model(id, ram_mb, base_url?)`, `speech_model_download(id)`, `stop_speech_model_download(id)` | Blocking download that resumes with HTTP Range and falls through the addresses in the list; checked against the SHA-256 and deleted when it does not match. Poll the progress from another thread. A model that needs more memory is refused. |
| model `system` | The platform's own recognizer (Q-AUD-6): a job with `options.model = "system"` needs no model file and runs only with an engine adapter, which gets an empty `model_path`. |
| `install_speech_model(id, path)`, `delete_speech_model(id)`, `speech_models_dir()` | A file the app downloaded itself (background `URLSession`, WorkManager, `request.agent`), deleting, and the folder to exclude from backups. |

HarmonyOS: there is no engine callback (ArkTS cannot answer a core thread synchronously); `runSpeechJob(id)`, `downloadSpeechModel(...)` and `refreshSpeechManifest(...)` return Promises, see `crates/inkstead-ohos/index.d.ts`.

Transcripts sync as derived blobs, and `X.vtt` and `X.transcript.json` next to an audio file are hidden from listings (see [sync-client.md](../docs/formats/sync-client.md)).

### whisper.cpp

`scripts/build-whisper.sh <target>...` clones whisper.cpp v1.9.5 (MIT) into `target/whisper/` and builds it with CMake as static libraries per target: Metal for iPad and iPhone, CPU only in the iOS simulator (as llama.cpp), NEON for Android and HarmonyOS, OpenMP off. It prints `export WHISPER_DIR_<target>=…`; `build.rs` compiles `csrc/whisper_shim.c` against those headers and links the libraries when the `whisper` feature is on. `scripts/build-apple.sh`, `build-android.sh`, `build-ohos.sh` and the apps' own `android/scripts/build-core.sh` and `harmony/scripts/build-core.sh` do both steps, from source; `INKSTEAD_WHISPER=0` leaves it out. With `WHISPER_GGML=llama` it builds against the ggml of the llama.cpp build for the same target instead of its own (into `target/whisper/shared-<target>`), so whisper.cpp and llama.cpp can be in one core; the platform scripts do this when both are on. Models are never in the app: the signed model list and the downloads come later from the project's mirror, and a build accepts a list only when it was compiled with the project's key in `INKSTEAD_MODEL_MANIFEST_KEY` (32 bytes, base64).

### llama.cpp

`scripts/build-llama.sh <target>...` clones llama.cpp b12000 (MIT) into `target/llama/` and builds it the same way (Metal for iPad and iPhone, NEON for Android and HarmonyOS, OpenMP, libcurl and OpenSSL off, so llama.cpp never opens a connection). It prints `export LLAMA_DIR_<target>=…`; `build.rs` compiles `csrc/llama_shim.c` and links the libraries when the `llama` feature is on. The app builds have it on: `scripts/build-apple.sh`, `build-android.sh`, `build-ohos.sh` and the apps' own `android/scripts/build-core.sh` and `harmony/scripts/build-core.sh` build llama.cpp from source first (`INKSTEAD_LLAMA=0` leaves it out). The iOS simulator gets a CPU-only build: ggml's Metal backend stops the app there when it reads results back (`_xpc_api_misuse` in the simulator's Metal driver); devices keep Metal. For HarmonyOS, `scripts/ohos-compat.h` maps `pthread_setaffinity_np`, which its musl lacks, to `sched_setaffinity` as ggml does on Android. On Android and HarmonyOS the static libc++ is linked by the NDK's clang (`static:-bundle`), so `build.rs` needs no NDK path. Tests with real models: `cargo test -p inkstead-core --features llama -- --ignored llama` with `LLAMA_DIR`, `INKSTEAD_TEST_LLM` and `INKSTEAD_TEST_EMBED` pointing at GGUF files.

`whisper` and `llama` can be on together when whisper.cpp is built against llama.cpp's ggml (`WHISPER_GGML=llama`, see above): a core can link one ggml only, and `build.rs` refuses a whisper.cpp build that brings its own. whisper.cpp v1.9.5 builds and runs on llama.cpp b12000's ggml 0.28 (its own is 0.26): `cargo test -p inkstead-core --features whisper,llama -- --ignored one_ggml` transcribes `INKSTEAD_TEST_WAV` with `INKSTEAD_TEST_WHISPER` and answers with `INKSTEAD_TEST_LLM` in one process.

Not in this core yet: live transcripts while recording, the own-API-key engine (it needs the AUD-15 connections and AUD-20 consent), sherpa-onnx diarization in the core, the Core ML encoder for the iPad, and merging transcript edits from two devices word by word (the last result to sync is kept).

## API added in M5 (search in handwriting and transcripts)

AUD-14 and ORG-09: one query over names, typed text, handwriting, scans, PDF text and transcripts. The index reads `.text.json`, `.ocr.json`, PDF text and `.vtt` transcripts into one piece of text per page or cue, with the place of every word (`index/sources.rs`; files in [recognition-format.md](../docs/formats/recognition-format.md#search)). Index schema 2: an index from M2 is rebuilt once.

| Call | What it does |
|---|---|
| `InkLibrary.search_all(query, limit) -> SearchResults` | Best first. `SearchResults { hits, pending_pages }`; `pending_pages` is the notebook pages with ink that are not recognized yet ("3 pages are still being recognized"). |
| `search_in(path, query, limit)` | "Search this book": the hits in one notebook, PDF or file, in page order. |
| `refresh_search_sources(path)` | Reads the item `path` belongs to again. The transcript work calls it after writing or editing a `.vtt`; recognition after writing a `.text.json` or `.ocr.json`. A reindex finds such changes too. |
| `search_pending_pages()` | As `pending_pages`. |

`SourceHit { path, title, kind, source, snippet, line, page, page_id, target, at_ms, end_ms, speaker, boxes, likely }`. `source` is `Title`, `Text`, `Handwriting`, `Scan`, `Pdf` or `Transcript` (the apps show a pen, scan or waveform icon). `page` counts from 0; `page_id` opens a notebook page; `boxes` are the matched words on the page in pt (px for an image) to draw a box around; `target` is the recording id of a transcript in a notebook, or a notebook image; `at_ms` is when the first matched word was said (start playback about 2 s before). `likely` marks a hit found through an engine's other reading of a word or inside a longer word. Typed hits keep `line` as in `search`.

Query syntax as for `search`, plus `in:handwriting`, `in:scan`, `in:pdf`, `in:audio`, `in:text`, `in:title` (Dutch `bron:`, `handschrift`, `tekst`, `titel` too). Ranking follows ORG-08: PDF text 0.8, OCR and transcripts 0.7 of typed text. The synced settings `search.handwriting`, `search.transcripts` and `search.alternatives` (default `true`) turn sources and engine alternatives off; `in:` still asks for one. Arabic folding treats ة as ه, as for typed text (ORG-08); AUD-14's setting to keep them apart is not there yet.

## API added in M5 (math and graphs)

AUD-18 and AUD-19, with our own parser, evaluator and solver (`math/`). Formulas are typed or LaTeX (`\frac{3}{4}+2^5` and `3/4 + 2^5` read the same): numbers, + − × ÷, fractions, powers, roots, parentheses, sin, cos, tan and their inverses, log, ln, π, e, absolute value. Sums, integrals and inequalities are recognized and rendered, not evaluated (`unsupported`).

| Call | What it does |
|---|---|
| `math_evaluate(formula, settings) -> MathAnswer` | "Evaluate": `value`, `text` (formatted), `latex`. A trailing `=` is fine. |
| `math_solve(formula, settings, from, to) -> MathSolution` | "Solve" for one unknown: linear and quadratic exactly (`exact`), else numerically between `from` and `to`, every solution found. |
| `math_latex(formula, settings)`, `math_display_text(formula, settings)` | Clean LaTeX for "Copy LaTeX" and inserting; one line of text (`3/4 + 2⁵`) as a formula object shows it on the page. |
| `math_abilities(formula, settings)` | Which of Evaluate, Solve and Graph to offer, and the unknowns. |
| `math_format_number(value, settings)`, `math_object_json(latex, x, y, from_strokes)` | A number as shown; the JSON for `add_object` of a formula object. |
| `InkPage.recognize_math(ids, platform, settings, math_settings) -> MathRecognition` | "Math" on a lasso selection: the best LaTeX and up to two alternatives. |
| `math_engine_available()` | False: see below. |
| `graph_plot(object_json, width_px, height_px, settings) -> GraphPlot` | Samples a graph object for its view: per series, polylines in graph coordinates (broken at jumps and asymptotes, nothing outside the domain, at most 4,000 points), table points, color, style, an error for the input line; grid ticks. |
| `graph_features(object_json, settings)`, `graph_trace(object_json, series, x, y, settings)` | Zeros, minima, maxima and crossings in the view; the point of a series nearest a tap. |
| `graph_object_json(exprs, x, y, settings)`, `graph_series_patch(object_json, exprs, settings)`, `graph_parameters(exprs, settings)` | A new graph object; a merge patch for `update_object` that changes the series and keeps the sliders in step; the parameters that get sliders. |

`MathSettings { decimals, degrees, separator }` (AUD-18 defaults 4, radians, the language's separator: `.`, `,` or `٫`, which is also read as the decimal mark). Swift and Kotlin get `MathError.Failed(code, detail)` with `code` one of `syntax`, `unsupported`, `unknowns`, `too-many-unknowns`, `no-unknown`, `undefined`, `no-solution`, `always-true`; ArkTS gets the same in an `error` field. Formula and graph objects are page objects (`math`, `graph`, see [ink-format.md](../docs/formats/ink-format.md#objects)); the canvas reports them as `Unknown` kind with their `type` in the JSON, so older app code keeps compiling, and they can be moved, resized and edited.

Math recognition is an adapter (`math::recognize::MathRecognizer`) for an image-to-LaTeX model run on the device. No such model is bundled or downloadable yet, so the core engine is a stub and `math_engine_available()` is false; until then the strokes are read by the platform's text recognizer and the words become LaTeX through the parser, which handles formulas written on one line, not stacked fractions or drawn roots. HarmonyOS reads the words with `prepareSelection` and `finish` and calls `mathFromWords(words, engine, settings)`.

## API added in M5 (summaries, questions and the AI log)

AUD-15 to AUD-17 and AUD-20. Format: [ai-format.md](../docs/formats/ai-format.md). The app keeps one `AiAssistant` per open library (`InkLibrary.ai_assistant()`). A request runs in two steps: `prepare_summary` or `prepare_ask` gathers the text and returns an `AiPlan` (the engine, every passage with its token count, `needs_consent`), the app shows the consent sheet from it when needed, and `run` sends it. With `needs_consent` only `AiDecision::Send` sends anything; `Cancel` sends nothing. The API key comes from the platform's secure storage with every call; the core never writes it.

| Call | What it does |
|---|---|
| `AiAssistant.settings`, `set_settings`, `engine_config(feature?)`, `set_engine_config(feature?, config?)`, `has_own_engine` | The synced `ai.settings` and `ai.engine` (`ai.engine.<fn>` for a feature's own engine). |
| `adapters`, `set_custom_adapter(json)`, `remove_custom_adapter` | `openai-compatible`, `anthropic` and custom adapters. |
| `exclude_rules`, `set_exclude_rules` | `ai.exclude`: `#private` and folders never go out. |
| `set_external_allowed(bool)` | The managed setting: `false` refuses external engines. |
| `set_system_model`, `set_local_model`, `set_embedder` | Engines the app runs, as the callback interface `LanguageModelAdapter`. |
| `app_backgrounded()` | Consent "per session" ends. |
| `test_connection(config, key)` | Sends "Reply with OK" (logged as `test`). Blocking. |
| `prepare_summary(path, page_from?, page_to?, format?, key)`, `prepare_summary_of_selection(path, text, format?, key)` | AUD-16. Notes, handwriting, PDF text and OCR through the core's text sources. |
| `prepare_ask(chat, question, scope, path, key)` | AUD-17. Updates the question index of the scope first; blocking. |
| `run(plan, decision, observer?, cancel)` | Streams to `AiStreamObserver.on_text`; returns `AiOutcome` with the lines, their checked source numbers and the cited passages. A question's answer joins its `AiChat`. Blocking. |
| `AiPlan.passages`, `set_included`, `preview`, `tokens_to_send`, `notices`, `excluded`, `summary_markdown(title, links)` | The consent sheet; the callout "Insert" writes. |
| `insert_summary(plan, note_path, title)`, `summary_note(plan, source_path, title)`, `save_chat(chat, title, not_found)` | Insert, Insert as new note, save a chat in `AI chats/`. |
| `try_log_entries`, `log_entries` | Newest first within the retention period. Both treat a missing log as empty and skip malformed JSON lines. On other read errors (including invalid UTF-8), `try_log_entries` reports `AiError::Library` and `log_entries` returns an empty list. |
| `clear_log`, `log_download(url, bytes, status)` | `.inkstead/ai/log-<device-id>.jsonl`. |
| `update_index(cancel)` | The question index in `vectors.sqlite`, for the background. |
| `local_models(ram_bytes) -> [AiLocalModel]`, `refresh_model_list(base_url?)` | Local answer (`llm`) and embedding (`embed`) models from the signed model list, with size, licence, class, whether they fit, the catalog default, installed and a newer version. |
| `download_local_model(id, ram_bytes, base_url?)`, `local_model_download(id)`, `stop_local_model_download(id)`, `delete_local_model(id)` | As the speech models, into `<app data>/models/llm/` and `models/embed/`. Blocking. |
| `load_local_models(ram_bytes) -> AiLocalStatus`, `unload_local_models()` | Loads the picked (else default) answer model as "Local model" and an embedding model into llama.cpp; a loaded model stays. Blocking. Without llama.cpp it only reports what it would use (`runtime` false). |
| `ai_key_id(config)`, `ai_default_engine(ram, local_available)`, `ai_model_classes(ram)`, `ai_estimate_tokens(text)`, `ai_local_runtime()` | Free functions. |

`AiCancel` and `AiChat` have constructors. Errors are `AiError` (`AiException` in Kotlin): `NotAvailable`, `Http { status, detail }`, `Network`, `Blocked`, `NoConsent`, `NoText`, `BadResponse`, `Invalid`, `Library`.

Text for summaries and questions comes from `TextSource`s (`ai/sources.rs`): Markdown (paragraphs under their heading), recognized handwriting (`p-<ULID>.text.json`, line by line), the PDF text layer and OCR (`.ocr.json`). Transcripts (AUD-08) plug in as one more source with `Anchor::Time`, through `Assistant::add_source` or `standard_sources()`.

The local model: llama.cpp built into the core with the `llama` feature (`src/ai/llama.rs`, a small C layer in `csrc/llama_shim.c`) runs the downloaded GGUF models, both for answers (with the model's chat template, streaming, "Stop") and for the vectors of questions; see [ai-format.md](../docs/formats/ai-format.md#local-models). Without a loaded model `local` reports "Not available on this device; use your own server or API key", and an app can still provide one through `set_local_model`; without an embedding model questions use keywords only and say so. The system models (Foundation Models, ML Kit GenAI) are not built in. Vectors are compared in Rust instead of through `sqlite-vec`.

HarmonyOS: the same API with string values for the enums. `AiPlan.run(decision, onText)`, `AiChat.prepare(question, scope, path, key)`, `testConnection`, `updateIndex`, `refreshModelList`, `downloadLocalModel` and `loadLocalModels` return Promises; failures throw an `Error` whose message is `<kind>|<detail>`. See `crates/inkstead-ohos/index.d.ts`.

## API added in M8 (version history)

ORG-12. Format: [version-history.md](../docs/formats/version-history.md). Versions of Markdown and text notes are saved by the core while a note opened through `open_note` is edited and saved; the apps only call `checkpoint_note` when a note closes.

| Call | What it does |
|---|---|
| `note_versions(path)` | `NoteVersion`s, newest first: id, time, device id and name, `this_device`, `reason` (`First`, `Edited`, `BeforeChange`, `Restored`, `External`), name, `restored_from_ms`, length. |
| `version_text(path, version)` | The text of a version, for the preview. |
| `version_changes(path, version)` | `DiffSpan`s (`Same`, `Added`, `Removed`) against the version before it, word by word. |
| `restore_version(path, version)` | Makes the note's text that of the version, as a normal edit that syncs and can be undone. An open editor reads the note's text again. |
| `name_version(path, version, name)` | Names a version; an empty name clears it. Named versions are never pruned. |
| `checkpoint_note(path)` | Saves a version if the note changed since the newest one. True when it did. |

Notebook pages and the annotations and ink of PDFs and EPUBs keep versions too. Each page has a version list of its own; the text of a page version is its `.inkj` file, so a restore brings back the same stroke ids and points. Pages save versions while they are open in an editor (first open, or the first saved edit of an empty page, after 10 minutes of editing, before more than 100 strokes are erased at once, around a restore); the apps call `checkpoint_pages` when a notebook closes. A document's annotations are kept as a JSON snapshot; `close_document` saves the last versions of the annotations and the ink. Both return `PageVersion`s: a `NoteVersion` with `page_id` (`None` for annotations) and `page` (the page's position, or the PDF page of the ink, from 0).

| Call | What it does |
|---|---|
| `InkNotebook.page_versions()` | The versions of every page that is not deleted, newest first. |
| `InkNotebook.page_version_png(page_id, version, scale, changes)` | A PNG of the page as it was, `scale` pixels per pt, visible layers only. With `changes`, strokes added or changed since the version before are green and removed ones red. |
| `InkNotebook.restore_page_version(page_id, version)` | Makes the page what it was, as one edit in the page's editor: it syncs and Undo takes it back. The page as it was is saved as a version first. An open page gets the change from `take_remote_change`. |
| `InkNotebook.name_page_version(page_id, version, name)` | Names a page version; an empty name clears it. |
| `InkNotebook.checkpoint_pages()` | Saves a version of every page changed since its newest one. True when it did. |
| `InkDocument.versions()` | The versions of the annotations and of the ink pages, newest first. |
| `InkDocument.annotations_version_text(version)`, `annotations_version_changes(version)` | The annotations as they were, as their Markdown text (without front matter and anchors), and the word changes against the version before. |
| `InkDocument.page_version_png(page_id, version, scale, changes)` | An ink page as it was, drawn on its PDF page where PDFium is available. |
| `InkDocument.restore_version(page_id, version)`, `name_version(page_id, version, name)` | Restore or name a version of the annotations (`page_id` `None`) or of an ink page. Restoring annotations changes only what differs; an open reader reads its highlights and ink again. |

HarmonyOS: the same calls in camelCase, with string values for the enums (`'before-change'`, `'added'`, ...). See `crates/inkstead-ohos/index.d.ts`.

## API added in M8 (real-time collaboration)

SYN-24 to SYN-26. Design and protocol additions: [collaboration.md](../docs/collaboration.md). A shared library is a library whose space has more than one person; its edits travel like those of one person's devices, so open notes and pages get other people's changes through `take_remote_edits` and `take_remote_change` as before. Needs sync with a server, or a library that syncs over the local network only: then the same calls (`create_invite`, `invites`, `join_requests`, `answer_join_request`, `set_member_role`, `remove_member`, `start_invite_join`) work over the LAN, with the members kept by the devices (`sync/memberlog.rs`, `sync/lan/invite.rs`, [collaboration.md 3.3](../docs/collaboration.md#33-without-a-server)); `InviteLink.over_lan` tells the join screen. `ChangeKind` gains `presence` (read `peers`) and `members` (read `members` and `join_requests`).

Records and enums: `MemberRole` (`owner`, `admin`, `editor`, `reader`), `Member` (`person_id`, `name`, `color` ARGB, `role`, `this_person`, `online`), `Invite` (`id`, `link`, `role`, `expires_ms`, `max_uses`, `uses`, `confirm`), `JoinRequest` (`id`, `name`, `platform`, `role`, `confirm_code`, `created_ms`), `InviteLink` (`server_url`, `library_name`), `LibraryFolder` (`path`, `id`, `name`), `Peer` (`person_id`, `name`, `color`, `item`, `page`, `cursor`, `pointer`, `tool`, `stroke`, `last_seen_ms`), `CursorRange` (`anchor`, `head`, UTF-16), `PagePoint` (`x`, `y`, page coordinates), `LiveStroke` (`color`, `width`, `points` as x, y, pressure). Object `InviteJoin` with `confirm_code()`, `library_name()`, `role()`, `wait(timeout_ms)` and `cancel()`.

| Call | What it does |
|---|---|
| `create_invite(role, confirm, valid_hours, max_uses)`, `invites()`, `revoke_invite(id)` | Invites with a link `inkstead://join?v=1&s=…&k=…&n=…`. Owners and admins. Blocking. |
| `join_requests()`, `check_join_requests()`, `answer_join_request(id, accept)` | Who asks to join, with the 6-digit code both screens show. Requests are looked for every 10 s while an invite is open. |
| `start_invite_join(link, target_dir, app_data_dir, person_name, device_name, platform)` | Opens a link: a new person for that library and a request. Then `InviteJoin.wait` until the library is in `target_dir`. Blocking. |
| `parse_invite_link(link)`, `libraries_in(dir)` | Whether a link is an invite; the libraries in the app's folder of shared libraries. |
| `members()`, `my_role()`, `refresh_members()`, `is_shared()` | The people, checked from the signed membership log and their signed device lists. |
| `set_member_role(person_id, role)`, `remove_member(person_id)` | Removing someone gives everyone else a new library key. Blocking. |
| `display_name()`, `set_display_name(name)` | The name others see. |
| `share_item(path, target_dir, person_name)` | Makes a new library from a folder or note, on the same server, and moves the item to the trash. Blocking. |
| `presence_view(item, page)`, `presence_cursor(range)`, `presence_pointer(point, tool)` | What this device shows; the core rates and sends it. |
| `presence_stroke_begin(color, width)`, `presence_stroke_points(points)`, `presence_stroke_end()` | A stroke in progress, every sample may be passed. |
| `presence_leave()`, `set_presence_visible(visible)`, `peers()` | Leaving; "Show my presence"; the other people here now. |
| `presence_viewport(rect)`, `presence_scroll(top)` | The part of the notebook page on screen (`PageRect`, page coordinates) and the first visible place of a note (UTF-16), for Follow. |
| `follow(person_id)`, `unfollow()`, `following()`, `follow_target()`, `followers()` | Follow: the leader's item, page, viewport and place (`FollowTarget`). Ends when they leave, on another item or page, a stroke, or `unfollow`. |
| `text_authors(path)`, `stroke_authors(page_id)` | Show authors: runs of text (`AuthorSpan`, UTF-16) and strokes (`StrokeAuthor`) with each person's name and color. Empty without sync and for encrypted items. |
| `show_authors()`, `set_show_authors(show)` | "Show authors" on this device (cache, off by default). |
| `mounts()`, `mounts_in(folder)`, `add_mount(folder, shared, item, name)`, `add_library_mount(folder, library_id, name)`, `move_mount(id, folder, name)`, `remove_mount(id)`, `resolve_mount(mount, libraries_dir)` | Mounts (`Mount`, `MountKind`): shared items shown in a folder, as synced settings. `share_item` leaves one where the item was. |

Tests: `tests/collab.rs` starts the real server: two people type into the same note at the same time and end with the same text; cursors and strokes in progress reach the other person; a reader's changes stay on the reader's device; a removed person neither gets nor sends changes after the key rotation; sharing a folder makes a library of it and leaves a mount in its place. Three people connect over the (fake) LAN, the server goes away, and edits and a cursor still reach the others while a reader's change does not; following someone shows their page and viewport and ends when they leave, on another page or with a stroke; text and strokes are attributed to the same people on both devices. Unit tests in `sync/follow.rs`, `sync/authors.rs` (client ids and runs from a real Yrs document) and `sync/mount.rs` (folders by id, renames, the checks).

LAN between people: a device accepts the devices of the other members of a shared library in the LAN handshake (checked from the membership log, cached), applies their envelopes only when they may write, and carries presence over the LAN (message type 10) while the server is not live. See [lan-sync.md](../docs/formats/lan-sync.md).

HarmonyOS: the same calls in camelCase; the blocking ones return Promises. See `crates/inkstead-ohos/index.d.ts`.

## API added in M9 (tabs, split view, picture-in-picture)

The open tabs of this device, kept in the private cache (`workspace` key), not synced. Each tab stores its item id
next to the path, so it follows renames and moves; tabs of deleted items and folders drop out when read.

| Call | Notes |
| --- | --- |
| `workspace()` | `Workspace { tabs: [WorkspaceTab { path, page }], active, split, split_ratio, pip }`: `split` and `pip` are indices into `tabs` (the second pane and the floating window). |
| `set_workspace(workspace)` | Saves and returns the workspace repaired: repeated and empty paths merged, at most 24 tabs (the leftmost off screen go first), indices out of range reset, one tab never in two places, the ratio clamped to 0.2–0.8. |

Tests: `src/workspace.rs` (the repairs) and `tests/workspace.rs` (a restart, renames, moves, deletions, folders).

HarmonyOS: the same calls in camelCase; `split` and `pip` are `number | null`. See `crates/inkstead-ohos/index.d.ts`.

## API added in M9 (custom toolbar, eye comfort, e-ink mode)

Module `display`. The toolbar layout and e-ink mode belong to one device, so the apps keep them in their own storage; the core gives them one JSON format and the rules. Eye comfort follows the person: it is the synced setting `eyeComfort` (SYN-10).

Records: `ToolbarLayout` (`tools`, tool ids in order; `position`: `top`, `left`, `right` or `floating`), `ToolbarOffer` (`available`, `defaults`, `required`: what an app has, starts with and cannot take off), `EyeComfort` (`on`, `strength` 0 to 1, `scheduled`, `from_minute` and `to_minute` after midnight, local time; the window may pass midnight), `Tint` (`red`, `green`, `blue`, `alpha`, 0 to 1, drawn over the app with normal blending).

| Call | What it does |
|---|---|
| `toolbar_tools()` | Every tool id: the pens, `eraser`, `lasso`, `shapes`, `text`, `connector`, `space`, `laser`, `measure` and `more` (the slot that opens every tool). |
| `toolbar_layout_parse(json, offer)`, `toolbar_layout_json(layout)` | The stored layout, `{"v":1,"tools":[…],"position":"left"}`. Missing or damaged JSON gives the default. |
| `toolbar_layout_clean(layout, offer)`, `toolbar_layout_default(offer)`, `toolbar_layout_move(layout, from, to)` | Drops tools the app doesn't have and repeats, keeps at most 16, puts the required tools back at the end, falls back to the defaults when nothing is left; a drag. |
| `eye_comfort_parse(json)`, `eye_comfort_json(comfort)`, `eye_comfort_key()` | The synced value; missing or damaged JSON is "off". Out-of-range numbers are clamped. |
| `InkLibrary.eye_comfort()`, `set_eye_comfort(comfort)` | The same through the library's synced settings. |
| `eye_comfort_tint(comfort, minute)` | The overlay now: an amber at up to 40 % that keeps red, takes some green and most of the blue; clear when off or outside the schedule. |
| `eye_comfort_minutes_to_change(comfort, minute)` | Minutes until the schedule starts or ends, so an app sets one timer; `None` when nothing changes by itself. |
| `looks_like_eink(manufacturer, brand, model, device)` | A known e-ink device (Onyx Boox, reMarkable, Kobo, PocketBook, Bigme, Supernote, Huawei MatePad Paper and others). A guess: the apps only offer e-ink mode. |

Tests: the unit tests in `src/display.rs` (layouts, cleaning, moving, the schedule over midnight, the tint, device names, the setting kept in the library) and `tests/sync.rs`, where eye comfort set on one device arrives on the second.

HarmonyOS: the same calls in camelCase. See the HarmonyOS app's `index.d.ts`.

## Building for the apps

### Swift and Kotlin sources only

```sh
scripts/gen-bindings.sh            # writes target/bindings/{swift,kotlin}
```

It builds the host library and runs `cargo run -p uniffi-bindgen -- generate --library <lib> --language swift|kotlin`. The output is:

- `target/bindings/swift/InksteadCore.swift`, `InksteadFFI.h`, `InksteadFFI.modulemap`
- `target/bindings/kotlin/org/inkstead/core/inkstead_ffi.kt`

### iPadOS and iOS (on a Mac)

```sh
rustup target add aarch64-apple-ios aarch64-apple-ios-sim x86_64-apple-ios
scripts/build-apple.sh             # PROFILE=debug for a debug build
```

The bundled SQLite is compiled by Xcode's clang through the `cc` crate; nothing extra is needed. It builds static libraries for the device (`aarch64-apple-ios`) and the simulator (`aarch64-apple-ios-sim` and `x86_64-apple-ios`, joined with `lipo`) with `IPHONEOS_DEPLOYMENT_TARGET=18.0`, then writes exactly:

- `core/target/apple/InksteadFFI.xcframework`: the static library `libinkstead_ffi.a` per platform, with `InksteadFFI.h` and `module.modulemap` (Clang module `InksteadFFI`) as headers.
- `core/target/apple/swift/InksteadCore.swift`: the generated Swift API. Add it to the app target (or a local Swift package) next to the XCFramework; it does `import InksteadFFI`.

### Android

```sh
cargo install cargo-ndk
rustup target add aarch64-linux-android x86_64-linux-android armv7-linux-androideabi
export ANDROID_NDK_HOME=/path/to/ndk
scripts/build-android.sh ../android/app/src/main/jniLibs
```

`cargo ndk` also points the `cc` crate at the NDK's clang, so the bundled SQLite builds without extra setup. It writes `libinkstead_ffi.so` for `arm64-v8a`, `x86_64` and `armeabi-v7a` (API level 29) into the given `jniLibs` folder (default `target/android/jniLibs`) and the Kotlin bindings into `target/android/kotlin/`. The Kotlin code loads the library through JNA: add `net.java.dev.jna:jna:5.18.1@aar` to the app.

The Kotlin bindings were checked in this repository's Linux container: generated from the host library, compiled with Kotlin 2.3.20 against JNA 5.18.1 on the JVM, and called (`coreVersion`, `openLibrary`, `createNotebook`, `listNotebooks`, and an `InksteadException.InvalidArgument` with its `detail`).

### HarmonyOS NEXT

```sh
rustup target add aarch64-unknown-linux-ohos
export OHOS_NDK_HOME=<HarmonyOS SDK>/default/openharmony/native
scripts/build-ohos.sh ../harmony/entry/libs
```

It cross-compiles `inkstead-ohos` (and the bundled SQLite C code, through the same `CC_`, `CFLAGS_` and `AR_` variables) with the NDK's clang and sysroot and copies `libinkstead_ohos.so` to `<libs>/arm64-v8a/`. ArkTS imports it as `import core from 'libinkstead_ohos.so'`. `ohrs build` from ohos-rs works as well and also generates type declarations.

## What the core does in M0

- Opens a library folder, creating `.inkstead/library.json` (id, name, format, created).
- Lists notebooks (`*.ink/` with `book.json`) and Markdown notes, skipping hidden entries and PDF or EPUB companions.
- Creates notebooks (one layer, one A4 page) and notes.
- Notebooks, pages and notes are Yrs documents. Adding a stroke is one transaction; erasing, recoloring and moving change separate keys, so concurrent edits merge.
- Saving appends the new changes to `.inkstead/crdt/<device-id>/seg-*.log` and then rewrites `book.json`, `<page>.inkj` or the `.md` file atomically, only when its content changed.
- Reloading replays the logs of all devices. A document with no log records is imported from its file.
- Unknown fields in `.inkj` and `book.json` survive the round trip through the CRDT.

## What the core adds in M1

- Stroke outlines per pen (pressure, tilt, speed, smoothing, tapers), about 0.2 ms for 1,000 points in a release build.
- A page editor that keeps outlines in memory and does the erasers, lasso selection, transforms, deletion and undo/redo, one Yrs transaction per step.
- Page operations (insert, move, duplicate, soft delete), templates, bookmarks and SVG previews.
- The pen box in the library's `settings` document.

## What the core adds in M2

- A library tree of folders, notebooks, notes and other files, with sorting, `.inksteadignore`, create, rename, move and import, and a trash in `.inkstead/trash/`.
- Markdown through comrak with the Obsidian additions (wikilinks, embeds, highlights, comments, callouts, math, footnotes, front matter), giving editor spans, reading-view HTML and properties.
- Links resolved the Obsidian way, updated in other notes after renames and moves.
- A SQLite FTS5 index outside the library: search, quick switch, recent items, backlinks, unlinked mentions and tags.

Not yet in M2: restoring deleted pages, notebook-wide undo, and the JSON Schemas.

## What the core adds in M2b

- The manifest: stable item ids for every folder, notebook, note and file; the folder is written from it, and changes made outside Inkstead are read back (renames and moves keep the id, notes merge three ways).
- Packs and compaction of the per-device log.
- Live, end-to-end encrypted sync through `inkstead-sync`: outbox, reconnects, offline merges, remote changes for open notes and pages, pairing, revoking with a new key, recovery codes, synced settings and pen box, handoff, status, and basic file blobs.

## API added in M8 (WebDAV and Nextcloud backups, OneDrive)

`CloudProvider` and `Transport` gain `onedrive` (Microsoft Graph, the app folder; see [cloud-sync.md](../docs/formats/cloud-sync.md)). Backups: [webdav-backup.md](../docs/formats/webdav-backup.md). Records and enums: `BackupSchedule` (`off`, `daily`, `weekly`), `BackupSettings` (`url`, `user`, `schedule`, `last_backup_ms`, `last_error`), `BackupEntry` (`name`, `library`, `size`, `created_ms`). The password is an argument to every call that reaches the server; the core never stores it. Those calls block (Promises in ArkTS).

| Call | What it does |
|---|---|
| `webdav_check(url, user, password) -> String` | The WebDAV folder that answered (for Nextcloud the user's files folder). |
| `InkLibrary.connect_webdav(url, user, password) -> BackupSettings` | Sets up the server for this library. |
| `backup_settings()`, `set_backup_schedule(schedule)`, `disconnect_webdav()` | Read and change the setup; disconnecting keeps the backups. |
| `backup_due() -> bool` | A scheduled backup should run now. |
| `back_up_now(password) -> BackupEntry` | Makes a backup and prunes old ones (7 daily, 4 weekly, 12 monthly). |
| `list_backups(password)`, `list_webdav_backups(url, user, password)` | Backups on the server, newest first. |
| `restore_webdav_backup(url, user, password, name, target_dir) -> String` | Unpacks a backup into an empty folder as a new library; returns its name. |

Encrypted backups ([backup-encryption.md](../docs/formats/backup-encryption.md)): `BackupSettings.encrypt` and `BackupEntry.encrypted` are new fields. The backup is encrypted with the password for encrypted notes (the library's age identity), so scheduled backups need no password.

| Call | What it does |
|---|---|
| `InkLibrary.set_backup_encryption(on)` | "Encrypt backup"; on fails with `InvalidArgument` until `set_up_encryption` was called. The library may stay locked. |
| `check_webdav_backup_password(url, user, password, name, backup_password)` | Checks the password for encrypted notes or the recovery code against an encrypted backup without downloading it; `WrongPassword` when it doesn't fit. |
| `restore_webdav_backup_with_password(url, user, password, name, backup_password, target_dir) -> String` | As `restore_webdav_backup`, for a backup that may be encrypted. `WrongPassword`, or `Sync` "The backup is damaged …" for a changed or cut backup. `restore_webdav_backup` fails with `Locked` for an encrypted one. |

## Import history and undo on Apple and Android

Open with `openLibraryWith` and the app-private data directory for durable history.
An opening without app data keeps the journal in memory. Imports made on another
device have no local run. A backup and its nested conversions form one run.

| InkLibrary method | Result |
| --- | --- |
| `listImportRuns(offset, limit)` | Newest first, at most 100. Times are Unix milliseconds. An interrupted run may have no known end time. |
| `importRunReport(id)` | Counts, all issue occurrences grouped by code, and settled undo outcomes. No source path, title, raw error, note body or link target is stored. |
| `previewImportUndo(id)` | Counts of eligible, changed, missing, used and uncertain files. Show a warning for `otherDevices` because references made offline may arrive later. |
| `undoImport(id)` | Call after confirmation. Returns the actual counts for this call. `changedInTrash` counts late edits whose original name was taken or could not be restored safely. |

Run these calls off the UI thread. The private library cache retains the newest
100 settled runs plus work in progress. Pruning history leaves the library and
the trash alone. States are `running`, `complete`, `interrupted`, `undoing`
and `undone`. A repeated undo skips settled files, including files restored
by the user. An unavailable or locked library throws `ImportUndoUnavailable`.

Only newly created files and notebook bundles with a matching manifest id, relative
path digest, filesystem identity, content digest and applicable document
version can move. A moved library keeps its history by library id. A copy
with new filesystem identities keeps its files. Folders stay in place.
Documents with companions, separately imported recordings,
sticker packs, sealed files and uncertain identities stay in place. The
manifest includes the individual files of compound items. Issue examples
in the existing import return values still have their original limit.

The journal records intent before a no-replace rename and records each
outcome separately. Recovery checks the trash before the ordinary library
scan. Startup defers individual unresolved moves and protects pending items
from external deletion detection. Undo retries recovery. Attachment checks
read note bodies once per call, then refresh new or changed notes and query
the live link index before each move.

An unopened, locally imported notebook moves as one directory. The check
covers its identity, book and page document logs, directory structure and
every authored part, including added recordings. Open editors block undo.
Generated page SVGs, recognition text without manual corrections and asset
OCR are excluded from the comparison. The search index lives outside the
notebook. Unknown or unreadable parts prevent a match.

A second digest check catches outside edits during the move. A writer
holding an open file descriptor can still finish in the trash. A new file
created at the original name stays there. Restore checks for late note
writes before regenerating Markdown from the CRDT. Normal ORG-05 edit
recovery and trash retention apply.

## API added in M8 (import from other note apps)

ORG-19. Format: [note-app-import.md](../docs/formats/note-app-import.md). The import uses the existing `ImportReport`; `ImportSource` gains `Evernote` and `OneNote` (ArkTS `'evernote'`, `'onenote'`), and `ImportIssueKind` gains `EncryptedText`, `MissingAttachment`, `Unsupported` and `AppLink`.

| Call | What it does |
|---|---|
| `app_export_source(name) -> ImportSource?` | `Evernote` for `.enex`; `OneNote` for `.one`, `.onepkg`, `.mht` and `.mhtml`; nothing otherwise. |
| `InkLibrary.import_app_export(path, parent) -> ImportReport` | Imports the export into a new folder in `parent`, named after the file: Markdown notes with their attachments in `attachments/<note>/`. A OneNote package gets a folder per section and section group; the handwriting of a OneNote page becomes a notebook next to its note (counted in `notebooks`). Nothing is left behind when it fails. Blocks; run it off the main thread. |

Niman's Markdown folder goes through `import_folder`, and the PDF exports of Noteful and StarNote through the normal file import.

M9 adds OneNote sections (`.one`) and packages (`.onepkg`) to the same call; no new records. A password-protected section fails with an error that says so (in a package: an `Encrypted` issue naming the section, the other sections come in); a section the parser cannot read inside a package is an `Unreadable` issue with the reason.

## API added in M8 (per-file encryption)

Encrypted Markdown notes and folders (SYN-23); format in [encryption.md](../docs/formats/encryption.md). One password per library. `LibraryItem` gains `encrypted`; an encrypted note's path ends in `.md.age` and its name has neither extension. New errors: `Locked` (an encrypted note was opened while locked), `WrongPassword`, `WeakPassword`; in ArkTS the messages start with `locked:` or read `wrong password` and `the password is too weak`. The calls that run scrypt or rewrite the log are slow (about a second); in ArkTS they return Promises.

| Call | What it does |
|---|---|
| `password_strength(password) -> u8` | zxcvbn score, 0 to 4; a new password needs 2. |
| `encryption_status() -> EncryptionStatus` | `set_up`, `unlocked`, `has_recovery_code`, `auto_lock_minutes`, `encrypted_notes`, `encrypted_folders`. |
| `set_up_encryption(password, recovery_code) -> Option<String>` | Chooses the password and unlocks; returns the recovery code when asked for. |
| `unlock_encryption(password)`, `recover_encryption(code, new_password)` | Unlock; the recovery code also sets a new password. |
| `change_encryption_password(old, new)`, `new_encryption_recovery_code()`, `remove_encryption_recovery_code()` | Change the password or the recovery code; nothing is encrypted again. |
| `set_encryption_auto_lock(minutes)` | 1, 5, 15, 60, or 0 for when the app goes to the background. |
| `lock_encryption()`, `lock_encryption_if_idle(in_background) -> bool` | Lock now, or when the auto-lock time has passed; call the second every 30 seconds and when the app comes or goes. |
| `encrypt_item(path)`, `decrypt_item(path) -> LibraryItem` | A Markdown note, or every note in a folder (and notes made in it later). Need the library unlocked. |
| `is_encrypted(path) -> bool` | For a note or a folder. |
| `encryption_key()`, `unlock_encryption_with_key(key)` | The key, for an app that keeps it behind biometrics. |

## API added in M8 (libraries in cloud folders, iCloud sync)

Design: [cloud-folders.md](../docs/cloud-folders.md). A library in a folder that a provider syncs (iCloud Drive, a File Provider folder, a picked HarmonyOS folder, the Android working copy) opens in cloud folder mode: other devices' log records come in on `rescan`, stand-ins for files not on the device (`.Name.icloud`) count as the files, and outside changes wait 20 seconds to settle. `CloudProvider` and `Transport` gain `ICloud` (ArkTS transport `'icloud'`), a folder mailbox in the app's iCloud container.

| Call | What it does |
|---|---|
| `open_library_in_cloud_folder(path, app_data_dir, device_id)` | Like `open_library_with`, in cloud folder mode. |
| `InkLibrary.rescan() -> CloudFolderStatus` | Reads other devices' log records, then the folder. `not_local`: items not on the device; `waiting`: items that settle. Blocks briefly; off the main thread. |
| `is_cloud_folder()`, `cloud_folder_status()` | The mode, and the status of the last scan. |
| `conflict_copy_name(path, device_name, at_ms)`, `rebuilt_from_log(path)` | A name for the other version of a file a provider kept two of; files rebuilt from the log need none (`rebuilt_from_log` is UniFFI only). |
| `mirror_plan(remote, device_name) -> [MirrorStep]`, `mirror_done(step, remote)` | UniFFI only: plans and records a two-way copy between the working copy and a folder the app reaches without a path (Android SAF). |
| `enable_folder_sync(provider, folder, device_name, platform) -> SyncStatus` | UniFFI only: syncs through `<iCloud container>/Sync`, turning sync on when it was off; call again on each launch with the current path. |
| `start_join_from_folder(provider, folder, target_dir, app_data_dir, device_name, platform) -> JoinPending` | UniFFI only: joins a library that syncs through that folder. |

## API added in M9 (local graph of a note)

The note with the items it links to and the items that link to it, out to one, two or three links, for a graph panel next to the note (`inkstead-core/src/graph/`). The core walks the links in the index and lays the graph out, so the apps only draw it and all three show the same picture.

| Call | What it does |
|---|---|
| `local_graph(path, GraphOptions) -> LocalGraph` | `GraphOptions`: `depth` (1 to 3), `show_missing` (links to notes that don't exist yet), `tags` and `folders` (keep only items with one of the tags or in one of the folders, below included; empty for all), `max_nodes` (0 for 300). |

`LocalGraph` has `nodes` (the note first, then by depth and path), `edges` (`from`, `to` by node index, `both` when the two link to each other), `tags` and `folders` found around the note before filtering (for the filter menu) and `truncated` when nodes were left out, with `hidden` counting those the node limit cut. A `GraphNode` has `path` (for a missing note the link target), `title`, `kind` (`note`, `notebook`, `file`, `missing`), `depth`, `encrypted`, `locked`, `links` (edges at the node) and `x`, `y`, with the note at (0, 0) and about one point per unit.

- Links go both ways and to any depth through the index; links between items of the last ring are shown too. Pictures and other files shown inside a note (`![[photo.jpg]]`) are not nodes; linked PDFs and notebooks are. A filtered-out item also hides what lies behind it.
- The layout is force-directed (Fruchterman and Reingold) with starting places taken from a hash of each path, a fixed visiting order and only `+ - * /` and `sqrt`, so the same graph gets the same positions on every device and each time it opens; a note that gains a link keeps most of its picture. Rounds are cut for big graphs to stay within about 12 million force steps.
- An encrypted note that is locked shows with its file name only, as in the library, and without its links or tags. Unlocked, its links are read from the note itself.
- At most 3,000 items are looked at and 300 shown, the nearest first.

Tests: `tests/graph.rs` (depths, links both ways, the outer ring, tag, folder and missing-note filters, the same layout after reopening, notebooks and PDFs but not pictures, a locked note leaks nothing, a library of 4,000 notes) and unit tests of the layout in `src/graph/tests.rs`. In a debug build on an M-series Mac the 4,000-note library takes 15 ms at depth 1, 29 ms at depth 2 and 0.4 s at depth 3 (300 nodes, 712 edges).

HarmonyOS: `localGraph(path, options)` with `maxNodes` optional. See `crates/inkstead-ohos/index.d.ts`.

## API added in M9 (folder colors, covers, pinned items)

A folder's color and symbol, a notebook's cover and an item's pin are keys of its manifest entry (`color`, `symbol`, `cover`, `pinned`; see [library-format.md](../docs/formats/library-format.md#folder-colors-covers-and-pins-m9)). They sync like a rename, follow the item when it is renamed or moved, and write nothing to the folder on disk. `LibraryItem` gains `color`, `symbol` (folders), `cover` (notebooks) and `pinned`; `list_folder` puts pinned items first, each group in the chosen order.

| Call | What it does |
|---|---|
| `folder_colors()`, `folder_symbols()` | The palette names (`red` … `gray`) and symbol names (`star` … `pencil`) the apps map to their theme colors and icons. |
| `set_folder_color(path, color)`, `set_folder_symbol(path, symbol)` | Set or remove (`None`); folders only, known names only. |
| `set_pinned(path, pinned)`, `pinned_items()` | Pin any note, notebook, file or folder; the pinned items not in the trash, in the order they were pinned (the same order on every device). |
| `builtin_covers() -> [BuiltinCover {id, name, color}]`, `builtin_cover_png(id, width_px)` | Twelve covers drawn by the core, the same on every device. |
| `set_notebook_cover(path, cover)` | `page` (the first page), `builtin:<id>`, or `None` for the default. |
| `set_notebook_cover_image(path, bytes, ext)` | A PNG, JPEG or WebP (at most 8 MB) stored as an asset of the notebook, so it travels and is encrypted with it. |
| `notebook_cover(path, width_px) -> bytes?` | The cover to draw: PNG for the first page and built-in covers, the stored picture otherwise. `None` for the default cover, an encrypted notebook, or a page or picture that has not arrived. |

An encrypted notebook shows no cover and refuses a new one; colors and pins work on encrypted items (the manifest already holds their names in the clear). In a shared library everyone sees the same colors, covers and pins; a reader's change stays on their device.

Tests: `tests/looks.rs` (one device, an encrypted notebook, and two devices sharing a cloud folder that change the same folder at once) and `folder_looks_and_pins_travel_over_the_lan` in `tests/lan.rs` (the sync engine between two devices, cover picture included).

HarmonyOS: the same calls in camelCase; bytes are `Uint8Array`. See `crates/inkstead-ohos/index.d.ts`.

## API added in M9 (app lock and locked notebooks)

The app lock (UI-26) and locked notebooks (PAG-25); see [app-lock.md](../docs/formats/app-lock.md) and "Locked notebooks" in [encryption.md](../docs/formats/encryption.md#locked-notebooks-m9). A locked notebook is an encrypted notebook (M8) whose id is also in `locked` of the synced setting `encryption`; which locked notebooks may open now is kept in memory only.

| Call | What it does |
|---|---|
| `notebook_access(path) -> NotebookAccess` | `Open`, `Authenticate` (ask the system for the face, finger or passcode) or `Unlock` (the password screen; the library is locked). |
| `grant_notebook(path)` | Lets a locked notebook open until it locks again; after the system check, or right after the password. |
| `lock_notebook(path)`, `remove_notebook_lock(path)` | Lock (encrypting first if needed); remove the lock and the encryption (needs a grant). Slow, like `encrypt_item`. |
| `lock_notebooks()` | "Lock now": saves and closes every open locked notebook. |
| `app_lock_parse(json)`, `app_lock_json(lock)`, `app_lock_key()`, `app_lock_after_choices()` | The device-local setting `privacy.appLock` (`AppLock {on, after_minutes, quick_capture}`). |
| `app_lock_locks_on_return(lock, left_at_ms, now_ms)`, `app_lock_captures_while_locked(lock)`, `app_lock_hides_in_app_switcher(lock, locked_notebook_open)` | When the lock screen shows, whether a quick capture may show its note, and when the app switcher is blank. |

`LibraryItem` gains `locked` and `EncryptionStatus` gains `locked_notebooks`. Without a grant `open_notebook` fails with `Locked`, and so does everything that opens a notebook (export, AI sources, audio, links); `lock_encryption_if_idle` also ends grants that weren't used for the auto-lock time; the local graph shows a closed locked notebook as a locked node, and the quick switcher returns it with `locked`. Decrypting a folder leaves a locked notebook in it locked.

Tests: the locked notebook tests in `src/vault/tests.rs` (asking each time, the auto-lock, saving on close, removing, folders, another device, search and the quick switcher), `a_locked_notebook_shows_its_name_only_until_it_opens` in `tests/graph.rs`, and the rules in `src/applock.rs`.

HarmonyOS: the same calls in camelCase; `notebookAccess` returns `'open'`, `'authenticate'` or `'unlock'`, and locking and removing a lock return Promises.

## Library previews and exports

The Swift and Kotlin bindings use lower camel case. Paths refer to library items unless a call takes a source file. Run library scans, conversion and export off the UI thread.

| Call | Result |
| --- | --- |
| `InkLibrary.removeTagEverywhere(tag, includeSubtags, preview)` | A preview returns the match count and matching paths in `pending`. Apply scans again and returns changed paths. Both report locked and failed paths separately. Use `noteVersions` and `restoreVersion` to undo each change. |
| `InkNotebook.exportWhiteboard(page, area, background, format)` | Returns bytes for `pdf` or `png`. Supply a rectangle in points, including negative origins, or omit it to fit content with a 36 pt border. Background paints the board color. Otherwise the export leaves the paper unpainted. PNG uses one pixel per point up to 8192 pixels on the longer edge. |
| `InkDocument.annotatedPages()` | Sorted zero-based PDF indices with Inkstead annotations, strokes or objects. Empty pages, bookmarks and inserted pages do not count. A private cache records presence on save. Older or externally edited files need an array check without decoding stroke points or opening editors. |
| `pdfHasRecoverableInk(source)` | Checks a source file with the same recognizer as `importPdfExport` with ink enabled. Requires no library. |
| `InkLibrary.importPdfNotebook(source, parent)` | Records an undoable notebook import and leaves the source file in place. PDFium renders each page to a locked background image at up to 144 dpi and 4096 pixels per edge. The combined PNG budget is 128 MiB. Check the returned import issues for missing images. The copy loses text selection, links, interactive forms, vector detail and independently editable PDF annotations. Companion ink is separate. |
| `InkLibrary.readingPosition(path)` | Optional. PDF supplies a zero-based page and saved fraction, EPUB a fraction from 0 to 1. A notebook supplies page and total while a device still references a live page through `setPosition`. |
| `InkLibrary.baseSources()` | The `sources` list includes standalone databases and fenced blocks. `skippedLocked` and `skippedUnreadable` count files that could not be inspected. Pass the source and view name to `baseQuery`. Unsupported sources have an empty view list. |
| `InkLibrary.dayPreview(date)` | For YYYY-MM-DD, returns an optional daily note path, up to 160 characters, counts of dated tasks and calendar events, and up to five entries from the existing agenda. A missing note leaves the path empty. A locked note also sets `locked` and withholds the excerpt. Both keep the agenda. |
| `InkLibrary.studyStats(deck, days, nowMs)` | For this deck and its subdecks, `retentionPeriod` is the percent of reviews rated above Again over 1–3650 study days ending today. `reviewsPeriod` is the denominator. No reviews gives null and zero. `ratingsPeriod` also counts learning and relearning. |
| `InkLibrary.listTrash()` | Each `TrashEntry.locked` is true while the vault is closed if the entry or anything inside it is protected. Refresh after locking or unlocking. Bulk restore can skip the entire entry, including a mixed folder, without opening it. |
| `InkLibrary.recordingsOverview(offset, limit, sampler)` | Newest first, zero-based offset, at most 100 rows. `total` counts public recordings. `skippedLocked` counts protected sources (one per notebook or conversation when its contents are hidden), even while unlocked. `skippedUnreadable` counts unavailable sources or malformed recording metadata. |

Each row gives the library audio `path`, owning notebook or conversation `owner`, recording or message `id`, title, Unix `startedMs`, `durationMs`, `local`, `hasTranscript` (VTT file or inline voice transcript), and optional `waveform`. The scan reads saved notebook metadata and current voice message blocks. Missing audio keeps its row without a waveform. Only the requested page needs samples.

Implement `RecordingSampler.windows(file, count)` with the platform audio decoder. Seek to each fraction `i / count` of the file for i from 0 through 31. Return 32 lists of up to 2048 mono floats each in −1…1, or an empty outer list on failure. The callback runs synchronously on the calling thread with the tree lock released. Use a background thread. Core checks the source before sampling and again before returning the page or writing the cache. Changed or newly protected rows are omitted and counted in `skippedLocked`. Core returns 32 unsigned relative heights (divide by 255) and caches them in the private library database by hashed path and file stamp. Without an app data directory the cache lasts only for this open library.
