# Version history

How `inkstead-core` keeps versions of a note (ORG-12, M8). Code: `core/crates/inkstead-core/src/history.rs`. The CRDT log itself is described in [library-format.md](library-format.md#crdt-log).

## What a version is

A version is the whole text of a Markdown or text note at one moment. The core keeps the text itself, compressed, rather than a state vector into the note's own document: note documents garbage-collect deleted text, so an old state could not be rebuilt from them.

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

## Not covered yet

Notebook pages, PDF annotations and keyframes of the spec are not versioned yet: only Markdown and text notes are.
