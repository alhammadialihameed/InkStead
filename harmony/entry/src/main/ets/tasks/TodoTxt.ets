// SPDX-License-Identifier: GPL-3.0-or-later

import { addDays, addMonths, daysBetween, isIsoDate, weekdayOf } from '../knowledge/Dates';
import { TxtSpan } from 'libinkstead_ohos.so';

// todo.txt (LRN-13): the line format by Gina Trapani with Simpletask's extensions (due:, t:,
// rec:, h:, pri:) and Inkstead's rem:. The core parses, completes and archives the real file;
// this is the stub's copy and what the list screen uses to group and sort. Pure code, tested.

export class TodoTask {
  /** 0-based line in the file. */
  line: number = 0;
  raw: string = '';
  done: boolean = false;
  completed: string = '';
  created: string = '';
  /** 'A'..'Z' or ''. */
  priority: string = '';
  /** The description: everything after the dates and priority. */
  text: string = '';
  projects: string[] = [];
  contexts: string[] = [];
  keys: Map<string, string> = new Map<string, string>();

  due(): string {
    return this.keys.get('due') ?? '';
  }

  threshold(): string {
    return this.keys.get('t') ?? '';
  }

  hidden(): boolean {
    return this.keys.get('h') === '1';
  }
}

const KEY_VALUE = /^([^\s:]+):([^\s:][^\s]*)$/;

function isKeyValue(word: string): boolean {
  const m = KEY_VALUE.exec(word);
  return m !== null && !m[2].startsWith('//');
}

export function parseTodoLine(raw: string, line: number): TodoTask {
  const t = new TodoTask();
  t.line = line;
  t.raw = raw;
  let rest = raw;
  if (rest.startsWith('x ')) {
    t.done = true;
    rest = rest.substring(2);
    const c = /^(\d{4}-\d{2}-\d{2})\s+/.exec(rest);
    if (c !== null) {
      t.completed = c[1];
      rest = rest.substring(c[0].length);
      const cr = /^(\d{4}-\d{2}-\d{2})\s+/.exec(rest);
      if (cr !== null) {
        t.created = cr[1];
        rest = rest.substring(cr[0].length);
      }
    }
  } else {
    const p = /^\(([A-Z])\)\s+/.exec(rest);
    if (p !== null) {
      t.priority = p[1];
      rest = rest.substring(p[0].length);
    }
    const cr = /^(\d{4}-\d{2}-\d{2})\s+/.exec(rest);
    if (cr !== null) {
      t.created = cr[1];
      rest = rest.substring(cr[0].length);
    }
  }
  t.text = rest;
  for (const w of rest.split(/\s+/)) {
    if (w.length > 1 && w.startsWith('+')) {
      t.projects.push(w.substring(1));
    } else if (w.length > 1 && w.startsWith('@')) {
      t.contexts.push(w.substring(1));
    } else if (isKeyValue(w)) {
      const i = w.indexOf(':');
      t.keys.set(w.substring(0, i), w.substring(i + 1));
    }
  }
  if (t.done && t.priority.length === 0) {
    const pri = t.keys.get('pri') ?? '';
    if (/^[A-Z]$/.test(pri)) {
      t.priority = pri;
    }
  }
  return t;
}

/** The lines of a file without their line endings; CRLF and a BOM are kept by the writers below. */
export function todoLines(text: string): string[] {
  const body = text.startsWith('﻿') ? text.substring(1) : text;
  return body.split(/\r?\n/);
}

export function parseTodo(text: string): TodoTask[] {
  const out: TodoTask[] = [];
  const ls = todoLines(text);
  for (let i = 0; i < ls.length; i++) {
    if (ls[i].trim().length > 0) {
      out.push(parseTodoLine(ls[i], i));
    }
  }
  return out;
}

function addSpan(out: TxtSpan[], base: number, start: number, end: number, kind: string, level: number): void {
  if (end > start) {
    out.push({ start: base + start, end: base + end, kind: kind, level: level });
  }
}

/** Highlighting spans, the stub's version of todo_spans (kinds as in the contract). */
export function stubTodoSpans(text: string, today: string): TxtSpan[] {
  const out: TxtSpan[] = [];
  let base = text.startsWith('﻿') ? 1 : 0;
  const crlf = text.indexOf('\r\n') >= 0;
  for (const line of todoLines(text)) {
    const t = parseTodoLine(line, 0);
    if (t.done) {
      addSpan(out, base, 0, line.length, 'done', 0);
    } else {
      if (t.priority.length > 0) {
        addSpan(out, base, 0, 3, 'priority', t.priority.charCodeAt(0) - 65);
      }
      if (t.created.length > 0) {
        const at = line.indexOf(t.created);
        addSpan(out, base, at, at + 10, 'date', 0);
      }
      const re = /\S+/g;
      let m = re.exec(line);
      while (m !== null) {
        const w = m[0];
        const s = m.index;
        if (w.length > 1 && w.startsWith('+')) {
          addSpan(out, base, s, s + w.length, 'project', 0);
        } else if (w.length > 1 && w.startsWith('@')) {
          addSpan(out, base, s, s + w.length, 'context', 0);
        } else if (isKeyValue(w)) {
          const key = w.substring(0, w.indexOf(':'));
          const value = w.substring(w.indexOf(':') + 1);
          let kind = 'keyvalue';
          if (key === 'due' && isIsoDate(value)) {
            const d = daysBetween(today, value);
            kind = d < 0 ? 'overdue' : d === 0 ? 'due' : 'keyvalue';
          }
          addSpan(out, base, s, s + w.length, kind, 0);
        }
        m = re.exec(line);
      }
    }
    base += line.length + (crlf ? 2 : 1);
  }
  return out;
}

/** Shifts a date by a Simpletask rec: amount ("1w", "2d", "1m", "1y", "3b" business days). */
export function shiftByRec(date: string, amount: string): string {
  const m = /^\+?(\d+)([dwmyb])$/i.exec(amount.trim());
  if (m === null) {
    return '';
  }
  const n = Number(m[1]);
  switch (m[2].toLowerCase()) {
    case 'd':
      return addDays(date, n);
    case 'w':
      return addDays(date, 7 * n);
    case 'm':
      return addMonths(date, n);
    case 'y':
      return addMonths(date, 12 * n);
    default: {
      let d = date;
      let left = n;
      while (left > 0) {
        d = addDays(d, 1);
        if (weekdayOf(d) !== 0 && weekdayOf(d) !== 6) {
          left--;
        }
      }
      return d;
    }
  }
}

function replaceKey(text: string, key: string, value: string): string {
  const re = new RegExp(`(^|\\s)${key}:\\S+`);
  return re.test(text) ? text.replace(re, `$1${key}:${value}`) : `${text} ${key}:${value}`;
}

/**
 * Completes a line the way Simpletask does: "x <today> <created> <text> pri:A". A task with
 * rec: also returns the next one, which the caller appends at the end of the file. `addCreated`
 * gives the new task a creation date.
 */
export function completeTodo(raw: string, today: string, addCreated: boolean): string[] {
  const t = parseTodoLine(raw, 0);
  if (t.done) {
    return [raw];
  }
  let text = t.text;
  if (t.priority.length > 0 && !t.keys.has('pri')) {
    text = `${text} pri:${t.priority}`;
  }
  const done = `x ${today}${t.created.length > 0 ? ' ' + t.created : ''} ${text}`;
  const rec = t.keys.get('rec');
  if (rec === undefined) {
    return [done];
  }
  const strict = rec.startsWith('+');
  let next = t.text;
  let changed = false;
  for (const key of ['due', 't']) {
    const old = t.keys.get(key);
    if (old !== undefined && isIsoDate(old)) {
      const shifted = shiftByRec(strict ? old : today, rec);
      if (shifted.length > 0) {
        next = replaceKey(next, key, shifted);
        changed = true;
      }
    }
  }
  if (!changed) {
    const shifted = shiftByRec(today, rec);
    if (shifted.length > 0) {
      next = replaceKey(next, 'due', shifted);
    }
  }
  const prefix = `${t.priority.length > 0 ? '(' + t.priority + ') ' : ''}${addCreated ? today + ' ' : ''}`;
  return [done, `${prefix}${next}`];
}

/** Turns a completed line back into an open one, restoring pri: as the priority. */
export function uncompleteTodo(raw: string): string {
  const t = parseTodoLine(raw, 0);
  if (!t.done) {
    return raw;
  }
  let text = t.text.replace(/(^|\s)pri:[A-Z](?=\s|$)/, '').trim();
  const pri = t.priority.length > 0 ? `(${t.priority}) ` : '';
  if (t.created.length > 0) {
    text = `${t.created} ${text}`;
  }
  return `${pri}${text}`;
}

/** A new task line: the priority typed as "(A)" first, then today's date when asked for. */
export function newTodoLine(input: string, today: string, addCreated: boolean): string {
  const s = input.trim();
  const p = /^\(([A-Z])\)\s+/.exec(s);
  const pri = p !== null ? `(${p[1]}) ` : '';
  const rest = p !== null ? s.substring(p[0].length) : s;
  const hasDate = /^\d{4}-\d{2}-\d{2}\s/.test(rest);
  return `${pri}${addCreated && !hasDate ? today + ' ' : ''}${rest}`;
}

/** Projects or contexts in the file for autocompletion, most used first. */
export function todoTokens(tasks: TodoTask[], sigil: string): string[] {
  const counts = new Map<string, number>();
  for (const t of tasks) {
    const list = sigil === '+' ? t.projects : t.contexts;
    for (const v of list) {
      counts.set(v, (counts.get(v) ?? 0) + 1);
    }
  }
  const out: string[] = [];
  counts.forEach((_n: number, k: string) => {
    out.push(k);
  });
  out.sort((a: string, b: string) => {
    const d = (counts.get(b) ?? 0) - (counts.get(a) ?? 0);
    return d !== 0 ? d : a.localeCompare(b);
  });
  return out;
}

/** The +word or @word being typed before the caret. */
export class TokenQuery {
  sigil: string;
  prefix: string;
  start: number;

  constructor(sigil: string, prefix: string, start: number) {
    this.sigil = sigil;
    this.prefix = prefix;
    this.start = start;
  }
}

export function tokenQueryAt(input: string, caret: number): TokenQuery | undefined {
  const before = input.substring(0, caret);
  const m = /(^|\s)([+@])(\S*)$/.exec(before);
  if (m === null) {
    return undefined;
  }
  return new TokenQuery(m[2], m[3], before.length - m[3].length - 1);
}

/** Completes the token being typed with `value` and a space. */
export function completeToken(input: string, q: TokenQuery, value: string, caret: number): string {
  return `${input.substring(0, q.start)}${q.sigil}${value} ${input.substring(caret).replace(/^\s+/, '')}`;
}

export class TodoGroup {
  key: string;
  tasks: TodoTask[];

  constructor(key: string, tasks: TodoTask[]) {
    this.key = key;
    this.tasks = tasks;
  }
}

function priorityRank(p: string): number {
  return p.length === 0 ? 99 : p.charCodeAt(0) - 65;
}

function groupKey(t: TodoTask, by: string): string {
  if (t.done) {
    return '~done';
  }
  switch (by) {
    case 'priority':
      return t.priority;
    case 'project':
      return t.projects.length > 0 ? t.projects[0] : '';
    case 'context':
      return t.contexts.length > 0 ? t.contexts[0] : '';
    default:
      return t.due();
  }
}

/**
 * Groups and sorts for the list view (LRN-13 step 5): by 'priority', 'project', 'context', 'due'
 * or 'file'. Completed tasks go last. Tasks with a future threshold are left out when
 * `hideFuture`, and h:1 tasks always.
 */
export function groupTodo(tasks: TodoTask[], by: string, today: string, hideFuture: boolean): TodoGroup[] {
  const visible = tasks.filter((t: TodoTask) => {
    if (t.hidden()) {
      return false;
    }
    const th = t.threshold();
    return !(hideFuture && th.length > 0 && isIsoDate(th) && daysBetween(today, th) > 0);
  });
  if (by === 'file') {
    return [new TodoGroup('', visible.slice().sort((a: TodoTask, b: TodoTask) => a.line - b.line))];
  }
  const groups = new Map<string, TodoTask[]>();
  for (const t of visible) {
    const k = groupKey(t, by);
    const list = groups.get(k) ?? [];
    list.push(t);
    groups.set(k, list);
  }
  const keys: string[] = [];
  groups.forEach((_v: TodoTask[], k: string) => {
    keys.push(k);
  });
  keys.sort((a: string, b: string) => {
    if (a === b) {
      return 0;
    }
    if (a === '~done' || b === '~done') {
      return a === '~done' ? 1 : -1;
    }
    if (a.length === 0 || b.length === 0) {
      return a.length === 0 ? 1 : -1;
    }
    return by === 'priority' ? priorityRank(a) - priorityRank(b) : a.localeCompare(b);
  });
  return keys.map((k: string) => {
    const list = groups.get(k) ?? [];
    list.sort((a: TodoTask, b: TodoTask) => {
      const p = priorityRank(a.priority) - priorityRank(b.priority);
      if (p !== 0) {
        return p;
      }
      const da = a.due().length > 0 ? a.due() : '9999';
      const db = b.due().length > 0 ? b.due() : '9999';
      return da !== db ? (da < db ? -1 : 1) : a.line - b.line;
    });
    return new TodoGroup(k, list);
  });
}

/** Replaces one line with zero or more lines, keeping the line ending style and the BOM. */
export function replaceTodoLine(text: string, line: number, replacement: string[]): string {
  const bom = text.startsWith('﻿') ? '﻿' : '';
  const eol = text.indexOf('\r\n') >= 0 ? '\r\n' : '\n';
  const ls = todoLines(text);
  if (line < 0 || line >= ls.length) {
    return text;
  }
  const out = ls.slice(0, line).concat(replacement).concat(ls.slice(line + 1));
  return bom + out.join(eol);
}

/** Appends a line, keeping the file's line ending style. */
export function appendTodoLine(text: string, line: string): string {
  const eol = text.indexOf('\r\n') >= 0 ? '\r\n' : '\n';
  if (text.length === 0 || text === '﻿') {
    return `${text}${line}${eol}`;
  }
  const endsWithEol = text.endsWith('\n');
  return `${text}${endsWithEol ? '' : eol}${line}${eol}`;
}

/** Moves completed lines out: returns [remaining text, lines for done.txt]. */
export function archiveTodo(text: string): string[] {
  const bom = text.startsWith('﻿') ? '﻿' : '';
  const eol = text.indexOf('\r\n') >= 0 ? '\r\n' : '\n';
  const keep: string[] = [];
  const done: string[] = [];
  for (const l of todoLines(text)) {
    if (l.startsWith('x ')) {
      done.push(l);
    } else {
      keep.push(l);
    }
  }
  return [bom + keep.join(eol), done.join(eol)];
}
