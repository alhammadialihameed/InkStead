// SPDX-License-Identifier: GPL-3.0-or-later

// LRN-16 edge case: handwriting that isn't recognized yet is recognized first, with progress,
// before cards are made from a notebook. The pages come from the core (`pagesToRecognize`) and are
// read as the background queue reads them (readPageForSearch), on the device.

import { InkLibrary, InkNotebook } from 'libinkstead_ohos.so';
import { readPageForSearch } from '../editor/PageRecognizer';

/** Returns how many pages were read; `progress(done, total)` before each page and at the end. */
export async function recognizeFirst(lib: InkLibrary, notebookId: string,
  progress: (done: number, total: number) => void): Promise<number> {
  let pending: string[] = [];
  let notebook: InkNotebook | undefined = undefined;
  try {
    notebook = lib.openNotebook(notebookId);
    pending = notebook.pagesToRecognize(true);
  } catch (e) {
    pending = [];
  }
  let read = 0;
  for (let i = 0; i < pending.length; i++) {
    progress(i, pending.length);
    try {
      if (notebook !== undefined && await readPageForSearch(notebook.openPage(pending[i]))) {
        read++;
      }
    } catch (e) {
      // Skipped: the cards come from the other pages.
    }
  }
  progress(pending.length, pending.length);
  return read;
}
