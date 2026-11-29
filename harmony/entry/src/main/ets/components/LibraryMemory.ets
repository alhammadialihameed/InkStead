// SPDX-License-Identifier: GPL-3.0-or-later

import { LibraryItem } from 'libinkstead_ohos.so';

/** What a LibraryView had going on, kept for the view that replaces it after a frame swap. */
export interface LibraryState {
  selecting: boolean;
  selected: string[];
  moveHere: string;
  sheetItem: LibraryItem | null;
  itemSheetShown: boolean;
  newSheetShown: boolean;
  importOpen: boolean;
  promptMode: string;
  promptInitial: string;
  promptPath: string;
  firstShown: number;
}

/**
 * HDS sizes: the library's state across a frame swap at 840 vp. The leaving view keeps it; the new
 * view of the same folder takes it within a moment. Later (going to another place, then back) it
 * starts fresh, as before.
 */
export class LibraryMemory {
  private static state: LibraryState | undefined = undefined;
  private static folder: string = '';
  private static at: number = 0;
  /** A swap builds the new frame at once; anything later is a new visit. */
  static readonly SWAP_MS: number = 2000;

  static keep(folder: string, state: LibraryState, now: number = Date.now()): void {
    LibraryMemory.state = state;
    LibraryMemory.folder = folder;
    LibraryMemory.at = now;
  }

  static take(folder: string, now: number = Date.now()): LibraryState | undefined {
    const s = LibraryMemory.state;
    LibraryMemory.state = undefined;
    if (s === undefined || folder !== LibraryMemory.folder || now - LibraryMemory.at > LibraryMemory.SWAP_MS) {
      return undefined;
    }
    return s;
  }
}
