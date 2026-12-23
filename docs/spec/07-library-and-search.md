# 07 Library and search

How notes are organized, found and brought in. A library is always a plain folder. Inkstead only adds a hidden `.inkstead/` folder, and the index can always be rebuilt. Search runs on SQLite FTS5 in the Rust core, so it behaves identically on all three platforms.

Scale target: a single library with 1 million notes stays fast. Each feature states what that means for it; ORG-18 collects the performance requirements.

Related: the CRDT model, manifest and sync are in [08-sync.md](08-sync.md). OCR and transcription come from [05-audio-and-recognition.md](05-audio-and-recognition.md). Tags and properties come from [03-markdown.md](03-markdown.md).

## Contents

| ID | Feature | Milestone |
|---|---|---|
| [ORG-01](#org-01-library-as-a-plain-folder) | Library as a plain folder | M2 |
| [ORG-02](#org-02-multiple-libraries) | Multiple libraries | M2 |
| [ORG-03](#org-03-nested-folders) | Nested folders | M2 |
| [ORG-04](#org-04-sorting-and-views) | Sorting and views | M2 |
| [ORG-05](#org-05-trash-30-days) | Trash (30 days) | M2 |
| [ORG-06](#org-06-pinned-and-keep-on-top) | Pinned and keep on top | M9 |
| [ORG-07](#org-07-folder-colors-and-covers) | Folder colors and covers | M9 |
| [ORG-08](#org-08-search-index-with-sqlite-fts5) | Search index with SQLite FTS5 | M2 |
| [ORG-09](#org-09-search-everything) | Search everything | M2 (text), M5 (OCR, PDF, audio) |
| [ORG-10](#org-10-search-filters-and-query-syntax) | Search filters and query syntax | M2 |
| [ORG-11](#org-11-quick-switcher) | Quick switcher | M2 |
| [ORG-12](#org-12-version-history-per-note) | Version history per note | M8 |
| [ORG-13](#org-13-recently-opened) | Recently opened | M2 |
| [ORG-14](#org-14-quick-capture) | Quick Capture | M6 |
| [ORG-15](#org-15-importing-files-and-zip-archives) | Importing files and .zip archives | M2 (single files), M8 (.zip) |
| [ORG-16](#org-16-opening-and-importing-an-obsidian-vault) | Opening and importing an Obsidian vault | M2 (open), M8 (import) |
| [ORG-17](#org-17-importing-goodnotes-and-notability-notebooks) | Importing Goodnotes and Notability notebooks | M8 |
| [ORG-18](#org-18-performance-at-one-million-notes) | Performance at one million notes | M2, tracked through M9 |
| [ORG-19](#org-19-importing-from-other-note-apps) | Importing from other note apps | M8 |
| [ORG-20](#org-20-assistants-shortcuts-and-visual-intelligence) | Assistants, shortcuts and Visual Intelligence | M12 |
| [Decisions](#decisions) | Q-ORG-1 to Q-ORG-11 | |

## Shared terms

- Library: a folder of notes, identified by `.inkstead/library.json`.
- Item: anything in the library: folder, markdown note (`.md`), notebook (`.ink/`), PDF, ePub, image, audio or other file.
- Item ID: a stable UUIDv7 per item. It survives renames and moves. It lives in the manifest (SYN-01), not in the file.
- Manifest: the CRDT document holding the folder tree and item properties (name, parent, color, on top, trash). Files on disk are written from it.
- Reference tablets: performance targets apply to the reference tablets in [00-overview.md](00-overview.md#reference-tablets) (iPad A16, Galaxy Tab S9 FE, MatePad 11.5 on HarmonyOS NEXT) unless stated otherwise.

The hidden folder:

```
MyLibrary/
└── .inkstead/
    ├── library.json        id, name, format version, creation date
    ├── crdt/               CRDT log per device (SYN-03), synced
    ├── trash/              trashed items (ORG-05)
    ├── covers/             custom cover images (ORG-07)
    └── .inksteadignore     files Inkstead ignores (gitignore syntax)
```

The search index, thumbnails and other caches are not in the library. They live in app-private storage (`<app-data>/libraries/<library-id>/`), so no SQLite file ever ends up in iCloud Drive or another cloud folder, where it would get corrupted.

---

### ORG-01 Library as a plain folder

**Goal:** notes live in a normal folder that Obsidian, a text editor, Files or a PDF reader can also open. No closed database. This is the Obsidian model, and the opposite of Goodnotes and Notability.
**Milestone:** M2

**Behavior**
1. On first launch the user picks "Create new library" or "Open existing folder".
2. Create: the app suggests a name ("My notes") and a per-platform default location (see Platform notes). The user can pick another folder.
3. Open: the system picker opens (Files, Storage Access Framework, or the HarmonyOS picker).
4. The core checks the folder:
   - `.inkstead/library.json` exists: open the library with its existing ID.
   - `.obsidian/` exists: continue with ORG-16.
   - Otherwise: create `.inkstead/library.json` with a new UUIDv7.
5. The core scans the folder (speed in ORG-18). Known files get a manifest item. Unknown files become plain file items: visible, movable and synced, but not editable.
6. The library appears in the sidebar. The first folder listing shows within 1.5 s, even while the index is still building. A bar above the list then reads "Updating index: 12,400 of 80,000".
7. External changes (from Obsidian, for example) are read on open, when returning to the app, and through a file watcher where the platform has one. SYN-02 covers how they get into the CRDT.

**Settings:**
- Library location: per-platform default.
- Show hidden files: off.
- Show unknown files: on.
- `.inksteadignore` defaults: `.DS_Store`, `Thumbs.db`, `.trash/`, `.obsidian/workspace*.json`.

**Edge cases:**
- Empty folder: empty state with "Create notebook", "Create markdown note" and "Import files".
- Folder unreachable (access revoked, USB stick removed, cloud folder signed out): the library stays in the sidebar with a warning icon and a "Grant access again" button. The index still works for read-only search.
- No write permission: open read-only with a banner.
- Obsidian and Inkstead writing at the same time: the core writes atomically (temp file, `fsync`, rename) and rereads the file after every external change. Nothing is lost (SYN-02).
- File names with characters another platform rejects (`: * ? " < > |`, or a trailing dot): the manifest keeps the real name, and disk gets a safe name (`Lesson 1꞉ intro.md`, using U+A789 as a substitute). The UI always shows the real name.
- Case: iPadOS and Android SAF are often case-insensitive. `Biology.md` and `biology.md` in one folder get a ` (2)` suffix on disk.
- RTL: Arabic folder names are right-aligned in the sidebar. File names are stored NFC-normalized so `أ` is the same file on every platform.
- Very long paths (over 255 characters on Android FAT/exFAT cards): the core shortens the name on disk with a hash suffix and shows a warning.

**Data:**
- `.inkstead/library.json`: `{ "id": "<uuidv7>", "name": "My notes", "format": 1, "created": "2026-10-25T10:00:00Z" }`.
- Manifest CRDT (SYN-01) with `kind`, `name`, `parent`, `created`, `docId` per item.
- Local cache: `<app-data>/libraries/<id>/index.sqlite` (ORG-08) and `thumbs/`.
- Folder access grant: security-scoped bookmark (iPad), persisted URI permission (Android), `fileShare.persistPermission` (HarmonyOS). Stored in app-private storage, not synced.
- Manifest and content sync through the CRDT. The folder does not need to be at the same path on every device.

**Platform notes**
- iPad: default location `On My iPad/Inkstead/My notes` (the app's `Documents`, exposed in Files through `UIFileSharingEnabled` and `LSSupportsOpeningDocumentsInPlace`). Other folders via `UIDocumentPickerViewController(forOpeningContentTypes: [.folder])`, access kept with `bookmarkData()` and `startAccessingSecurityScopedResource()`. The core gets a plain path and uses `std::fs`. For iCloud Drive or File Provider folders, every read and write goes through `NSFileCoordinator`.
- Android: default location in the app folder (`getExternalFilesDir`) so the core can use `std::fs` directly. Inkstead exposes it to other apps with its own `DocumentsProvider`, so it shows up in Files. Other folders via `ACTION_OPEN_DOCUMENT_TREE` and `takePersistableUriPermission`. For SAF folders the core uses the `Vfs` adapter: Kotlin opens files with `openFileDescriptor` and hands the fd to Rust. Directory listing is one `query` per folder on `DocumentsContract.buildChildDocumentsUriUsingTree`, not one per file.
- HarmonyOS: default location in the app sandbox (`context.filesDir`). Other folders via `picker.DocumentViewPicker` with `DocumentSelectMode.FOLDER` (API 12+). Access kept with `fileShare.persistPermission`, plus `fileShare.activatePermission` on every launch. The core gets file descriptors through `fs.openSync(uri)`.

**Done when:**
- A 10,000-file Obsidian folder opens on all three platforms and the first listing appears within 1.5 s.
- A `.md` file edited in another app shows the change in Inkstead within 2 s of returning to the app.
- After the library folder is moved, the core recognizes it by ID. No duplicate items, no lost history.
- No SQLite file exists inside the library folder (automated test).
- File names with `:` and Arabic characters work on all three platforms and look identical in the UI after a sync round trip.

---

### ORG-02 Multiple libraries

**Goal:** separate libraries for school, work and personal use, each with its own sync and key. Similar to Obsidian vaults.
**Milestone:** M2

**Behavior**
1. The library switcher sits at the top of the sidebar, showing the active library's name and color.
2. Tapping it lists all libraries with name, item count, sync status (SYN-12) and location.
3. "Add library" offers: create new, open existing folder, or pull a synced library from another device (list from the profile, SYN-10).
4. Switching takes under 500 ms. The previous library stays in memory until the OS reclaims it.
5. "Remove from list" forgets the library in the app; the folder stays. "Remove from this device" deletes the local copy after confirmation, but only if the content is synced elsewhere. Otherwise the app asks for an export first.
6. Search (ORG-09) defaults to the active library. An "All libraries" toggle searches every index at once.

**Settings:**
- Library order: manual drag.
- Color and icon per library: assigned automatically.
- Open on launch: last used library (default) or a fixed one.

**Edge cases:**
- Two libraries with the same name: the switcher shows the location underneath.
- Same folder opened twice: the core recognizes the ID and does not open a second copy.
- Copied library folder (same ID, different folder): the app asks "Is this a copy?". If yes, the copy gets a new ID and a new key (SYN-07), so two copies never get mixed up in sync.
- Synced library not yet on this device: shown grayed out with "Download".

**Data:**
- Per-device library list: `<app-data>/libraries.json` (path, bookmark, ID).
- Synced libraries and their encrypted keys: the profile document `libraries` (SYN-10).
- Each library has its own index, CRDT store and key.

**Platform notes**
- iPad: library as scene context, so two Stage Manager windows can show different libraries.
- Android: multiple windows via `FLAG_ACTIVITY_LAUNCH_ADJACENT`, each with its own library choice.
- HarmonyOS: multiple windows via `UIAbility` with a `libraryId` `want` parameter.

**Done when:**
- Switching between two libraries of 100,000 notes each takes under 500 ms to the first list.
- "All libraries" search across 5 libraries totaling 1 million notes returns first results within 300 ms (p95).
- A copied library folder never causes mixed sync (test with two copies on two devices).

---

### ORG-03 Nested folders

**Goal:** organize notes in a folder tree of any depth.
**Milestone:** M2

**Behavior**
1. In the library the user taps "+" and picks "Folder". It's named "New folder" with the name field selected.
2. Moving works three ways: drag with finger or pen (also onto the sidebar), "Move to..." with a folder picker and search field, or cut and paste (`⌘X`/`Ctrl+X`, `⌘V`/`Ctrl+V`).
3. Multi-select: long press to enter selection mode, or lasso with the pen in grid view.
4. Rename: long press then "Rename", or `Enter` on a selected item with a keyboard.
5. The core applies a move as a single change to the item's `parent` field in the manifest, then moves the file or folder on disk.
6. Wikilinks to a moved item keep working because Obsidian wikilinks resolve by name. Relative markdown links (`[text](../folder/note.md)`) are rewritten in every referring note as normal CRDT text edits, so they sync and can be undone.
7. A breadcrumb above the list shows the path. Tapping a segment jumps there.
8. Undo: `⌘Z`/`Ctrl+Z`, or "Undo" in the toast (visible 10 s).

**Settings:**
- Update links on move: on.
- Confirm moves of more than 100 items: on.

**Edge cases:**
- Dropping a folder into itself or a descendant: not allowed; the target is grayed out.
- Name already exists at the destination: the app suggests "Name (2)" and asks to confirm.
- Two devices simultaneously move A into B and B into A (a cycle): resolved deterministically. The move with the highest HLC timestamp is reverted and that item lands in the root with a notice (SYN-05).
- Moving 50,000 items: one manifest transaction; the disk moves run in the background. The UI shows the new tree immediately.
- Empty folders are tracked and synced (unlike Git).
- RTL: the breadcrumb runs right to left with mirrored arrows.

**Data:**
- Manifest item `{ kind: "folder", name, parent, created }`. Folders have no content CRDT document.
- On disk: a real folder with the same name.
- A move is one `parent` change. Concurrent rename and move of the same item on two devices both apply.

**Platform notes**
- iPad: `onDrag`/`onDrop` with `NSItemProvider`, also across windows. Context menu via `contextMenu`.
- Android: Compose `dragAndDropSource` and `dragAndDropTarget`; cross-window drag via `View.startDragAndDrop` with `DRAG_FLAG_GLOBAL`.
- HarmonyOS: ArkUI `onDragStart` and `onDrop`; context menu via `bindContextMenu`.

**Done when:**
- Moving a folder with 10,000 notes shows the new tree within 200 ms; everything is moved on disk within 30 s.
- Relative links in 1,000 referring notes are all correct after the move (automated test).
- The cycle test (A into B and B into A on two devices) ends with the same tree on both, with no loss.
- Folders 30 levels deep work on all three platforms.

---

### ORG-04 Sorting and views

**Goal:** a quick overview of a folder, as a list or as a thumbnail grid.
**Milestone:** M2

**Behavior**
1. Each folder has "View" and "Sort" buttons at the top right.
2. Views: grid (thumbnails, default for notebooks), list (name, date, size), compact list (name only, for big folders).
3. Sort by: name (natural order, so "Lesson 2" before "Lesson 10"), modified, created, opened, size, kind, or manual.
4. Ascending or descending.
5. Folders first: on or off.
6. Manual sort is drag in the list. Order is stored as a fractional index so concurrent reordering on two devices doesn't clash.
7. Items kept on top (ORG-06) always come first.
8. Thumbnails: first page or cover (ORG-07) for notebooks, first page for PDFs, first lines of text for markdown. Generated lazily as they scroll into view.

**Settings:**
- Remember view and sort per folder: on. New folders default to grid, name ascending, folders first.
- Thumbnail size: small, medium (default), large.
- Natural sort: on.

**Edge cases:**
- Folder with 100,000 items: the list is virtualized and fetched from the index in pages of 200. Scrolling holds 60 fps (120 on ProMotion).
- Mixed scripts (Latin, Arabic): the core sorts with ICU collation (`icu_collator`) for the UI language.
- Index not ready: the list shows what it has and re-sorts when the index finishes, without jumping the current scroll position.
- Manual order plus a new item from another device: the new item goes to the bottom.

**Data:**
- View and sort per folder: user document `state` (SYN-10), under `folderViews[folderId]`. Personal: in a shared library each person has their own sort.
- Manual order: `order` field (fractional index string) in the manifest. Shared.
- Thumbnails: cached in `<app-data>/libraries/<id>/thumbs/<itemId>-<version>.webp`. Not synced.

**Platform notes**
- iPad: `LazyVGrid` and `List`; thumbnails rendered by the core with `tiny-skia`, shown as `CGImage`.
- Android: `LazyVerticalGrid` and `LazyColumn` with a stable `key` per item ID.
- HarmonyOS: `Grid` and `List` with `LazyForEach` and an `IDataSource` that pages from the core.

**Done when:**
- A folder with 100,000 notes opens within 300 ms and scrolls without stutter (no frame over 16.7 ms in a 10 s scroll measurement).
- Re-sorting that folder on another field takes under 200 ms.
- "Lesson 2" sorts before "Lesson 10"; Arabic names sort in correct alphabetical order (fixed-list test).

---

### ORG-05 Trash (30 days)

**Goal:** recover items deleted by accident. After 30 days they're gone for good.
**Milestone:** M2

**Behavior**
1. "Delete" moves an item to the trash. A toast shows "Moved to trash" with "Undo" (10 s).
2. The core sets `trashedAt` (time) and `trashedSv` (the document's state vector at that moment) in the manifest. On disk the file moves to `.inkstead/trash/<itemId>/<original name>` so other apps no longer see it.
3. Trash sits at the bottom of the sidebar. Each entry shows name, original folder, deleted on, deleted by (device or person), and "23 days left".
4. "Restore" puts the item back in its original folder, or in the root if that folder is gone.
5. "Delete permanently" and "Empty trash" both ask for confirmation.
6. After 30 days, any device with the library open deletes the item permanently. The operation is idempotent, so two devices doing it at once is harmless.
7. Deleting a folder trashes it with its contents as one item.
8. A file deleted outside Inkstead (in Files, say) is moved to the trash. Its content can be restored from CRDT state even though the file is gone.

**Settings:**
- Retention: 30 days (default); choices 7, 30, 90 days or "never automatically".
- Confirm on delete: off (the trash is the safety net).

**Edge cases:**
- Device A deletes while device B edits the same note offline: edit wins over delete. An item only counts as deleted if the document's state vector is not ahead of `trashedSv`. If the document contains edits A didn't have, the item is restored on every device with the notice "Restored because it was edited on another device". All devices reach the same result.
- Permanently deleted on A while B is still editing: B's edits arrive at A for a document that no longer exists. The core recreates the item in the root as "Recovered: <name>".
- Trash with 100,000 items: virtualized list; emptying runs in the background in batches of 1,000.
- Low storage: the app suggests emptying the trash and shows how much space that frees.
- Shared library: only editors and above can delete; readers don't see the trash.

**Data:**
- Manifest: `trashedAt` (ISO time), `trashedSv` (base64), `trashedBy` (device or person ID), `originalParent`.
- On disk: `.inkstead/trash/<itemId>/`.
- Permanent delete removes the item from the manifest and releases the CRDT document and blobs for compaction (SYN-03) and server cleanup (SYN-18).
- The trash is shared across all devices and members of the library.

**Platform notes**
- iPad: "Delete" swipe action via `swipeActions`; trash in the sidebar.
- Android: swipe via `SwipeToDismissBox`; toast as a `Snackbar` with action.
- HarmonyOS: swipe via `ListItem.swipeAction`; `promptAction.showToast` plus a custom undo bar.

**Done when:**
- A deleted item shows up in the trash on every connected online device within 1 s (SYN-04).
- Restore brings back content, history, color and location in full (automated test on md, ink and pdf).
- After 30 days the item is gone on every device, and its server blobs are cleaned up within 7 days after that.
- The "A deletes, B edits offline" test ends with the item restored on both devices and all edits present.

---

### ORG-06 Pinned and keep on top

**Goal:** fast access to important notes and folders.
**Milestone:** M9

**Behavior**
1. Pin: "Pin" in the context menu or in an open note's More menu. Pinned items appear in the sidebar under "Pinned" in a custom order.
2. Keep on top: "Keep on top" in the context menu. The item sits at the top of its folder with a small marker.
3. Notes, notebooks, PDFs, folders and saved searches (ORG-10) can all be pinned.
4. Reorder pinned items by dragging in the sidebar.
5. Pinned items also appear in the widget (ORG-14) and at the top of the quick switcher (ORG-11).

**Settings:**
- Show "Pinned" in the sidebar: on.
- Max items kept on top per folder: no limit (a handful is the intended use).

**Edge cases:**
- Pinned item moved to trash: disappears from Pinned and comes back on restore.
- Pinned item in a library that isn't open: shown with the library name; tapping opens that library.
- Shared library: pins are personal; "keep on top" is shared with everyone (only editors can set it).

**Data:**
- Pinned: user document `state`, `pinned` (list of `{libraryId, itemId}` with fractional index). Syncs across your own devices only.
- Keep on top: manifest field `onTop: true`. Syncs to all members.

**Platform notes**
- iPad: pinned items also exposed as Spotlight items (`CSSearchableItem`) and App Shortcuts.
- Android: pinned items as dynamic shortcuts (`ShortcutManagerCompat.pushDynamicShortcut`, max 4).
- HarmonyOS: home screen shortcuts via `shortcuts` in `module.json5`, and dynamically through the Form Kit card.

**Done when:**
- An item pinned on iPad is visible on Android and HarmonyOS within 1 s.
- Items kept on top come first under every sort from ORG-04 (tested).
- In a shared library, person B can't see person A's pinned items (tested).

---

### ORG-07 Folder colors and covers

**Goal:** make folders and notebooks recognizable at a glance, like notebooks on a shelf.
**Milestone:** M9

**Behavior**
1. Context menu "Color": 12 preset colors plus a custom one (picker with hex input).
2. Folders show their color in the folder icon, the sidebar and the breadcrumb.
3. Notebooks get a cover. "Change cover" offers 24 built-in covers (plain, linen, kraft, patterned), "Photo or image", and "First page".
4. A cover can show the title, with font and position (top, middle, bottom).
5. Markdown notes and PDFs can get a color label (a colored dot in the list).
6. Color several items at once from selection mode.

**Settings:**
- Default cover for new notebooks: plain, random color.
- Show title on cover: on.
- Adapt colors in dark mode: on. The core computes a dark variant that meets WCAG AA 3:1 against the background.

**Edge cases:**
- Large cover image (a 48 MP photo, say): scaled to at most 1600 px on the long side and saved as WebP (quality 85).
- Cover from another device whose image hasn't downloaded yet: show the color first, the image once the blob arrives.
- Color blindness: every color label also has a name ("Red", "Blue") for screen readers and tooltips.
- RTL: the cover title follows the direction of the title text.

**Data:**
- Manifest: `color` (hex, e.g. `#E5484D`) and `cover` (`{ kind: "builtin" | "image" | "firstPage", id, titlePos, font }`).
- Notebooks also store `cover` in `book.json`, so the cover survives outside Inkstead.
- Custom image: `Name.ink/cover.webp` for notebooks, otherwise `.inkstead/covers/<itemId>.webp`. Synced as a blob (SYN-18).

**Platform notes**
- iPad: `ColorPicker`; photos via `PhotosPicker`.
- Android: custom Compose color picker; photos via the Photo Picker (`PickVisualMedia`).
- HarmonyOS: custom ArkUI color picker; photos via `photoAccessHelper.PhotoViewPicker`.

**Done when:**
- Color and cover appear on another connected device within 1 s (cover images up to 1 MB within 3 s).
- A notebook with a custom cover keeps it when copied to another library.
- All 12 preset colors reach 3:1 contrast in light and dark themes (automated test).

---

### ORG-08 Search index with SQLite FTS5

**Goal:** one fast index in the core for every content type, up to 1 million notes.
**Milestone:** M2 (titles, text, tags); M5 (OCR, PDF text, transcripts)

**Behavior**
1. The core keeps one SQLite database per library at `<app-data>/libraries/<id>/index.sqlite`, accessed through `rusqlite` with bundled SQLite (feature `bundled`, at least 3.45). That gives FTS5 and the same version on every platform.
2. Every change to a CRDT document, local or from sync, puts the item on `index_queue`. A background tokio task drains the queue in transactions of 500 items.
3. The core splits each item into chunks: title, body per heading section, tags, properties, OCR text per page, PDF text per page, transcript per 30 s segment, annotations. Each chunk records where it came from (page, timestamp, position) so a hit opens at the exact spot.
4. Normalization, applied in Rust to both indexed text and queries before FTS5:
   - Unicode NFKC and lowercase.
   - Diacritics stripped (`unicode61 remove_diacritics 2`), so "cafe" finds "café".
   - Arabic: harakat (tashkeel) and tatweel removed; أ إ آ become ا; ى becomes ي; ة becomes ه. So "مدرسة" also finds "مدرسه".
   - The Dutch ij ligature matches "ij".
5. A full rebuild is always possible because the index is a cache. On a new index version the core rebuilds in the background and keeps the old index usable until the new one is ready.

Schema (simplified):

```sql
PRAGMA journal_mode = WAL;
PRAGMA synchronous = NORMAL;

CREATE TABLE items (
  id INTEGER PRIMARY KEY,
  item_id BLOB UNIQUE NOT NULL,      -- UUIDv7
  parent_id BLOB, kind TEXT, title TEXT, path TEXT,
  created INTEGER, modified INTEGER, opened INTEGER,
  size INTEGER, color TEXT, on_top INTEGER, trashed INTEGER,
  sort_key TEXT                      -- ICU sort key
);
CREATE INDEX items_parent ON items(parent_id, trashed, sort_key);
CREATE INDEX items_modified ON items(modified DESC);

CREATE TABLE chunks (
  id INTEGER PRIMARY KEY,
  item INTEGER NOT NULL REFERENCES items(id) ON DELETE CASCADE,
  source TEXT NOT NULL,              -- title|body|tag|prop|ocr|pdf|transcript|annotation
  locator TEXT,                      -- e.g. "p=12" or "t=00:14:30" or "h=Introduction"
  text TEXT NOT NULL
);

CREATE VIRTUAL TABLE chunks_fts USING fts5(
  text, content='chunks', content_rowid='id',
  tokenize="unicode61 remove_diacritics 2",
  prefix='2 3'
);

CREATE VIRTUAL TABLE titles_fts USING fts5(   -- for the quick switcher (ORG-11)
  title, content='items', content_rowid='id',
  tokenize="unicode61 remove_diacritics 2", prefix='1 2 3'
);

CREATE TABLE tags (item INTEGER, tag TEXT, PRIMARY KEY(tag, item)) WITHOUT ROWID;
CREATE TABLE links (src INTEGER, dst_name TEXT, dst INTEGER);  -- also used for backlinks (MD)
```

6. Ranking uses `bm25()` with per-source weights: title 10, tag 6, heading 4, body 1, annotation 1, PDF 0.8, OCR 0.7, transcript 0.7. Recently opened items get a small boost.
7. Result snippets come from `snippet()` with matched words highlighted.

**Settings:**
- Index OCR, PDF text and transcripts: on (M5).
- Background indexing only while charging: off (on for libraries over 200,000 items during the first build).
- Rebuild index: button in Settings > Library > Advanced.

**Edge cases:**
- Very large note (100 MB of markdown): the first 10 MB is indexed in full, the rest per section in separate transactions so the UI doesn't block.
- Corrupt index (after a crash mid-write, for example): `PRAGMA quick_check` on open; on failure the index is dropped and rebuilt.
- Trashed items stay indexed with `trashed = 1` so searching the trash works; they're excluded from normal results.
- Encrypted notes (SYN-23): not indexed by default; title only if the user turns that on.
- Chinese, Japanese and Korean: `unicode61` doesn't split these into words. For chunks containing CJK the core fills a second table using the `trigram` tokenizer (Q-ORG-8).
- Storage: the index is roughly 30 to 50 percent of total text size. Below 500 MB free, indexing pauses with a notice.

**Data:**
- `index.sqlite` in app-private storage. Not synced; each device builds its own from CRDT documents and blobs.
- OCR results and transcripts themselves are stored in the library ([05-audio-and-recognition.md](05-audio-and-recognition.md)) and do sync, so not every device has to run OCR.

**Platform notes**
- iPad: in `Library/Application Support/` with `isExcludedFromBackup = true` (rebuildable, so no need for iCloud backup).
- Android: in `noBackupFilesDir`.
- HarmonyOS: in `context.filesDir` under a folder excluded from system backup (`backup` excluded in `module.json5`).

**Done when:**
- The first build indexes at least 2,000 markdown notes (2 KB average) per second on every reference tablet; 1 million notes in under 10 minutes.
- An edit is searchable within 500 ms.
- The index for a 1 million note test library (2 GB of text) is under 1.2 GB.
- "مدرسه" finds "مدرسة", "cafe" finds "café", "ijs" finds "ĳs" (automated test).
- A deliberately corrupted index is detected and rebuilt without user involvement.

---

### ORG-09 Search everything

**Goal:** one search field that finds titles, typed text, tags, handwriting, PDF text and spoken words.
**Milestone:** M2 (titles, text, tags); M5 (handwriting OCR, PDF text, transcripts)

**Behavior**
1. The search field is at the top of the sidebar. `⌘F`/`Ctrl+F` in the library, `⌘⇧F`/`Ctrl+Shift+F` anywhere.
2. Results update on every keystroke (80 ms debounce).
3. Results are grouped per item: icon, title, folder, date, and up to 3 snippets labeled with their source ("Handwriting, p. 12", "PDF, p. 4", "Audio, 14:30", "Tag").
4. Tapping a snippet opens the item at that spot:
   - Markdown: scrolls there and highlights the words.
   - Notebook: opens the page and draws a colored box around the recognized handwritten words (position from the OCR results).
   - PDF: opens the page and highlights the text.
   - Audio: opens the note and starts playback 2 s before the matched word.
5. Inside an open note, `⌘F`/`Ctrl+F` searches only that note, with next/previous and a hit count.
6. Search all libraries: toggle above the results (ORG-02).
7. An empty query shows recent searches (last 20) and saved searches.

**Settings:**
- Sources: titles, text, tags, handwriting, PDF, audio, annotations. All on.
- Search as you type: on.
- Keep search history: on; one button clears it.
- Titles in system search (Spotlight, AppSearch): on, per library. Only titles, never content. Notes with per-file encryption (SYN-23) and locked notebooks (PAG-25) are never added. Turning it off removes the library's entries.

**Edge cases:**
- No results: "Nothing found", with suggestions: alternate spelling (via the FTS5 prefix index), remove filters, or search all libraries.
- Index not ready: banner "Searching 64% of the library". Results fill in as indexing proceeds.
- Handwriting still in OCR: those pages don't count yet; a counter shows "120 pages waiting for recognition".
- Arabic query in a Dutch or English UI: works; snippets render RTL with proper bidi isolation (`U+2068`/`U+2069`).
- 50,000 hits: the list shows the best 200 and loads more on scroll; the total is estimated ("about 50,000").
- Offline: works fully, everything is local.

**Data:**
- Search history: user document `state`, `searchHistory` (last 20, syncs across your own devices; can be turned off).
- Otherwise read-only access to `index.sqlite`.

**Platform notes**
- iPad: `searchable` modifier in the sidebar. Note titles go into Spotlight via `CSSearchableIndex` (Q-ORG-10).
- Android: Compose `SearchBar`; note titles go into system search through AppSearch.
- HarmonyOS: ArkUI `Search` component.

**Done when:**
- With 1 million notes, first results appear within 100 ms (p95) after the last keystroke on every reference tablet.
- A handwritten word recognized by OCR opens on the right page with a box around it (test with 50 handwritten pages in Dutch, English and Arabic).
- A spoken word in a transcript starts playback within 3 s of the right moment.
- A typed word is searchable within 500 ms, including when typed on another device (after it arrives through sync).

---

### ORG-10 Search filters and query syntax

**Goal:** precise search with filters, and saved searches that act as smart folders. The syntax follows Obsidian; the chips follow Goodnotes.
**Milestone:** M2 (basics), M5 (source filters for OCR, PDF, audio)

**Behavior**
1. Filter chips sit below the search field: Kind, Folder, Tag, Date, Source, Color.
2. The same filters can be typed:

| Syntax | Meaning |
|---|---|
| `photosynthesis chlorophyll` | both words (AND) |
| `"light reaction in chloroplasts"` | exact phrase |
| `photosynthesis OR assimilation` | either |
| `-exam` | exclude word |
| `photo*` | prefix |
| `tag:#biology/cell` | tag, including nested tags below it |
| `path:Courses/Biology` | inside folder |
| `type:ink` / `type:md` / `type:pdf` / `type:epub` / `type:audio` | kind |
| `in:handwriting` / `in:pdf` / `in:audio` / `in:title` | source |
| `modified:>2026-09-01` / `created:2026-10` / `opened:<7d` | date |
| `color:red` | color label |
| `[status:done]` | YAML property (see MD) |
| `is:pinned` / `is:ontop` / `is:trashed` / `is:encrypted` | state |

3. The core translates the query into an FTS5 `MATCH` plus SQL conditions on `items` and `tags`. Invalid syntax falls back to plain words, never an error.
4. "Save search": the query gets a name and appears as a smart folder in the sidebar or under Pinned. Its contents stay current.
5. Chips and typed syntax are two views of the same thing: picking a chip writes the text into the field, and typing updates the chips.

**Settings:**
- Show syntax help when typing `:`: on.
- Date format in queries: ISO (`2026-10-25`) plus relative forms (`7d`, `3w`, `1y`).

**Edge cases:**
- Tags with spaces or Arabic text: `tag:"#مادة/فصل"` works.
- Localized keywords: in Dutch, `soort:`, `map:`, `bron:`, `gewijzigd:` also work; Arabic has its own equivalents. The English forms always work, so shared searches work across languages.
- Smart folder with 200,000 hits: virtualized list as in ORG-04.

**Data:**
- Saved searches: user document `state`, `savedSearches` (`{ id, name, query, sort }`). Syncs across your own devices.

**Platform notes**
- iPad: chips as `Menu` buttons; suggestions above the keyboard (`inputAccessoryView`).
- Android: Material 3 `FilterChip`.
- HarmonyOS: `Chip` component (API 12) or custom chips.

**Done when:**
- Every row in the table above has an automated test that returns the right result.
- A query with 3 filters on 1 million notes returns within 150 ms (p95).
- A search saved on iPad appears in the Android sidebar within 1 s.

---

### ORG-11 Quick switcher

**Goal:** jump to any note or command with a few keystrokes or pen taps, like Obsidian's Quick Switcher and Command Palette.
**Milestone:** M2

**Behavior**
1. Open with `⌘O`/`Ctrl+O`, a two-finger swipe down on the library, or a toolbar button.
2. A floating panel with one field. Typing does a fuzzy title match: "biochap3" finds "Biology chapter 3".
3. Order: pinned and kept on top, then recently opened, then best title match.
4. A leading `>` switches to commands ("> new folder", "> dark theme", "> export as PDF").
5. `#` searches tags; `@` searches headings in the open note.
6. `Enter` opens; `⌘Enter`/`Ctrl+Enter` opens in a second pane next to the current note.
7. No match: "Create note '<text>'" is the first option.
8. Pen input in the field uses the system recognizer (Scribble on iPad, handwriting input on Android and HarmonyOS).

**Settings:**
- Fuzzy matching: on.
- New note type: markdown (default) or notebook.

**Edge cases:**
- 1 million titles: the core first uses `titles_fts` with its prefix index to find 500 candidates, then scores them in Rust with `nucleo-matcher`. Under 2 characters, only recents and pinned items are shown.
- Duplicate titles: show the folder.
- RTL: the panel mirrors; fuzzy scoring runs on normalized Arabic text (ORG-08).

**Data:** no storage of its own; reads from the index and `state.recent`.

**Platform notes**
- iPad: shortcuts via `keyboardShortcut`, also listed in the shortcut overlay (hold `⌘`).
- Android: shortcuts via `onPreviewKeyEvent`, listed in the Keyboard Shortcuts Helper (`onProvideKeyboardShortcuts`).
- HarmonyOS: shortcuts via ArkUI `keyboardShortcut`.

**Done when:**
- With 1 million notes, title matches appear within 50 ms (p95) after each keystroke.
- Open the switcher, type 4 characters, press `Enter`: the note is open in under 1 s total.
- Every menu command can be found with `>` (automated check against the command list).

---

### ORG-12 Version history per note

**Goal:** view and restore an earlier version of a note, including changes made on another device or by someone else. Notability 16.5.3 added this; we build it on the CRDT log.
**Milestone:** M8

**Behavior**
1. In an open note: menu "Version history".
2. A timeline lists versions with time, device and person ("Tuesday 14:32, iPad, Ali"), grouped by day.
3. Tapping a version shows a read-only preview:
   - Markdown: side by side or inline with word-level diffs (green added, red struck through).
   - Notebook: the page as it was; a "Show changes" toggle colors added strokes green and removed strokes red.
   - PDF annotations: the annotations from then, on the PDF.
4. Actions:
   - "Restore this version": the core computes the diff between now and then and applies it as a new change. The restore syncs normally and can itself be undone.
   - "Make a copy": creates a new note "<name> (version Oct 14)".
   - "Name": for example "Before the exam". Named versions are never pruned automatically.
5. The core writes a version marker into the document's update log (SYN-03):
   - after 10 minutes of active editing, if something changed;
   - when the note is closed;
   - before a large change (import, restore, pasting more than 5,000 characters, erasing more than 100 strokes);
   - when the user names a version.
6. A version is the document state after all updates up to that marker. Viewing one means replaying the updates up to the marker into a temporary Yrs document.

**Settings:**
- Retention (default): every version for 24 hours, then hourly up to 7 days, daily up to 30 days, weekly up to 1 year. Named versions forever.
- Max history space: 10 percent of library size; beyond that, the oldest unnamed versions go first.
- Version history: on.

**Edge cases:**
- Note with no history (just imported): one version, "Imported".
- External change (in Obsidian): becomes its own version with source "Changed outside Inkstead".
- Replaying a long update chain is slow, so the core stores a full state (keyframe) every 50 markers. Replay never takes more than 50 steps.
- Large notebook (500 pages): each page is its own document, so history is per page. A notebook view merges all page versions by time.
- Shared note: readers can see history; only editors can restore.
- Encrypted note (SYN-23): history only after unlocking.
- RTL: the diff view respects text direction per paragraph.

**Data:**
- Version markers: small records `{ docId, versionId, stateVector, time, deviceId, authorId, name?, reason }` in the CRDT log (`.inkstead/crdt/`, SYN-03). They sync as their own message type `checkpoint` (SYN-04), so every device sees the same history.
- Compaction (SYN-03) merges updates between kept markers, never across them. That's why Yrs garbage collection can stay on.
- Keyframes: full Yrs state (update encoding v2, zstd) every 50 markers.

**Platform notes**
- iPad: timeline as a `List` in a sheet; diff view uses the shared renderer.
- Android: timeline in a `ModalBottomSheet`, or a side pane on wide screens.
- HarmonyOS: timeline in `bindSheet`.

**Done when:**
- Any version from the last 24 hours of a 1 MB markdown note opens within 300 ms.
- Any version of an ink page with 5,000 strokes opens within 500 ms.
- Restoring gives exactly the old text or strokes (byte-identical for markdown; same stroke IDs and points for ink).
- History of a note edited on 3 devices is identical on all 3.
- History stays within the configured limit (test with one simulated year of editing).

---

### ORG-13 Recently opened

**Goal:** get back to what you were just doing, on any device.
**Milestone:** M2

**Behavior**
1. The sidebar has "Recent" with the last 50 opened items, newest first.
2. Each entry shows where and when it was opened ("Android, 5 min ago").
3. The library home screen has a strip with the last 8 items as thumbnails.
4. Opening from Recent goes to the last position (page, scroll offset), taken from "Continue where you left off" (SYN-11).
5. Context menu: "Remove from Recent"; "Clear Recent" at the top of the list.

**Settings:**
- Number of items: 50 (choices 20, 50, 100).
- Show recents from other devices: on.
- Track recents: on. Turning it off also disables "Continue where you left off".

**Edge cases:**
- Trashed item: removed from Recent.
- Item from a library that isn't open: shown with the library name.
- Shared library: Recent is personal.

**Data:**
- User document `state`, `recent`: list of `{ libraryId, itemId, openedAt, deviceId }`, max 200, oldest dropped first. Syncs across your own devices.
- `items.opened` in the index for sorting by date opened.

**Platform notes**
- iPad: recent items also published as `NSUserActivity` for Handoff and the app switcher.
- Android: recent items as dynamic shortcuts (shared with pinned items, max 4).
- HarmonyOS: recent items in the Form Kit card (ORG-14).

**Done when:**
- An item opened on iPad is at the top of Recent on Android and HarmonyOS within 1 s.
- Recent opens in under 100 ms, even with 1 million notes.

---

### ORG-14 Quick Capture

**Goal:** jot something down in two seconds without picking a folder: from the home screen, the lock screen or the pen. Comparable to Samsung Notes screen-off memo, Apple Notes on the lock screen, and Google Keep.
**Milestone:** M6

**Behavior**
1. Entry points:
   - a home screen widget (buttons "Write", "Type", "Voice", "Photo");
   - a lock screen widget or control, where the platform allows;
   - a system shortcut (Shortcuts/Siri, Quick Settings tile, HarmonyOS shortcut);
   - the system pen button, where Inkstead can be the default notes app (Android 14+).
2. A minimal screen opens straight into a blank page (pen) or text field (keyboard). No library, no sidebar.
3. Every change saves automatically. Closing is done.
4. The note goes to `Inbox/` in the default library, named with date and time (`2026-10-25 14.32`). The user can move it later. With OCR on, the app suggests a title from the first recognized line.
5. Voice records and transcribes locally ([05-audio-and-recognition.md](05-audio-and-recognition.md)). Photo creates a notebook with the photo as a page.
6. Lock screen (where the platform allows writing without unlocking, such as Android 14+): capture is write-only. Without unlocking you can't see other notes, the library or search. You can see notes created in the current locked session, until the screen turns off.

**Settings:**
- Default library and folder: first library, `Inbox`.
- Default type: notebook with blank page (tablets), text (phones).
- Allow on lock screen: on.
- Open the captured note in the full app after unlocking: on.

**Edge cases:**
- Encrypted library: the key is in the keychain with "after first unlock" access, so lock screen writes work. With per-file encryption (SYN-23) quick notes go into an unencrypted inbox, and settings show a warning.
- No library set up: the app creates "My notes".
- Storage full: the note stays in memory with a warning and is saved once space is available.
- `Inbox` deleted by the user: recreated.
- Sync: the note syncs immediately; from the lock screen only if the OS allows network access.

**Data:**
- A normal note (`.ink/` or `.md`) in `Inbox/`; manifest field `capturedVia: "widget" | "lockscreen" | "shortcut" | "stylus"`.
- Settings in the profile document `settings` (SYN-10), under `quickCapture`.

**Platform notes**
- iPad: WidgetKit widget on the home and lock screen (accessory widgets, iPadOS 17+), a `ControlWidget` for Control Center and the lock screen (iPadOS 18+), and an App Intent "Quick note" for Shortcuts and Siri. A lock screen widget or control requires unlocking (Face ID or Touch ID) before Inkstead opens, then goes straight to the quick note. True writing without unlocking is reserved for Apple Notes (the Pencil tap on the lock screen); third-party apps can't take that over.
- Android: Jetpack Glance widget; Quick Settings tile (`TileService`); the notes role (`RoleManager.ROLE_NOTES`, Android 14+) so the pen button or a system gesture opens Inkstead with `ACTION_CREATE_NOTE`, including over the lock screen (`showWhenLocked`). Samsung's screen-off memo stays Samsung's.
- HarmonyOS: service card (Form Kit, ArkTS card) on the home screen; shortcuts via `shortcuts`. Lock screen access depends on what API HarmonyOS NEXT exposes (Q-ORG-6).

**Done when:**
- Widget tap to first stroke on screen: under 1.5 s cold, under 500 ms warm.
- No existing note is visible from the lock screen (manual test and UI test per platform).
- A quick note is in `Inbox/` on another connected device within 1 s of closing.

---

### ORG-15 Importing files and .zip archives

**Goal:** bring existing files and whole folder trees into Inkstead.
**Milestone:** M2 (single files), M8 (.zip with folders)

**Behavior**
1. Import via the "Import" button in the library, "Open with Inkstead" or "Share to Inkstead" from another app, or drag onto the window (also in Split View).
2. Supported files:

| Kind | Extensions | Becomes |
|---|---|---|
| Text | `.md`, `.markdown`, `.txt` | markdown note |
| Ink | `.inkj`, `.ink` (as zipped folder) | notebook |
| PDF | `.pdf` | PDF item (annotation in M3) |
| ePub | `.epub` | ePub item (M3) |
| Image | `.png`, `.jpg`, `.heic`, `.webp` | image, or notebook with the image as a page (user choice) |
| Audio | `.m4a`, `.mp3`, `.wav`, `.ogg`, `.opus` | voice note (M5) |
| Office | `.docx`, `.pptx`, `.xlsx` | converted to PDF (M3) |
| Goodnotes, Notability | `.goodnotes`, `.note` | notebook with vector ink, see ORG-17 (M8) |
| Evernote, OneNote | `.enex`, `.onepkg` | notes and notebooks, see ORG-19 (M8) |
| Other | anything | plain file |

3. The user picks the destination folder (default: the open folder).
4. A .zip with folders is extracted by streaming with the `zip` crate (ZIP64 supported), first into `.inkstead/import-tmp/<id>/`. Only when everything succeeds does the core move it to the destination in one step and create the manifest items in one transaction.
5. Progress shows file count and megabytes, with "Cancel". Cancelling leaves nothing half-done.
6. Duplicates are detected by BLAKE3 hash of the content. On a match: "Skip", "Import anyway" or "Replace" (with "Apply to all").
7. At the end, a summary ("1,204 files imported, 3 skipped, 1 error") with a list of errors.

**Settings:**
- Import images as: image (default) or notebook page.
- Duplicates: ask (default), always skip, always import.
- OCR imported PDFs right away: on (M5, only for PDFs without a text layer).

**Edge cases:**
- Zip slip: paths with `..`, absolute paths and symlinks are rejected.
- Zip bomb: the core stops if extracted size exceeds 100 times the compressed size, or free space minus 1 GB.
- File names in old zips (CP437 without the UTF-8 flag): the core guesses the encoding with `chardetng` and shows a preview if unsure.
- `__MACOSX/`, `.DS_Store` and `Thumbs.db` are skipped.
- Password-protected zip: the app asks for the password (ZipCrypto and AES-256 via `zip` with the `aes-crypto` feature).
- 20 GB zip: works by streaming; memory stays under 200 MB.
- Interrupted import (app closed, battery dead): on next launch the core cleans `.inkstead/import-tmp/` and asks "Import didn't finish. Try again?".
- Name clash at the destination: append " (2)".

**Data:**
- New manifest items carry `importedFrom: { kind: "file" | "zip", name, at }`.
- Each text file becomes a CRDT document (one initial update); binary files become blobs (SYN-18).
- Afterwards they sync like any other item. Large imports go to the server in bundles (SYN-04).

**Platform notes**
- iPad: `fileImporter` with multi-select; "Open with" via `CFBundleDocumentTypes`; drag via `onDrop(of: [.item])`; share sheet via a Share Extension that drops the file in a shared App Group folder.
- Android: `ACTION_OPEN_DOCUMENT` with `EXTRA_ALLOW_MULTIPLE`; intent filters for `ACTION_SEND`/`ACTION_SEND_MULTIPLE` and `ACTION_VIEW`; drag via `dragAndDropTarget`.
- HarmonyOS: `picker.DocumentViewPicker.select` with multiple files; share to Inkstead via `skills` with `ohos.want.action.sendData`; drag via `onDrop`.

**Done when:**
- A 1 GB zip with 10,000 files in 500 folders imports within 2 minutes with the exact same folder tree.
- Every zip slip and zip bomb file in the test set is rejected, with nothing written outside the import folder.
- Memory stays under 200 MB while importing a 20 GB zip.
- After cancel, nothing from the import is in the library or the manifest.

---

### ORG-16 Opening and importing an Obsidian vault

**Goal:** an existing Obsidian vault works in Inkstead right away, with no conversion.
**Milestone:** M2 (open in place), M8 (import as copy)

**Behavior**
1. The core recognizes a vault by its `.obsidian/` folder.
2. The app asks: "This folder is an Obsidian vault. Open it in place (you can keep using Obsidian) or import a copy?"
3. Open in place: the core only creates `.inkstead/`. It changes no existing file until the user edits something. `.obsidian/` is left alone.
4. Import a copy: as ORG-15, using the vault settings below.
5. The core reads from `.obsidian/`:
   - `app.json`: `attachmentFolderPath` (where new attachments go), `newLinkFormat` (shortest, relative or absolute), `useMarkdownLinks`.
   - `daily-notes.json`: folder, date format and template for daily notes ([03-markdown.md](03-markdown.md)).
   - `templates.json`: templates folder.
   - `bookmarks.json`: offered as pinned items (ORG-06).
6. Works as is: wikilinks `[[Note]]`, `[[Note#Heading]]`, `[[Note|alias]]`, embeds `![[image.png]]` and `![[Note]]`, tags, YAML properties, callouts, KaTeX, Mermaid.
7. Shown but not fully editable in 1.0: `.canvas` (JSON Canvas) as a read-only whiteboard ([02-pages-and-canvas.md](02-pages-and-canvas.md)), `.excalidraw.md` as markdown with the drawing as a preview, Dataview blocks as code blocks (Bases views in MD).
8. After opening, a short report lists notes, attachments, unresolved links, and plugins Inkstead doesn't replicate.

**Settings:**
- Follow Obsidian settings (attachment folder, link format): on.
- Sync `.obsidian/` through Inkstead Sync: on, except `workspace*.json` and `cache` (see Q-SYN-7 in 08).

**Edge cases:**
- Vault in iCloud Drive also used by Obsidian: works; both apps write through `NSFileCoordinator`. Obsidian's changes reach the CRDT as described in SYN-02.
- Vault with 100,000 notes: first scan and indexing per ORG-18.
- Link to a note that doesn't exist: gray link; tapping creates the note, as in Obsidian.
- Obsidian Sync and Inkstead Sync on the same folder: technically works (Inkstead picks up external changes), but the app discourages it with a notice, because two sync systems keep replaying each other's changes.
- Arabic file names and RTL notes: as in ORG-01.

**Data:**
- Opening changes no existing files; only `.inkstead/` is added.
- Copy import: manifest items with `importedFrom: { kind: "obsidian" }`.

**Platform notes**
- iPad: common vault locations are iCloud Drive (`iCloud~md~obsidian`) and "On My iPad/Obsidian"; the folder picker starts there if it exists.
- Android: vaults are often in `Documents/` via SAF; the slowness warning from ORG-18 applies.
- HarmonyOS: there's no Obsidian on HarmonyOS NEXT; vaults arrive through sync, a cloud folder or a .zip.

**Done when:**
- The official Obsidian sample vault and three real test vaults (1,000, 10,000 and 100,000 notes) open without a single modified file (hash comparison before and after).
- All wikilinks and embeds in the test vaults resolve (broken link count equals Obsidian's, automated).
- A note edited in Obsidian while Inkstead is open shows the change in Inkstead within 2 s, without losing a concurrent edit made in Inkstead.

---

### ORG-17 Importing Goodnotes and Notability notebooks

**Goal:** switch from Goodnotes or Notability without losing notebooks, with the ink still editable. This is the main way to win users from the two biggest iPad apps (Q-ORG-5).
**Milestone:** M8

**Behavior**
1. "Import > From Goodnotes or Notability" accepts native `.goodnotes` and Notability `.note` files, a .zip of either, or PDF exports. Files can also come in through the share sheet or Files. A Goodnotes backup on a WebDAV server or Nextcloud can be read from there: sign in, choose the folder, and its `.goodnotes` files are copied to the device and imported once. Later changes on the server are not followed, and the sign-in is not kept.
2. Native files (best effort): both formats are zip archives with protobuf or plist records. The core reads pages, page sizes, backgrounds, images, typed text and handwriting. Strokes become Inkstead strokes as vectors, keeping points, pressure where stored, width and color. Each notebook becomes an `.ink/` notebook.
3. Anything the core can't read (unknown record types, a newer format version, a corrupt page) falls back to PDF: that page keeps its background or embedded PDF where the file has one, otherwise the app asks the user to export that notebook as PDF. The import report lists every page that fell back.
4. PDF exports: the core detects the origin from PDF metadata (`Producer`/`Creator` contains "GoodNotes" or "Notability"). The user picks:
   - As PDF (default): becomes a PDF item you can keep writing on with the pen (M3).
   - As notebook: each PDF page becomes a page background (a reference to the PDF blob, not a copy per page). New ink goes on top.
5. Recovering ink from PDFs: `/Ink` annotations become Inkstead strokes (points without pressure; width from `/BS /W`, color from `/C`). Flattened ink stays background.
6. Outlines and bookmarks become the notebook's table of contents. Notability audio recordings become linked recordings (AUD-01) when the file contains them.
7. Folder structure from a .zip is kept (ORG-15).
8. OCR runs on the pages after import (M5), so old handwriting becomes searchable.

**Settings:**
- Default import for PDF exports: PDF.
- Recover editable ink from PDF annotations: on.
- OCR after import: on.

**Edge cases:**
- 2 GB file with 3,000 pages: streamed, thumbnails lazy.
- Format changed by a Goodnotes or Notability update: unknown parts fall back to PDF; the rest still imports. The parser is versioned and covered by a corpus of sample files.
- Corrupt PDF: the core tries repair through pdfium; if that fails, it stays a plain file with a notice.
- Password PDF: asks for the password; without one it's imported as a plain file.
- Mixed page sizes (A4 and landscape): each page keeps its own size.

**Data:**
- Native import: `book.json` plus `p-<ULID>.inkj` per page; strokes with `source: "goodnotes"` or `"notability"`; images and audio in `assets/`.
- PDF as a blob (SYN-18). Notebook from PDF: `book.json` with `background: { kind: "pdf", blob, page }` per page. Recovered strokes with `source: "pdf-annotation"`.
- Manifest: `importedFrom: { kind: "goodnotes" | "notability" | "pdf", native: true | false, fallbackPages: [] }`.

**Platform notes**
- All parsing runs in the core, so results match on every platform.
- iPad: PDFKit for preview. Android and HarmonyOS: pdfium in the core.

**Done when:**
- A test set of 20 native files (10 `.goodnotes`, 10 `.note`, Dutch/English/Arabic) imports with page order, sizes and backgrounds intact, and ink as editable vector strokes.
- Imported strokes match the original shape (deviation under 0.5 pt per point) on pages the parser supports.
- A file with an unknown record type imports, with only the affected pages as PDF and listed in the report.
- 20 PDF exports import without errors, preserving page order, size and outline; `/Ink` annotations become editable strokes.
- A 1,000-page import finishes within 30 s (excluding OCR).

---

### ORG-18 Performance at one million notes

**Goal:** Inkstead stays fast with very large libraries, even after years of use. This collects the requirements for all ORG features.
**Milestone:** M2 (design and benchmark setup), tracked in every milestone through M9

**Behavior**
1. The index, not the file system, is the source for lists. Opening folders, sorting and search all read from `index.sqlite`. The file system is only touched when opening an item and when checking for external changes.
2. First scan of an existing folder: parallel with `jwalk` (on `std::fs`), metadata first (name, size, mtime), content later. Browsing works once the scan is done; content indexing continues in the background.
3. Later launches: the core compares each folder's mtime, and each file's size and mtime, against the index. Only files that differ are read. Where the platform has a watcher (inotify via `notify` on Android and HarmonyOS inside the app folder, `NSFilePresenter` on iPad), the core follows changes live.
4. Memory: the core keeps at most 64 CRDT documents open (LRU). The UI loads lists in pages of 200.
5. CRDT storage: bundles per device, not one file per note (SYN-03), so 1 million notes don't create 2 million extra files.
6. Benchmarks: a generator in the core (`inkstead-bench`) builds test libraries of 10,000, 100,000 and 1,000,000 items (80% markdown, 15% notebooks, 5% PDF). CI benchmarks the core on Linux for every change; every milestone is measured on the three reference tablets.

**Settings:** none for users. A developer menu has "Performance measurement" and "Index statistics".

**Edge cases:**
- Android SAF folder with many files: SAF costs about 1 to 5 ms per query. Above 50,000 files the app recommends moving the library into the app folder (which is visible in Files anyway through the `DocumentsProvider`). See Q-ORG-1.
- iCloud placeholders (files not downloaded yet): the scan uses `NSMetadataQuery` and doesn't download everything. Content is downloaded for indexing only if "Keep everything offline" is on.
- Low memory warning: the core closes all non-visible documents and clears the in-memory thumbnail cache.

**Data:** see ORG-08 and SYN-03.

**Platform notes**
- iPad: forward `didReceiveMemoryWarning`/`UIApplication.didReceiveMemoryWarningNotification` to the core.
- Android: forward `onTrimMemory` to the core.
- HarmonyOS: forward `onMemoryLevel` in the `AbilityStage` to the core.

**Done when:** (1,000,000-item test library, on each reference tablet)
- Cold start to usable library (index present): under 1.5 s.
- Open a folder with 100,000 items: under 300 ms.
- Search: first results within 100 ms (p95); quick switcher within 50 ms (p95).
- Restart check for external changes (none present): under 5 s, in the background.
- Core memory while browsing and searching: under 300 MB.
- Full first indexing: under 10 minutes (text only; OCR separate).

---

### ORG-19 Importing from other note apps

**Goal:** everyone can move over from the apps we compared, not only Goodnotes and Notability, and keep as much as possible editable. One import screen covers them all.
**Milestone:** M8

**Behavior**
1. "Import > From another app" lists the apps by name with their names and a one-line hint on what to export there first. Picking one opens the right picker or sign-in.
2. Per app:

| App | What the user brings | What Inkstead makes of it |
|---|---|---|
| Goodnotes | `.goodnotes`, PDF export | notebook with vector ink (ORG-17) |
| Notability | `.note`, PDF export | notebook with vector ink and audio (ORG-17) |
| Obsidian | vault folder | opened in place or copied (ORG-16) |
| Niman | its notes folder (Markdown) | Markdown notes with folders kept (ORG-15) |
| OneNote | sign-in to a Microsoft account, or a `.onepkg` file, or PDF export | sections become folders, pages become notes: typed text as Markdown, handwriting as vector ink |
| Noteful | PDF export, or its backup file | notebook per PDF; native backup best effort |
| StarNote | PDF export, or its backup file | notebook per PDF; native backup best effort |
| Evernote | `.enex` export | Markdown notes with attachments, tags kept |
| Apple Notes, Google Keep, Bear, Notion | Markdown, HTML or PDF exports from those apps | Markdown notes, or PDF items |

3. OneNote through the account: the user signs in with Microsoft (read-only `Notes.Read` scope). The core lists notebooks and sections, the user picks what to bring. Page content arrives as HTML with handwriting as InkML (`includeinkML=true`). HTML becomes Markdown (headings, lists, tables, checkboxes, images); InkML strokes become Inkstead strokes with pressure where stored. Pages that mix typed text and ink become a notebook page with a text block, so the layout stays close. The token is used only for this import and then removed.
4. OneNote `.onepkg` files (desktop backup): the core reads them per the published `[MS-ONESTORE]` format, best effort. Anything it can't read falls back to asking for a PDF export, like ORG-17.
5. Noteful and StarNote: their PDF exports go through the PDF path of ORG-17 (as PDF or as notebook, `/Ink` annotations recovered as strokes). Their own backup files are imported natively only once we have a sample corpus and the format is readable; until then the app explains how to export PDF.
6. Evernote `.enex`: ENML becomes Markdown, `<en-todo>` becomes task checkboxes, resources become attachments in the note's attachment folder, tags become tags, created and updated dates are kept. One `.enex` per notebook becomes one folder.
7. Every import ends with the report from ORG-15, plus a per-app line on what could not be carried over (for example "OneNote: 2 pages with embedded files kept as attachments").

**Settings:**
- Same as ORG-15 and ORG-17 (destination, duplicates, PDF as PDF or notebook, OCR after import).
- OneNote: bring page creation dates (on).

**Edge cases:**
- OneNote notebook with 5,000 pages: fetched in pages of 100 with Graph's paging and retry on throttling (HTTP 429 with `Retry-After`); the import can be paused and resumed.
- OneNote password-protected sections: not readable through the API; listed in the report with a hint to unlock them in OneNote first.
- `.enex` larger than 1 GB: parsed as a stream; memory stays under 200 MB.
- Notes with the same title in one folder: " (2)" is added, as in ORG-15.
- Arabic and other right-to-left content keeps its direction (the `dir` attribute in HTML and ENML is carried into Markdown).

**Data:**
- Manifest: `importedFrom: { kind: "onenote" | "evernote" | "noteful" | "starnote" | "niman" | "markdown", native: true | false }`.
- Strokes from InkML carry `source: "onenote"`.
- No account tokens are stored after the import ends.

**Platform notes**
- Microsoft sign-in uses the platform browser session (`ASWebAuthenticationSession`, Custom Tabs, HarmonyOS web session). Parsing and conversion run in the core.

**Done when:**
- A test OneNote account with 3 notebooks (typed, handwritten and mixed pages, Dutch, English and Arabic) imports with sections as folders and handwriting as editable strokes.
- 10 `.enex` files import with all attachments, tags and checkboxes; dates match the originals.
- Noteful and StarNote PDF exports import with page order intact and ink annotations recovered where present.
- A Niman notes folder imports with every note and folder intact.

---

### ORG-20 Assistants, shortcuts and Visual Intelligence

**Goal:** reach notes from the system: ask Siri or the phone's assistant to make, add to or find a note, and find notes about what the camera sees.
**Milestone:** M12

**Behavior**
1. Actions offered to the system on all three platforms: New note, Add to a note (text or a voice note), Open a note, Find notes, Start a recording, Add a task. They work from the assistant, from shortcuts and from automations.
2. Find notes uses the search index (ORG-08) and returns titles and the first line; opening one asks to unlock when app lock is on.
3. iPad and iPhone: with Visual Intelligence, "Search with Inkstead" shows notes that match what the camera or a screenshot shows (labels and recognized text, matched on the device).
4. iPad and iPhone: Writing Tools work in Markdown notes and text boxes when AI features are on (AUD-22).

**Settings:** "Show notes to the system assistant": **on** (titles only, like Q-ORG-10). Per library.

**Edge cases:**
- Encrypted notes and locked notebooks are never offered, found or named (SYN-23, PAG-25).
- An action that adds to a note while the app is locked: allowed for "Add to a note" only when quick capture while locked is on (UI-26).

**Data:** nothing new; actions go through the core's library API.

**Platform notes**
- iPad and iPhone: App Intents (`AppIntent`, `AppEntity` for notes, `IndexedEntity` for Spotlight), App Shortcuts, Visual Intelligence through `IntentValueQuery` with `SemanticContentDescriptor` (iOS 26 and later).
- Android: app shortcuts with capabilities in `shortcuts.xml` for Google Assistant and Gemini, and App Functions on Android 16 and later.
- HarmonyOS: Intents Kit (`insight_intent.json`) for Celia.

**Done when:**
- Each action works from the platform's assistant or shortcut app on a test device, in English, Dutch and Arabic where the assistant supports the language.

---

## Decisions

**Q-ORG-1 Where does the library live by default on Android?**
The app folder is fast (direct `std::fs`) but only visible through our own `DocumentsProvider`. A shared SAF folder is visible everywhere but slow with many files.
Decision: default to the app folder with our `DocumentsProvider`, so Files and other apps can see it. SAF folders stay supported, with a recommendation above 50,000 files. Uninstalling the app deletes the app folder, so the app warns when neither sync nor backup is on.

**Q-ORG-2 Is trash retention configurable?**
Decision: yes: 7, 30, 90 days or "never automatically", default 30. In shared libraries the owner sets it.

**Q-ORG-3 Are pinned items personal or shared?**
Decision: pinned items, Recent and sort preferences are personal (user document). Keep on top, colors and covers are shared (manifest).

**Q-ORG-4 Do we put the item ID in markdown frontmatter?**
It would make renames outside Inkstead easier to track, but it pollutes users' files and Obsidian vaults.
Decision: no. The ID stays in the manifest. The core matches renames done outside Inkstead by identical content (BLAKE3) within the same scan. An "ID in frontmatter" option can come later.

**Q-ORG-5 Do we support native `.goodnotes` and `.note` files?**
Those formats are closed and change without notice.
Decision: yes. Import `.goodnotes` and Notability `.note` files natively, best effort, keeping ink as vectors and falling back to PDF for anything we can't read (ORG-17, M8). This is the main way to win users from the two biggest iPad apps.

**Q-ORG-6 What can Quick Capture do on the HarmonyOS NEXT lock screen?**
It's unclear which API HarmonyOS NEXT exposes for this.
Decision: in M6, ship a home screen service card and a shortcut first. Ask Huawei Developer Support about lock screen access and add it once there's an official API.

**Q-ORG-7 Which milestone gets Quick Capture?**
The roadmap doesn't list it yet.
Decision: M6 (productivity), after the ink and audio foundations from M1 and M5.

**Q-ORG-8 How do we search Chinese, Japanese and Korean text?**
HarmonyOS users often write Chinese, and `unicode61` doesn't split it into words.
Decision: a second FTS5 table with the `trigram` tokenizer, filled only for chunks containing CJK characters. Full word segmentation (e.g. `jieba-rs`) after 1.0.

**Q-ORG-9 How much space can version history take?**
Decision: the retention schedule from ORG-12, capped at 10 percent of library size. Named versions don't count toward the cap.

**Q-ORG-10 Can Inkstead put titles in system search (Spotlight, AppSearch)?**
Useful, but titles then leave the app.
Decision: note titles go into system search by default; note content never does. Can be turned off per library. Never for notes with per-file encryption (SYN-23) or locked notebooks (PAG-25). Finding a note from the home screen is expected on every platform.

**Q-ORG-11 A public read-only link to a note, viewable on the web?**
Decision: after 1.0. It needs a web viewer and Inkstead Sync (hosted), and the key must stay in the link's fragment so the server can't read the note. Sharing with people through a shared library (SYN-24) covers 1.0.
