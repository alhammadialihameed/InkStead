// SPDX-License-Identifier: GPL-3.0-or-later

import { LibraryItem } from 'libinkstead_ohos.so';
import { itemKindOf } from '../core/CoreBridge';

// The rules of the library-wide queue that reads handwriting for search (flow 5, AUD-12), kept
// apart for the tests. HandwritingQueue runs them: it walks the library's notebooks, the open
// ones first and then the most recently edited, and has the core recognize each page whose text
// is missing or out of date, one page at a time.
//
// It yields to the person: it waits while they write (5 seconds after the last edit, as the core
// asks) or record, in power saving mode, while the tablet is hot, and while the app is in the
// background. Locked and encrypted notebooks are left alone: reading them would write their words
// next to them unencrypted, so their handwriting stays out of search while they are locked.

/** A notebook the queue may read. */
export interface QueueNotebook {
  path: string;
  notebookId: string;
  modifiedMs: number;
  /** Locked (PAG-25) or encrypted (SYN-23): never read. */
  isClosed: boolean;
}

/** Why the queue waits; '' when it goes on. */
export type QueuePause = '' | 'background' | 'recording' | 'writing' | 'powerSave' | 'hot';

/** What the queue looks at before each page. */
export interface QueueConditions {
  inBackground: boolean;
  recording: boolean;
  /** When the person last changed a page, in ms; -1 for never. */
  lastEditMs: number;
  powerSave: boolean;
  /** thermal.ThermalLevel: COOL 0, NORMAL 1, WARM 2, HOT 3 … ESCAPE 7. */
  thermalLevel: number;
  nowMs: number;
}

/** The core asks for recognition 5 seconds after writing stops. */
export const WRITING_PAUSE_MS = 5000;

/** thermal.ThermalLevel.HOT: the level at which the transcription queue waits too. */
export const THERMAL_HOT = 3;

export function queueConditions(): QueueConditions {
  const c: QueueConditions = {
    inBackground: false,
    recording: false,
    lastEditMs: -1,
    powerSave: false,
    thermalLevel: 0,
    nowMs: 0
  };
  return c;
}

export function queueNotebook(path: string, notebookId: string, modifiedMs: number, isClosed: boolean): QueueNotebook {
  const b: QueueNotebook = { path: path, notebookId: notebookId, modifiedMs: modifiedMs, isClosed: isClosed };
  return b;
}

/** Why the queue should wait now, or '' to go on. */
export function queuePause(c: QueueConditions): QueuePause {
  if (c.inBackground) {
    return 'background';
  }
  if (c.recording) {
    return 'recording';
  }
  if (c.lastEditMs >= 0 && c.nowMs - c.lastEditMs < WRITING_PAUSE_MS) {
    return 'writing';
  }
  if (c.powerSave) {
    return 'powerSave';
  }
  if (c.thermalLevel >= THERMAL_HOT) {
    return 'hot';
  }
  return '';
}

/** True for the pauses search mentions: they last, so the count stands still for a while. */
export function pauseLasts(p: QueuePause): boolean {
  return p === 'recording' || p === 'powerSave' || p === 'hot';
}

/**
 * The notebooks to read, in order: the open ones first, in the order given (front tab first),
 * then the others with the most recently edited first. Locked and encrypted notebooks are left
 * out.
 */
export function queueOrder(notebooks: QueueNotebook[], open: string[]): QueueNotebook[] {
  const readable = notebooks.filter((b: QueueNotebook) => !b.isClosed);
  const out: QueueNotebook[] = [];
  const seen = new Set<string>();
  for (const path of open) {
    const b = readable.find((n: QueueNotebook) => n.path === path);
    if (b !== undefined && !seen.has(b.path)) {
      seen.add(b.path);
      out.push(b);
    }
  }
  const rest = readable.filter((b: QueueNotebook) => !seen.has(b.path));
  rest.sort((a: QueueNotebook, b: QueueNotebook) => a.modifiedMs !== b.modifiedMs ? b.modifiedMs - a.modifiedMs :
    (a.path < b.path ? -1 : a.path > b.path ? 1 : 0));
  for (const b of rest) {
    if (!seen.has(b.path)) {
      seen.add(b.path);
      out.push(b);
    }
  }
  return out;
}

/** An edited notebook goes back to the front of the queue, once. */
export function queueRequeue(notebook: QueueNotebook, queue: QueueNotebook[]): QueueNotebook[] {
  if (notebook.isClosed) {
    return queue;
  }
  const out: QueueNotebook[] = [notebook];
  for (const b of queue) {
    if (b.path !== notebook.path) {
      out.push(b);
    }
  }
  return out;
}

/** The pages of one notebook to read: the core's order, with the page on screen in an editor last. */
export function queuePages(pending: string[], shown: string[]): string[] {
  return pending.filter((id: string) => shown.indexOf(id) < 0).concat(pending.filter((id: string) => shown.indexOf(id) >= 0));
}

/**
 * The notebooks worth a visit: all of them while the core says handwriting waits somewhere, else
 * only those with pictures not read yet. Locked and encrypted ones stay in the list for search's
 * note; queueOrder leaves them out.
 */
export function queueWaiting(notebooks: QueueNotebook[], handwritingWaits: boolean, withPictures: string[]): QueueNotebook[] {
  return notebooks.filter((b: QueueNotebook) => b.isClosed || handwritingWaits || withPictures.indexOf(b.path) >= 0);
}

/** The notebooks left out because they are locked or encrypted. */
export function queueClosed(notebooks: QueueNotebook[]): QueueNotebook[] {
  return notebooks.filter((b: QueueNotebook) => b.isClosed);
}

/**
 * Every notebook of a library, walking its folders with `list`. Encrypted folders are not
 * opened; a notebook is closed when it is encrypted, locked, its title is hidden or it is in
 * `locked`. A readable notebook without an id cannot be opened and is left out.
 */
export function queueNotebooks(list: (folder: string) => LibraryItem[], locked: string[]): QueueNotebook[] {
  const found: QueueNotebook[] = [];
  const folders: string[] = [''];
  while (folders.length > 0) {
    const folder = folders.pop() as string;
    let items: LibraryItem[] = [];
    try {
      items = list(folder);
    } catch (e) {
      items = [];
    }
    for (const item of items) {
      const kind = itemKindOf(item.kind);
      if (kind === 'folder') {
        if (item.encrypted !== true) {
          folders.push(item.path);
        }
      } else if (kind === 'notebook') {
        const closed = item.encrypted === true || item.locked === true || item.titleHidden === true ||
          locked.indexOf(item.path) >= 0;
        const id = item.notebookId;
        const hasId = id !== undefined && id !== null && id.length > 0;
        if (closed || hasId) {
          found.push(queueNotebook(item.path, hasId ? id as string : '', Number(item.modifiedMs), closed));
        }
      }
    }
  }
  return found;
}

/** The open tabs that are notebooks, the front tab first. */
export function openNotebookPaths(paths: string[], active: number): string[] {
  const out: string[] = [];
  if (active >= 0 && active < paths.length) {
    out.push(paths[active]);
  }
  for (const p of paths) {
    if (out.indexOf(p) < 0) {
      out.push(p);
    }
  }
  return out.filter((p: string) => p.endsWith('.ink'));
}
