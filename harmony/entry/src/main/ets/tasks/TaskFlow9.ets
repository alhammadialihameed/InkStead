// SPDX-License-Identifier: GPL-3.0-or-later

// Flow 9 recheck: how a task reads in the Tasks list (dates as "Fri, Oct 23", reminders as
// "16:00" or "Fri 19:00", the text without link brackets and tags), the chip menus' choices and
// labels, and the picker's quick days, repeat rules and priorities. Pure, for the unit tests.

import { TaskFields, TaskItem } from 'libinkstead_ohos.so';
import { addDays, dayName, formatMoment, langOf, parseIso, weekdayOf } from '../knowledge/Dates';
import { TaskView } from './TaskLine';

/** "Fri, Oct 23" (English), "vr. 23 okt." (Dutch), "الجمعة 23 أكتوبر" (Arabic). */
export function weekdayDateLabel(iso: string, lang: string): string {
  const d = parseIso(iso);
  if (d === undefined) {
    return iso;
  }
  switch (langOf(lang)) {
    case 'nl':
      return formatMoment('dd D MMM', d.getTime(), 'nl');
    case 'ar':
      return formatMoment('dddd D MMMM', d.getTime(), 'ar');
    default:
      return formatMoment('ddd, MMM D', d.getTime(), 'en');
  }
}

/** A task's date as Main writes it: Today, Tomorrow, else the weekday and the date. */
export function dueLabelOf(iso: string, today: string, todayWord: string, tomorrowWord: string, lang: string): string {
  if (iso === today) {
    return todayWord;
  }
  if (iso === addDays(today, 1)) {
    return tomorrowWord;
  }
  return weekdayDateLabel(iso, lang);
}

/** "9:00" from "09:00". */
export function clockOf(time: string): string {
  const m = /^(\d{1,2}):(\d{2})/.exec(time);
  return m === null ? time : `${Number(m[1])}:${m[2]}`;
}

/** The reminder beside a task: "16:00", or "Fri 19:00" when it rings on another day than the date. */
export function reminderLabelOf(reminder: string, due: string, lang: string): string {
  const m = /^(\d{4}-\d{2}-\d{2})(?:[ T](\d{1,2}:\d{2}))?/.exec(reminder.trim());
  if (m === null) {
    return reminder;
  }
  const time = clockOf(m[2] ?? '09:00');
  if (due.length > 0 && m[1] !== due) {
    const l = langOf(lang);
    return `${dayName(lang, weekdayOf(m[1]), l === 'ar' ? 'full' : 'short')} ${time}`;
  }
  return time;
}

const WIKILINK: RegExp = /\[\[([^\]|]+)(?:\|([^\]]+))?\]\]/g;
const MDLINK: RegExp = /\[([^\]]+)\]\([^)]*\)/g;
const TAG: RegExp = /(^|\s)#[\p{L}\p{N}_\/-]+/gu;

/** The words of a task as Main shows them: links as their text, tags left out (in todo.txt, projects and contexts). */
export function taskTextOf(t: TaskItem): string {
  if (t.source === 'notebook') {
    return t.text;
  }
  if (t.source === 'todotxt') {
    const words = t.text.split(' ').filter((w: string) => !(w.length > 1 && (w.charAt(0) === '+' || w.charAt(0) === '@')));
    const s = words.join(' ').trim();
    return s.length > 0 ? s : t.text;
  }
  const plain = t.text.replace(WIKILINK, (_m: string, a: string, b: string | undefined) => b !== undefined && b.length > 0 ? b : a)
    .replace(MDLINK, (_m: string, a: string) => a);
  const untagged = plain.replace(TAG, ' ').replace(/\s{2,}/g, ' ').trim();
  return untagged.length > 0 ? untagged : plain;
}

/** "+Arabic", "@store": shown after a todo.txt task's text. */
export function taskExtrasOf(t: TaskItem): string[] {
  return t.projects.map((p: string) => `+${p}`).concat(t.contexts.map((c: string) => `@${c}`));
}

/** The priority choices of flow 9 and the stored priorities (1 highest .. 5 lowest) each covers. */
export const BANDS: string[] = ['high', 'medium', 'low', 'none'];

export function bandPriorities(band: string): number[] {
  switch (band) {
    case 'high':
      return [1, 2];
    case 'medium':
      return [3];
    case 'low':
      return [4, 5];
    default:
      return [0];
  }
}

/**
 * Flow 9 T1 (Ali, 27 Nov 2026): priority as a letter on every source: A high (Highest shows as A), B medium, C low
 * (Lowest as C); '' for none. The files keep their own syntax.
 */
export function priorityLetter(priority: number): string {
  switch (bandOf(priority)) {
    case 'high':
      return 'A';
    case 'medium':
      return 'B';
    case 'low':
      return 'C';
    default:
      return '';
  }
}

export function bandOf(priority: number): string {
  if (priority === 1 || priority === 2) {
    return 'high';
  }
  if (priority === 3) {
    return 'medium';
  }
  return priority >= 4 ? 'low' : 'none';
}

/** True when [band] is ticked in [v]. */
export function bandOn(v: TaskView, band: string): boolean {
  return bandPriorities(band).some((p: number) => v.priorities.indexOf(p) >= 0);
}

/** [v]'s priorities with [band] ticked or cleared. */
export function toggleBand(v: TaskView, band: string): number[] {
  const on = bandOn(v, band);
  const covered = bandPriorities(band);
  const rest = v.priorities.filter((p: number) => covered.indexOf(p) < 0);
  return on ? rest : rest.concat(covered).sort((a: number, b: number) => a - b);
}

/** The top folder of a task, '' at the library root (Main's Folder menu). */
export function topFolderOf(path: string): string {
  const i = path.indexOf('/');
  return i < 0 ? '' : path.substring(0, i);
}

/** True when anything but Show done narrows the list. */
export function viewFilters(v: TaskView): boolean {
  return v.sources.length + v.folders.length + v.tags.length + v.priorities.length > 0;
}

/**
 * What a chip says: its name with nothing picked, the one pick, or how many. [one] words a single
 * pick, [many] the count.
 */
export function chipLabelOf(picked: string[], base: string, one: (s: string) => string, many: (n: number) => string): string {
  if (picked.length === 0) {
    return base;
  }
  return picked.length === 1 ? one(picked[0]) : many(picked.length);
}

/**
 * The quick days of the picker (Reminder A1): today, tomorrow, the day after, and next week (the
 * next start of the week that is not one of the others). [firstDay] 0 is Sunday.
 */
export function quickDaysOf(today: string, firstDay: number): string[] {
  const wd = weekdayOf(today);
  let ahead = (firstDay - wd + 7) % 7;
  if (ahead === 0) {
    ahead = 7;
  }
  if (ahead <= 2) {
    ahead += 7;
  }
  return [today, addDays(today, 1), addDays(today, 2), addDays(today, ahead)];
}

/** Repeat rules: "every 2 weeks" in a note (the Tasks plugin), "2w" in todo.txt (Simpletask). */
export const UNITS: string[] = ['day', 'week', 'month', 'year'];

export function repeatRuleOf(todo: boolean, n: number, unit: string): string {
  if (todo) {
    return `${n}${unit.charAt(0)}`;
  }
  return n === 1 ? `every ${unit}` : `every ${n} ${unit}s`;
}

export class RepeatRule {
  n: number = 1;
  unit: string = 'week';
}

export function parseRepeatRule(todo: boolean, text: string): RepeatRule | undefined {
  const t = text.trim().toLowerCase();
  const out = new RepeatRule();
  if (todo) {
    const m = /^\+?(\d+)([dwmy])$/.exec(t);
    if (m === null) {
      return undefined;
    }
    out.n = Number(m[1]);
    out.unit = UNITS.find((u: string) => u.charAt(0) === m[2]) ?? 'day';
    return out;
  }
  const m = /^every\s+(?:(\d+)\s+)?(day|week|month|year)s?$/.exec(t);
  if (m === null) {
    return undefined;
  }
  out.n = m[1] !== undefined ? Number(m[1]) : 1;
  out.unit = m[2];
  return out;
}

/** 'never' | 'daily' | 'weekly' | 'monthly' | 'custom' for a stored rule. */
export function repeatChoiceOf(todo: boolean, rule: string): string {
  if (rule.length === 0) {
    return 'never';
  }
  const r = parseRepeatRule(todo, rule);
  if (r !== undefined && r.n === 1) {
    if (r.unit === 'day') {
      return 'daily';
    }
    if (r.unit === 'week') {
      return 'weekly';
    }
    if (r.unit === 'month') {
      return 'monthly';
    }
  }
  return 'custom';
}

/** The rule a repeat choice writes; Custom keeps a custom rule, else every 2 weeks (Main). */
export function repeatFor(todo: boolean, choice: string, current: string): string {
  switch (choice) {
    case 'daily':
      return repeatRuleOf(todo, 1, 'day');
    case 'weekly':
      return repeatRuleOf(todo, 1, 'week');
    case 'monthly':
      return repeatRuleOf(todo, 1, 'month');
    case 'custom':
      return repeatChoiceOf(todo, current) === 'custom' ? current : repeatRuleOf(todo, 2, 'week');
    default:
      return '';
  }
}

/** The fields the picker writes: a reminder needs a date (today when there is none). */
export function pickerFields(base: TaskFields, date: string, time: string, remindDay: string, repeat: string,
  priority: number): TaskFields {
  const day = remindDay.length > 0 ? remindDay : date;
  return {
    due: date.length > 0 ? date : null,
    scheduled: base.scheduled,
    start: base.start,
    recurrence: repeat.length > 0 ? repeat : null,
    reminder: time.length > 0 && day.length > 0 ? `${day} ${time}` : null,
    priority: priority
  };
}

/** Main's priority choice for a stored priority: highest reads as High, lowest as Low. */
export function priorityChoiceOf(priority: number): number {
  const b = bandOf(priority);
  return b === 'high' ? 2 : b === 'medium' ? 3 : b === 'low' ? 4 : 0;
}

/** Later (Notify A1): in 10 minutes, in 1 hour, tomorrow at 9:00. */
export function laterChoices(nowMs: number): number[] {
  const d = new Date(nowMs);
  const tomorrow = new Date(d.getFullYear(), d.getMonth(), d.getDate() + 1, 9, 0, 0, 0).getTime();
  const minute = Math.floor(nowMs / 60000) * 60000;
  return [minute + 10 * 60000, minute + 60 * 60000, tomorrow];
}

/**
 * A todo.txt line with [f] set as the core writes it: `due:`, `t:`, `rec:` and `rem:` at the end,
 * the priority as `(A)` in front (on an open task).
 */
export function todoLineWith(line: string, f: TaskFields): string {
  let rest = line;
  let head = '';
  const done = /^x (\d{4}-\d{2}-\d{2} )?/.exec(rest);
  if (done !== null) {
    head = done[0];
    rest = rest.substring(done[0].length);
  } else {
    const p = /^\([A-Z]\) /.exec(rest);
    if (p !== null) {
      rest = rest.substring(p[0].length);
    }
    if (f.priority >= 1 && f.priority <= 5) {
      head = `(${String.fromCharCode(64 + f.priority)}) `;
    }
  }
  const created = /^\d{4}-\d{2}-\d{2} /.exec(rest);
  if (created !== null) {
    head += created[0];
    rest = rest.substring(created[0].length);
  }
  const words = rest.split(' ').filter((w: string) => !/^(due|t|rec|rem):\S/.test(w));
  while (words.length > 0 && words[words.length - 1].length === 0) {
    words.pop();
  }
  if (f.due !== undefined && f.due !== null && f.due.length > 0) {
    words.push(`due:${f.due}`);
  }
  const t = f.start ?? f.scheduled;
  if (t !== undefined && t !== null && t.length > 0) {
    words.push(`t:${t}`);
  }
  if (f.recurrence !== undefined && f.recurrence !== null && f.recurrence.length > 0) {
    words.push(`rec:${f.recurrence.replace(/ /g, '')}`);
  }
  if (f.reminder !== undefined && f.reminder !== null && f.reminder.length > 0) {
    const parts = f.reminder.split(' ').filter((s: string) => s.length > 0);
    words.push(parts.length > 1 ? `rem:${parts[0]}T${parts[1]}` : `rem:${parts[0]}`);
  }
  return head + words.join(' ');
}
