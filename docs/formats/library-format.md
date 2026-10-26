# Library format, version 1

A library is a regular folder. Inkstead adds one hidden folder, `.inkstead/`, and otherwise stores notes as files that other programs can open. This document describes the layout exactly as `inkstead-core` reads and writes it in M2 (`core/crates/inkstead-core/src/library.rs`, `tree.rs`, `trash.rs`, `ignore.rs`, `relink.rs`, `book.rs`, `doc/`, `penbox.rs`, `template.rs`, `crdt/`). The page files are described in [ink-format.md](ink-format.md).

## Layout

```
MyLibrary/
├── .inkstead/
│   ├── library.json             library id, name, format version, creation date
│   ├── .inksteadignore          optional, names the library hides (see below)
│   ├── local/
│   │   └── device.json          this copy's device id (M0 fallback, see below)
│   ├── trash/
│   │   ├── t-<ULID>/            one folder per trashed item
│   │   │   └── Old note.md      the item itself, under its name
│   │   └── t-<ULID>.json        where it came from
│   └── crdt/
│       ├── d-<ULID>/            one folder per device; only that device writes in it
│       │   ├── seg-000001.log
│       │   └── seg-000002.log
│       └── d-<ULID>/
├── Biology.ink/                 handwritten notebook
│   ├── book.json                title, layers, page list and order
│   ├── p-<ULID>.inkj            one file per page
│   ├── p-<ULID>.svg             its preview (ink-format.md, "SVG preview")
│   ├── p-<ULID>.inkj
│   └── p-<ULID>.svg
├── .inksteadignore              optional, same syntax as the one in .inkstead/
├── Plan.md                      Markdown note
├── Diagram.png                  any other file is shown as a file
└── Courses/                     folders nest freely
    └── Cells.md
```

Planned in the architecture but not written by the M2 core: `assets/`, `audio/` and `cover.webp` inside notebooks, `File.pdf.ink/` and `File.pdf.md` next to PDFs, `.inkstead/covers/`, and the manifest document. The search index and caches never go in the library; they live in app-private storage (see [Search index](#search-index)).

## Opening a library

`open_library(path)`:

1. Creates the folder if it does not exist. A path that is a file is refused.
2. Creates `.inkstead/` if needed.
3. Reads `.inkstead/library.json`, or creates it with a new id when it is missing.
4. Chooses the device id: the one the app passes, or the one in `.inkstead/local/device.json` (created when missing).

Nothing else is written on open.

## `.inkstead/library.json`

```json
{
  "id": "01JBX4M3A9C7E5G3J1L9N7Q5S3",
  "name": "My notes",
  "format": 1,
  "created": "2026-10-25T10:00:00Z"
}
```

| Field | Type | Meaning |
|---|---|---|
| `id` | string | Library id, a ULID (26 characters, no prefix). It never changes. |
| `name` | string | Display name. A new library takes the folder name. |
| `format` | integer | Library format version, `1`. A higher value is refused. |
| `created` | string | Creation time, RFC 3339 in UTC with second precision. |

Unknown fields are kept.

## `.inkstead/local/device.json`

```json
{
  "device": "d-01JBX4P0000000000000000000"
}
```

Each device that writes to a library needs its own id, because it names that device's CRDT log folder. The apps should create one id per installation (`new_device_id()`), keep it in app-private storage, and open libraries with `open_library_as_device(path, id)`. When they call `open_library(path)` instead, the core keeps the id in this file. That is a stopgap for M0: a folder synced through a cloud drive would carry the file to the other devices, so they would share one id.

## Identifiers

New ids are a type prefix, a dash and a ULID. Ids read from files may use any body of 1 to 64 characters from `A-Z a-z 0-9 _ -`, so hand-written ids such as `l-main` are valid.

| Prefix | What |
|---|---|
| `b-` | notebook (`book.json` field `id`) |
| `p-` | page; the page file is `<id>.inkj` |
| `s-` | stroke |
| `l-` | layer; every new notebook starts with `l-main` |
| `o-` | object on a page |
| `d-` | device |

The library id is a bare ULID. The architecture documents mention UUIDv7 for library and item ids; M0 uses ULIDs everywhere.

## Notebooks

A notebook is a folder whose name ends in `.ink` and that contains a readable `book.json`. A new notebook is created in the library root with a folder name made from its title (see [File names](#file-names)), one layer `l-main` named "Layer 1", and one empty A4 portrait page with the template `lined`.

### `book.json`

```json
{
  "format": "inkstead-book",
  "version": 1,
  "id": "b-01JBX4N7S5D3F1G9H7J5K3L1M9",
  "title": "Biology",
  "direction": "ltr",
  "created": 1761390000000,
  "layers": [
    {
      "id": "l-main",
      "name": "Layer 1",
      "order": "a0",
      "visible": true,
      "locked": false,
      "opacity": 1.0
    }
  ],
  "pages": [
    {
      "id": "p-01JBX4Q8RW3KZ5V7N2M4C6T8E0",
      "order": "a0",
      "size": "A4",
      "orientation": "portrait",
      "template": "t-lined-n"
    },
    {
      "id": "p-01JBX4QB6M1T9V3C5X7Z2N4P6R",
      "order": "a1",
      "size": "A4",
      "orientation": "portrait",
      "locked": true
    }
  ],
  "cover": {
    "color": "#2A6F4EFF",
    "kind": "color",
    "label": "BIO"
  }
}
```

This is the test fixture `core/crates/inkstead-core/tests/fixtures/book.json`; reading and rewriting it gives the same bytes. `cover` and the page's `locked` are fields the M0 core does not know yet; they are kept.

Top level:

| Field | Type | Required | Meaning |
|---|---|---|---|
| `format` | string | yes | Always `"inkstead-book"`. |
| `version` | integer | yes | `1`. A higher version is refused. |
| `id` | string | yes | Notebook id. It does not change on rename or move; links use it. |
| `title` | string | yes | Display name. It may contain characters the folder name cannot. |
| `direction` | string | no | Reading direction, `"ltr"` or `"rtl"`. Missing reads as `"ltr"`. |
| `created` | integer | no | Creation time, Unix milliseconds. Missing reads as `0`. |
| `layers` | array | no | See below. |
| `pages` | array | no | See below. |

Layer:

| Field | Type | Required | Meaning |
|---|---|---|---|
| `id` | string | yes | Layer id; strokes refer to it. |
| `name` | string | yes | Display name. |
| `order` | string | yes | Order key ([ink-format.md](ink-format.md#order-keys)); layers are drawn from the lowest key up. |
| `visible` | boolean | no | Missing reads as `true`. |
| `locked` | boolean | no | Missing reads as `false`. |
| `opacity` | number | no | 0 to 1. Missing reads as `1`. |

Page:

| Field | Type | Required | Meaning |
|---|---|---|---|
| `id` | string | yes | Page id; the page is `<id>.inkj` in the same folder. |
| `order` | string | yes | Order key; pages are listed from the lowest key up. |
| `size` | string | no | `A4`, `A5`, `Letter`, or a name this version does not know (kept). Missing reads as `"A4"`. |
| `orientation` | string | no | `"portrait"` or `"landscape"`. Missing reads as `"portrait"`. |
| `template` | string | no | Template name, see [Templates](#templates). Written only when set. |
| `bookmark` | object | no | The page is bookmarked (PAG-10). Optional fields `name` (string) and `color` (`#RRGGBBAA`); the M1 apps write `{}`. Absent means no bookmark. |
| `deletedAt` | integer | no | The page was deleted at this time (Unix milliseconds). It is not shown, but the entry and its files stay so it can be restored (PAG-08). |

Unknown fields are kept at the top level, in layers and in pages. The file is written with the same rules as `.inkj` ([ink-format.md](ink-format.md#how-the-core-writes-a-file)): fixed field order, layers and pages sorted by `order` then `id`, unknown fields after the known ones and sorted by name, atomic write, untouched when unchanged.

### Page operations

- Inserting a page gives it an `order` key between its neighbors among the pages that are not deleted, the paper size of the page before it (or after it, at the start), and an empty `.inkj` and `.svg`.
- Moving a page changes only its `order`. When two pages share a key (inserted on two devices at the same moment) the visible pages are first renumbered after the highest key in use.
- Duplicating a page makes a new page right after it with the same size, orientation and template, and a copy of every stroke (new stroke ids, everything else the same) and object. The bookmark is not copied.
- Deleting a page sets `deletedAt`. When no page is left, a new empty page with the same size and template is added.

### Templates

A page's `template` names its paper pattern. The apps draw it from the name with the theme's `template-line` color; the SVG preview uses `#BCD0E2` on `#FFFFFF`. Built in (PAG-03):

| Name | Pattern (pt; 1 mm = 2.8346 pt) |
|---|---|
| `blank` | nothing |
| `lined` | horizontal lines 0.5 pt wide every 20.13 pt (7.1 mm), the first at 60.38 pt (three spacings) from the top, while inside the page; a vertical margin line 0.5 pt wide at 70.87 pt (25 mm) from the left edge, or from the right edge when the notebook's `direction` is `rtl` |
| `dotted` | dots 1.2 pt across at every multiple of 14.17 pt (5 mm) in x and y, inside the page (not on the edges) |
| `grid` | horizontal and vertical lines 0.5 pt wide at every multiple of 14.17 pt (5 mm), inside the page |

A missing template, or a name not in this table (for example one written by a newer version), is drawn blank and kept as it is.

## Pen box

The pen presets (PEN-09) live in a library-wide Yrs document with id `settings`, so they follow the library. Its roots:

| Root | Content |
|---|---|
| `meta` | `schema` (1), `penboxSet` (true once the pen box was saved) |
| `penbox` | preset id → map `name`, `order` (order key), `style` (the same value as a stroke's `style` in a page document: `tool`, `brush`, `color`, `width`, ...) |

Until `penboxSet` is true the apps show six defaults and nothing is written: `pen-ballpoint-black`, `pen-ballpoint-blue`, `pen-ballpoint-red` (ballpoint, 0.5 mm = 1.42 pt), `pen-fountain-black` (0.7 mm = 1.98 pt), `pen-pencil-gray` (0.6 mm = 1.7 pt) and `pen-highlighter-yellow` (5 mm = 14.17 pt), in the colors of the default palette. The ids are fixed, so two devices starting fresh never duplicate them. Saving replaces the whole list (at most 24); presets without an id get `pen-<ULID>`, and unchanged presets are not rewritten. There is no readable mirror file for the settings document.

## Item paths and names

Every item (folder, notebook, note, other file) is named by its path relative to the library root, with `/` between names, for example `Courses/Biology/Cells.md`. The root is the empty path `""`. Paths have no leading or trailing `/`, no `.` or `..` parts, and no empty parts; the core refuses anything else.

Names are compared and stored in Unicode NFC. A name stored decomposed on disk (older macOS file systems, some sync tools) is found by its NFC form and reported in NFC. Names the core creates are written in NFC.

## The library tree

`list_folder(path, sort)` lists one folder. An entry is:

| Kind | What |
|---|---|
| `notebook` | a folder named `*.ink` that holds `book.json` |
| `folder` | any other folder |
| `note` | a file named `*.md` |
| `file` | any other file |

Hidden, and never listed, searched or indexed:

- every name starting with `.` (including `.inkstead/`, `.obsidian/`, `.git/`) and everything inside;
- symbolic links;
- `*.pdf.ink/`, `*.epub.ink/`, `*.pdf.md` and `*.epub.md` when the PDF or EPUB they belong to is next to them (companions);
- names matched by `.inksteadignore` (below).

The display name of a note is its file name without `.md`; of a notebook, its `book.json` title; otherwise the file or folder name. The default order is by name, ascending, folders first (notebooks sort with notes and files), comparing names without case and with digit runs as numbers (`Note 2` before `Note 10`; Arabic-Indic digits count as digits). Other orders: modified, created, size, kind. Ties fall back to the name.

### `.inksteadignore`

Two optional files, read when the library opens and joined: `<library>/.inksteadignore` and `<library>/.inkstead/.inksteadignore`. One pattern per line, in a subset of the `.gitignore` syntax:

- empty lines and lines starting with `#` are skipped; lines starting with `!` (negation) are skipped too;
- a pattern without `/` matches the name of an item at any depth: `*.tmp`, `Thumbs.db`;
- a pattern with `/` matches the whole path from the library root: `Archive/old/*.md` (a leading `/` is allowed and changes nothing);
- a trailing `/` matches only folders: `build/`;
- `*` matches any characters within one name, `?` one character, `**` any number of folders: `**/cache`;
- a hidden folder hides everything inside it.

Patterns always in effect: `Thumbs.db`, `desktop.ini`, `*.inkstead-tmp`.

### Creating, renaming and moving

- `create_folder(parent, name)`, `create_note(parent, title)` and `create_notebook_in(parent, title)` make the item in `parent` with a name built by the [file name rules](#file-names); a taken name gets ` (2)`, ` (3)`, .... A new note's file is `# <title>` and a line break.
- `rename_item(path, new_name)`: for a note `new_name` is the name without `.md`; for a notebook it is the title (`book.json` and the folder name both change); for a file the full name, and the old extension is kept when the new name has none. A name already taken in the folder is refused (compared without case). A rename that changes only the case goes through a temporary name, so it works on file systems that ignore case.
- `move_item(path, new_parent)`: a folder cannot move into itself. A taken name in the target folder gets ` (2)`, ` (3)`, ....
- `import_file(source, parent)` copies a file into the library. `.md`, `.markdown` and `.txt` files that are valid UTF-8 become notes named `*.md`; other files are copied as they are.

Open notes are saved before a rename or move and follow it. Links in other notes are then updated (see [Link updates](#link-updates)).

## Trash

`trash_item(path)` moves the item into `.inkstead/trash/<id>/<name>`, where `<id>` is `t-` and a ULID and `<name>` the item's file or folder name, and writes `.inkstead/trash/<id>.json` next to that folder:

```json
{
  "format": 1,
  "name": "Old note.md",
  "kind": "note",
  "originalParent": "Courses",
  "trashedMs": 1761480000000,
  "device": "d-01JBX4P0000000000000000000"
}
```

| Field | Type | Meaning |
|---|---|---|
| `format` | integer | `1`. |
| `name` | string | The file or folder name inside `<id>/`. |
| `kind` | string | `folder`, `notebook`, `note` or `file`. |
| `originalParent` | string | Item path of the folder it was in; `""` for the root. |
| `trashedMs` | integer | When it was trashed, Unix milliseconds. |
| `device` | string | The device that trashed it. |

Unknown fields are kept. The JSON file is written first (atomically), then the item is moved. A `t-*` folder without its JSON file (a crash in between) is still listed: name from the folder's single entry, kind from the entry, time from the folder's modification time, original folder the root.

Links to a trashed item are left as they are; they show as missing until it comes back.

- `list_trash()` lists entries, newest first. `days_left` counts whole days, rounded up, until 30 days after `trashedMs`; 0 means due.
- `restore_trash(id)` moves the item back into `originalParent`, or into the root when that folder no longer exists. A taken name gets ` (2)`, ` (3)`, .... Both trash files are removed.
- `delete_trash(id)` and `empty_trash()` delete for good.
- `purge_trash(days)` deletes entries trashed more than `days` days ago; the apps call it with 30 at start.

## Markdown notes

Any `*.md` file is a note. The file holds the whole note, front matter included; the core does not add anything to it.

A note's document id is `md:` and its item path (for example `md:Courses/Cells.md`); there is no stable note id until the manifest (SYN-01). When the core renames or moves a note, the new path's document gets the note's full state as one update with origin `rename`. Log records already stored under the new path (left by an earlier note there that was renamed, moved or trashed) would otherwise come back. So whenever the core puts a note at a path, by create, rename, move, restore or import, and the log has records for that path, it loads that document, sets its text to the file's text (origin `import`) and saves. The file is the truth in that case.

### Links

The core reads these links from note text:

| Form | Example |
|---|---|
| wikilink | `[[Cells]]`, `[[Courses/Cells]]`, `[[Cells#Mitosis]]`, `[[Cells\|label]]` |
| embed | `![[Cells]]`, `![[diagram.png]]` |
| Markdown link | `[label](Cells.md)`, `[label](../Courses/Cells.md#mitosis)`, `[label](<My note.md>)` |

Markdown link targets are percent-decoded; links with a scheme (`https:`, `mailto:`, ...) are not library links. Links inside code and inside front matter do not count.

A target resolves the way Obsidian does it: a path with `/` is tried from the library root, then relative to the linking note, then as a path suffix; a bare name matches a file name, and a note's name without `.md`. When several items match, the one in the linking note's folder wins, then the shortest path, then the alphabetically first. Names compare without case, in NFC.

### Link updates

After a rename or move, every note with a link that resolved to the moved item (or to anything inside a moved folder) is rewritten, in the form it had:

- a wikilink keeps the bare name when that name is still unambiguous, and becomes the path from the root otherwise; the `#anchor` and `|label` stay;
- a Markdown link gets the new path relative to the linking note, percent-encoded (spaces as `%20`) unless it was written in `<...>`; the `#anchor` stays.

Relative Markdown links inside a moved note, and inside notes of a moved folder, are rewritten so they still point at the same items. Each rewritten note is saved with origin `rename`, so the change goes through its document and the CRDT log like any edit.

### Tags and properties

A tag is `#` at the start of a line or after white space, followed by letters, digits, `_`, `-` and `/`, with at least one character that is not a digit (`#2026` is not a tag). `/` nests: `#biology/cells` also counts for `#biology`. Tags compare without case; the front matter keys `tags` and `tag` add tags (a list, or a string split at commas and spaces; `#` optional). Front matter is YAML between `---` lines at the very top of the file.

## Search index

The search index is a cache. It is never written inside the library: the apps pass a folder in app-private storage (`attach_index(cache_dir)`), and the core refuses one inside the library folder. It writes `<cache_dir>/index.sqlite` (SQLite in WAL mode, so also `index.sqlite-wal` and `index.sqlite-shm`). Without that call the index is kept in memory.

The file records the library id and a schema version (`1`); a file for another library, a different version or a damaged file is deleted and rebuilt. It holds one row per visible item (path, kind, size, times), the text of notes for full-text search (SQLite FTS5, contentless, with text folded to lowercase without accents or Arabic letter variants), tags, links, and up to 200 recently opened items. A reindex compares size and modification time with the files and reads only what changed. Deleting the file loses only the recent list.

## What `list_notebooks` shows

The M0 call, kept for the shells. The core walks the whole library and returns notebooks and Markdown notes, newest first (then by title, then by id). It skips:

- every file or folder whose name starts with `.` (including `.inkstead/` and `.obsidian/`), and everything inside them;
- PDF and EPUB companions: `*.pdf.ink/`, `*.epub.ink/`, `*.pdf.md`, `*.epub.md`;
- `.ink` folders without a readable `book.json`;
- symbolic links;
- names matched by `.inksteadignore`.

It does not descend into `.ink` folders. For a notebook, `modified_ms` is the newest modification time of `book.json` and the `.inkj` files; for a note, the file's modification time. `kind` is `ink` or `markdown`.

## File names

A new folder, notebook or note gets a file name made from its title:

- `:` becomes `꞉` (U+A789, looks the same);
- `/ \ * ? " < > |` and control characters become `-`;
- leading and trailing spaces and trailing dots are removed;
- an empty name, or one starting with `.`, gets `Untitled` in front;
- the name is stored in NFC;
- when the name is taken (compared without case, in NFC), ` (2)`, ` (3)`, ... is added before the extension.

The title itself is kept unchanged in `book.json`.

## CRDT log

Every notebook, page and note is a Yrs document (the Rust port of Yjs). The readable files are written from the document. Every change is stored as a Yrs update in the CRDT log, so two devices that edit offline merge without conflicts once their logs meet.

### Documents

| Document id | Root types |
|---|---|
| `book:<notebook-id>` | `meta` (map: `schema`, `title`, `direction`, `created`, `extra`), `layers` (map: layer id → map `name`, `order`, `visible`, `locked`, `opacity`, `extra`), `pages` (map: page id → map `order`, `size`, `orientation`, `template`, `bookmark`, `deletedAt`, `extra`) |
| `page:<page-id>` | `meta`, `strokes`, `objects`, see [ink-format.md](ink-format.md#the-page-in-the-crdt) |
| `md:<relative path>` | `body` (text: the whole file), `meta` (map: `schema`) |
| `settings` | `meta`, `penbox`, see [Pen box](#pen-box) |

`schema` is `1`. `extra` holds unknown fields of an imported file and is present only when there are any. Text positions in `body` are UTF-16 code units. Every transaction is tagged with an origin: `local-ui` for edits, `remote` for updates from other devices and from the log, `import` for files read into a document, `rename` for link updates and for a note's state copied to its new path. Note undo tracks only `local-ui`.

A page is its own document rather than a Yrs subdocument of the notebook, so a page is loaded only when it is opened.

When a document has no records in any log but its file exists (a page made by another app, a library copied without `.inkstead/`), the file is imported into a new document. Two devices that import the same file independently would each insert its content; for notebooks and pages this is harmless (the same keys get the same values), for Markdown notes the text would appear twice. The manifest and external-change handling (SYN-01, SYN-02) remove this case.

### Log files

Each device writes only to `.inkstead/crdt/<device-id>/`, so two devices never write the same file, even in a cloud folder. Readers read the folders of all devices. A device folder holds segments `seg-NNNNNN.log` (six digits, from `000001`). A device appends to its newest segment and starts the next one once a record would take it past 8 MiB.

A segment:

```text
header   "INKSTLOG" (8 bytes ASCII), format version u32 little-endian (= 1)
records  one after another until the end of the file
```

A record:

```text
u32 LE   payload length in bytes
payload  kind (u8), document id length (u16 LE), document id (UTF-8), data
u32 LE   CRC-32C (Castagnoli) of the payload
```

| Kind | Data |
|---|---|
| 1 `update` | a Yrs update, v1 encoding |
| 2 `checkpoint` | reserved for version markers (ORG-12); not written yet, skipped by readers |
| 3 `snapshot` | the full state of a document as one Yrs v1 update; not written yet, read like an update |

Other kinds are skipped. A segment with a higher format version is refused. Reading stops at the first record that is cut off or fails its CRC (a crash during a write); the records before it count. Before appending, a device truncates a damaged tail of its own newest segment. Each append is synced to disk.

Saving a document appends the changes made since the last save as one merged update record, then rewrites the readable file. Updates from other devices that were applied to an open document are also written to this device's log, which is harmless because applying a Yrs update twice changes nothing. To load a document, the core applies the records for its id from all device folders; the order does not matter.

Not in M0: packs and compaction (SYN-03), the private state cache, version markers, and detection of files changed outside Inkstead (SYN-02).
