# Library format, version 1

A library is a regular folder. Inkstead adds one hidden folder, `.inkstead/`, and otherwise stores notes as files that other programs can open. This document describes the layout exactly as `inkstead-core` reads and writes it in M2b (`core/crates/inkstead-core/src/library.rs`, `manifest.rs`, `materialize.rs`, `cache.rs`, `tree.rs`, `trash.rs`, `ignore.rs`, `relink.rs`, `book.rs`, `doc/`, `penbox.rs`, `template.rs`, `crdt/`). The page files are described in [ink-format.md](ink-format.md); what a device keeps for sync, and what goes to the server, in [sync-client.md](sync-client.md).

## Layout

```
MyLibrary/
├── .inkstead/
│   ├── library.json             library id, name, format version, creation date
│   ├── .inksteadignore          optional, names the library hides (see below)
│   ├── local/
│   │   └── device.json          this copy's device id (M0 fallback, see below)
│   ├── state/
│   │   ├── playback.json        last playback position per recording (M5, a copy)
│   │   ├── timer.json           the running study timer (M7, a copy)
│   │   └── focus-<device>.json  focus mode on that device (M7, LRN-10)
│   ├── study/                   review history and FSRS presets (M7, study-format.md)
│   │   ├── reviews-2026.jsonl   one line per review, a year per file; not rebuildable
│   │   ├── quiz-results.jsonl   finished quizzes
│   │   ├── sessions.jsonl       finished study timer blocks
│   │   └── fsrs.json            FSRS presets (a copy)
│   ├── trash/
│   │   ├── i-<ULID>/            one folder per trashed item, named by its item id
│   │   │   └── Old note.md      the item itself, under its name
│   │   └── i-<ULID>.json        where it came from
│   └── crdt/
│       ├── d-<ULID>/            one folder per device; only that device writes in it
│       │   ├── pack-000001.pack compacted documents (SYN-03)
│       │   ├── seg-000001.log
│       │   └── seg-000002.log
│       └── d-<ULID>/
├── Biology.ink/                 handwritten notebook
│   ├── book.json                title, layers, page list and order
│   ├── p-<ULID>.inkj            one file per page
│   ├── p-<ULID>.svg             its preview (ink-format.md, "SVG preview")
│   ├── p-<ULID>.inkj
│   ├── p-<ULID>.svg
│   ├── assets/                  pictures and sticker art (M4)
│   └── audio/                   recordings and their metadata (M5)
├── .inksteadignore              optional, same syntax as the one in .inkstead/
├── Plan.md                      Markdown note
├── Diagram.png                  any other file is shown as a file
└── Courses/                     folders nest freely
    └── Cells.md
```

Notebook covers (M9) are not files of their own: the choice is a key of the manifest entry and a picture is one of the notebook's assets, see [Folder colors, covers and pins](#folder-colors-covers-and-pins-m9). `assets/` arrived in M4 and `audio/` in M5 ([audio-format.md](audio-format.md)). Since M3 the core writes `File.pdf.ink/`, `File.pdf.md` and `Book.epub.md` next to PDFs and EPUBs; see [annotation-format.md](annotation-format.md). The search index, the cache and the sync keys never go in the library; they live in app-private storage (see [Search index](#search-index) and [App-private cache](#app-private-cache)).

## Opening a library

`open_library_with(path, app_data_dir, device_id)` (and the older `open_library(path)`, which keeps the cache in memory):

1. Creates the folder if it does not exist. A path that is a file is refused.
2. Creates `.inkstead/` if needed.
3. Reads `.inkstead/library.json`, or creates it with a new id when it is missing.
4. Chooses the device id: the one the app passes, or the one in `.inkstead/local/device.json` (created when missing). A library used before with another device id opens normally; the new id simply gets its own log folder.
5. Opens the cache in `<app_data_dir>/libraries/<library id>/crdt-cache.sqlite`.
6. Loads the [manifest](#manifest). The first time (a library from M2 or earlier, or a folder made by other apps) every item on disk gets an entry; a note's M2 history (document `md:<path>`) is copied to its new document as one snapshot record.
7. Reads the folder for changes made outside Inkstead and writes what the manifest says (see [Changes made outside Inkstead](#changes-made-outside-inkstead)).
8. Starts sync when `<app_data_dir>/libraries/<library id>/sync.json` exists.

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

### Fields added in M4

All optional, so `version` stays 1 and an older core keeps them as unknown fields.

Layer: `deletedAt` (Unix ms; the layer and its content are hidden and can be restored for 30 days, then they are no longer listed) and `hiddenOn` (array of page ids where the layer is hidden).

Page: `locked` (boolean, the page cannot be edited) and `plannerDate` (the period of a planner page: `2027`, `2027-03`, `2027-W11` or `2027-03-15`). A whiteboard page has the size `whiteboard`.

Top level:

| Field | Type | Meaning |
|---|---|---|
| `outline` | array | The notebook outline (PAG-13): items `{ id, title, page, y, parent, order }`, `id` `u-<ULID>`, `y` in pt from the top of the page, `parent` the id of the parent item. An item whose page is deleted stays and comes back with the page. |
| `view` | object | `{ "openIn": "read" }`: the notebook opens in read mode. `"layout": "paged"`: the horizontal page flow, one page at a time (PAG-09); missing, or a layout this version does not know, is the vertical flow. |
| `planner` | object | The notebook is a planner: `{ from, to, pages, weekStart, locale, hijri, style, paper, weekLayout }`, see [Planners](#planners). |

M5 adds `audioReplay` (object): the stroke replay setting during playback (AUD-03), see [audio-format.md](audio-format.md#in-the-notebook-document). It is a key of `meta` in the CRDT document.

Paper options (flow 2, before 1.0): a page has `paperColor` (`#RRGGBBAA`) when its paper is not white (the Add page sheet offers cream `#FBF6EAFF`, gray `#EEF1F1FF` and dark `#1E2526FF`; any color is read); the SVG preview fills the page with it, and dark paper (relative luminance under 0.25) gets template lines in `#46575A`. A page of the size `endless-v` is A4 wide and grows: the core keeps half an A4 page (420.95 pt) of room under its lowest ink and stores the current height as `width` and `height`, as for a page that grew by Insert space; leaving the page trims it back, never under A4's height. The top level may have `defaults`, the paper for new pages ("Use for new pages", Notebook settings): `{ "template", "size", "orientation", "paperColor" }`; without it a new page gets the paper of the page before it. The notebook's `direction` (`ltr`, `rtl`) can be changed in Notebook settings; it moves the margin of lined paper. In the CRDT document `paperColor` is a key of the page's map and `defaults` a key of `meta`.

M10 adds `liveMath` (boolean, live math on the page, AUD-21) in two places: on a page ("This page") and at the top level ("Notebook"). A page without its own value follows the notebook; `false` on a page keeps it off while the notebook is on. Each page keeps its own variables (Q-AUD-12). Answers are not stored anywhere: every device works them out from the page's `.text.json`, and the page's SVG preview shows them as text. In the CRDT document `liveMath` is a key of the page's map and of `meta`.

In the notebook's CRDT document, `outline` is a map of item id to a nested map, layers keep `deletedAt` and `hiddenOn` as their own keys, pages keep `locked` and `plannerDate` as their own keys, and `view` and `planner` are keys of `meta`. Two devices can rename and move the same item or layer at once; a delete beats a concurrent rename (a deleted layer keeps the new name and its content, ready to restore).

### Assets

Pictures and stickers placed on pages are stored in `Name.ink/assets/<first 16 hex digits of the SHA-256>.<ext>`, once per notebook however often they are used. Objects point at them with `src: "assets/..."`.

### Recordings

Audio recorded while writing, and imported audio, lives in `Name.ink/audio/` as `r_<ULID>.m4a` (or `.aac`) with `r_<ULID>.json`; the metadata is kept in the notebook document's root map `audio`. See [audio-format.md](audio-format.md).

### Planners

A planner is a notebook made by the planner builder, with a page per year, month, ISO week and day between `from` and `to` (at most three years), in the order year, month, week, day. Weeks are keyed by the ISO week of their fourth day, so a week that starts on Sunday or Saturday has one stable key. Each planner page has the template `blank` and its `plannerDate`; the apps draw the planner template the core computes from the date (`templateArt`): grids, headings, Hijri dates (Umm al-Qura) when `hijri` is on, edge tabs for the year and its months, and tap targets between year, month, week and day. These links are not stored: they follow from the dates. `locale` is `en`, `nl` or `ar` (Arabic pages are laid out right to left), `style` `classic`, `warm` or `mono`, `paper` `A4`, `A5` or `Letter`, `weekLayout` `rows` or `columns`.

### Stickers

The core has two built-in packs: Inkstead (vector `.inkj` stickers, CC0) and about 300 Twemoji 15.0.0 graphics (CC BY 4.0). Custom packs live in `.inkstead/stickers/<pack-id>/stickers.json` with their files:

```json
{ "version": 1, "id": "sp-...", "name": "Biology",
  "stickers": [ { "id": "st-...", "name": "Cell", "keywords": ["mitosis"], "file": "st-....inkj" } ] }
```

A pack exports and imports as a zip of that folder. Which packs are hidden is the synced setting `stickers.hidden`. Placing a sticker copies its file into the notebook's assets.

### Handwriting blocks

A handwriting block in a note is `_ink/<note>-<6 characters>.inkj` with `_ink/<note>-<6 characters>.svg`, in an `_ink` folder next to the note; the note embeds the `.svg`. The `.inkj` is an item of its own kind (`inkblock`) whose manifest entry has `notebook` `page:<page-id>`: it syncs as a page document and is hidden in folder listings, where the `.svg` shows as a file. When the note is renamed, its blocks are renamed with it and the embeds follow.

### Links on ink pages

The `link` field of an object is written like the inside of a wikilink and resolved like one: `#page=p-...` is a page of the same notebook, `Biology#page=p-...` or `Biology.ink#page=p-...` a page of another notebook, `Biology` the notebook, `Cells#Mitosis` a note and heading, `Paper.pdf#page=12` a document page (from 1), and `https://`, `http://` or `mailto:` addresses the web. "Linked from" for a page lists notes whose links name the page id and ink pages with objects that link to it.

### Page operations

- Inserting a page gives it an `order` key between its neighbors among the pages that are not deleted, the paper size of the page before it (or after it, at the start), and an empty `.inkj` and `.svg`. Inserting with a paper (Add page) uses that paper's template, size, orientation and color instead.
- Moving a page changes only its `order`. When two pages share a key (inserted on two devices at the same moment) the visible pages are first renumbered after the highest key in use.
- Duplicating a page makes a new page right after it with the same size, orientation and template, and a copy of every stroke (new stroke ids, everything else the same) and object. The bookmark is not copied.
- Deleting a page sets `deletedAt`. When no page is left, a new empty page with the same size and template is added.

### Templates

A page's `template` names its paper pattern. The apps draw it from the name with the theme's `template-line` color; the SVG preview uses `#BCD0E2` on `#FFFFFF` (on the page's `paperColor` when it has one, with `#46575A` lines on dark paper). Built in (PAG-03):

| Name | Pattern (pt; 1 mm = 2.8346 pt) |
|---|---|
| `blank` | nothing |
| `lined` | horizontal lines 0.5 pt wide every 20.13 pt (7.1 mm), the first at 60.38 pt (three spacings) from the top, while inside the page; a vertical margin line 0.5 pt wide at 70.87 pt (25 mm) from the left edge, or from the right edge when the notebook's `direction` is `rtl` |
| `dotted` | dots 1.2 pt across at every multiple of 14.17 pt (5 mm) in x and y, inside the page (not on the edges) |
| `grid` | horizontal and vertical lines 0.5 pt wide at every multiple of 14.17 pt (5 mm), inside the page |

A missing template, or a name not in this table (for example one written by a newer version), is drawn blank and kept as it is.

## Pen box and synced settings

The pen presets (PEN-09), synced app settings (SYN-10) and each device's last position (SYN-11) live in a library-wide Yrs document with id `settings`, so they follow the library. Its roots:

| Root | Content |
|---|---|
| `meta` | `schema` (1), `penboxSet` (true once the pen box was saved) |
| `penbox` | preset id → map `name`, `order` (order key), `style` (the same value as a stroke's `style` in a page document: `tool`, `brush`, `color`, `width`, ...) |
| `values` | setting key → a JSON value as a string (`theme`, `language`, `darkPages`, `editor.mode`, ...); written by `set_setting`, read by `setting` |
| `positions` | device id → map `item` (item id), `path` (item path when written), `page` (page id or `""`), `at` (Unix ms), `device` (device name) |
| `playback` | recording id → last playback position in ms (M5, AUD-05), copied to `.inkstead/state/playback.json` |

`handoff()` returns the newest position of another device when it is newer than this device's own, with the item's current path (found by item id, so it survives renames).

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

`trash_item(path)` marks the item trashed in the manifest (`trashedAt`, `trashedBy`, `originalParent`, `trashedSv`), then moves it into `.inkstead/trash/<id>/<name>`, where `<id>` is the item id (`i-` and a ULID) and `<name>` the item's file or folder name, and writes `.inkstead/trash/<id>.json` next to that folder. Other devices do the same when the manifest change reaches them. Libraries from M2 may still hold `t-<ULID>` entries; they are listed and restored as before. A deleted recording (M5) is an entry `a-<ULID>` that holds its audio files and names its notebook; see [audio-format.md](audio-format.md#deleting).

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

Unknown fields are kept. The JSON file is written first (atomically), then the item is moved. A trash folder without its JSON file (a crash in between) is still listed: name from the folder's single entry, kind from the entry, time from the folder's modification time, original folder from the manifest (the root for `t-` entries).

An edit wins over a delete: when another device changed a trashed item's documents after it was trashed (their state is ahead of `trashedSv`), the item comes back to its folder by itself.

Links to a trashed item are left as they are; they show as missing until it comes back.

- `list_trash()` lists entries, newest first. `days_left` counts whole days, rounded up, until 30 days after `trashedMs`; 0 means due.
- `restore_trash(id)` moves the item back into `originalParent`, or into the root when that folder no longer exists. A taken name gets ` (2)`, ` (3)`, .... Both trash files are removed.
- `delete_trash(id)` and `empty_trash()` delete for good, and remove the entries from the manifest.
- `purge_trash(days)` deletes entries trashed more than `days` days ago; the apps call it with 30 at start.

## Markdown notes

Any `*.md` file is a note. The file holds the whole note, front matter included; the core does not add anything to it.

A note's document id is `md:` and its item id (for example `md:i-01JBX4P0000000000000000000`), so renames and moves leave the document as it is. In M2 the id was `md:` and the item path; the first open of such a library copies that history to the new id (see [Opening a library](#opening-a-library)).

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
| `book:<notebook-id>` | `meta` (map: `schema`, `title`, `direction`, `created`, `extra`), `layers` (map: layer id → map `name`, `order`, `visible`, `locked`, `opacity`, `extra`), `pages` (map: page id → map `order`, `size`, `orientation`, `template`, `bookmark`, `deletedAt`, `extra`), `outline` (M4), `audio` (M5: recording id → map of the fields of `r_<ULID>.json` and `deletedAt`) |
| `page:<page-id>` | `meta`, `strokes`, `objects`, see [ink-format.md](ink-format.md#the-page-in-the-crdt) |
| `md:<item-id>` | `body` (text: the whole file), `meta` (map: `schema`), `cards` (M7: card id → map `at`, `q`, see [study-format.md](study-format.md#card-ids)) |
| `ann:<item-id>` | Annotations of a PDF or EPUB (M3), see [annotation-format.md](annotation-format.md#crdt-document-annitem-id) |
| `hist:<item-id>`, `hist:<item-id>:<version-id>` | Version history of a note (M8), see [version-history.md](version-history.md) |
| `manifest` | `meta`, `entries`, see [Manifest](#manifest) |
| `settings` | `meta`, `penbox`, `values`, `positions`, `playback`, see [Pen box and synced settings](#pen-box-and-synced-settings) |
| `study` | `meta`, `reviews`, `presets`, `quizResults`, `timer`, `sessions` (M7), see [study-format.md](study-format.md#the-study-document) |

`schema` is `1`. `extra` holds unknown fields of an imported file and is present only when there are any. Text positions in `body` are UTF-16 code units. Every transaction is tagged with an origin: `local-ui` for edits, `remote` for updates from other devices and from the log, `import` for files read into a document (and changes made outside Inkstead), `rename` for link updates. Note undo tracks only `local-ui`.

A page is its own document rather than a Yrs subdocument of the notebook, so a page is loaded only when it is opened.

When a document has no records in any log but its file exists (a page made by another app, a library copied without `.inkstead/`), the file is imported into a new document. Two devices that import the same file independently would each insert its content; for notebooks and pages this is harmless (the same keys get the same values), for Markdown notes the text would appear twice. Since M2b a note's document is keyed by its item id, and a new item gets a new id, so this happens only when two devices create the manifest entry for the same file on their own; the second import then sees the first one's text and changes nothing.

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
| 2 `checkpoint` | reserved; not written, skipped by readers. Version history uses documents of its own ([version-history.md](version-history.md)) |
| 3 `snapshot` | the full state of a document as one Yrs v1 update; read like an update |
| 4 `packed` | in packs only: the compacted state of a document, a zstd-compressed Yrs v1 update |

Other kinds are skipped. A segment with a higher format version is refused. Reading stops at the first record that is cut off or fails its CRC (a crash during a write); the records before it count. Before appending, a device truncates a damaged tail of its own newest segment. Each append is synced to disk.

Saving a document appends the changes made since the last save as one merged update record, then rewrites the readable file. Updates from other devices that were applied to an open document are also written to this device's log, which is harmless because applying a Yrs update twice changes nothing. To load a document, the core applies the records for its id from all device folders; the order does not matter.

Updates that arrive from other devices through sync are appended to this device's log (as `update` records) before they are applied, so they survive a crash and can be compacted.

### Packs and compaction

A device compacts its own folder (SYN-03) when the app pauses and its segments hold at least 2,000 records or 16 MiB. Every document's records from its segments and older packs are merged into one state and written as a `packed` record in a new pack `pack-NNNNNN.pack` (header `INKSTPAK`, format version u32 LE = 1, then records as in a segment). The pack is written atomically (a temporary file, synced, then renamed) before the old segments and packs are deleted. The texts of pruned versions are left out ([version-history.md](version-history.md#pruning)). Other devices' folders are never touched. Packs have no trailing index; readers build one in memory when they open the log.


## Manifest

The `manifest` document (SYN-01) holds the folder tree. Every folder, notebook, note and other file is an entry with a stable item id (`i-` and a ULID):

| Root | Content |
|---|---|
| `meta` | `schema` (1), `migrated` (true once the first folder scan filled it) |
| `entries` | item id → map with the keys below |

| Key | Meaning |
|---|---|
| `kind` | `folder`, `notebook`, `note` or `file` |
| `name` | the file or folder name as chosen (`Plan.md`, `Biology.ink`) |
| `parent` | parent item id, `""` for the root |
| `created`, `createdBy` | Unix ms and device id |
| `moved` | hybrid logical clock time of the last change of `parent`: 13-digit Unix ms, `-`, 4-digit hex counter, `-`, device id, so it sorts as text |
| `notebook` | for notebooks: the `book.json` id |
| `trashedAt`, `trashedBy`, `originalParent`, `trashedSv` | set while the item is in the trash; `trashedSv` is JSON `{docId: base64 state vector}` of the item's documents when it was trashed |
| `blob` | for files synced as blobs: map `id` (keyed BLAKE3 of the content, hex), `size` and, for a file that changed, `was` (the ids it came after), set from the file by the device that has it ([sync-client.md](sync-client.md#files-syn-18)) |
| `color`, `symbol`, `cover`, `pinned` | M9, optional strings: a folder's color and symbol, a notebook's cover, the time an item was pinned; see [Folder colors, covers and pins](#folder-colors-covers-and-pins-m9) |

Each property is its own key, so a rename on one device and a move on another both apply, and two renames of the same item end with one name everywhere. When the tree is written to disk:

- Two items with the same name in one folder (compared without case): the one created later gets ` (2)`, ` (3)`, ... on disk; the manifest keeps the chosen name.
- A cycle of moves made on two devices (A into B, B into A): the item with the latest `moved` time goes to the root.
- An entry whose parent is gone goes to the root.

### Folder colors, covers and pins (M9)

Four optional keys of a manifest entry. A key that is missing (or empty) means the default; removing a choice removes the key. Like every entry key they merge on their own, so a color chosen on one device and a pin made on another both apply; two devices changing the same key end with one value everywhere. Nothing is written to the folder on disk, the schema stays 1, and an older core keeps the keys without showing them.

| Key | On | Value |
|---|---|---|
| `color` | folders | A palette name: `red`, `orange`, `yellow`, `green`, `teal`, `blue`, `purple`, `pink`, `brown`, `gray`. The apps draw it with the theme's color, light or dark. |
| `symbol` | folders | `star`, `heart`, `book`, `briefcase`, `school`, `science`, `lightbulb`, `music`, `home`, `globe`, `calendar`, `pencil`; each app maps it to an icon of its platform. |
| `cover` | notebooks | `page` (the first page that is not deleted, drawn from its `.svg`), `builtin:<id>` (a cover drawn by the core: `navy-linen`, `forest-linen`, `coral-dots`, `sand-dots`, `ocean-stripes`, `plum-stripes`, `slate-grid`, `teal-waves`, `amber-sun`, `mint-blocks`, `ink-marble`, `kraft`) or `image:assets/<hash>.<ext>` (a PNG, JPEG or WebP of at most 8 MB stored as one of the notebook's [assets](#assets)). Without it the apps draw a plain cover color picked from the notebook id. |
| `pinned` | any item | The [hybrid logical clock](#manifest) time of the pin. Pinned items come first in their folder and are listed on the home screen in the order of these times. |

Unknown values (from a newer core) are kept and passed to the apps, which draw the default for them. The `cover` object some `book.json` files carry (see the fixture above) is a different, older idea and is still only kept.

Encrypted items: the keys are not secret (the manifest holds names in the clear too), so colors and pins work on encrypted folders, notes and notebooks. An encrypted notebook shows no cover; the core refuses a new cover for it and `notebook_cover` returns nothing. A cover picture chosen before encrypting is encrypted with the notebook's other assets.

Shared libraries ([collaboration.md](../collaboration.md)): the keys sync to every member; a reader's change stays on the reader's device, like their other changes.

## Changes made outside Inkstead

The core records, in the [cache](#app-private-cache), where each item is on disk and the size, modification time and BLAKE3 hash of each file it wrote. When the library opens and when the app resumes (`resume()`), it reads the folder (SYN-02):

- A new file or folder gets a manifest entry. A new note's text goes into its document.
- A missing item together with a new one with the same content (the same hash, the same notebook id, or a folder whose children moved with it) is a rename or move: the entry keeps its id and open notes follow.
- A missing item goes to the trash; other devices see it trashed. A missing file that was never synced as a blob is removed from the manifest.
- A note changed outside is merged three ways (the last text the core wrote, the file, and the document), so edits made at the same time in the app and elsewhere both stay. An open note hears it as a `Document` change.
- A changed `book.json` or page file is read into its document by id.

The core's own writes are recorded as it makes them, so they never look like outside changes.

## App-private cache

`<app_data_dir>/libraries/<library id>/crdt-cache.sqlite` (SQLite, WAL) can be deleted at any time; it is rebuilt from the folder and the log. Tables:

| Table | Content |
|---|---|
| `meta` | key → value: `sync_last_seq` (the server position received so far), `sync_msg_counter` (next message id), `sync_devices` (the last device list), `sync_last_synced`, `device_name` |
| `mat_items` | item id → path on disk, kind, trashed |
| `mat_files` | path → size, modification time, BLAKE3 hash, and for notes the text last written (`base` of the three-way merge) |
| `outbox` | local updates not yet confirmed by the sync server: document id, update, time, message id |


## Text files, daily notes and quick capture (M6)

### Text items

`.txt` and `.base` files are text items: kind `text` in the manifest. Like a note, a text item's content is a document (`md:<item id>`), so edits from two devices merge line by line instead of one file replacing the other, and the file on disk is written from the document. Inkstead edits them for todo.txt, calendar.txt, Bases views and checklists ([tasks-format.md](tasks-format.md)); other `.txt` files open in the plain text editor. In the tree they show as files.

A `.txt` or `.base` file that an older version recorded as kind `file` becomes a text item the next time the folder is read or the file is opened: the entry keeps its id, its `blob` key goes, and the file's content becomes the document's first state. Versions before M6 do not know the kind `text` and leave such entries out of their tree.

### Daily notes

A daily note is `<daily.folder>/<date in daily.format>.md` (defaults `Daily notes` and `YYYY-MM-DD`; the format may hold folders, as in `YYYY/MM-MMMM/YYYY-MM-DD dddd`). Its first text comes from `daily.template`. Two devices that open the same day while offline both create the note, so creation is made to merge:

- The item id is `i-` and a ULID made of the first 16 bytes of `BLAKE3("inkstead derived item id\0" + library id + "\0" + path)`. Missing folders on the way get ids the same way.
- The first content is one Yrs update with client id 0, built only from the date (the template is expanded without the clock time, clipboard or questions). Both devices make the same update, so the text appears once.

`daily.dayStart` (hours, default 0) moves the start of the day for "today", for people who write after midnight. `daily.lang` sets the language of month and day names.

### Voice notes

Voice notes (M5, AUD-07) live in `Voice notes/`: one Markdown note per conversation (`Inbox.md` is made the first time, with an item id derived from its path as for daily notes, and the folder too), the audio in `Voice notes/audio/` and photos in `Voice notes/photos/`. Each message is a block of the note that starts with an `<!-- inkstead:voice … -->` comment. Transcripts sit next to their audio as `.vtt` and `.transcript.json` and are hidden from listings. See [transcript-format.md](transcript-format.md).

### Quick capture

Quick capture makes a note or notebook in `quickCapture.folder` (default `Inbox`, made again when it was deleted) named with `quickCapture.nameFormat` (default `YYYY-MM-DD HH.mm`). The manifest entry gets the key `capturedVia`, the way it was made: `widget`, `shortcut`, `tile` or `lockscreen`.

### Rendered formulas and diagrams

KaTeX and Mermaid output is cached in `<app_data_dir>/libraries/<library id>/render/` (one file per key), never in the library. The key is a BLAKE3 hash of the renderer version, the kind, the source and either the KaTeX macros (formulas) or the theme (diagrams). Custom callout types and KaTeX macros live in the synced settings document (`markdown.callouts`, `markdown.katexMacros`), with read-only copies in `.inkstead/callouts.json` and `.inkstead/katex-macros.json` for other tools.
