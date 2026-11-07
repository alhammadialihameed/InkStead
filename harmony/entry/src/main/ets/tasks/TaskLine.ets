// SPDX-License-Identifier: GPL-3.0-or-later

import { addDays, addMonths, daysBetween, isIsoDate, isoOfMs, msOf, parseIso, weekdayOf } from '../knowledge/Dates';
import { NaturalDate, TaskFields, TaskItem } from 'libinkstead_ohos.so';

// Markdown tasks (LRN-02): reading Tasks emoji and Dataview fields, writing Tasks emoji (or
// Dataview fields as a setting) with the Reminder plugin's (@date time) for reminders; groups
// for the Tasks screen; recurrence; and natural-language dates in English, Dutch and Arabic for
// the stub. The core does the same for the real library. Pure code, unit tested.

export const PRIORITY_EMOJI: string[] = ['', '🔺', '⏫', '🔼', '🔽', '⏬'];
const DATAVIEW_PRIORITY: string[] = ['', 'highest', 'high', 'medium', 'low', 'lowest'];

const TASK_LINE = /^(\s*(?:[-*+]|\d{1,9}[.)])\s+)\[([ xX\-/])\]\s?(.*)$/;
const DATE = '(\\d{4}-\\d{2}-\\d{2})';

export class ParsedTask {
  indent: string = '';
  mark: string = ' ';
  /** The text without fields. */
  text: string = '';
  fields: TaskFields = { priority: 0 };
  doneDate: string = '';
  /** Unknown trailing text kept as it was (other plugins' fields). */
  extra: string = '';
}

export function isTaskLine(line: string): boolean {
  return TASK_LINE.test(line);
}

function grab(rest: string, re: RegExp): string {
  const m = re.exec(rest);
  return m === null ? '' : m[1];
}

function either(a: string, b: string): string {
  return a.length > 0 ? a : b;
}

/** Reads a task line; undefined when the line is no task. */
export function parseTaskLine(line: string): ParsedTask | undefined {
  const m = TASK_LINE.exec(line);
  if (m === null) {
    return undefined;
  }
  const t = new ParsedTask();
  t.indent = m[1];
  t.mark = m[2];
  let rest = m[3];
  const due = either(grab(rest, new RegExp(`(?:📅|📆|🗓️?)\\s*${DATE}`, 'u')),
    grab(rest, new RegExp(`\\[due::\\s*${DATE}\\s*\\]`)));
  const scheduled = either(grab(rest, new RegExp(`(?:⏳|⌛)\\s*${DATE}`, 'u')),
    grab(rest, new RegExp(`\\[scheduled::\\s*${DATE}\\s*\\]`)));
  const start = either(grab(rest, new RegExp(`🛫\\s*${DATE}`, 'u')),
    grab(rest, new RegExp(`\\[start::\\s*${DATE}\\s*\\]`)));
  t.doneDate = either(grab(rest, new RegExp(`✅\\s*${DATE}`, 'u')),
    grab(rest, new RegExp(`\\[completion::\\s*${DATE}\\s*\\]`)));
  const rec = either(grab(rest, /🔁\s*([^📅📆🗓⏳⌛🛫✅🔺⏫🔼🔽⏬(\[]+)/u).trim(),
    grab(rest, /\[repeat::\s*([^\]]+)\]/).trim());
  const reminder = grab(rest, /\(@(\d{4}-\d{2}-\d{2}(?:[ T]\d{1,2}:\d{2})?(?: [A-Za-z_]+\/[A-Za-z_\/-]+)?)\)/);
  let priority = 0;
  for (let p = 1; p < PRIORITY_EMOJI.length; p++) {
    if (rest.indexOf(PRIORITY_EMOJI[p]) >= 0) {
      priority = p;
      break;
    }
  }
  if (priority === 0) {
    const dv = grab(rest, /\[priority::\s*(\w+)\s*\]/).toLowerCase();
    const i = DATAVIEW_PRIORITY.indexOf(dv);
    priority = i > 0 ? i : 0;
  }
  t.fields = {
    due: due.length > 0 ? due : null,
    scheduled: scheduled.length > 0 ? scheduled : null,
    start: start.length > 0 ? start : null,
    recurrence: rec.length > 0 ? rec : null,
    reminder: reminder.length > 0 ? reminder.replace('T', ' ') : null,
    priority: priority
  };
  rest = stripFields(rest);
  t.text = rest.trim();
  return t;
}

/** The task text without Tasks emoji fields, Dataview fields and the reminder. */
export function stripFields(text: string): string {
  return text
    .replace(new RegExp(`(?:📅|📆|🗓️?|⏳|⌛|🛫|✅)\\s*${DATE}`, 'gu'), '')
    .replace(/🔁\s*[^📅📆🗓⏳⌛🛫✅🔺⏫🔼🔽⏬(\[]+/gu, '')
    .replace(/[🔺⏫🔼🔽⏬]/gu, '')
    .replace(/\[(?:due|scheduled|start|completion|repeat|priority|created)::[^\]]*\]/g, '')
    .replace(/\(@\d{4}-\d{2}-\d{2}(?:[ T]\d{1,2}:\d{2})?(?: [A-Za-z_]+\/[A-Za-z_\/-]+)?\)/g, '')
    .replace(/\s{2,}/g, ' ')
    .trim();
}

function has(v: string | null | undefined): boolean {
  return v !== undefined && v !== null && v.length > 0;
}

/**
 * Writes the fields after the text. Tasks emoji in the order the Tasks plugin uses (priority,
 * recurrence, start, scheduled, due, done), then the reminder; or Dataview fields.
 */
export function formatFields(fields: TaskFields, doneDate: string, dataview: boolean): string {
  const parts: string[] = [];
  const p = Math.max(0, Math.min(5, fields.priority));
  if (dataview) {
    if (p > 0) {
      parts.push(`[priority:: ${DATAVIEW_PRIORITY[p]}]`);
    }
    if (has(fields.recurrence)) {
      parts.push(`[repeat:: ${fields.recurrence}]`);
    }
    if (has(fields.start)) {
      parts.push(`[start:: ${fields.start}]`);
    }
    if (has(fields.scheduled)) {
      parts.push(`[scheduled:: ${fields.scheduled}]`);
    }
    if (has(fields.due)) {
      parts.push(`[due:: ${fields.due}]`);
    }
    if (doneDate.length > 0) {
      parts.push(`[completion:: ${doneDate}]`);
    }
  } else {
    if (p > 0) {
      parts.push(PRIORITY_EMOJI[p]);
    }
    if (has(fields.recurrence)) {
      parts.push(`🔁 ${fields.recurrence}`);
    }
    if (has(fields.start)) {
      parts.push(`🛫 ${fields.start}`);
    }
    if (has(fields.scheduled)) {
      parts.push(`⏳ ${fields.scheduled}`);
    }
    if (has(fields.due)) {
      parts.push(`📅 ${fields.due}`);
    }
    if (doneDate.length > 0) {
      parts.push(`✅ ${doneDate}`);
    }
  }
  if (has(fields.reminder)) {
    parts.push(`(@${fields.reminder})`);
  }
  return parts.join(' ');
}

/** The whole line with new fields; the text and list marker stay. */
export function rewriteTaskLine(line: string, fields: TaskFields, dataview: boolean): string {
  const t = parseTaskLine(line);
  if (t === undefined) {
    return line;
  }
  const f = formatFields(fields, t.doneDate, dataview);
  return `${t.indent}[${t.mark}] ${t.text}${f.length > 0 ? ' ' + f : ''}`;
}

/**
 * Checks or unchecks a task line (LRN-02 step 5 and 6). Checking appends ✅ today; checking a
 * recurring task also returns the next one, to go directly above it. Returns the new lines.
 */
export function toggleTaskLine(line: string, today: string, dataview: boolean): string[] {
  const t = parseTaskLine(line);
  if (t === undefined) {
    return [line];
  }
  if (t.mark !== ' ') {
    return [`${t.indent}[ ] ${t.text}${tail(t.fields, '', dataview)}`];
  }
  const done = `${t.indent}[x] ${t.text}${tail(t.fields, today, dataview)}`;
  const rec = t.fields.recurrence;
  if (rec === undefined || rec === null || rec.length === 0) {
    return [done];
  }
  const next = nextFields(t.fields, today);
  if (next === undefined) {
    return [done];
  }
  return [`${t.indent}[ ] ${t.text}${tail(next, '', dataview)}`, done];
}

function tail(fields: TaskFields, doneDate: string, dataview: boolean): string {
  const f = formatFields(fields, doneDate, dataview);
  return f.length > 0 ? ' ' + f : '';
}

/** Days of the week as recurrence and natural-language words. */
const WEEKDAYS_EN: string[] = ['sunday', 'monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday'];
const WEEKDAYS_NL: string[] = ['zondag', 'maandag', 'dinsdag', 'woensdag', 'donderdag', 'vrijdag', 'zaterdag'];
const WEEKDAYS_AR: string[] = ['الأحد', 'الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت'];

/** Next date of a recurrence rule from `from` ("every week", "every 2 days", "every monday"). */
export function nextOccurrence(rule: string, from: string): string {
  const r = rule.trim().toLowerCase().replace(/\s+when done$/, '');
  const unit = /^every\s+(?:(\d+)\s+)?(day|week|month|year)s?$/.exec(r);
  if (unit !== null) {
    const n = unit[1] !== undefined && unit[1] !== null && unit[1].length > 0 ? Number(unit[1]) : 1;
    switch (unit[2]) {
      case 'day':
        return addDays(from, n);
      case 'week':
        return addDays(from, 7 * n);
      case 'month':
        return addMonths(from, n);
      default:
        return addMonths(from, 12 * n);
    }
  }
  const wd = /^every\s+([a-z]+)$/.exec(r);
  if (wd !== null) {
    const i = WEEKDAYS_EN.indexOf(wd[1]);
    if (i >= 0) {
      const delta = ((i - weekdayOf(from)) + 7) % 7;
      return addDays(from, delta === 0 ? 7 : delta);
    }
    if (wd[1] === 'weekday') {
      let d = addDays(from, 1);
      while (weekdayOf(d) === 0 || weekdayOf(d) === 6) {
        d = addDays(d, 1);
      }
      return d;
    }
  }
  return '';
}

/** The fields of the next instance of a recurring task: every date moves by the rule. */
export function nextFields(fields: TaskFields, today: string): TaskFields | undefined {
  const rule = fields.recurrence ?? '';
  const whenDone = /when done$/i.test(rule.trim());
  const anchor = fields.due ?? fields.scheduled ?? fields.start ?? today;
  const base = whenDone ? today : (anchor ?? today);
  const next = nextOccurrence(rule, base);
  if (next.length === 0) {
    return undefined;
  }
  const shift = daysBetween(base, next);
  const move = (d: string | null | undefined): string | null => {
    if (d === undefined || d === null || d.length === 0) {
      return null;
    }
    return whenDone && d === anchor ? next : addDays(d, shift);
  };
  let reminder: string | null = null;
  const rem = fields.reminder;
  if (rem !== undefined && rem !== null && rem.length >= 10) {
    reminder = `${addDays(rem.substring(0, 10), shift)}${rem.substring(10)}`;
  }
  return {
    due: move(fields.due),
    scheduled: move(fields.scheduled),
    start: move(fields.start),
    recurrence: fields.recurrence,
    reminder: reminder,
    priority: fields.priority
  };
}

/** Groups of the Tasks screen (LRN-02 step 7), in order. */
export const TASK_GROUPS: string[] = ['overdue', 'today', 'next7', 'later', 'nodate'];

/** The group of a task for a day: by due date, else scheduled, else start. */
export function groupOf(task: TaskItem, today: string): string {
  const d = task.due ?? task.scheduled ?? null;
  if (d === undefined || d === null || !isIsoDate(d)) {
    return 'nodate';
  }
  const diff = daysBetween(today, d);
  if (diff < 0) {
    return task.done ? 'today' : 'overdue';
  }
  if (diff === 0) {
    return 'today';
  }
  if (diff <= 7) {
    return 'next7';
  }
  return 'later';
}

export class TaskGroup {
  id: string;
  tasks: TaskItem[];

  constructor(id: string, tasks: TaskItem[]) {
    this.id = id;
    this.tasks = tasks;
  }
}

/** Sorts by date, then priority (1 first, 0 last), then text. */
export function compareTasks(a: TaskItem, b: TaskItem): number {
  const da = a.due ?? a.scheduled ?? '9999-99-99';
  const db = b.due ?? b.scheduled ?? '9999-99-99';
  if (da !== db) {
    return da < db ? -1 : 1;
  }
  const pa = a.priority === 0 ? 9 : a.priority;
  const pb = b.priority === 0 ? 9 : b.priority;
  if (pa !== pb) {
    return pa - pb;
  }
  return a.text.localeCompare(b.text);
}

export function comparePriority(a: TaskItem, b: TaskItem): number {
  const pa = a.priority === 0 ? 9 : a.priority;
  const pb = b.priority === 0 ? 9 : b.priority;
  return pa !== pb ? pa - pb : compareTasks(a, b);
}

/** The non-empty groups, each sorted. */
export function groupTasks(tasks: TaskItem[], today: string, byPriority: boolean): TaskGroup[] {
  const out: TaskGroup[] = [];
  for (const g of TASK_GROUPS) {
    const list = tasks.filter((t: TaskItem) => groupOf(t, today) === g);
    list.sort(byPriority ? comparePriority : compareTasks);
    if (list.length > 0) {
      out.push(new TaskGroup(g, list));
    }
  }
  return out;
}

/** Folder of a library path ('' for the root). */
export function folderOfPath(path: string): string {
  const i = path.lastIndexOf('/');
  return i < 0 ? '' : path.substring(0, i);
}

/** Every value of one facet across tasks, with counts, most used first. */
export class FacetCount {
  value: string;
  count: number;

  constructor(value: string, count: number) {
    this.value = value;
    this.count = count;
  }
}

export function facetCounts(tasks: TaskItem[], facet: string): FacetCount[] {
  const counts = new Map<string, number>();
  for (const t of tasks) {
    let values: string[] = [];
    if (facet === 'source') {
      values = [t.source];
    } else if (facet === 'folder') {
      values = [folderOfPath(t.path)];
    } else if (facet === 'tag') {
      values = t.tags.concat(t.projects).concat(t.contexts);
    } else if (facet === 'priority') {
      values = [`${t.priority}`];
    }
    for (const v of values) {
      counts.set(v, (counts.get(v) ?? 0) + 1);
    }
  }
  const out: FacetCount[] = [];
  counts.forEach((n: number, v: string) => {
    out.push(new FacetCount(v, n));
  });
  out.sort((a: FacetCount, b: FacetCount) => b.count !== a.count ? b.count - a.count : a.value.localeCompare(b.value));
  return out;
}

/** The saved views, per device (flow 9: under Tasks in the sidebar). */
export const VIEWS_KEY: string = 'tasks.views';

/** The app-side filter of the Tasks screen (sources is not part of the core's TaskFilter). */
export class TaskView {
  name: string = '';
  sources: string[] = [];
  folders: string[] = [];
  tags: string[] = [];
  priorities: number[] = [];
  byPriority: boolean = false;
  includeDone: boolean = false;
  query: string = '';
}

export function matchesView(t: TaskItem, v: TaskView): boolean {
  if (v.sources.length > 0 && v.sources.indexOf(t.source) < 0) {
    return false;
  }
  if (v.folders.length > 0 && !v.folders.some((f: string) => {
    const folder = folderOfPath(t.path);
    return f.length === 0 ? folder.length === 0 : folder === f || folder.startsWith(f + '/');
  })) {
    return false;
  }
  if (v.tags.length > 0) {
    const all = t.tags.concat(t.projects).concat(t.contexts);
    if (!v.tags.some((g: string) => all.some((x: string) => x === g || x.startsWith(g + '/')))) {
      return false;
    }
  }
  if (v.priorities.length > 0 && v.priorities.indexOf(t.priority) < 0) {
    return false;
  }
  if (!v.includeDone && t.done) {
    return false;
  }
  const q = v.query.trim().toLowerCase();
  return q.length === 0 || t.text.toLowerCase().indexOf(q) >= 0;
}

/** Saved views as JSON for the app settings (synced key tasks.views). */
export function encodeViews(views: TaskView[]): string {
  return JSON.stringify(views);
}

export function decodeViews(json: string): TaskView[] {
  const out: TaskView[] = [];
  if (json.trim().length === 0) {
    return out;
  }
  try {
    const list = JSON.parse(json) as TaskView[];
    if (!Array.isArray(list)) {
      return out;
    }
    for (const o of list) {
      const v = new TaskView();
      v.name = typeof o.name === 'string' ? o.name : '';
      v.sources = Array.isArray(o.sources) ? o.sources : [];
      v.folders = Array.isArray(o.folders) ? o.folders : [];
      v.tags = Array.isArray(o.tags) ? o.tags : [];
      v.priorities = Array.isArray(o.priorities) ? o.priorities : [];
      v.byPriority = o.byPriority === true;
      v.includeDone = o.includeDone === true;
      v.query = typeof o.query === 'string' ? o.query : '';
      if (v.name.length > 0) {
        out.push(v);
      }
    }
  } catch (e) {
    return [];
  }
  return out;
}

// Natural-language dates (LRN-02 step 3), the stub's version of parse_natural_date.

class DateWord {
  re: RegExp;
  days: number;

  constructor(re: RegExp, days: number) {
    this.re = re;
    this.days = days;
  }
}

const RELATIVE: DateWord[] = [
  new DateWord(/\b(today|vandaag)\b|اليوم/i, 0),
  new DateWord(/\b(day after tomorrow|overmorgen)\b|بعد غد/i, 2),
  new DateWord(/\b(tomorrow|morgen)\b|غدا|غدًا|غداً|بكرة/i, 1)
];

const TIME_RE = /(?:\b(?:at|om)\s+|الساعة\s*)?\b(\d{1,2})(?::(\d{2}))?\s*(am|pm|uur|u)?\b/i;

/** Finds a date phrase in `text`; the stub covers the common words of the three languages. */
export function stubParseNaturalDate(text: string, lang: string, nowMs: number): NaturalDate | undefined {
  const today = isoOfMs(nowMs);
  let start = -1;
  let end = -1;
  let date = '';
  let recurrence: string | null = null;
  const every = /\b(?:every|elke|iedere)\s+(day|week|month|year|dag|week|maand|jaar|[a-z]+dag|monday|tuesday|wednesday|thursday|friday|saturday|sunday)\b|كل\s+(يوم|أسبوع|شهر|سنة|(?:يوم\s+)?(?:الأحد|الاثنين|الثلاثاء|الأربعاء|الخميس|الجمعة|السبت))/i
    .exec(text);
  if (every !== null) {
    const word = (every[1] ?? every[2] ?? '').toLowerCase().replace(/^يوم\s+/, '');
    const rule = recurrenceRule(word);
    if (rule.length > 0) {
      recurrence = rule;
      start = every.index;
      end = every.index + every[0].length;
      date = rule.startsWith('every ') && WEEKDAYS_EN.indexOf(rule.substring(6)) >= 0 ?
        nextWeekday(today, WEEKDAYS_EN.indexOf(rule.substring(6)), true) : today;
    }
  }
  if (date.length === 0) {
    for (const w of RELATIVE) {
      const m = w.re.exec(text);
      if (m !== null) {
        start = m.index;
        end = m.index + m[0].length;
        date = addDays(today, w.days);
        break;
      }
    }
  }
  if (date.length === 0) {
    const inDays = /\b(?:in|over)\s+(\d+)\s+(days?|dagen|weeks?|weken)\b|بعد\s+(\d+)\s+(أيام|يوم|أسابيع|أسبوع)/i.exec(text);
    if (inDays !== null) {
      const n = Number(inDays[1] ?? inDays[3]);
      const unit = (inDays[2] ?? inDays[4] ?? '').toLowerCase();
      const weeks = unit.startsWith('week') || unit.startsWith('أسبوع') || unit.startsWith('أسابيع');
      start = inDays.index;
      end = inDays.index + inDays[0].length;
      date = addDays(today, weeks ? n * 7 : n);
    }
  }
  if (date.length === 0) {
    const nextWeek = /\b(next week|volgende week)\b|الأسبوع القادم|الأسبوع المقبل/i.exec(text);
    if (nextWeek !== null) {
      start = nextWeek.index;
      end = nextWeek.index + nextWeek[0].length;
      date = nextWeekday(today, 1, true);
    }
  }
  if (date.length === 0) {
    for (let i = 0; i < 7; i++) {
      const m = new RegExp(`(?:\\b(?:next|on|op|volgende)\\s+)?\\b(${WEEKDAYS_EN[i]}|${WEEKDAYS_NL[i]})\\b|(?:يوم\\s+)?${WEEKDAYS_AR[i]}`, 'i')
        .exec(text);
      if (m !== null) {
        start = m.index;
        end = m.index + m[0].length;
        date = nextWeekday(today, i, false);
        break;
      }
    }
  }
  if (date.length === 0) {
    const iso = /\b(\d{4}-\d{2}-\d{2})\b/.exec(text);
    if (iso !== null && isIsoDate(iso[1])) {
      start = iso.index;
      end = iso.index + iso[0].length;
      date = iso[1];
    }
  }
  if (date.length === 0) {
    return undefined;
  }
  // A time right after the date words, or anywhere with "at"/"om"/"الساعة".
  let time: string | null = null;
  const after = text.substring(end);
  const tm = TIME_RE.exec(after);
  if (tm !== null && (tm.index <= 2 || /^(\s*(?:at|om|الساعة))/i.test(after))) {
    let h = Number(tm[1]);
    const min = tm[2] !== undefined && tm[2] !== null ? Number(tm[2]) : 0;
    const ampm = (tm[3] ?? '').toLowerCase();
    if (ampm === 'pm' && h < 12) {
      h += 12;
    } else if (ampm === 'am' && h === 12) {
      h = 0;
    }
    const explicit = (tm[2] !== undefined && tm[2] !== null) || ampm.length > 0 || /at|om|الساعة/i.test(tm[0]);
    if (h <= 23 && min <= 59 && explicit) {
      time = `${h < 10 ? '0' + h : h}:${min < 10 ? '0' + min : min}`;
      end = end + tm.index + tm[0].length;
    }
  }
  return { start: start, end: end, date: date, time: time, recurrence: recurrence };
}

function nextWeekday(today: string, weekday: number, strictlyAfter: boolean): string {
  let delta = (weekday - weekdayOf(today) + 7) % 7;
  if (delta === 0 && strictlyAfter) {
    delta = 7;
  }
  return addDays(today, delta === 0 ? 7 : delta);
}

/** "dag", "week", "maandag", "الاثنين" -> "every day", "every monday" (stored in English). */
export function recurrenceRule(word: string): string {
  const w = word.toLowerCase();
  if (w === 'day' || w === 'dag' || w === 'يوم') {
    return 'every day';
  }
  if (w === 'week' || w === 'أسبوع') {
    return 'every week';
  }
  if (w === 'month' || w === 'maand' || w === 'شهر') {
    return 'every month';
  }
  if (w === 'year' || w === 'jaar' || w === 'سنة') {
    return 'every year';
  }
  let i = WEEKDAYS_EN.indexOf(w);
  if (i < 0) {
    i = WEEKDAYS_NL.indexOf(w);
  }
  if (i < 0) {
    i = WEEKDAYS_AR.indexOf(word);
  }
  return i >= 0 ? `every ${WEEKDAYS_EN[i]}` : '';
}

// Reminders

/** "YYYY-MM-DD HH:MM[ Zone]" -> local ms (a zone name is honoured by the core; the stub ignores it). */
export function reminderMs(reminder: string): number {
  const m = /^(\d{4}-\d{2}-\d{2})(?:[ T](\d{1,2}:\d{2}))?/.exec(reminder.trim());
  if (m === null) {
    return NaN;
  }
  return msOf(m[1], m[2] ?? '09:00');
}

export function reminderText(ms: number): string {
  const d = new Date(ms);
  const p = (n: number): string => n < 10 ? `0${n}` : `${n}`;
  return `${isoOfMs(ms)} ${p(d.getHours())}:${p(d.getMinutes())}`;
}

/** The "Later" choices of a reminder notification (LRN-02 step 4). */
export function laterTimes(nowMs: number, morning: string): number[] {
  const tomorrow = msOf(addDays(isoOfMs(nowMs), 1), morning);
  return [nowMs + 10 * 60000, nowMs + 60 * 60000, tomorrow];
}

/** Quick choices in the date and reminder picker: in 10 minutes, this evening, tomorrow, next week. */
export class QuickTime {
  id: string;
  ms: number;

  constructor(id: string, ms: number) {
    this.id = id;
    this.ms = ms;
  }
}

export function quickTimes(nowMs: number, morning: string): QuickTime[] {
  const today = isoOfMs(nowMs);
  const out: QuickTime[] = [new QuickTime('in10', Math.ceil((nowMs + 10 * 60000) / 60000) * 60000)];
  const evening = msOf(today, '19:00');
  if (evening > nowMs + 30 * 60000) {
    out.push(new QuickTime('evening', evening));
  }
  out.push(new QuickTime('tomorrow', msOf(addDays(today, 1), morning)));
  out.push(new QuickTime('nextweek', msOf(nextWeekday(today, 1, true), morning)));
  return out;
}

/** Steps of 15 minutes for the time stepper. */
export function stepTime(time: string, minutes: number): string {
  const m = /^(\d{1,2}):(\d{2})$/.exec(time);
  const total = m === null ? 9 * 60 : Number(m[1]) * 60 + Number(m[2]);
  const next = ((Math.round((total + minutes) / 15) * 15) % 1440 + 1440) % 1440;
  const h = Math.floor(next / 60);
  const mm = next % 60;
  return `${h < 10 ? '0' + h : h}:${mm < 10 ? '0' + mm : mm}`;
}

/** Stable id of a reminder: hash of path, task text without fields, and time (LRN-02 data). */
export function reminderId(path: string, text: string, fireAtMs: number): string {
  const s = `${path}\n${stripFields(text)}\n${fireAtMs}`;
  let h = 0x811c9dc5;
  for (let i = 0; i < s.length; i++) {
    h = Math.imul(h ^ s.charCodeAt(i), 16777619) >>> 0;
  }
  return `r${h.toString(36)}`;
}

/** True when a date string is before today. */
export function isPast(date: string, today: string): boolean {
  return parseIso(date) !== undefined && daysBetween(today, date) < 0;
}
