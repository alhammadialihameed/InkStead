// SPDX-License-Identifier: GPL-3.0-or-later

// Flow 3, "Save this note as a template" (owner-kept row, `3:md-template-none`): a copy of the open note goes into the
// templates folder (Settings › Markdown › Templates folder), under the note's title, and the gallery lists it from
// then on. Pure apart from the library calls, for the tests.

import { LibraryItem } from 'libinkstead_ohos.so';
import { LibraryApi } from '../core/LibraryApi';

/** The folders of a path, without the last part. */
function partsOf(folder: string): string[] {
  return folder.split('/').map((p: string) => p.trim()).filter((p: string) => p.length > 0);
}

/** The template's name: the note's title, or `fallback` when it has none. */
export function templateName(title: string, fallback: string): string {
  const t = title.trim();
  return t.length > 0 ? t : fallback;
}

/**
 * Writes `text` as a new note named `name` in `folder` (made when it isn't there; a taken name gets " (2)" from the
 * core) and returns it.
 */
export function saveAsTemplate(api: LibraryApi, folder: string, name: string, text: string): LibraryItem {
  let parent = '';
  for (const part of partsOf(folder)) {
    const path = parent.length > 0 ? `${parent}/${part}` : part;
    if (api.find(path) === undefined) {
      api.createFolder(parent, part);
    }
    parent = path;
  }
  const item = api.createNote(parent, name);
  const note = api.raw().openNote(item.path);
  note.setText(text);
  note.save();
  return item;
}
