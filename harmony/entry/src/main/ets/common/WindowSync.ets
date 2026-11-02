// SPDX-License-Identifier: GPL-3.0-or-later

import { hilog } from '@kit.PerformanceAnalysisKit';

/** A change one window made: the item's path and who made it. */
export type WindowListener = (path: string, from: number) => void;

class Entry {
  id: number;
  fn: WindowListener;

  constructor(id: number, fn: WindowListener) {
    this.id = id;
    this.fn = fn;
  }
}

/** The one edit that turns one text into another, in UTF-16 units. */
export interface WindowEdit {
  start: number;
  len: number;
  text: string;
}

function isTrail(s: string, i: number): boolean {
  if (i <= 0 || i >= s.length) {
    return false;
  }
  const c = s.charCodeAt(i);
  return c >= 0xDC00 && c <= 0xDFFF;
}

/**
 * Edits made in one window show at once in the other windows of the library (M9, a second
 * window). The windows run in one process and share the core's note and page objects, but each
 * editor keeps its own copy to draw; the core sends no event for edits made on this device. After
 * every change an editor posts here, and the editors of the same item in other windows bring
 * their copy in step with the core.
 */
export class WindowSync {
  private static listeners: Entry[] = [];
  private static next: number = 1;

  /** A number for an editor, so it can tell its own changes from the others'. */
  static token(): number {
    return WindowSync.next++;
  }

  static add(fn: WindowListener): number {
    const id = WindowSync.next++;
    WindowSync.listeners.push(new Entry(id, fn));
    return id;
  }

  static remove(id: number): void {
    WindowSync.listeners = WindowSync.listeners.filter((e: Entry) => e.id !== id);
  }

  /** `from` changed the item at `path`. */
  static post(path: string, from: number): void {
    for (const e of WindowSync.listeners.slice()) {
      try {
        e.fn(path, from);
      } catch (err) {
        hilog.error(0x0000, 'Inkstead', 'window sync listener failed: %{public}s', JSON.stringify(err));
      }
    }
  }

  /** The changed middle between the common start and end of two texts; undefined when equal. */
  static edit(before: string, after: string): WindowEdit | undefined {
    if (before === after) {
      return undefined;
    }
    const limit = Math.min(before.length, after.length);
    let start = 0;
    while (start < limit && before.charCodeAt(start) === after.charCodeAt(start)) {
      start++;
    }
    if (isTrail(before, start) || isTrail(after, start)) {
      start--;
    }
    let end = 0;
    while (end < limit - start &&
      before.charCodeAt(before.length - 1 - end) === after.charCodeAt(after.length - 1 - end)) {
      end++;
    }
    if (end > 0 && (isTrail(before, before.length - end) || isTrail(after, after.length - end))) {
      end--;
    }
    return { start: start, len: before.length - end - start, text: after.substring(start, after.length - end) };
  }
}
