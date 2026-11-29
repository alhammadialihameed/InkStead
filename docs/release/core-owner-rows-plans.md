# Core plans for owner-kept rows (29 November 2026)

Four owner-kept rows (docs/release/owner-kept-rows.md, flow 3) need the core before an app can build them; Android's
#976 names them. These are the plans for the core part, with what each app does on top. Nothing here is built yet.
Already in the core (branch core/age-export-rename-links): export as an encrypted `.zip.age` (`export_encrypted`,
`decrypt_export`) and a rename that can leave the links to it (`rename_item_with`). "Write dates as: Plain date"
needs no core: the editor writes the date it suggests, so a plain date is the app putting `2026-11-30` in place of
the typed words instead of a due field; `tasks.format` values other than `dataview` already read as the Tasks style.

## 1. Embed block: Edit here, Create heading, Show pictures in this vault (M)

Today `markdown/links.rs` marks a link as `embed` and `markdown/blocks.rs` turns only a lone `![[x.svg]]` into a
handwriting block (`svg_embed_target`).

- **Core:** a new `MdBlockKind::Embed` for a paragraph that is only one `![[target]]` or `![[target#Heading]]`
  (not an `.svg` of a handwriting block, not a picture), with the resolved target path, the heading and whether
  it exists: `embed_block(note_path, text, range) -> EmbedBlock { target, heading, found, heading_found, range_in_target }`,
  using `resolve.rs` as links do. `range_in_target` is the part of the target note the embed shows (the whole
  note, or the heading's section), so an app can show it and write back into it.
- **Edit here:** the app edits that range in place and saves through the target note's own session
  (`open_note(target)`, then its edit API); the core needs nothing more.
- **Create heading:** `append_heading(target, heading)` writes `## Heading` at the end of the target (one undo
  step), so `heading_found` becomes true.
- **Show pictures in this vault:** a library setting `embeds.showPictures` (synced), read by the apps' renderers.
- **Tests:** blocks.rs unit tests for the new kind (found, missing note, missing heading, `.svg` untouched), and
  one for `append_heading`.

## 2. Open as a page (handwriting block) (M)

A handwriting block is an `.inkj` file beside its note (`inkblock/mod.rs`), not a notebook page.

- **Core:** `ink_block_to_page(inkj_path, notebook_path, at) -> PageSummary`: copies the block's strokes into a new
  page of a notebook (a new notebook next to the note when `notebook_path` is empty), with the page size of the
  block, through `Notebook::insert_page` and the same stroke import `import_page_file` uses. The block stays; the
  app may offer to replace it by a link to the page (`[[Notebook#p-N]]`, a link form the resolver already reads).
- **App:** Open as a page in the block's menu; the notebook opens on the new page.
- **Tests:** strokes and size carried over; a new notebook made when none is given; the block left as it was.

## 3. Can't open a note: View as text, Convert to UTF-8 (M)

`doc/note.rs` `read_file` fails with `Error::Format` when a file is not UTF-8.

- **Core:** `Error::NotUtf8 { path, encoding }` instead of the bare format error, with the encoding detected from
  the bytes (a BOM for UTF-16, else Windows-1252 or another single-byte code page by a small detector such as
  `chardetng` with `encoding_rs`; `encoding_rs` is already in the lock file through another crate, `chardetng` would be new;
  both are MIT or Apache-2.0). `decoded_text(path) -> String` returns the text read
  with that encoding, read-only. `convert_to_utf8(path)` rewrites the file as UTF-8 after keeping the old bytes as
  a version (the history the library keeps for a file changed outside Inkstead), then opens it as a note.
- **App:** the note screen shows "Can't open this note" with View as text (the decoded text, read-only) and
  Convert to UTF-8.
- **What `open_note` reports (Apple #990):** `NoteOpen { encoding, truncated, replaced }` beside the note: the
  encoding the bytes were read in (`utf-8` for every normal note), whether the file was cut short (a note over the
  size the editor takes, today's limit, is opened read-only up to it) and how many bytes could not be decoded. The
  apps show the banner from it, so "Can't open a note" and "Opened as Windows-1252" come from one call.
- **Tests:** a UTF-16 file with a BOM, a Windows-1252 file with é and €, conversion keeps the old bytes, a UTF-8
  file still opens as before.

## 4. Conflict: Keep both, Keep mine, Take theirs (L)

Edits from other devices merge in the CRDT, and a file changed outside Inkstead merges three ways
(`merge.rs` `three_way`): "where both changed the same text, the internal text stays and the external text is
inserted in front of it". Nothing is reported, so there is never a conflict to choose about.

- **Core, step 1:** `three_way` also returns the overlapping ranges (both sides changed the same text) as
  `Conflict { range_mine, theirs_text }`, and the note keeps them as a list until they are resolved
  (`note_conflicts(path)`), announced with a change event. The CRDT path for other devices stays automatic (its
  edits interleave by design); only external file changes, and sync through a plain cloud folder that arrives as
  file changes, produce conflicts.
- **Core, step 2:** `resolve_conflict(path, id, choice)`: Keep mine drops the inserted text, Take theirs replaces
  the range with theirs, Keep both writes theirs as a new note "Name (conflict).md" next to it and keeps mine; each
  is one undo step.
- **The notice when an open note changes outside Inkstead (md-conflict, Apple #1005):** the merge of an external
  change (`materialize.rs`, through `three_way`) also sends a change event `ExternalEdit { path, overlapped }` for the
  open note. The app shows "Changed outside Inkstead" for a merge that needed nothing, and the conflict bar when
  `overlapped` is true. Both come from the same place.
- **App:** a bar over the note while it has conflicts, opening a sheet with the three choices per conflict.
- **Tests:** overlapping and non-overlapping changes; each choice; a resolved conflict is gone after reopening.
- **Size:** two to three days for the core, a day per app.

## 5. Open a vault: what it holds and what Inkstead can't read (M, Apple #990)

A vault opened in place (a library location, or an Obsidian folder chosen as the library) has no import report
today: the import path (`exchange/import.rs`, `ImportReport`) only runs for a copy.

- **Core:** `vault_report(folder) -> VaultReport`, read-only, walking the folder as the tree does:
  - counts: notes, notebooks, PDFs and ePubs, pictures, other files, folders;
  - `unreadable: Vec<VaultIssue { path, kind }>`, where `kind` is one of:
    - `canvas`: `.canvas` and `.excalidraw`, shown as files;
    - `encrypted`: age or other encryption without the key;
    - `not_utf8`: as plan 3;
    - `too_large`;
    - `unsafe_name`: names other devices can't store (`:`, `?`, `*`, `"`, `<`, `>`, `|`, trailing dots and spaces,
      reserved names such as `CON`);
    - `plugin_data`: `.obsidian/plugins/*`;
  - `plugins` (the community plugins named, as `ImportReport.plugins` has them).
  - At most 200 issues listed, with the total.
- **Rename N files:** `rename_unsafe(paths) -> RenameReport`, each name made safe (the forbidden characters as `-`,
  trailing dots dropped, a reserved name with ` (file)`), with the links updated through `rename_item`. A taken name
  gets ` (2)`.
- **View file:** the app opens an issue's path in the reader or the system's viewer; no core.
- **Tests:** a fixture vault with one of each kind; the counts; the unsafe names renamed with a link that follows.

## 6. Tags across the library: Rename tag…, Merge tags, Remove from this note (L, Apple #990, Android #976)

Tags live in note text (`#tag`, nested `#tag/sub`) and in front matter (`tags:`; `markdown/props.rs` `tags`);
the index lists them (`index/api.rs` `tags`).

- **Core:**
  - `rename_tag(from, to) -> TagReport { notes, occurrences }` rewrites `#from` and `#from/…` (nested tags move
    along) in note bodies, outside code spans and code blocks, and in `tags:`, as a list item or inline.
  - Each note is one undo step, saved through its note so open editors take the edit.
  - Renaming onto a tag that exists is Merge tags: the same call, and the front matter drops the duplicate.
  - `remove_tag(path, tag)` takes one tag out of one note: the `#tag` word, or the front-matter entry.
  - Both refresh the index.
- **Board view:** the app opens a base filtered by the tag (Bases exist on Apple and Android); no core.
- **Tests:**
  - body, nested and front-matter tags
  - a tag inside code left alone
  - merge without duplicates
  - one undo per note
  - the index count after the rename

## 7. A Color filter in search: a color on each hit (S to M, Apple #998)

Search hits (`index/everywhere.rs` `SourceHit`) carry the path, source, page and snippet, but no color.

- **Core:** `SourceHit.color: Option<String>` (`#RRGGBBAA`):
  - for handwriting, the color of most of the matched word's ink: the word's `strokes` in `p-….text.json`, looked up
    on the page;
  - for a PDF highlight or note, the mark's color;
  - for typed text and others, `None`.
- **Query syntax:** `color:yellow` (the five highlight names and the pen palette's names, in English and in the app
  language) and `color:#RRGGBB`, matched within a small distance, so a yellow from another app counts too. Hits
  without a color drop out when the filter is on.
- **App:** a Color chip row in the search filters (flow 5), each chip a swatch with its name (the color-blind shapes
  of flow 8 on the highlight colors).
- **Tests:** a page with red and blue ink, each word found with its color, and `color:red` keeping only the red word;
  a yellow PDF highlight found by `color:yellow`.

## 8. Model downloads: Pause and Resume (S, Apple #998)

Downloads already go on from their `.part` file with an HTTP Range request (`speech/models.rs` `fetch`), and
`stop_speech_model_download` keeps the part. What's missing is that a paused download is forgotten when the app
closes: the download list lives in memory only.

- **Core:**
  - `ModelState.paused_bytes: Option<u64>`, from the `.part` file's size, so the list shows "Paused · 120 of 466 MB"
    after a restart.
  - `pause_model_download(id)`, the same as today's stop, named for what it does.
  - `resume_model_download(id)`, which is `download_speech_model` and goes on from the part.
  - Language models (AI) share `download_into`, so they get the same.
  - A part older than the manifest's model (another version) is deleted, not resumed.
- **Tests:** a local HTTP server that sends half and is paused, a `ModelState` read again that shows the paused
  bytes, and a resume that sends a Range request and installs the checked file.

## 9. Search across all libraries (L, Apple #998)

Each library has its own index (`Library::search_all`); the app opens one library at a time.

- **Core:**
  - `search_libraries(libraries: Vec<LibraryRef>, query, limit) -> Vec<LibraryHit { library_id, library_name,
    hit: SourceHit }>`.
  - It opens each other library's index read-only (`attach_index` without opening its notes or sync) and runs the
    same query.
  - It merges by rank and caps the total. It stops early at the limit, and takes a cancel token for the next
    keystroke.
  - Encrypted libraries that are locked are skipped and counted (`skipped_locked`).
- **App:** an "All libraries" scope in search. A hit from another library switches to it (the library switcher's
  call), then opens the hit.
- **FFI:** `search_libraries(paths, query, limit)` on a free function (no `InkLibrary` needed), and the HarmonyOS
  twin.
- **Tests:** two libraries with the same word, hits from both ranked together; a locked one skipped; the limit kept.

## 10. Device details: fingerprint, joined, ways, waiting changes (S to M, Apple #1003)

`DeviceInfo` (`sync/mod.rs`) has the id, name, platform, last seen and whether it is this device. The device details
sheet wants more.

- **Core:** four new fields on `DeviceInfo`:
  - `fingerprint: String`: the first 8 bytes of BLAKE3 over the device's public key, the value pairing already puts
    in the QR code (`pairing.rs`, `f=`), shown as 4 groups of 4 so two people can compare it aloud.
  - `joined_ms: i64`: when the member log added the device (`memberlog.rs`), or `created_ms` for this device.
  - `ways: Vec<String>`: how this device reaches it now: `server`, `lan` (seen on the same Wi-Fi by the mesh),
    `cloud_folder`. It's empty when it was last seen through none of them.
  - `waiting_changes: Option<u32>`: this device's changes the other one hasn't taken yet, from the change counts both
    sides report. It's `None` when the way they sync doesn't report them (a plain cloud folder).
- **FFI:** the same fields on the UniFFI record and the napi object.
- **Tests:**
  - the fingerprint equals the QR's `f=` for the same key;
  - `joined_ms` after pairing;
  - `ways` with the server and with LAN only;
  - `waiting_changes` going to 0 after a sync with the stub server.
- **After plans 5 and 7, as the coordinator suggests.**

## 11. Move to another server (L, Apple #1003)

A library syncs through one server (`enable_sync` with its address). Moving it today means turning sync off and on,
and pairing every device again.

- **Core:** `move_to_server(new_url) -> MoveReport`, in the background with progress in the sync status:
  1. Register the library on the new server with the same library key and members, from the recovery secret, as
     `enable_sync` does for a new library.
  2. Upload the whole log there: segments and blobs, encrypted as they are. The new server needs nothing it couldn't
     read before.
  3. Write a signed member-log entry "moved to <url>" on the old server.
  4. Every other device reads that entry on its next sync and follows it on its own: same key, new address. It is
     verified like any member-log entry, so a server can't send devices elsewhere.
  5. Each device that has moved acknowledges on the new server. The old server's copy is deleted only when every
     device has acknowledged, never on a timer: a device that was offline for a month still finds its way through it.
     Until then the old copy stays, and the app can remove it by hand (`remove_old_server_copy()`, which the user
     confirms, knowing the devices not moved yet will have to pair again).
- **App:** Sync › Move to another server: the address, Move, the progress, then "1 device hasn't moved yet" (with
  its name and when it was last seen) for as long as one hasn't. Beside it, "Remove the old copy", which asks first.
- **Tests:**
  - with two stub servers, the move;
  - a second device following the signed entry;
  - an unsigned or wrongly signed "moved" entry ignored;
  - the old copy kept until the last acknowledgment, however long that takes;
  - `remove_old_server_copy` deleting it before then.

## 12. Progress and Cancel for opening a PDF and for exports (M, Apple #1005)

Opening a large PDF (`open_document`) and every export (`export_item`, `export_pdf_with`, `export_pngs`,
`export_encrypted`) run as one call with no word on how far they are.

- **Core:** a `Progress` trait passed in where it applies: `fn step(&self, done: u64, total: u64)` and
  `fn cancelled(&self) -> bool`.
  - Exports call it per page and per file, and stop at the next step when cancelled. Nothing half-written is left:
    they already write to a temporary name.
  - Opening a PDF reports the stages: reading the file, the page sizes, the outline and the text of the first pages.
    A cancel closes it.
  - The `_with` calls of plans 1, 5 and 4 take it as their last argument, `Option<…>`.
- **FFI:** a UniFFI callback interface `ProgressListener`. On HarmonyOS, a `ThreadsafeFunction` for the step and a
  shared cancel flag (`cancel()` on a returned handle). The calls run off the main thread as today.
- **Tests:** an export cancelled after its first page leaves no file and returns `Cancelled`; the steps count up to
  the total; opening a large fixture PDF reports its stages.

## 13. Pages kept twice after a sync conflict (S to M, Apple #1006)

The cloud-folder mirror keeps a file changed on two devices twice, this device's version under a conflict name
(`mirror.rs` `KeepBoth`, `cloudfolder.rs` `conflict_copy_name`: "Plan (conflict iPad 2026-10-31 1405).md"). Nothing
lists them afterwards.

- **Core:**
  - `conflict_copies() -> Vec<ConflictCopy { original, copy, device, at_ms, kind }>`, read from the mirror's records
    (kept in the library's app data) and from conflict names found on disk.
  - `kind` is note, page (an `.inkj` of a notebook) or file.
  - `resolve_conflict_copy(copy, keep: Original | Copy | Both)`: Keep this one deletes the other through the Trash;
    Both renames the copy to a plain free name.
  - For a page, "Both" adds the copy as a new page after the original in the notebook, so it isn't a loose file.
- **App:** "2 pages were kept twice" in Sync, with each pair opening side by side, and the three choices.
- **Tests:** a mirrored conflict on a note and on a page listed; each choice; a page copy kept as a page.

## 14. Typed network errors: offline is not failed (S, Apple #1006)

Every sync and network failure is `Error::Sync(String)`, so the apps can't tell "you're offline" from "the server
refused".

- **Core:** `Error::Network { kind: NetworkKind, detail }` with `NetworkKind`:
  - `Offline` (no route, DNS down)
  - `Timeout`
  - `Tls`
  - `Refused`
  - `Http(u16)`
  - `Server` (an answer it couldn't read)

  These come from the HTTP client's errors (`is_connect`, `is_timeout`, the status) in `sync/http.rs`, in model
  downloads and in the AI engine calls. `SyncStatus.state` gains `Offline` beside `Failed`, set from `Offline` and
  from `set_online(false)`. `Error::Sync` stays for what isn't the network (a key, a code).
- **FFI:** the error enum's `Network { kind, message }` variant; the napi error carries `code: "network.<kind>"`.
- **Tests:** a closed port (`Refused`), an address that doesn't resolve (`Offline`), a server answering 503
  (`Http(503)`), a slow server past the timeout (`Timeout`), and the status `Offline` after `set_online(false)`.

## 15. Restyle one tape strip: its color and pattern (S, Apple #1008)

A tape strip takes the tool's color and pattern when it is drawn (the style's `pattern` extra, `ink/mod.rs`:
`solid`, `stripes`, `dots`, `checks`, `washi`). `set_style` (`edit/select.rs`) changes color and width only, so a
strip can't be restyled afterwards.

- **Core:** `set_style` gains `pattern: Option<&str>`, applied to the tape strokes in the selection only, checked
  against the five names. The color applies as today. It's one undo step with the rest of the change. A tap on one
  strip selects it, so "this strip" is a selection of one.
- **FFI:** the extra argument on the existing call, and its napi twin.
- **Tests:** a strip restyled to `dots` and red keeps its outline; a pen stroke in the same selection keeps its own
  style but takes the color; undo puts both back; an unknown pattern is refused.

## 16. A card's rating history: "Rated … the last N times" (S, Apple #1009)

Every rating is an event in the study document (`study/history.rs`: `card`, `t`, `rating`, `elapsed`, `ms`, `n`).
Nothing reads them back per card.

- **Core:** `card_history(card_id, limit) -> Vec<CardRating { at_ms, rating, elapsed_days, ms }>`, newest first.
  It covers rating events only, across every device, since the document is synced. A card moved between decks keeps
  its history, because the card id stays. The app writes "Rated Good, Good, Again the last 3 times".
- **FFI:** the record and the call.
- **Tests:** three ratings on two devices come back in time order; other cards' events are left out; the limit is
  kept.

## 17. Convert to text: other readings (M, Apple #1009)

The recognizers give alternatives per word (`EngineWord.alt`), and they are kept in the page's text file
(`recognize/files.rs` `Word.alt`). The preview card shows only the first reading.

- **Core:**
  - `readings(page_id, stroke_ids, limit) -> Vec<Reading { text, confidence }>`.
  - For the selected words, it combines each word's first reading and its alternatives into whole-line candidates,
    ranked by the product of the confidences, with at most `limit` (3 on the card).
  - Each alternative's confidence is spread under its word's own confidence, because the engines don't score
    alternatives.
  - `use_reading(page_id, stroke_ids, text)` keeps the chosen line as the correction (`TextFile::correct`, the same
    as Correct under Read as), so it survives a new recognition until the ink changes.
- **FFI:** the record and both calls.
- **Tests:**
  - two words with two alternatives each give the four lines in the right order;
  - a word without alternatives stays fixed;
  - the chosen reading is kept as the fix and returned on the next read.
