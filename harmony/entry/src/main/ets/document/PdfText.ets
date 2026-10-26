// SPDX-License-Identifier: GPL-3.0-or-later

import { DocRect, TextRun } from 'libinkstead_ohos.so';
import { firstStrongIsRtl } from '../common/TextUtil';

// Text selection on a PDF page from the runs of `pageText` (DOC-03). A run is one line in
// reading order. When a run has one rectangle per character the boxes are used as they are;
// otherwise the line's rectangle is split evenly over its characters (right to left for an
// Arabic or Hebrew line). Pure, so the tests cover it.

/** A caret between characters: before character `index` of run `run`. */
export class TextPos {
  run: number;
  index: number;

  constructor(run: number, index: number) {
    this.run = run;
    this.index = index;
  }
}

export class TextSelection {
  start: TextPos;
  end: TextPos;
  /** The selected text, lines joined with a space or a line break. */
  quote: string;
  /** One rectangle per selected line part, in page points. */
  rects: DocRect[];

  constructor(start: TextPos, end: TextPos, quote: string, rects: DocRect[]) {
    this.start = start;
    this.end = end;
    this.quote = quote;
    this.rects = rects;
  }
}

/** The union of a run's rectangles. */
export function runBounds(run: TextRun): DocRect | undefined {
  if (run.rects.length === 0) {
    return undefined;
  }
  let x0 = run.rects[0].x;
  let y0 = run.rects[0].y;
  let x1 = x0 + run.rects[0].width;
  let y1 = y0 + run.rects[0].height;
  for (const r of run.rects) {
    x0 = Math.min(x0, r.x);
    y0 = Math.min(y0, r.y);
    x1 = Math.max(x1, r.x + r.width);
    y1 = Math.max(y1, r.y + r.height);
  }
  return { x: x0, y: y0, width: x1 - x0, height: y1 - y0 };
}

/** One box per UTF-16 unit of the run's text. */
export function charBoxes(run: TextRun): DocRect[] {
  const n = run.text.length;
  if (n === 0) {
    return [];
  }
  if (run.rects.length === n) {
    return run.rects;
  }
  const b = runBounds(run);
  if (b === undefined) {
    return [];
  }
  const rtl = firstStrongIsRtl(run.text);
  const w = b.width / n;
  const out: DocRect[] = [];
  for (let i = 0; i < n; i++) {
    const x = rtl ? b.x + b.width - (i + 1) * w : b.x + i * w;
    out.push({ x: x, y: b.y, width: w, height: b.height });
  }
  return out;
}

/** The run under or nearest to a point (vertically), or -1 when the page has no text. */
export function runAt(runs: TextRun[], x: number, y: number): number {
  let best = -1;
  let bestDist = Number.MAX_VALUE;
  for (let i = 0; i < runs.length; i++) {
    const b = runBounds(runs[i]);
    if (b === undefined) {
      continue;
    }
    const dy = y < b.y ? b.y - y : (y > b.y + b.height ? y - b.y - b.height : 0);
    const dx = x < b.x ? b.x - x : (x > b.x + b.width ? x - b.x - b.width : 0);
    // Vertical distance counts most: a point in the margin beside a line belongs to that line.
    const d = dy * 4 + dx;
    if (d < bestDist) {
      bestDist = d;
      best = i;
    }
  }
  return best;
}

/** The caret nearest to a point: before the character whose box half the point is in. */
export function posAt(runs: TextRun[], x: number, y: number): TextPos | undefined {
  const r = runAt(runs, x, y);
  if (r < 0) {
    return undefined;
  }
  const boxes = charBoxes(runs[r]);
  const rtl = firstStrongIsRtl(runs[r].text);
  let best = boxes.length;
  let bestDist = Number.MAX_VALUE;
  for (let i = 0; i < boxes.length; i++) {
    const b = boxes[i];
    const cx = b.x + b.width / 2;
    const d = Math.abs(x - cx);
    if (d < bestDist) {
      bestDist = d;
      // Past the middle of the box the caret goes after the character.
      const after = rtl ? x < cx : x > cx;
      best = after ? i + 1 : i;
    }
  }
  return new TextPos(r, Math.max(0, Math.min(boxes.length, best)));
}

/** The character under a point, or undefined between lines. */
export function charAt(runs: TextRun[], x: number, y: number, slop: number): TextPos | undefined {
  for (let r = 0; r < runs.length; r++) {
    const boxes = charBoxes(runs[r]);
    for (let i = 0; i < boxes.length; i++) {
      const b = boxes[i];
      if (x >= b.x - slop && x <= b.x + b.width + slop && y >= b.y - slop && y <= b.y + b.height + slop) {
        return new TextPos(r, i);
      }
    }
  }
  return undefined;
}

function isWordChar(ch: string): boolean {
  return !/[\s.,;:!?()\[\]{}"'،؛؟«»“”‘’]/.test(ch);
}

/** The word around a character, as a selection (long press, DOC-03). */
export function wordAt(runs: TextRun[], pos: TextPos): TextSelection | undefined {
  const text = runs[pos.run]?.text ?? '';
  if (pos.index < 0 || pos.index >= text.length || !isWordChar(text.charAt(pos.index))) {
    return undefined;
  }
  let a = pos.index;
  let b = pos.index + 1;
  while (a > 0 && isWordChar(text.charAt(a - 1))) {
    a--;
  }
  while (b < text.length && isWordChar(text.charAt(b))) {
    b++;
  }
  return select(runs, new TextPos(pos.run, a), new TextPos(pos.run, b));
}

function before(a: TextPos, b: TextPos): boolean {
  return a.run < b.run || (a.run === b.run && a.index <= b.index);
}

/** Merges a line's character boxes into one rectangle. */
function lineRect(boxes: DocRect[], from: number, to: number): DocRect | undefined {
  if (to <= from) {
    return undefined;
  }
  let x0 = Number.MAX_VALUE;
  let y0 = Number.MAX_VALUE;
  let x1 = -Number.MAX_VALUE;
  let y1 = -Number.MAX_VALUE;
  for (let i = from; i < to && i < boxes.length; i++) {
    const b = boxes[i];
    x0 = Math.min(x0, b.x);
    y0 = Math.min(y0, b.y);
    x1 = Math.max(x1, b.x + b.width);
    y1 = Math.max(y1, b.y + b.height);
  }
  if (x1 < x0) {
    return undefined;
  }
  return { x: x0, y: y0, width: x1 - x0, height: y1 - y0 };
}

/** Joins two lines: a hyphen at a line end is kept, other lines get a space. */
function joinLines(a: string, b: string): string {
  if (a.length === 0) {
    return b;
  }
  if (a.endsWith('-') || a.endsWith(' ') || b.startsWith(' ')) {
    return a + b;
  }
  return `${a} ${b}`;
}

/** Text for the clipboard and the quote: ligatures expanded and presentation forms folded (NFKC). */
export function cleanQuote(text: string): string {
  return text.normalize('NFKC').replace(/\s+/g, ' ').trim();
}

/** Everything from one caret to the other, in reading order. */
export function select(runs: TextRun[], a: TextPos, b: TextPos): TextSelection {
  const start = before(a, b) ? a : b;
  const end = before(a, b) ? b : a;
  let quote = '';
  const rects: DocRect[] = [];
  for (let r = start.run; r <= end.run && r < runs.length; r++) {
    const run = runs[r];
    const from = r === start.run ? start.index : 0;
    const to = r === end.run ? end.index : run.text.length;
    if (to <= from) {
      continue;
    }
    quote = joinLines(quote, run.text.substring(from, to));
    const rect = lineRect(charBoxes(run), from, to);
    if (rect !== undefined) {
      rects.push(rect);
    }
  }
  return new TextSelection(start, end, cleanQuote(quote), rects);
}

/** The page's text as one string, for a page without per-character positions. */
export function pageString(runs: TextRun[]): string {
  let out = '';
  for (const run of runs) {
    out = joinLines(out, run.text);
  }
  return out;
}

/**
 * DOC-04 search fallback for a page whose text came from PDF Kit: case- and accent-insensitive
 * matches with the rectangles of the matched characters, and a snippet with the match between
 * U+0002 and U+0003.
 */
export function findInRuns(runs: TextRun[], query: string, limit: number): TextSelection[] {
  const needle = foldForSearch(query);
  const out: TextSelection[] = [];
  if (needle.length === 0) {
    return out;
  }
  for (let r = 0; r < runs.length && out.length < limit; r++) {
    const hay = foldForSearch(runs[r].text);
    let at = hay.indexOf(needle);
    while (at >= 0 && out.length < limit) {
      out.push(select(runs, new TextPos(r, at), new TextPos(r, at + needle.length)));
      at = hay.indexOf(needle, at + needle.length);
    }
  }
  return out;
}

/**
 * Lowercase, without accents or Arabic diacritics (tashkeel), length-preserving so offsets match
 * the original text.
 */
export function foldForSearch(text: string): string {
  let out = '';
  for (let i = 0; i < text.length; i++) {
    const ch = text.charAt(i);
    const base = ch.normalize('NFD').charAt(0);
    const folded = /[ً-ٰٟ]/.test(ch) ? 'ـ' : base.toLowerCase();
    out += folded.length === 1 ? folded : ch;
  }
  return out;
}

/** "...before \u0002hit\u0003 after..." around a match in a run. */
export function snippetFor(run: TextRun, sel: TextSelection, context: number): string {
  const text = run.text;
  const a = sel.start.index;
  const b = sel.end.index;
  const from = Math.max(0, a - context);
  const to = Math.min(text.length, b + context);
  const lead = from > 0 ? '…' : '';
  const tail = to < text.length ? '…' : '';
  return `${lead}${text.substring(from, a)}\u0002${text.substring(a, b)}\u0003${text.substring(b, to)}${tail}`;
}
