// SPDX-License-Identifier: GPL-3.0-or-later

import { TaskItem } from 'libinkstead_ohos.so';

// Which task a reminder opened (flow 9, Notify A4) and how the bar keeps it. Pure, unit tested.

export const ARRIVED_KEY = 'inkstead.arrivedTask';

/** The task a reminder opened: its id, its words and where it lives. */
export class Arrival {
  task: string = '';
  title: string = '';
  path: string = '';
  line: number = -1;
  /** A handwritten task: its page in the notebook at [path], and that page's number (from 1, 0 unknown). */
  pageId: string = '';
  page: number = 0;
}

export function encodeArrival(a: Arrival | undefined): string {
  return a === undefined ? '' : [a.task, a.title, a.path, `${a.line}`, a.pageId, `${a.page}`]
    .map((p: string) => encodeURIComponent(p)).join('|');
}

/** A notebook's path (`Name.ink`): a reminder of a task in it opens a page, not a line. */
export function isNotebookPath(path: string): boolean {
  return path.toLowerCase().endsWith('.ink');
}

export function decodeArrival(raw: string): Arrival | undefined {
  if (raw.length === 0) {
    return undefined;
  }
  const parts = raw.split('|').map((p: string) => decodeURIComponent(p));
  if (parts.length < 4 || parts[0].length === 0) {
    return undefined;
  }
  const a = new Arrival();
  a.task = parts[0];
  a.title = parts[1];
  a.path = parts[2];
  a.line = Number(parts[3]);
  a.pageId = parts.length > 4 ? parts[4] : '';
  a.page = parts.length > 5 ? Number(parts[5]) || 0 : 0;
  return a;
}

/**
 * The arrival for the reminder of task [id]: a task in a note or todo.txt opens at its line, a
 * handwritten task (a notebook checkbox, which keeps its reminder since the core added it) at its
 * page; a task that is gone or done opens Tasks instead.
 */
export function arrivalFor(tasks: TaskItem[], id: string): Arrival | undefined {
  const t = tasks.find((x: TaskItem) => x.id === id);
  if (t === undefined || t.done) {
    return undefined;
  }
  const a = new Arrival();
  a.task = t.id;
  a.title = t.text;
  a.path = t.path;
  a.line = t.line;
  if (t.source === 'notebook') {
    const page = t.pageId;
    if (page === undefined || page === null || page.length === 0) {
      return undefined;
    }
    a.pageId = page;
    a.line = -1;
  }
  return a;
}
