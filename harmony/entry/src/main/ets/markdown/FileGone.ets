// SPDX-License-Identifier: GPL-3.0-or-later

// Flow 3 `3:md-file-gone` (owner-kept row, MD-01): which Trash entry is the open note's, for Save again. Pure code, for
// the tests; NoteSession.saveAgain says why the entry comes back instead of a new note being made.

import { TrashEntry } from 'libinkstead_ohos.so';

/** A note's name as the library shows it: its file name without `.md` or `.md.age`. */
export function noteNameOf(path: string): string {
  return path.substring(path.lastIndexOf('/') + 1).replace(/\.md(\.age)?$/i, '');
}

/**
 * The Trash entry of the note at `path`, newest first: a note of that name from that folder. Only one that went there
 * after the note was opened (`sinceMs`): an older note of the same name is another note, and stays in the Trash.
 */
export function trashedNote(entries: TrashEntry[], path: string, sinceMs: number): TrashEntry | undefined {
  const slash = path.lastIndexOf('/');
  const parent = slash < 0 ? '' : path.substring(0, slash);
  const name = noteNameOf(path);
  let found: TrashEntry | undefined = undefined;
  for (const e of entries) {
    const at = Number(e.trashedMs);
    if (e.kind === 'note' && e.name === name && e.originalParent === parent && at >= sinceMs &&
      (found === undefined || at > Number(found.trashedMs))) {
      found = e;
    }
  }
  return found;
}
