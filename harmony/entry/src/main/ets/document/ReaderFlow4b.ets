// SPDX-License-Identifier: GPL-3.0-or-later

import { DocRect } from 'libinkstead_ohos.so';

// The rules behind flow 4's excerpt loop, excerpt collection and flashcards from a selection, as
// the Android app has them (ReaderFlow4b.kt). No UI here, so hypium tests them.

/** A point on a PDF page, in points. */
export interface LoopPoint {
  x: number;
  y: number;
}

/** Points closer than this (in points) to the last one are not kept. */
export const LOOP_STEP = 1.5;

/** Adds [p] to the excerpt pen's loop unless it is too close to the last point. */
export function addLoopPoint(points: LoopPoint[], p: LoopPoint): LoopPoint[] {
  if (points.length === 0) {
    return [p];
  }
  const last = points[points.length - 1];
  if (Math.abs(last.x - p.x) + Math.abs(last.y - p.y) < LOOP_STEP) {
    return points;
  }
  return points.concat([p]);
}

/**
 * The area the loop catches (Margin A3): the box around its points, as the core cuts excerpts as
 * rectangles; undefined for a loop too small to clip.
 */
export function loopArea(points: LoopPoint[], minSize: number = 4): DocRect | undefined {
  if (points.length < 3) {
    return undefined;
  }
  let x0 = Number.MAX_VALUE;
  let y0 = Number.MAX_VALUE;
  let x1 = -Number.MAX_VALUE;
  let y1 = -Number.MAX_VALUE;
  for (const p of points) {
    x0 = Math.min(x0, p.x);
    y0 = Math.min(y0, p.y);
    x1 = Math.max(x1, p.x);
    y1 = Math.max(y1, p.y);
  }
  if (x1 - x0 <= minSize || y1 - y0 <= minSize) {
    return undefined;
  }
  const r: DocRect = { x: x0, y: y0, width: x1 - x0, height: y1 - y0 };
  return r;
}

/** One excerpt in a collection note (Margin A4). */
export class ExcerptEntry {
  /** The excerpt's picture as a library path, or '' when it has none. */
  image: string;
  /** The quoted text, its lines joined by spaces. */
  quote: string;
  /** The PDF it came from, as the link names it (`Mechanics.pdf`). */
  pdf: string;
  /** The page, 1-based. */
  page: number;
  /** "Mechanics, p. 112". */
  label: string;

  constructor(image: string, quote: string, pdf: string, page: number, label: string) {
    this.image = image;
    this.quote = quote;
    this.pdf = pdf;
    this.page = page;
    this.label = label;
  }
}

const SOURCE_LINE = /^>\s*Source:\s*\[\[([^#\]|]+)#page=(\d+)(?:\|([^\]]*))?\]\]/;
const IMAGE_LINE = /^!\[\[([^\]|]+)(?:\|[^\]]*)?\]\]\s*$/;

function parentFolder(path: string): string {
  const i = path.lastIndexOf('/');
  return i < 0 ? '' : path.substring(0, i);
}

function fileNameOf(path: string): string {
  const i = path.lastIndexOf('/');
  return i < 0 ? path : path.substring(i + 1);
}

/**
 * The excerpts in a collection note, read back from what the core writes for each one: the
 * picture (`![[_excerpts/…png]]`), the text as a quote, and `> Source: [[File.pdf#page=N|…]] ^id`.
 * The reader's own lines in between belong to no excerpt.
 */
export function parseExcerptCollection(text: string, notePath: string): ExcerptEntry[] {
  const folder = parentFolder(notePath);
  const out: ExcerptEntry[] = [];
  let image = '';
  let quote: string[] = [];
  for (const raw of text.split('\n')) {
    const line = raw.trim();
    const s = SOURCE_LINE.exec(line);
    if (s !== null) {
      const pdf = s[1].trim();
      const page = Number.parseInt(s[2]);
      const dot = pdf.lastIndexOf('.');
      const stem = dot > 0 ? pdf.substring(0, dot) : pdf;
      const label = s[3] !== undefined && s[3].trim().length > 0 ? s[3].trim() : `${stem}, p. ${page}`;
      out.push(new ExcerptEntry(image, quote.join(' ').trim(), pdf, page, label));
      image = '';
      quote = [];
      continue;
    }
    const i = IMAGE_LINE.exec(line);
    if (i !== null) {
      const link = i[1].trim();
      image = folder.length === 0 || link.startsWith(`${folder}/`) ? link : `${folder}/${link}`;
      quote = [];
    } else if (line.startsWith('>')) {
      quote.push(line.substring(1).trim());
    } else if (line.length > 0) {
      image = '';
      quote = [];
    }
  }
  return out;
}

/** How many different PDFs the excerpts come from. */
export function excerptSources(entries: ExcerptEntry[]): number {
  const seen: string[] = [];
  for (const e of entries) {
    const k = e.pdf.toLowerCase();
    if (seen.indexOf(k) < 0) {
      seen.push(k);
    }
  }
  return seen.length;
}

/** True when the excerpt points into the PDF at [pdfPath], so a tap turns there. */
export function excerptIsFrom(entry: ExcerptEntry, pdfPath: string): boolean {
  return entry.pdf.toLowerCase() === fileNameOf(pdfPath).toLowerCase();
}

// Flashcards from a selection (Mark A1), as the iPad and Android write them.

export const FLASHCARD_FOLDER = 'Flashcards';

export function flashcardDeckName(documentPath: string): string {
  const name = fileNameOf(documentPath);
  const dot = name.lastIndexOf('.');
  const stem = dot > 0 ? name.substring(0, dot) : name;
  return stem.length > 0 ? stem : 'Cards';
}

/** `Flashcards/Mechanics.md` for `Physics/Mechanics.pdf`. */
export function flashcardDeckPath(documentPath: string): string {
  return `${FLASHCARD_FOLDER}/${flashcardDeckName(documentPath)}.md`;
}

/** `#flashcards/Deck-name`: spaces become dashes, other marks are dropped. */
export function flashcardTag(deck: string): string {
  let part = '';
  for (const ch of deck) {
    const c = /\s/.test(ch) ? '-' : ch;
    if (/[\p{L}\p{N}_-]/u.test(c)) {
      part += c;
    }
  }
  return part.length === 0 ? '#flashcards' : `#flashcards/${part}`;
}

/** `[[Mechanics.pdf#page=112]]` for page index 111. */
export function flashcardSource(documentPath: string, page: number): string {
  return `[[${fileNameOf(documentPath)}#page=${page + 1}]]`;
}

/** One side of a card on one line, without a `::` that would split it. */
export function cleanCardSide(text: string): string {
  return text.replace(/\r/g, ' ').replace(/\n/g, ' ').split('::').join(':').trim();
}

/** What goes at the end of the deck: the tag first for a new deck, then the card, its link and a blank line. */
export function flashcardAddition(existing: string, deck: string, front: string, back: string, source: string): string {
  let add = '';
  if (existing.length === 0) {
    add += `${flashcardTag(deck)}\n\n`;
  } else if (!existing.endsWith('\n')) {
    add += '\n';
  }
  add += `${cleanCardSide(front)}::${cleanCardSide(back)}\n${source}\n\n`;
  return add;
}

// Pulling the page edge out for the margin (flow 4, Margin A1 and A2), as on Android: the grip on
// the right edge of the page on screen widens the margin while it is dragged, in 5 % steps;
// letting go adds it to every page, and pulling it back removes it. The pages share one canvas
// here, so the grip follows the page on screen rather than sitting on each page.

export const MARGIN_MIN_FRACTION = 0.1;
export const MARGIN_MAX_FRACTION = 1;

/** The fraction while pulling: where the pull started plus the finger's travel (vp) over the page's width (vp). */
export function marginPullFraction(start: number, dragVp: number, pageWidthVp: number): number {
  if (pageWidthVp <= 0) {
    return Math.max(0, Math.min(MARGIN_MAX_FRACTION, start));
  }
  return Math.max(0, Math.min(MARGIN_MAX_FRACTION, start + dragVp / pageWidthVp));
}

/** The width the pull ends on: 5 % steps, as the margin panel's slider. */
export function marginPullSnapped(fraction: number): number {
  return Math.max(0, Math.min(MARGIN_MAX_FRACTION, Math.round(fraction * 20) / 20));
}

/** True when letting go now adds (or keeps) a margin: "Release to add" rather than "Pull further". */
export function marginPullAdds(fraction: number): boolean {
  return marginPullSnapped(fraction) >= MARGIN_MIN_FRACTION - 1e-4;
}

/** What letting go does: the fraction to add, 0 to remove the margin, -1 for nothing. */
export function marginPullOutcome(fraction: number, hadMargin: boolean): number {
  if (marginPullAdds(fraction)) {
    return Math.max(MARGIN_MIN_FRACTION, marginPullSnapped(fraction));
  }
  return hadMargin ? 0 : -1;
}

/** The label over the pull: "Margin 40 %". */
export function marginPullPercent(fraction: number): number {
  return Math.round(marginPullSnapped(fraction) * 100);
}

