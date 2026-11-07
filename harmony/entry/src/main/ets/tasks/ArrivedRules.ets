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
}

export function encodeArrival(a: Arrival | undefined): string {
  return a === undefined ? '' : [a.task, a.title, a.path, `${a.line}`].map((p: string) => encodeURIComponent(p)).join('|');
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
  return a;
}

/**
 * The arrival for the reminder of task [id]: only a task in a note or todo.txt can be opened at
 * its line; a notebook checkbox has no reminder, and a task that is gone opens Tasks instead.
 */
export function arrivalFor(tasks: TaskItem[], id: string): Arrival | undefined {
  const t = tasks.find((x: TaskItem) => x.id === id);
  if (t === undefined || t.source === 'notebook' || t.done) {
    return undefined;
  }
  const a = new Arrival();
  a.task = t.id;
  a.title = t.text;
  a.path = t.path;
  a.line = t.line;
  return a;
}
