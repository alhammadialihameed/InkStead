// SPDX-License-Identifier: GPL-3.0-or-later

import { addDays, daysBetween, FILE_DAY_NAMES, isIsoDate, isoWeekOf, pad2, weekdayOf } from '../knowledge/Dates';
import { CalendarDay, CalendarItem, TxtSpan } from 'libinkstead_ohos.so';

// calendar.txt (LRN-14), the format by Tero Karvinen: one line per day, "2026-10-26 w44 Mon"
// and then the day's items separated by commas. The core reads and edits the real file; this is
// the stub's copy and the helpers of the week and month views. Pure code, unit tested.

const DAY_LINE = /^(\d{4}-\d{2}-\d{2})(?:\s+(w\d{1,2}))?(?:\s+(Mon|Tue|Wed|Thu|Fri|Sat|Sun))?(?:\s+(.*))?$/;
const TIME_AT_START = /^(\d{1,2}:\d{2})(?:\s*-\s*(\d{1,2}:\d{2}))?\s+/;

function normTime(t: string): string {
  const m = /^(\d{1,2}):(\d{2})$/.exec(t);
  return m === null ? t : `${pad2(Number(m[1]))}:${m[2]}`;
}

export function parseItem(raw: string): CalendarItem {
  let text = raw.trim();
  let start: string | null = null;
  let end: string | null = null;
  const t = TIME_AT_START.exec(text + ' ');
  if (t !== null) {
    start = normTime(t[1]);
    end = t[2] !== undefined && t[2] !== null ? normTime(t[2]) : null;
    text = (text + ' ').substring(t[0].length).trim();
  }
  let place: string | null = null;
  const projects: string[] = [];
  const tags: string[] = [];
  for (const w of text.split(/\s+/)) {
    if (w.length > 1 && w.startsWith('@') && place === null) {
      place = w.substring(1);
    } else if (w.length > 1 && w.startsWith('+')) {
      projects.push(w.substring(1));
    } else if (w.length > 1 && w.startsWith('#')) {
      tags.push(w.substring(1));
    }
  }
  return { text: text, start: start, end: end, place: place, projects: projects, tags: tags };
}

/** Items of the free text after the weekday, split on ", ". */
export function parseItems(rest: string): CalendarItem[] {
  if (rest.trim().length === 0) {
    return [];
  }
  return rest.split(/,\s+/).filter((s: string) => s.trim().length > 0).map((s: string) => parseItem(s));
}

/** One day line, or undefined when the line has no valid date at its start. */
export function parseDayLine(raw: string, line: number): CalendarDay | undefined {
  const m = DAY_LINE.exec(raw.trimEnd());
  if (m === null || !isIsoDate(m[1])) {
    return undefined;
  }
  const date = m[1];
  const week = m[2] !== undefined && m[2] !== null ? m[2] : `w${pad2(isoWeekOf(date).week)}`;
  const weekday = m[3] !== undefined && m[3] !== null ? m[3] : FILE_DAY_NAMES[weekdayOf(date)];
  return { date: date, week: week, weekday: weekday, line: line, items: parseItems(m[4] ?? ''), hijri: null };
}

function linesOf(text: string): string[] {
  const body = text.startsWith('﻿') ? text.substring(1) : text;
  return body.split(/\r?\n/);
}

/** Days from..to (inclusive, "YYYY-MM-DD"; '' for open ends), the stub's calendarDays. */
export function calendarDaysIn(text: string, from: string, to: string): CalendarDay[] {
  const out: CalendarDay[] = [];
  const ls = linesOf(text);
  for (let i = 0; i < ls.length; i++) {
    const d = parseDayLine(ls[i], i);
    if (d === undefined) {
      continue;
    }
    if ((from.length > 0 && d.date < from) || (to.length > 0 && d.date > to)) {
      continue;
    }
    out.push(d);
  }
  return out;
}

/** The line for a day as the format writes it: "2026-10-26 w44 Mon". */
export function dayHeader(date: string): string {
  return `${date} w${pad2(isoWeekOf(date).week)} ${FILE_DAY_NAMES[weekdayOf(date)]}`;
}

/** Every day of a year, one line each, as the format's sample script prints them. */
export function yearLines(year: number): string[] {
  const out: string[] = [];
  let d = `${year}-01-01`;
  while (d.startsWith(`${year}-`)) {
    out.push(dayHeader(d));
    d = addDays(d, 1);
  }
  return out;
}

function eolOf(text: string): string {
  return text.indexOf('\r\n') >= 0 ? '\r\n' : '\n';
}

/**
 * Adds an item to a day (LRN-14 step 5): after the weekday, with ", " when the day already has
 * something. A day without a line gets one in date order.
 */
export function addCalendarItem(text: string, date: string, item: string): string {
  const bom = text.startsWith('﻿') ? '﻿' : '';
  const eol = eolOf(text);
  const ls = linesOf(text);
  const clean = item.trim();
  for (let i = 0; i < ls.length; i++) {
    const d = parseDayLine(ls[i], i);
    if (d !== undefined && d.date === date) {
      const base = ls[i].trimEnd();
      const header = DAY_LINE.exec(base);
      const rest = header !== null ? (header[4] ?? '') : '';
      ls[i] = rest.trim().length > 0 ? `${base}, ${clean}` : `${dayHeader(date)} ${clean}`;
      return bom + ls.join(eol);
    }
  }
  // Insert in order before the first later date.
  let at = ls.length;
  for (let i = 0; i < ls.length; i++) {
    const d = parseDayLine(ls[i], i);
    if (d !== undefined && d.date > date) {
      at = i;
      break;
    }
  }
  if (at === ls.length && ls.length > 0 && ls[ls.length - 1].length === 0) {
    at = ls.length - 1;
  }
  ls.splice(at, 0, `${dayHeader(date)} ${clean}`);
  return bom + ls.join(eol);
}

/** True when day lines are out of order or a date appears twice (LRN-14 edge case). */
export function needsSortMerge(text: string): boolean {
  let last = '';
  for (const l of linesOf(text)) {
    const d = parseDayLine(l, 0);
    if (d === undefined) {
      continue;
    }
    if (d.date <= last) {
      return true;
    }
    last = d.date;
  }
  return false;
}

/** Sorts day lines and merges duplicates; lines without a date stay at the top in their order. */
export function sortMerge(text: string): string {
  const bom = text.startsWith('﻿') ? '﻿' : '';
  const eol = eolOf(text);
  const other: string[] = [];
  const days = new Map<string, string[]>();
  for (const l of linesOf(text)) {
    const m = DAY_LINE.exec(l.trimEnd());
    if (m === null || !isIsoDate(m[1])) {
      if (l.length > 0) {
        other.push(l);
      }
      continue;
    }
    const list = days.get(m[1]) ?? [];
    const rest = (m[4] ?? '').trim();
    if (rest.length > 0) {
      list.push(rest);
    }
    days.set(m[1], list);
  }
  const dates: string[] = [];
  days.forEach((_v: string[], k: string) => {
    dates.push(k);
  });
  dates.sort();
  const out = other.slice();
  for (const d of dates) {
    const items = days.get(d) ?? [];
    out.push(items.length > 0 ? `${dayHeader(d)} ${items.join(', ')}` : dayHeader(d));
  }
  return bom + out.join(eol) + eol;
}

function addSpan(out: TxtSpan[], start: number, end: number, kind: string, level: number): void {
  if (end > start) {
    out.push({ start: start, end: end, kind: kind, level: level });
  }
}

/**
 * Highlighting spans, the stub's calendar_spans: 'today', 'weekend' and 'past' over whole lines,
 * 'date' and 'week' for the fixed part (level 1 on Mondays, for the rule above a new week),
 * 'time', 'place', 'project' and 'tag' in the items.
 */
export function stubCalendarSpans(text: string, today: string): TxtSpan[] {
  const out: TxtSpan[] = [];
  let base = text.startsWith('﻿') ? 1 : 0;
  const step = text.indexOf('\r\n') >= 0 ? 2 : 1;
  for (const line of linesOf(text)) {
    const m = DAY_LINE.exec(line.trimEnd());
    if (m !== null && isIsoDate(m[1])) {
      const date = m[1];
      const diff = daysBetween(today, date);
      const wd = weekdayOf(date);
      if (diff === 0) {
        addSpan(out, base, base + line.length, 'today', 0);
      } else if (diff < 0) {
        addSpan(out, base, base + line.length, 'past', 0);
      }
      if (wd === 0 || wd === 6) {
        addSpan(out, base, base + line.length, 'weekend', 0);
      }
      addSpan(out, base, base + 10, 'date', wd === 1 ? 1 : 0);
      if (m[2] !== undefined && m[2] !== null) {
        const w = line.indexOf(m[2], 10);
        addSpan(out, base + w, base + w + m[2].length, 'week', 0);
      }
      const restAt = m[4] !== undefined && m[4] !== null ? line.indexOf(m[4], 10) : -1;
      if (restAt >= 0) {
        const re = /(\d{1,2}:\d{2}(?:\s*-\s*\d{1,2}:\d{2})?)|([@+#][^\s,]+)/g;
        const rest = line.substring(restAt);
        let t = re.exec(rest);
        while (t !== null) {
          const s = base + restAt + t.index;
          const e = s + t[0].length;
          if (t[1] !== undefined && t[1] !== null) {
            addSpan(out, s, e, 'time', 0);
          } else {
            const c = t[0].charAt(0);
            addSpan(out, s, e, c === '@' ? 'place' : c === '+' ? 'project' : 'tag', 0);
          }
          t = re.exec(rest);
        }
      }
    }
    base += line.length + step;
  }
  return out;
}

/** Items sorted for a day cell: timed ones first by time, then the rest in file order. */
export function sortedItems(items: CalendarItem[]): CalendarItem[] {
  const timed = items.filter((i: CalendarItem) => i.start !== undefined && i.start !== null);
  const rest = items.filter((i: CalendarItem) => i.start === undefined || i.start === null);
  timed.sort((a: CalendarItem, b: CalendarItem) => (a.start ?? '') < (b.start ?? '') ? -1 : 1);
  return timed.concat(rest);
}

function emptyDay(date: string): CalendarDay {
  return {
    date: date,
    week: `w${pad2(isoWeekOf(date).week)}`,
    weekday: FILE_DAY_NAMES[weekdayOf(date)],
    line: -1,
    items: [],
    hijri: null
  };
}

/** The days of a week starting at `first`, each with its items (empty days included). */
export function weekDays(days: CalendarDay[], first: string): CalendarDay[] {
  const out: CalendarDay[] = [];
  for (let i = 0; i < 7; i++) {
    const date = addDays(first, i);
    const found = days.find((d: CalendarDay) => d.date === date);
    out.push(found !== undefined ? found : emptyDay(date));
  }
  return out;
}

/** Dates in a month that have at least one item, for the dots of the month view. */
export function datesWithItems(days: CalendarDay[]): Set<string> {
  const out = new Set<string>();
  for (const d of days) {
    if (d.items.length > 0) {
      out.add(d.date);
    }
  }
  return out;
}

/** The text of a time range for display: "09:00" or "14:00–16:00". */
export function timeRange(item: CalendarItem): string {
  const s = item.start ?? '';
  const e = item.end ?? '';
  return s.length === 0 ? '' : e.length > 0 ? `${s}–${e}` : s;
}
