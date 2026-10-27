// SPDX-License-Identifier: GPL-3.0-or-later

import { AgendaItem } from 'libinkstead_ohos.so';
import { PlannerSpec } from '../canvas/CanvasApi';

// The planner builder's choices and the read-only calendar layer (PAG-22, LRN-15, Q-PAG-13). The core makes the
// notebook and draws the templates; this holds what the builder sheet needs to know before it calls
// createPlanner, and lays system calendar events out in a day's slots. No UI, so it runs in the Node tests.

export const PLANNER_PAGE_KINDS: string[] = ['year', 'month', 'week', 'day'];
export const PLANNER_WEEK_STARTS: string[] = ['monday', 'sunday', 'saturday'];
export const PLANNER_STYLES: string[] = ['light', 'calm', 'colorful'];
export const PLANNER_WEEK_LAYOUTS: string[] = ['columns', 'rows'];
/** More months than this is refused by the builder; the core is tested to a year of day pages. */
export const PLANNER_MAX_MONTHS = 24;

/** `2027-03` for a date. */
export function monthKey(d: Date): string {
  return `${d.getFullYear()}-${(d.getMonth() + 1).toString().padStart(2, '0')}`;
}

/** `2027-03-15` for a date. */
export function dayKey(d: Date): string {
  return `${monthKey(d)}-${d.getDate().toString().padStart(2, '0')}`;
}

function parseMonth(key: string): number {
  const y = parseInt(key.substring(0, 4), 10);
  const m = parseInt(key.substring(5, 7), 10);
  if (isNaN(y) || isNaN(m) || m < 1 || m > 12 || key.length !== 7 || key.charAt(4) !== '-') {
    return -1;
  }
  return y * 12 + (m - 1);
}

/** Inclusive month count from `from` to `to`, or 0 when either is malformed or `to` comes first. */
export function monthsBetween(from: string, to: string): number {
  const a = parseMonth(from);
  const b = parseMonth(to);
  return a < 0 || b < 0 || b < a ? 0 : b - a + 1;
}

/** The month `n` months after `key`. */
export function addMonths(key: string, n: number): string {
  const v = parseMonth(key) + n;
  const y = Math.floor(v / 12);
  const m = v - y * 12 + 1;
  return `${y}-${m.toString().padStart(2, '0')}`;
}

function daysIn(year: number, month0: number): number {
  return new Date(year, month0 + 1, 0).getDate();
}

/** The default planner: this month through the end of the year (at least 12 months), month and day pages. */
export function defaultPlanner(today: Date, title: string, locale: string): PlannerSpec {
  const from = monthKey(today);
  const to = `${today.getFullYear() + (today.getMonth() > 0 ? 1 : 0)}-${today.getMonth() > 0 ?
    today.getMonth().toString().padStart(2, '0') : '12'}`;
  const spec: PlannerSpec = {
    title: title,
    from: from,
    to: to,
    pages: ['year', 'month', 'week', 'day'],
    weekStart: locale === 'ar' ? 'saturday' : 'monday',
    locale: locale,
    hijri: false,
    style: 'calm',
    paper: 'lines',
    weekLayout: 'columns'
  };
  return spec;
}

/** Turns a kind of page on or off, keeping the year-month-week-day order. */
export function togglePageKind(spec: PlannerSpec, kind: string): void {
  const on = spec.pages.indexOf(kind) >= 0;
  spec.pages = PLANNER_PAGE_KINDS.filter((k: string) => k === kind ? !on : spec.pages.indexOf(k) >= 0);
}

/** How many pages the core will make, so the builder can show it before creating (about 440 for a year). */
export function plannerPageCount(spec: PlannerSpec): number {
  const months = monthsBetween(spec.from, spec.to);
  if (months === 0) {
    return 0;
  }
  const start = parseMonth(spec.from);
  let days = 0;
  for (let i = 0; i < months; i++) {
    const v = start + i;
    days += daysIn(Math.floor(v / 12), v % 12);
  }
  let count = 0;
  if (spec.pages.indexOf('year') >= 0) {
    const firstYear = Math.floor(start / 12);
    const lastYear = Math.floor((start + months - 1) / 12);
    count += lastYear - firstYear + 1;
  }
  if (spec.pages.indexOf('month') >= 0) {
    count += months;
  }
  if (spec.pages.indexOf('week') >= 0) {
    count += Math.ceil(days / 7) + 1;
  }
  if (spec.pages.indexOf('day') >= 0) {
    count += days;
  }
  return count;
}

/** Empty when the spec can be created, else the reason: 'title', 'range', 'tooLong' or 'noPages'. */
export function plannerProblem(spec: PlannerSpec): string {
  if (spec.title.trim().length === 0) {
    return 'title';
  }
  const months = monthsBetween(spec.from, spec.to);
  if (months === 0) {
    return 'range';
  }
  if (months > PLANNER_MAX_MONTHS) {
    return 'tooLong';
  }
  return spec.pages.length === 0 ? 'noPages' : '';
}

/** The date a planner page shows for "Today": the most specific page kind the planner has. */
export function todayKey(spec: PlannerSpec, today: Date): string {
  if (spec.pages.indexOf('day') >= 0) {
    return dayKey(today);
  }
  if (spec.pages.indexOf('month') >= 0) {
    return monthKey(today);
  }
  return `${today.getFullYear()}`;
}

// Calendar layer (read-only, never stored)

/** One event from the system calendar, as the calendar layer needs it. */
export class PlannerEvent {
  title: string;
  startMs: number;
  endMs: number;
  allDay: boolean;
  color: string;

  constructor(title: string, startMs: number, endMs: number, allDay: boolean, color: string) {
    this.title = title;
    this.startMs = startMs;
    this.endMs = endMs;
    this.allDay = allDay;
    this.color = color;
  }
}

/** An event placed in a day's slot area, in page points. */
export class EventChip {
  event: PlannerEvent;
  x: number;
  y: number;
  w: number;
  h: number;

  constructor(event: PlannerEvent, x: number, y: number, w: number, h: number) {
    this.event = event;
    this.x = x;
    this.y = y;
    this.w = w;
    this.h = h;
  }
}

/** A timed agenda item without an end lasts this long, in ms. */
export const AGENDA_DEFAULT_MS = 30 * 60000;

function clockMs(text: string | null | undefined): number | undefined {
  const m = text === undefined || text === null ? null : /^(\d{1,2}):(\d{2})/.exec(text);
  return m === null ? undefined : (parseInt(m[1], 10) * 60 + parseInt(m[2], 10)) * 60000;
}

/**
 * The library's own agenda (dated tasks and calendar notes, from `agenda()`) as calendar layer
 * events: an item without a time takes the whole day, one without an end lasts half an hour.
 */
export function agendaEvents(items: AgendaItem[], color: string): PlannerEvent[] {
  const out: PlannerEvent[] = [];
  for (const item of items) {
    const parts = item.date.split('-').map((p: string) => parseInt(p, 10));
    if (parts.length !== 3 || parts.some((p: number) => isNaN(p))) {
      continue;
    }
    const day = new Date(parts[0], parts[1] - 1, parts[2]).getTime();
    const start = clockMs(item.start);
    if (start === undefined) {
      out.push(new PlannerEvent(item.title, day, new Date(parts[0], parts[1] - 1, parts[2] + 1).getTime(), true, color));
      continue;
    }
    const end = clockMs(item.end);
    out.push(new PlannerEvent(item.title, day + start, day + (end !== undefined && end > start ? end : start + AGENDA_DEFAULT_MS),
      false, color));
  }
  return out;
}

export const ALL_DAY_ROW_H = 22;
export const MIN_CHIP_H = 18;

/**
 * Lays the events of one day out in a time column from `firstHour` to `lastHour`. All-day events stack at the
 * top; overlapping timed events share the width in columns. `rtl` mirrors the columns.
 */
export function layoutDay(events: PlannerEvent[], dayStartMs: number, x: number, y: number, w: number, h: number,
  firstHour: number, lastHour: number, rtl: boolean): EventChip[] {
  const out: EventChip[] = [];
  const allDay = events.filter((e: PlannerEvent) => e.allDay);
  allDay.forEach((e: PlannerEvent, i: number) => {
    out.push(new EventChip(e, x, y + i * ALL_DAY_ROW_H, w, ALL_DAY_ROW_H - 2));
  });
  const top = y + allDay.length * ALL_DAY_ROW_H;
  const span = (lastHour - firstHour) * 3600000;
  const height = h - (top - y);
  if (span <= 0 || height <= 0) {
    return out;
  }
  const from = dayStartMs + firstHour * 3600000;
  const timed = events.filter((e: PlannerEvent) => !e.allDay && e.endMs > from && e.startMs < from + span)
    .sort((a: PlannerEvent, b: PlannerEvent) => a.startMs - b.startMs || b.endMs - a.endMs);
  // Greedy clusters of overlapping events, each spread over as many columns as it needs.
  let i = 0;
  while (i < timed.length) {
    const cluster: PlannerEvent[] = [timed[i]];
    let end = timed[i].endMs;
    let j = i + 1;
    while (j < timed.length && timed[j].startMs < end) {
      cluster.push(timed[j]);
      end = Math.max(end, timed[j].endMs);
      j++;
    }
    const colEnds: number[] = [];
    const cols: number[] = [];
    for (const e of cluster) {
      let c = colEnds.findIndex((t: number) => t <= e.startMs);
      if (c < 0) {
        c = colEnds.length;
        colEnds.push(e.endMs);
      } else {
        colEnds[c] = e.endMs;
      }
      cols.push(c);
    }
    const colW = w / colEnds.length;
    cluster.forEach((e: PlannerEvent, k: number) => {
      const s = Math.max(e.startMs, from);
      const t = Math.min(e.endMs, from + span);
      const cy = top + (s - from) / span * height;
      const ch = Math.max(MIN_CHIP_H, (t - s) / span * height);
      const col = rtl ? colEnds.length - 1 - cols[k] : cols[k];
      out.push(new EventChip(e, x + col * colW, cy, colW - 2, Math.min(ch, top + height - cy)));
    });
    i = j;
  }
  return out;
}

/** The text "Put on page" writes into a text box: the time range and the title. */
export function eventText(e: PlannerEvent, timeOf: (ms: number) => string): string {
  return e.allDay ? e.title : `${timeOf(e.startMs)}–${timeOf(e.endMs)} ${e.title}`;
}
