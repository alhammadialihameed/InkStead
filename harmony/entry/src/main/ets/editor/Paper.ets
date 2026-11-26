// SPDX-License-Identifier: GPL-3.0-or-later

import { HandwritingHeading, InkNotebook, PagePaper, PaperOfPage, PageSummary } from 'libinkstead_ohos.so';
import { PagePaint } from './DarkPages';
import { OutlineItem } from '../canvas/CanvasApi';

// Paper options (flow 2, Templates A1), the notebook settings (paper for new pages, reading
// direction) and the headings found in the handwriting (flow 2, Pages A4). The core decides
// (paper.rs, outline/handwriting.rs); these helpers keep older native builds working and draw
// what the core says.

export const ENDLESS = 'endless-v';
/** The sizes of the Add page sheet, in its order. */
export const PAPER_SIZES: string[] = ['A4', 'Letter', 'A5', ENDLESS];
/** White first, as the core's PAPER_COLORS. */
export const PAPER_COLOR_NAMES: string[] = ['white', 'cream', 'gray', 'dark'];
const PAPER_COLOR_HEX: string[] = ['#FFFFFFFF', '#FBF6EAFF', '#EEF1F1FF', '#1E2526FF']; // ink-content: the paper colors a person picks for a page
/** Template lines on dark paper (the core's DARK_LINE_COLOR). */
export const DARK_LINE = '#46575A'; // ink-content: the paper colors a person picks for a page

export function plainPaper(template: string = 'lined'): PagePaper {
  const p: PagePaper = { template: template, size: 'A4', orientation: 'portrait', color: '' };
  return p;
}

export function copyPaper(p: PagePaper): PagePaper {
  const c: PagePaper = { template: p.template, size: p.size, orientation: p.orientation, color: p.color };
  return c;
}

export function isEndless(p: PagePaper): boolean {
  return p.size === ENDLESS;
}

/** The stored form: '#RRGGBBAA', '' for white. */
export function normalizedPaperColor(color: string): string {
  const c = color.trim();
  const at = PAPER_COLOR_NAMES.indexOf(c.toLowerCase());
  if (at >= 0) {
    return at === 0 ? '' : PAPER_COLOR_HEX[at];
  }
  let hex = c.toUpperCase();
  if (!hex.startsWith('#')) {
    hex = '#' + hex;
  }
  if (hex.length === 7) {
    hex += 'FF';
  }
  return hex.length !== 9 || hex === PAPER_COLOR_HEX[0] || !/^#[0-9A-F]{8}$/.test(hex) ? '' : hex;
}

/** 'white', 'cream', 'gray' or 'dark'; '' for another color. */
export function paperColorName(color: string): string {
  const hex = normalizedPaperColor(color);
  const at = PAPER_COLOR_HEX.indexOf(hex.length === 0 ? PAPER_COLOR_HEX[0] : hex);
  return at >= 0 ? PAPER_COLOR_NAMES[at] : '';
}

export function paperColorHex(name: string): string {
  const at = PAPER_COLOR_NAMES.indexOf(name);
  return at >= 0 ? PAPER_COLOR_HEX[at] : PAPER_COLOR_HEX[0];
}

/** '#RRGGBBAA' as ArkUI's '#AARRGGBB'. */
export function arkColor(color: string): string {
  const hex = normalizedPaperColor(color);
  if (hex.length !== 9) {
    return '#FFFFFFFF'; // ink-content: the paper colors a person picks for a page
  }
  return '#' + hex.substring(7, 9) + hex.substring(1, 7);
}

/** Relative luminance under 0.25, as the core decides. */
export function isDarkPaper(color: string): boolean {
  const hex = normalizedPaperColor(color);
  if (hex.length !== 9) {
    return false;
  }
  const channel = (i: number): number => {
    const v = parseInt(hex.substring(i, i + 2), 16) / 255;
    return v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
  };
  return 0.2126 * channel(1) + 0.7152 * channel(3) + 0.0722 * channel(5) < 0.25;
}

/** Whether an ArkUI color ('#RRGGBB' or '#AARRGGBB') is a dark page. */
export function isDarkPage(color: string): boolean {
  const hex = color.replace('#', '');
  const rgb = hex.length === 8 ? hex.substring(2) : hex;
  const r = parseInt(rgb.substring(0, 2), 16);
  const g = parseInt(rgb.substring(2, 4), 16);
  const b = parseInt(rgb.substring(4, 6), 16);
  return 0.2126 * r + 0.7152 * g + 0.0722 * b < 128;
}

/**
 * The page paint on a page of `color` ('' for white): light paper colors show on light pages, dark
 * paper is dark with light lines in every theme.
 */
export function paintOnPaper(paint: PagePaint, color: string): PagePaint {
  if (color.length === 0) {
    return paint;
  }
  if (isDarkPaper(color)) {
    return new PagePaint(arkColor(color), DARK_LINE, paint.edge, paint.tinted);
  }
  return isDarkPage(paint.page) ? paint : new PagePaint(arkColor(color), paint.templateLine, paint.edge, paint.tinted);
}

/** Width and height in pt of a new page of this paper (an endless page starts as A4). */
export function paperSize(p: PagePaper): number[] {
  let w = 595.28;
  let h = 841.89;
  if (p.size === 'Letter') {
    w = 612;
    h = 792;
  } else if (p.size === 'A5') {
    w = 419.53;
    h = 595.28;
  }
  return p.size !== ENDLESS && p.orientation === 'landscape' ? [h, w] : [w, h];
}

/** Whether the notebook (the core or the stub) answers the paper calls. */
export function hasPaperCalls(book: InkNotebook | undefined): boolean {
  return book !== undefined && typeof book.pagePapers === 'function' && typeof book.addPageWith === 'function';
}

export function readPapers(book: InkNotebook | undefined): Map<string, PagePaper> {
  const map: Map<string, PagePaper> = new Map();
  if (book === undefined || !hasPaperCalls(book)) {
    return map;
  }
  book.pagePapers().forEach((p: PaperOfPage) => map.set(p.pageId, p.paper));
  return map;
}

export function readDirection(book: InkNotebook | undefined): string {
  return book !== undefined && typeof book.direction === 'function' ? book.direction() : 'ltr';
}

export function readHeadings(book: InkNotebook | undefined): HandwritingHeading[] {
  return book !== undefined && typeof book.handwritingHeadings === 'function' ? book.handwritingHeadings() : [];
}

/**
 * The headings that group the pages: the outline's top-level ones, or, without them, the largest
 * headings found in the handwriting (flow 2, Pages A4).
 */
export function withHandwriting(outline: OutlineItem[], found: HandwritingHeading[]): OutlineItem[] {
  if (outline.some((o: OutlineItem) => o.parent.length === 0 && !o.pageDeleted)) {
    return outline;
  }
  return found.filter((h: HandwritingHeading) => h.level === 0).map((h: HandwritingHeading) => asOutline(h));
}

/** A found heading as an outline item, to open it like one. */
export function asOutline(h: HandwritingHeading): OutlineItem {
  const o: OutlineItem = {
    id: `hw-${h.pageId}-${Math.round(h.y)}`,
    title: h.title,
    pageId: h.pageId,
    y: h.y,
    parent: '',
    order: '',
    pageDeleted: false
  };
  return o;
}
