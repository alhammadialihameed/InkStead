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
- **App:** a bar over the note while it has conflicts, opening a sheet with the three choices per conflict.
- **Tests:** overlapping and non-overlapping changes; each choice; a resolved conflict is gone after reopening.
- **Size:** two to three days for the core, a day per app.
