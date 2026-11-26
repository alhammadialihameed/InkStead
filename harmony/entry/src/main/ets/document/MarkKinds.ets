// SPDX-License-Identifier: GPL-3.0-or-later

import { DocRect, Highlight, ReadingPage } from 'libinkstead_ohos.so';

/*
 * Flow 4 parts the core added in PR #137, the logic the reader screens share. Pure, unit tested.
 *
 * Underline and Strikethrough (Mark A1 and A2): a highlight is a marker over the words, an
 * underline or a strikethrough a line in its own color; a mark switches between them.
 *
 * Insert page after (Main, Nav A2): the page strip and the page grid list the pages in reading
 * order, an inserted page right after the PDF page it follows, labelled "112 +1".
 */

export const MARK_HIGHLIGHT = 'highlight';
export const MARK_UNDERLINE = 'underline';
export const MARK_STRIKETHROUGH = 'strikethrough';

/** The line colors of the board: an underline in the blue highlighter's ink, a strikethrough in red. */
export const UNDERLINE_HEX = '#3B7DD8FF'; // ink-content: the underline, strike-through and highlight colors written into the PDF
export const STRIKETHROUGH_HEX = '#C2412DFF'; // ink-content: the underline, strike-through and highlight colors written into the PDF

export function markColorOf(kind: string): string {
  return kind === MARK_STRIKETHROUGH ? STRIKETHROUGH_HEX : UNDERLINE_HEX;
}

/** The kind of [h], a highlight when the core gives none. */
export function markKindOf(h: Highlight): string {
  const own = h.kind;
  return own !== undefined && own !== null && own.length > 0 ? own : MARK_HIGHLIGHT;
}

/** The kinds a mark can be switched between in its menu (Mark A2), in the board's order. */
export const SWITCHABLE_KINDS: string[] = [MARK_HIGHLIGHT, MARK_UNDERLINE, MARK_STRIKETHROUGH];

/** The yellow marker a line becomes when it turns into a highlight. */
export const DEFAULT_HIGHLIGHT_HEX = '#FFE14DFF'; // ink-content: the underline, strike-through and highlight colors written into the PDF

/**
 * The color a mark takes when it becomes [kind] (Mark A2): a line keeps its own red or blue, a
 * highlight the yellow marker unless it was one already.
 */
export function markColorFor(kind: string, current: string): string {
  if (kind === MARK_UNDERLINE || kind === MARK_STRIKETHROUGH) {
    return markColorOf(kind);
  }
  return current === UNDERLINE_HEX || current === STRIKETHROUGH_HEX ? DEFAULT_HIGHLIGHT_HEX : current;
}

/** Drawn as a line under or through the words instead of a marker. */
export function isLineMark(kind: string): boolean {
  return kind === MARK_UNDERLINE || kind === MARK_STRIKETHROUGH;
}

/**
 * The line drawn for a mark on one line of text, in page points: under the words a little above
 * the bottom of the line, or through its middle.
 */
export function markLine(r: DocRect, kind: string): DocRect {
  if (kind === MARK_STRIKETHROUGH) {
    const t = Math.max(1, r.height * 0.08);
    const line: DocRect = { x: r.x, y: r.y + r.height / 2 - t / 2, width: r.width, height: t };
    return line;
  }
  const t = Math.max(1.2, r.height * 0.1);
  const line: DocRect = { x: r.x, y: r.y + r.height - r.height * 0.08 - t / 2, width: r.width, height: t };
  return line;
}

/** The paper of an inserted page: lined, as on the board. */
export const INSERTED_PAPER = 'lined';

/** A page of the strip: a PDF page (from 0), or an inserted page after one, its place after it 1, 2 … */
export class ReaderPageEntry {
  pdfPage: number = -1;
  inserted: string = '';
  after: number = -1;
  nth: number = 0;

  /** "112" or "112 +1" (pages counted from 1). */
  label(): string {
    return this.inserted.length === 0 ? `${this.pdfPage + 1}` : `${this.after + 1} +${this.nth}`;
  }

  key(): string {
    return this.inserted.length > 0 ? this.inserted : `${this.pdfPage}`;
  }
}

export function readerPageEntries(order: ReadingPage[], pageCount: number): ReaderPageEntry[] {
  const out: ReaderPageEntry[] = [];
  if (order.length === 0) {
    for (let p = 0; p < pageCount; p++) {
      const e = new ReaderPageEntry();
      e.pdfPage = p;
      out.push(e);
    }
    return out;
  }
  let last = 0;
  let nth = 0;
  for (const p of order) {
    const e = new ReaderPageEntry();
    if (p.pdfPage !== null && p.pdfPage !== undefined) {
      last = Number(p.pdfPage);
      nth = 0;
      e.pdfPage = last;
      out.push(e);
    } else if (p.inkPage !== null && p.inkPage !== undefined) {
      nth++;
      e.inserted = p.inkPage;
      e.after = last;
      e.nth = nth;
      out.push(e);
    }
  }
  return out;
}

/** The PDF page an inserted page follows; -1 when it is not in [order]. */
export function insertedAfter(order: ReadingPage[], inkPage: string): number {
  const e = readerPageEntries(order, 0).find((x: ReaderPageEntry) => x.inserted === inkPage);
  return e === undefined ? -1 : e.after;
}

/** "112 +1" for an inserted page; '' when it is not in [order]. */
export function insertedLabel(order: ReadingPage[], inkPage: string): string {
  const e = readerPageEntries(order, 0).find((x: ReaderPageEntry) => x.inserted === inkPage);
  return e === undefined ? '' : e.label();
}
