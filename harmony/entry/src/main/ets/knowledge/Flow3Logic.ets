// SPDX-License-Identifier: GPL-3.0-or-later

import { BaseRow } from 'libinkstead_ohos.so';
import { BaseFilterChip, FilterOp } from './BaseFile';
import { formatMoment, msOf } from './Dates';
import { ThemeColors } from '../design/Tokens';

// Flow 3 (Markdown): what the table and kanban views of a base and the new note gallery draw on
// top of the core. Column kinds, chip tones, the summary row, filters, the status cycle, kanban
// order and card fields; template fields, categories, card lines and previews. A .base file keeps
// its view's filters, sort and grouping in its own keys (BaseFile); a base block in a note keeps
// them while the view is open, and these rules apply them. Pure code, unit tested (the same rules
// as Android's BaseLook and TemplateGallery).

export enum ColumnKind { Name, Status, Category, Person, Date, Progress, List, Number, Text }

/** The tone of a status, as Main's TONE map: Planned, Draft, In review, Done, and others. */
export enum StatusTone { Planned, Draft, Review, Done, Other }

/** One filter chip: "Course is Physics 2", or with negate "Status is not Planned". */
export class BaseFilter {
  column: number;
  value: string;
  negate: boolean;

  constructor(column: number, value: string, negate: boolean) {
    this.column = column;
    this.value = value;
    this.negate = negate;
  }
}

/** A value of the summary row: kind is 'count', 'distinct', 'done', 'dates' or 'tasks'. */
export class BaseSummary {
  kind: string;
  a: number;
  b: number;
  from: string;
  to: string;

  constructor(kind: string, a: number, b: number, from: string, to: string) {
    this.kind = kind;
    this.a = a;
    this.b = b;
    this.from = from;
    this.to = to;
  }
}

/** Column indexes a kanban card shows, -1 when there is none. */
export class CardFields {
  chip: number = -1;
  date: number = -1;
  person: number = -1;
  progress: number = -1;
}

const PERSON_KEYS: string[] = ['person', 'partner', 'owner', 'assignee', 'author', 'people', 'who', 'with'];
const PLANNED_WORDS: string[] = ['planned', 'todo', 'to do', 'gepland', 'مخطط'];
const DRAFT_WORDS: string[] = ['draft', 'concept', 'مسودة'];
const REVIEW_WORDS: string[] = ['in review', 'review', 'doing', 'in progress', 'bezig', 'قيد المراجعة', 'قيد التنفيذ'];
const DONE_WORDS: string[] = ['done', 'completed', 'complete', 'finished', 'klaar', 'gedaan', 'منجز', 'مكتمل'];
/** Main.dc.html's nextStatus order, in its spelling. */
export const STATUS_CYCLE: string[] = ['Planned', 'Draft', 'In review', 'Done'];

export function columnKey(column: string): string {
  return column.startsWith('note.') ? column.substring(5) : column;
}

export function isStatusKey(column: string): boolean {
  return columnKey(column).toLowerCase() === 'status';
}

export function isDone(value: string): boolean {
  return DONE_WORDS.indexOf(value.trim().toLowerCase()) >= 0;
}

export function statusTone(value: string): StatusTone {
  const v = value.trim().toLowerCase();
  if (PLANNED_WORDS.indexOf(v) >= 0) {
    return StatusTone.Planned;
  }
  if (DRAFT_WORDS.indexOf(v) >= 0) {
    return StatusTone.Draft;
  }
  if (REVIEW_WORDS.indexOf(v) >= 0) {
    return StatusTone.Review;
  }
  if (DONE_WORDS.indexOf(v) >= 0) {
    return StatusTone.Done;
  }
  return StatusTone.Other;
}

/** Where a value stands in STATUS_CYCLE, without case ("doing" is In review); -1 for others. */
export function statusIndex(value: string): number {
  switch (statusTone(value)) {
    case StatusTone.Planned:
      return 0;
    case StatusTone.Draft:
      return 1;
    case StatusTone.Review:
      return 2;
    case StatusTone.Done:
      return 3;
    default:
      return -1;
  }
}

/**
 * Main's TONE map for a status: [chip background, chip text, kanban dot], from the theme's status
 * tokens (planned neutral, draft warning, in review accent, done success), so every theme keeps
 * its contrast; empty for a value outside the cycle (the theme's neutral colors then).
 */
export function statusColors(value: string, c: ThemeColors): string[] {
  switch (statusTone(value)) {
    case StatusTone.Planned:
      return [c.surfaceSunken, c.onSurface, c.outlineStrong];
    case StatusTone.Draft:
      return [c.warningContainer, c.onSurface, c.warning];
    case StatusTone.Review:
      return [c.accentContainer, c.onAccentContainer, c.accent];
    case StatusTone.Done:
      return [c.successContainer, c.onSurface, c.success];
    default:
      return [];
  }
}

/** Planned → Draft → In review → Done → Planned, in the cycle's spelling; others start at Planned. */
export function nextStatus(current: string): string {
  return STATUS_CYCLE[(statusIndex(current) + 1) % STATUS_CYCLE.length];
}

/** Whether a row's group is a kanban column, without case ("draft" is in "Draft"). */
export function inGroup(rowGroup: string, column: string): boolean {
  return rowGroup.trim().toLowerCase() === column.trim().toLowerCase();
}

/** "2/4" as [2, 4]; undefined for other values. */
export function parseProgress(cell: string): number[] | undefined {
  const m = /^\s*(\d+)\s*\/\s*(\d+)\s*$/.exec(cell);
  if (m === null) {
    return undefined;
  }
  const done = Number(m[1]);
  const total = Number(m[2]);
  return total > 0 && done <= total ? [done, total] : undefined;
}

/** "YYYY-MM-DD" (with a time after it or not) as "YYYY-MM-DD"; '' for other values. */
export function parseDate(cell: string): string {
  const m = /^(\d{4})-(\d{2})-(\d{2})(?:[ T].*)?$/.exec(cell.trim());
  if (m === null) {
    return '';
  }
  const month = Number(m[2]);
  const day = Number(m[3]);
  if (month < 1 || month > 12 || day < 1 || day > 31) {
    return '';
  }
  return `${m[1]}-${m[2]}-${m[3]}`;
}

/** A list value as the core sends it (JSON); undefined for other values. */
export function listValues(cell: string): string[] | undefined {
  const t = cell.trim();
  if (!t.startsWith('[') || !t.endsWith(']')) {
    return undefined;
  }
  try {
    const list = JSON.parse(t) as string[];
    if (Array.isArray(list)) {
      return list.map((v: string) => `${v}`);
    }
  } catch (e) {
    return undefined;
  }
  return undefined;
}

/** The values a cell holds: the list's items, or the cell itself. */
export function cellValues(cell: string): string[] {
  const list = listValues(cell);
  if (list !== undefined) {
    return list;
  }
  const t = cell.trim();
  return t.length > 0 ? [t] : [];
}

function isEmpty(cell: string): boolean {
  const t = cell.trim();
  return t.length === 0 || t === '[]';
}

export function kindOf(column: string, index: number, cells: string[]): ColumnKind {
  const k = columnKey(column).toLowerCase();
  if (index === 0 || k === 'file.name' || k === 'file.basename') {
    return ColumnKind.Name;
  }
  if (k === 'status') {
    return ColumnKind.Status;
  }
  if (k === 'tags' || k === 'file.tags') {
    return ColumnKind.List;
  }
  const filled = cells.map((c: string) => c.trim()).filter((c: string) => !isEmpty(c));
  if (filled.length === 0) {
    return PERSON_KEYS.indexOf(k) >= 0 ? ColumnKind.Person : ColumnKind.Text;
  }
  if (filled.every((c: string) => parseProgress(c) !== undefined)) {
    return ColumnKind.Progress;
  }
  if (filled.every((c: string) => listValues(c) !== undefined)) {
    return ColumnKind.List;
  }
  if (filled.every((c: string) => parseDate(c).length > 0)) {
    return ColumnKind.Date;
  }
  if (filled.every((c: string) => /^-?\d+(?:[.,]\d+)?$/.test(c))) {
    return ColumnKind.Number;
  }
  if (PERSON_KEYS.indexOf(k) >= 0) {
    return ColumnKind.Person;
  }
  const distinct = filled.filter((c: string, i: number) => filled.indexOf(c) === i);
  if (distinct.length < filled.length && filled.every((c: string) => c.length <= 24)) {
    return ColumnKind.Category;
  }
  return ColumnKind.Text;
}

export function columnKinds(columns: string[], rows: BaseRow[]): ColumnKind[] {
  return columns.map((c: string, i: number) => kindOf(c, i, rows.map((r: BaseRow) => i < r.cells.length ? r.cells[i] : '')));
}

/** The summary under a column, or undefined where there is none. */
export function summaryOf(kind: ColumnKind, cells: string[]): BaseSummary | undefined {
  const filled = cells.map((c: string) => c.trim()).filter((c: string) => c.length > 0);
  switch (kind) {
    case ColumnKind.Name:
      return new BaseSummary('count', cells.length, 0, '', '');
    case ColumnKind.Status:
      return new BaseSummary('done', cells.filter((c: string) => isDone(c)).length, cells.length, '', '');
    case ColumnKind.Category: {
      const lower = filled.map((c: string) => c.toLowerCase());
      return new BaseSummary('distinct', lower.filter((c: string, i: number) => lower.indexOf(c) === i).length, 0, '', '');
    }
    case ColumnKind.Date: {
      const dates = filled.map((c: string) => parseDate(c)).filter((d: string) => d.length > 0).sort();
      return dates.length === 0 ? undefined : new BaseSummary('dates', 0, 0, dates[0], dates[dates.length - 1]);
    }
    case ColumnKind.Progress: {
      let done = 0;
      let total = 0;
      let any = false;
      for (const c of filled) {
        const p = parseProgress(c);
        if (p !== undefined) {
          done += p[0];
          total += p[1];
          any = true;
        }
      }
      return any ? new BaseSummary('tasks', done, total, '', '') : undefined;
    }
    default:
      return undefined;
  }
}

export function matchesFilter(row: BaseRow, f: BaseFilter): boolean {
  const cell = f.column < row.cells.length ? row.cells[f.column] : '';
  const hit = cellValues(cell).some((v: string) => v.toLowerCase() === f.value.toLowerCase());
  return hit !== f.negate;
}

/** The rows that pass every filter and whose name holds the query. */
export function filterRows(rows: BaseRow[], filters: BaseFilter[], query: string): BaseRow[] {
  const q = query.trim().toLowerCase();
  return rows.filter((r: BaseRow) => filters.every((f: BaseFilter) => matchesFilter(r, f)) &&
    (q.length === 0 || (r.cells.length > 0 ? r.cells[0] : '').toLowerCase().indexOf(q) >= 0));
}

function statusRank(v: string): number {
  const i = statusIndex(v);
  return i < 0 ? STATUS_CYCLE.length : i;
}

/** Compares two cells of a column of a kind; empty cells go last. */
export function compareCells(kind: ColumnKind, a: string, b: string): number {
  const ea = isEmpty(a);
  const eb = isEmpty(b);
  if (ea || eb) {
    return ea === eb ? 0 : (ea ? 1 : -1);
  }
  if (kind === ColumnKind.Progress) {
    const pa = parseProgress(a);
    const pb = parseProgress(b);
    return (pa !== undefined ? pa[0] / pa[1] : 0) - (pb !== undefined ? pb[0] / pb[1] : 0);
  }
  if (kind === ColumnKind.Number) {
    return Number(a.replace(',', '.')) - Number(b.replace(',', '.'));
  }
  if (kind === ColumnKind.Status) {
    const r = statusRank(a) - statusRank(b);
    if (r !== 0) {
      return r;
    }
  }
  return cellValues(a).join(', ').localeCompare(cellValues(b).join(', '), undefined, { numeric: true, sensitivity: 'base' });
}

/** Sorts by a column (A to Z, or Z to A); empty cells last either way. */
export function sortByKind(rows: BaseRow[], column: number, descending: boolean, kind: ColumnKind): BaseRow[] {
  const out = rows.slice();
  out.sort((x: BaseRow, y: BaseRow) => {
    const a = column < x.cells.length ? x.cells[column] : '';
    const b = column < y.cells.length ? y.cells[column] : '';
    if (isEmpty(a) || isEmpty(b)) {
      return compareCells(kind, a, b);
    }
    const c = compareCells(kind, a, b);
    return descending ? -c : c;
  });
  return out;
}

/** The column that shows a property ("course" is "note.course"); -1 when none does. */
export function columnOf(columns: string[], property: string): number {
  return columns.findIndex((c: string) => c === property || columnKey(c) === columnKey(property));
}

/** Whether a row passes a filter chip; a filter on a column the view does not show passes. */
export function matchesChip(row: BaseRow, columns: string[], chip: BaseFilterChip): boolean {
  const column = columnOf(columns, chip.property);
  if (column < 0) {
    return true;
  }
  const hit = cellValues(column < row.cells.length ? row.cells[column] : '').indexOf(chip.value) >= 0;
  return chip.op === FilterOp.NotEquals ? !hit : hit;
}

/** The rows that pass every chip and whose name holds the query. */
export function filterByChips(rows: BaseRow[], columns: string[], chips: BaseFilterChip[], query: string): BaseRow[] {
  const q = query.trim().toLowerCase();
  return rows.filter((r: BaseRow) => chips.every((c: BaseFilterChip) => matchesChip(r, columns, c)) &&
    (q.length === 0 || (r.cells.length > 0 ? r.cells[0] : '').toLowerCase().indexOf(q) >= 0));
}

/** The chip a filter on a column of a kind starts as: "has" for lists, "is" for others. */
export function chipFor(column: string, kind: ColumnKind, value: string): BaseFilterChip {
  return new BaseFilterChip(columnKey(column), kind === ColumnKind.List ? FilterOp.Contains : FilterOp.Equals, value);
}

/** One group of a grouped table: the value ('' for none) and its rows. */
export class RowGroup {
  value: string;
  rows: BaseRow[];

  constructor(value: string, rows: BaseRow[]) {
    this.value = value;
    this.rows = rows;
  }
}

/**
 * The rows of a table grouped by a column: groups in the column's order (status by status,
 * others by name), rows without a value last. A list value groups under its first item.
 */
export function groupRows(rows: BaseRow[], column: number, kind: ColumnKind): RowGroup[] {
  const groups: RowGroup[] = [];
  const keys: string[] = [];
  for (const r of rows) {
    const values = cellValues(column < r.cells.length ? r.cells[column] : '');
    const value = values.length > 0 ? values[0] : '';
    const k = value.toLowerCase();
    const at = keys.indexOf(k);
    if (at >= 0) {
      groups[at].rows.push(r);
      continue;
    }
    keys.push(k);
    const i = kind === ColumnKind.Status ? statusIndex(value) : -1;
    groups.push(new RowGroup(i >= 0 ? STATUS_CYCLE[i] : value, [r]));
  }
  groups.sort((a: RowGroup, b: RowGroup) => compareCells(kind, a.value, b.value));
  return groups;
}

/** Kanban columns in reading order: by status for a status property, no value last. */
export function orderGroups(groups: string[], groupBy: string): string[] {
  const status = isStatusKey(groupBy);
  // One column per value whatever its case, a status in the cycle's spelling.
  const out: string[] = [];
  const seen: string[] = [];
  for (const g of groups) {
    const k = g.trim().toLowerCase();
    if (seen.indexOf(k) >= 0) {
      continue;
    }
    seen.push(k);
    const i = status ? statusIndex(g) : -1;
    out.push(i >= 0 ? STATUS_CYCLE[i] : g);
  }
  if (!status) {
    return out;
  }
  out.sort((a: string, b: string) => {
    if ((a.length === 0) !== (b.length === 0)) {
      return a.length === 0 ? 1 : -1;
    }
    return statusRank(a) - statusRank(b);
  });
  return out;
}

/** The values a filter on a column can pick, without repeats. */
export function filterChoices(rows: BaseRow[], column: number): string[] {
  const out: string[] = [];
  const seen: string[] = [];
  for (const r of rows) {
    for (const v of cellValues(column < r.cells.length ? r.cells[column] : '')) {
      if (seen.indexOf(v.toLowerCase()) < 0) {
        seen.push(v.toLowerCase());
        out.push(v);
      }
    }
  }
  return out.sort((a: string, b: string) => a.localeCompare(b, undefined, { sensitivity: 'base' }));
}

/** What a card shows: the first category chip, date, person and progress, not the group's column. */
export function cardFields(kinds: ColumnKind[], columns: string[], groupBy: string): CardFields {
  const out = new CardFields();
  const first = (kind: ColumnKind): number => {
    for (let i = 0; i < kinds.length; i++) {
      const c = i < columns.length ? columns[i] : '';
      if (kinds[i] === kind && (groupBy.length === 0 || columnKey(c) !== columnKey(groupBy))) {
        return i;
      }
    }
    return -1;
  };
  out.chip = first(ColumnKind.Category);
  out.date = first(ColumnKind.Date);
  out.person = first(ColumnKind.Person);
  out.progress = first(ColumnKind.Progress);
  return out;
}

export function initialOf(name: string): string {
  const t = name.trim();
  for (let i = 0; i < t.length; i++) {
    const ch = t.charAt(i);
    if (ch.toLowerCase() !== ch.toUpperCase() || /[0-9]/.test(ch)) {
      return ch.toUpperCase();
    }
  }
  return t.length > 0 ? t.charAt(0) : '';
}

/** The tone of a category chip, 0 to 3: the same value always gets the same tone. */
export function categoryTone(value: string): number {
  const s = value.trim().toLowerCase();
  let h = 0;
  for (let i = 0; i < s.length; i++) {
    h = (h * 31 + s.charCodeAt(i)) | 0;
  }
  return ((h % 4) + 4) % 4;
}

/** "Oct 25" for "2026-10-25" (MMM D), with the year when it is not this year; lang is en, nl or ar. */
export function shortDate(iso: string, lang: string, thisYear: number): string {
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(iso);
  if (m === null) {
    return iso;
  }
  const ms = msOf(iso, '');
  if (Number.isNaN(ms)) {
    return iso;
  }
  return formatMoment(Number(m[1]) === thisYear ? 'MMM D' : 'MMM D, YYYY', ms, lang);
}

// The new note gallery (Templates A1)

/** A variable in a template's source, start to end with the braces; name is what it shows. */
export class TemplateField {
  start: number;
  end: number;
  name: string;

  constructor(start: number, end: number, name: string) {
    this.start = start;
    this.end = end;
    this.name = name;
  }
}

/** One line of a card's small preview: kind is 'heading', 'task', 'bullet', 'quote', 'table' or 'text'. */
export class PreviewLine {
  kind: string;
  width: number;

  constructor(kind: string, width: number) {
    this.kind = kind;
    this.width = width;
  }
}

/** What a variable shows: title, cursor, date for {{date:YYYY}}, the question of a prompt. */
export function fieldName(inner: string): string {
  const t = inner.trim();
  const colon = t.indexOf(':');
  const head = colon >= 0 ? t.substring(0, colon) : t;
  const lower = head.toLowerCase();
  if (lower === 'prompt' || lower === 'select') {
    const rest = t.substring(colon + 1);
    const bar = rest.indexOf('|');
    const q = (bar >= 0 ? rest.substring(0, bar) : rest).trim();
    return q.length > 0 ? q : lower;
  }
  if (t.toLowerCase().startsWith('date')) {
    return 'date';
  }
  if (t.toLowerCase().startsWith('time')) {
    return 'time';
  }
  return head.trim();
}

/** The {{…}} variables of a source, not the escaped \{{…}} ones. */
export function templateFields(source: string): TemplateField[] {
  const out: TemplateField[] = [];
  const re = /(\\?)\{\{([^{}]+)\}\}/g;
  let m = re.exec(source);
  while (m !== null) {
    if (m[1].length === 0) {
      out.push(new TemplateField(m.index, m.index + m[0].length, fieldName(m[2])));
    }
    m = re.exec(source);
  }
  return out;
}

/** "N fields": the different variables. */
export function fieldCount(source: string): number {
  const names = templateFields(source).map((f: TemplateField) => f.name.toLowerCase());
  return names.filter((n: string, i: number) => names.indexOf(n) === i).length;
}

/** The category of a template: the subfolder of the templates folder it sits in, '' at the top. */
export function templateCategory(path: string, folder: string): string {
  const base = folder.replace(/^\/+|\/+$/g, '');
  let rel = path;
  if (base.length > 0) {
    if (!path.startsWith(`${base}/`)) {
      return '';
    }
    rel = path.substring(base.length + 1);
  }
  const slash = rel.indexOf('/');
  return slash > 0 ? rel.substring(0, slash) : '';
}

/** The categories the templates really have, by name. */
export function templateCategories(paths: string[], folder: string): string[] {
  const out: string[] = [];
  for (const p of paths) {
    const c = templateCategory(p, folder);
    if (c.length > 0 && out.indexOf(c) < 0) {
      out.push(c);
    }
  }
  return out.sort((a: string, b: string) => a.localeCompare(b, undefined, { sensitivity: 'base' }));
}

function bodyLines(source: string): string[] {
  const lines = source.split('\n').map((l: string) => l.replace(/\r$/, ''));
  if (lines.length === 0 || lines[0].trim() !== '---') {
    return lines;
  }
  for (let i = 1; i < lines.length; i++) {
    const t = lines[i].trim();
    if (t === '---' || t === '...') {
      return lines.slice(i + 1);
    }
  }
  return lines;
}

/** The card's line: the template's headings ("Method, Data"), else its first line. */
export function templateSummary(source: string): string {
  const lines = bodyLines(source).map((l: string) => l.trim()).filter((l: string) => l.length > 0);
  const headings = lines.filter((l: string) => l.startsWith('#') && l.indexOf('{{') < 0)
    .map((l: string) => l.replace(/^#+/, '').trim())
    .filter((l: string) => l.length > 0);
  if (headings.length > 0) {
    return headings.slice(0, 4).join(', ');
  }
  const first = lines.find((l: string) => l.indexOf('{{') < 0);
  return first !== undefined ? first.replace(/^[#>\-* ]+/, '') : '';
}

/** The first lines of the template's body as a card's small preview. */
export function templatePreview(source: string, max: number): PreviewLine[] {
  return bodyLines(source).map((l: string) => l.trim())
    .filter((l: string) => l.length > 0 && !/^\|?\s*:?-{3,}/.test(l))
    .slice(0, max)
    .map((l: string): PreviewLine => {
      let kind = 'text';
      if (l.startsWith('#')) {
        kind = 'heading';
      } else if (/^[-*+]\s\[.\]/.test(l)) {
        kind = 'task';
      } else if (/^([-*+]|\d+\.)\s/.test(l)) {
        kind = 'bullet';
      } else if (l.startsWith('>')) {
        kind = 'quote';
      } else if (l.startsWith('|')) {
        kind = 'table';
      }
      return new PreviewLine(kind, Math.min(1, 0.3 + l.length / 50));
    });
}

/** The source in parts for drawing: [text, field name, text, …]; odd parts are fields. */
export function markedParts(source: string): string[] {
  const out: string[] = [];
  let pos = 0;
  const text = source.replace(/\s+$/, '');
  for (const f of templateFields(text)) {
    out.push(text.substring(pos, f.start));
    out.push(f.name);
    pos = f.end;
  }
  out.push(text.substring(pos));
  return out;
}
