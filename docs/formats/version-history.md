# Version history

How `inkstead-core` keeps versions of a note (ORG-12, M8). Code: `core/crates/inkstead-core/src/history.rs`. The CRDT log itself is described in [library-format.md](library-format.md#crdt-log).

## What a version is

A version is the whole text of a Markdown or text note at one moment. Notebook pages and the annotations of a PDF or EPUB keep versions the same way (see [Notebook pages and documents](#notebook-pages-and-documents)). The core keeps the text itself, compressed, rather than a state vector into the note's own document: note documents garbage-collect deleted text, so an old state could not be rebuilt from them.

Versions live in the CRDT log as documents of their own, so they reach every device through sync like any other change, over the server, the local network and the user's own cloud, without a new message type. Every device sees the same history.

## Documents

| Document id | Root types |
|---|---|
| `hist:<item-id>` | `versions` (map: version id → map, below), `names` (map: version id → name), `pruned` (map: version id → `true`) |
| `hist:<item-id>:<version-id>` | `v` (map: `md` → the note's text, UTF-8, zstd-compressed, as a Yrs binary value) |

The item id is the note's id in the manifest, as in its document `md:<item-id>`, so a renamed or moved note keeps its history. A version id is `v-` and a ULID.

An entry in `versions`:

| Key | Meaning |
|---|---|
| `t` | Unix ms when it was saved |
| `d`, `n` | id and sync name of the device that saved it (the name is empty without sync) |
| `r` | why: `first`, `edited`, `before-change`, `restored` or `external`; unknown values read as `edited` |
| `h` | the first 32 hex digits of the BLAKE3 hash of the text, to tell whether the note changed |
| `s` | size of the compressed text in bytes |
| `l` | length of the text in UTF-16 code units |
| `f` | for `restored`: the `t` of the version brought back |

The text of a version is written once, before its entry, and never changed. Each text has a document of its own so that a pruned version can really go away: Yrs keeps deleted content inside merged updates, so a text stored in the list itself would stay in the log for good.

## When a version is saved

Only the device that made a change saves a version of it:

- `first`: when a note is opened for editing and has no versions yet.
- `edited`: when the note has been changed for 10 minutes since its newest version, and when it is closed (the apps call `checkpoint_note`).
- `before-change`: before a restore, before a paste or delete of more than 5,000 characters, and before a change made to the file outside Inkstead is merged.
- `external`: right after such an outside change is merged.
- `restored`: right after a restore, with the time of the version brought back.

Nothing is saved when the text equals the newest version (by hash).

## Restore

`restore_version` computes the edits from the note's text now to the old text and applies them to the note as one local edit. It syncs like typing, merges with edits made elsewhere at the same time, and Undo takes it back. The result is byte for byte the old text.

## Pruning

Each time a version is saved, the device thins out the list:

- every version of the last 24 hours;
- then the newest version per hour up to 7 days, per day up to 30 days and per week up to a year;
- nothing older than a year;
- named versions and the newest version always stay;
- beyond 400 unnamed versions or 16 MiB of compressed text per note, the oldest unnamed versions go first.

The result depends only on the list and the time, so two devices pruning at once agree. A pruned version's entry and name are removed and its id is added to `pruned`. Compaction (`compact_log`) leaves out the text documents listed in `pruned`. Deleting a note for good prunes all its versions.

The spec's limit of 10 percent of the library size is not used; the per-note limits above keep the history small without measuring the whole library.

## Notebook pages and documents

Each notebook page keeps its own versions, so a notebook of 500 pages never loads one large list. The apps show the versions of all pages in one timeline, newest first.

| Document id | Holds |
|---|---|
| `hist:<page-id>` | The versions of a notebook page, or of the ink on a PDF page (`p-doc-...`). The text of a version is the page's `.inkj` file. |
| `hist:ann-<item-id>` | The versions of the annotations of a PDF or EPUB. The text of a version is a JSON snapshot (below). |

Both use the same root types, entries, text documents and pruning as notes. A page's list follows the page id, so it stays when pages are moved or the notebook is renamed.

A page saves a version while it is open in an editor:

- `first`: when a page with content is opened and has no versions yet; an empty page gets its first version with its first saved edit, so leafing through a long PDF adds nothing.
- `edited`: when it has been changed for 10 minutes since its newest version, and when the app closes the notebook (`checkpoint_pages`).
- `before-change`: before more than 100 strokes are erased at once, and before a restore.
- `restored`: right after a restore.

A page restore changes the page into the old `.inkj` in one transaction of the page's editor, touching only the strokes and objects that differ: the same stroke ids and points come back, the change syncs, and Undo takes it back.

The annotation snapshot is a JSON object with `annotations` (id, kind, color, page, quads, cfi, chapter, locator, text, before, after, note, created, modified), `bookmarks` (id, page, href, title, created), `excerpts` (id, page, target, created), `free_text`, `sections` and `form`. Reading positions are left out: moving through a document is not a change. The annotations save a version after each change once they have been changed for 10 minutes, and when the document is closed; nothing is saved for a document that was never annotated. A restore deletes, adds or changes only what differs; an annotation whose color or note alone changed keeps its id and merges with edits made elsewhere.

The preview of a page version is a PNG of its visible layers. "Show changes" draws strokes added or changed since the version before in green and draws removed strokes back in red; objects are drawn as they were. The ink of a PDF is drawn with its PDF page laid over it in multiply mode where the core has PDFium, so both the page and the ink show. The preview of an annotation version is the annotations' Markdown text without front matter and anchors, with word changes like a note.

Deleting a document for good prunes the versions of its annotations and ink pages.

## Not covered yet

Keyframes of the spec are not used: every version keeps its whole text. The changes of objects (text boxes, pictures) are not marked in page previews.
