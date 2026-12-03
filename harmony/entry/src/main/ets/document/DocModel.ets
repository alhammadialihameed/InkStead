// SPDX-License-Identifier: GPL-3.0-or-later

import {
  DocHit,
  DocKind,
  DocRect,
  DocSize,
  FieldKind,
  FormField,
  Highlight,
  InkDocument,
  LibraryItem,
  OutlineEntry,
  TextRun
} from 'libinkstead_ohos.so';

// Pure helpers for the PDF and EPUB readers: kinds from paths, record normalization, colors,
// page layout and the annotation siblings of a document. Nothing here touches ArkUI or a kit,
// so the tests run it directly.

/**
 * Page numbers the core uses in calls and records. The app counts from 0 everywhere and converts
 * here, so a core that counts from 1 needs only this constant changed.
 */
export const CORE_PAGE_BASE: number = 0;

export function toCorePage(page: number): number {
  return page + CORE_PAGE_BASE;
}

export function fromCorePage(page: number | null | undefined): number {
  if (page === undefined || page === null) {
    return -1;
  }
  return Number(page) - CORE_PAGE_BASE;
}

export const PDF_SUFFIX: string = '.pdf';
export const EPUB_SUFFIX: string = '.epub';
/** Suffixes the document picker offers on top of the M2 ones. */
export const DOC_IMPORT_SUFFIXES: string[] = ['.pdf', '.epub'];

/** 'pdf', 'epub' or '' from a path or file name. */
export function docKindOfPath(path: string): string {
  const lower = path.toLowerCase();
  if (lower.endsWith(PDF_SUFFIX)) {
    return 'pdf';
  }
  if (lower.endsWith(EPUB_SUFFIX)) {
    return 'epub';
  }
  return '';
}

export function isDocPath(path: string): boolean {
  return docKindOfPath(path).length > 0;
}

/** The core's DocKind, whatever case the napi enum uses. */
export function normDocKind(kind: DocKind | string): string {
  const k = `${kind}`.toLowerCase();
  return k === 'epub' ? 'epub' : 'pdf';
}

/** Name without the folder. */
export function fileNameOf(path: string): string {
  const i = path.lastIndexOf('/');
  return i < 0 ? path : path.substring(i + 1);
}

/** Folder of a library path, '' for the root. */
export function parentOf(path: string): string {
  const i = path.lastIndexOf('/');
  return i < 0 ? '' : path.substring(0, i);
}

/** "Chapter3.pdf" becomes "Chapter3". */
export function stemOf(path: string): string {
  const name = fileNameOf(path);
  const dot = name.lastIndexOf('.');
  return dot > 0 ? name.substring(0, dot) : name;
}

/** The library path of a child of `parent`. */
export function joinPath(parent: string, name: string): string {
  return parent.length === 0 ? name : `${parent}/${name}`;
}

/** DOC-10: excerpts go to "Excerpts - Chapter3.md" next to the PDF. */
export function excerptNoteTitle(docPath: string): string {
  return `Excerpts - ${stemOf(docPath)}`;
}

/** DOC-06: "File (annotated).pdf" next to the original. */
export function exportName(docPath: string, flatten: boolean): string {
  return flatten ? `${stemOf(docPath)} (annotated).pdf` : `${stemOf(docPath)} (annotations).pdf`;
}

/**
 * True for the files that belong to a PDF or EPUB and show as part of it (`File.pdf.md`,
 * `File.pdf.ink/`, `Book.epub.md`), when the document itself is in the same listing. The core's
 * manifest already hides them; this keeps the list right with an older core.
 */
export function isDocSibling(path: string, siblings: Set<string>): boolean {
  const lower = path.toLowerCase();
  for (const suffix of ['.md', '.ink']) {
    if (!lower.endsWith(suffix)) {
      continue;
    }
    const base = path.substring(0, path.length - suffix.length);
    if (isDocPath(base) && siblings.has(base)) {
      return suffix === '.ink' ? docKindOfPath(base) === 'pdf' : true;
    }
  }
  return false;
}

/** The list without the annotation files of documents that are in it. */
export function withoutDocSiblings(items: LibraryItem[]): LibraryItem[] {
  const paths = new Set<string>();
  items.forEach((i: LibraryItem) => paths.add(i.path));
  return items.filter((i: LibraryItem) => !isDocSibling(i.path, paths));
}

// Records

export function normRect(r: DocRect): DocRect {
  return { x: Number(r.x), y: Number(r.y), width: Number(r.width), height: Number(r.height) };
}

export function normRects(list: DocRect[] | null | undefined): DocRect[] {
  if (list === undefined || list === null) {
    return [];
  }
  return list.map((r: DocRect) => normRect(r));
}

export function normSize(s: DocSize): DocSize {
  const w = Number(s.width);
  const h = Number(s.height);
  return { width: w > 0 ? w : 595.28, height: h > 0 ? h : 841.89 };
}

function optText(s: string | null | undefined): string | null {
  return s === undefined || s === null || s.length === 0 ? null : s;
}

/** App form: page counted from 0 (-1 for none), empty strings for missing optional text. */
export function normOutline(e: OutlineEntry): OutlineEntry {
  const page = fromCorePage(e.page);
  return {
    title: e.title,
    level: Math.max(0, Number(e.level)),
    page: page >= 0 ? page : null,
    href: optText(e.href)
  };
}

export function normHighlight(h: Highlight): Highlight {
  const page = fromCorePage(h.page);
  return {
    id: h.id,
    page: page >= 0 ? page : null,
    rects: normRects(h.rects),
    cfi: optText(h.cfi),
    quote: h.quote,
    color: h.color,
    note: h.note,
    createdMs: Number(h.createdMs),
    kind: optText(h.kind)
  };
}

/**
 * The color and note to write for a highlight edited in the popup. The core's updateHighlight
 * writes both; the popup started from the app's copy, so a field the user did not change there
 * is taken from the document as it is now ([current]). Otherwise a note changed on another
 * device in the meantime would silently be put back. Returns [color, note].
 */
export function resolveHighlightEdit(shown: Highlight, current: Highlight | undefined, color: string,
  note: string): string[] {
  const base: Highlight = current ?? shown;
  return [color !== shown.color ? color : base.color, note !== shown.note ? note : base.note];
}

/**
 * Writes an edit from the comment editor. A changed note is written only while the stored note is still the one the
 * editor started from, checked in the same step (CMT-8); a color alone never sends a note. True when saved, false when
 * the note changed since: then nothing changes. Throws what the core throws.
 */
export function saveHighlightEdit(doc: InkDocument, shown: Highlight, color: string, note: string): boolean {
  const current = doc.highlights().find((x: Highlight) => x.id === shown.id);
  const resolved = resolveHighlightEdit(shown, current, color, note);
  if (note !== shown.note) {
    return doc.updateHighlightIf(shown.id, resolved[0], note, shown.note);
  }
  if (color !== shown.color) {
    doc.updateHighlightColor(shown.id, color);
  }
  return true;
}

/** Whether the comment editor has something to save. Plain logic. */
export function commentChanged(shown: Highlight | undefined, color: string, note: string): boolean {
  return shown !== undefined && (shown.note !== note || shown.color !== color);
}

/** Typed comment text, and the stored note it was typed from. */
export class KeptComment {
  text: string = '';
  basedOn: string = '';
}

/**
 * Typed comment text that couldn't be saved when its editor closed (CMT-7), by document and highlight, in memory
 * until that comment is opened again. It's lost if the app ends.
 */
export class PendingComments {
  private static texts: Map<string, KeptComment> = new Map<string, KeptComment>();

  /** `basedOn`: the stored note the text was typed from. */
  static keep(docPath: string, id: string, text: string, basedOn: string): void {
    const kept = new KeptComment();
    kept.text = text;
    kept.basedOn = basedOn;
    PendingComments.texts.set(`${docPath}\n${id}`, kept);
  }

  /** The kept text, once; undefined when there is none. */
  static take(docPath: string, id: string): KeptComment | undefined {
    const key = `${docPath}\n${id}`;
    const kept = PendingComments.texts.get(key);
    PendingComments.texts.delete(key);
    return kept;
  }
}

/**
 * The newer stored note when typed text was based on another one (CMT-8): then the editor asks before anything is
 * written. Undefined when there's no conflict. Plain logic.
 */
export function commentConflict(basedOn: string, stored: string): string | undefined {
  return basedOn === stored ? undefined : stored;
}

/** `h` with another note: the one an editor's text was typed from. */
export function withNote(h: Highlight, note: string): Highlight {
  return {
    id: h.id,
    page: h.page,
    rects: h.rects,
    cfi: h.cfi,
    quote: h.quote,
    color: h.color,
    note: note,
    createdMs: h.createdMs,
    kind: h.kind
  };
}

/** The highlight as [doc] has it now, for opening the popup; [h] when it cannot be read. */
export function freshHighlight(doc: InkDocument, h: Highlight): Highlight {
  try {
    const found = doc.highlights().find((x: Highlight) => x.id === h.id);
    return found !== undefined ? normHighlight(found) : h;
  } catch (e) {
    return h;
  }
}

export function normRun(r: TextRun): TextRun {
  return { text: r.text, rects: normRects(r.rects) };
}

export function normHit(h: DocHit): DocHit {
  const page = fromCorePage(h.page);
  return { page: page >= 0 ? page : null, href: optText(h.href), rects: normRects(h.rects), snippet: h.snippet };
}

export function normFieldKind(kind: FieldKind | string): FieldKind {
  const k = `${kind}`.toLowerCase();
  if (k === 'checkbox' || k === 'radio') {
    return k as FieldKind;
  }
  return 'text';
}

export function normField(f: FormField): FormField {
  return {
    id: f.id,
    name: f.name,
    kind: normFieldKind(f.kind),
    page: Math.max(0, fromCorePage(f.page)),
    rect: normRect(f.rect),
    value: f.value,
    options: f.options === undefined || f.options === null ? [] : f.options.slice(),
    readOnly: f.readOnly === true
  };
}

/** Page of a highlight, -1 for EPUB highlights. */
export function highlightPage(h: Highlight): number {
  return h.page === undefined || h.page === null ? -1 : Number(h.page);
}

/** DOC-07 order: by page, then top to bottom, then left to right (right to left for RTL). */
export function sortHighlights(list: Highlight[], rtl: boolean): Highlight[] {
  return list.slice().sort((a: Highlight, b: Highlight) => {
    const pa = highlightPage(a);
    const pb = highlightPage(b);
    if (pa !== pb) {
      return pa - pb;
    }
    const ra = a.rects.length > 0 ? a.rects[0] : undefined;
    const rb = b.rects.length > 0 ? b.rects[0] : undefined;
    if (ra === undefined || rb === undefined) {
      return a.createdMs - b.createdMs;
    }
    if (Math.abs(ra.y - rb.y) > 0.5) {
      return ra.y - rb.y;
    }
    return rtl ? rb.x - ra.x : ra.x - rb.x;
  });
}

// Colors

/** DOC-03 highlight colors as "#RRGGBBAA" (the core's order), yellow first. */
export const HIGHLIGHT_COLORS: string[] = ['#FFE14DFF', '#9BE67AFF', '#8CCBFFFF', '#FF9CCBFF', '#FFB347FF']; // ink-content: the highlighter colors a person picks, written into the PDF

/** Canvas color for a highlight: its RGB at a fixed strength, so text shows through. */
export function highlightFill(color: string, strength: number): string {
  const h = color.startsWith('#') ? color.substring(1) : color;
  if (h.length < 6) {
    return `rgba(255,225,77,${strength})`;
  }
  const r = parseInt(h.substring(0, 2), 16);
  const g = parseInt(h.substring(2, 4), 16);
  const b = parseInt(h.substring(4, 6), 16);
  return `rgba(${r},${g},${b},${strength})`;
}

/** ArkUI color ("#AARRGGBB" or "#RRGGBB") from a core color. */
export function arkColor(color: string): string {
  const h = color.startsWith('#') ? color.substring(1) : color;
  if (h.length >= 8) {
    return `#${h.substring(6, 8)}${h.substring(0, 6)}`;
  }
  return `#${h.substring(0, 6)}`;
}

/** Index of the palette color with the same RGB, or -1. */
export function paletteIndex(color: string): number {
  const rgb = color.substring(0, 7).toUpperCase();
  return HIGHLIGHT_COLORS.findIndex((c: string) => c.substring(0, 7) === rgb);
}

// Layout

/** Space between pages in the continuous view, in vp. */
export const PAGE_GAP_VP: number = 12;
/** DOC-05: default margin is 40% of the page width, between 10% and 100%, capped at 2,000 pt. */
export const MARGIN_DEFAULT_FRACTION: number = 0.4;
export const MARGIN_MAX_PT: number = 2000;

export function marginFor(pageWidth: number, fraction: number): number {
  const f = Math.max(0.1, Math.min(1, fraction));
  return Math.min(MARGIN_MAX_PT, Math.round(pageWidth * f));
}

/** Width in points that the view fits: the widest page plus its margin. */
export function layoutWidth(sizes: DocSize[], margins: number[]): number {
  let widest = 0;
  for (let i = 0; i < sizes.length; i++) {
    const m = i < margins.length ? margins[i] : 0;
    widest = Math.max(widest, sizes[i].width + Math.max(0, m));
  }
  return widest > 0 ? widest : 595.28;
}

/** vp per point so that `widthPt` fills `viewWidthVp` at `zoom`. */
export function pointScale(viewWidthVp: number, widthPt: number, zoom: number): number {
  if (viewWidthVp <= 0 || widthPt <= 0) {
    return 1;
  }
  return viewWidthVp * zoom / widthPt;
}

/** Zoom limits of DOC-01: 25% to 800%, relative to fitting the width. */
export const MIN_ZOOM: number = 0.25;
export const MAX_ZOOM: number = 8;

export function clampZoom(zoom: number): number {
  if (!Number.isFinite(zoom)) {
    return 1;
  }
  return Math.max(MIN_ZOOM, Math.min(MAX_ZOOM, zoom));
}

/**
 * Pixels per point for a page bitmap at this view scale, capped so the long side stays within
 * `maxPx` (DOC-14 keeps memory bounded; zoomed views get tiles for the visible part instead).
 */
export function renderScale(vpPerPt: number, density: number, size: DocSize, maxPx: number): number {
  const wanted = vpPerPt * Math.max(1, density);
  const long = Math.max(size.width, size.height);
  const cap = long > 0 ? maxPx / long : wanted;
  return Math.max(0.1, Math.min(wanted, cap));
}

/** Rectangle normalized to a positive width and height. */
export function rectFromPoints(x0: number, y0: number, x1: number, y1: number): DocRect {
  return { x: Math.min(x0, x1), y: Math.min(y0, y1), width: Math.abs(x1 - x0), height: Math.abs(y1 - y0) };
}

export function rectHit(r: DocRect, x: number, y: number, slop: number): boolean {
  return x >= r.x - slop && x <= r.x + r.width + slop && y >= r.y - slop && y <= r.y + r.height + slop;
}

/** The rectangle limited to the page (excerpts never leave a page, DOC-10). */
export function clipToPage(r: DocRect, size: DocSize): DocRect {
  const x0 = Math.max(0, r.x);
  const y0 = Math.max(0, r.y);
  const x1 = Math.min(size.width, r.x + r.width);
  const y1 = Math.min(size.height, r.y + r.height);
  return { x: x0, y: y0, width: Math.max(0, x1 - x0), height: Math.max(0, y1 - y0) };
}

/** DOC-10: 300 dpi, at most 2,400 pixels on the long side. */
export function excerptScale(r: DocRect): number {
  const dpiScale = 300 / 72;
  const long = Math.max(r.width, r.height);
  if (long <= 0) {
    return dpiScale;
  }
  return Math.min(dpiScale, 2400 / long);
}

/** Index of the page at a vertical offset (vp) in the continuous view, given each page's height. */
export function pageAtOffset(offsetVp: number, heightsVp: number[], gapVp: number): number {
  let y = 0;
  for (let i = 0; i < heightsVp.length; i++) {
    y += heightsVp[i] + gapVp;
    if (offsetVp < y) {
      return i;
    }
  }
  return Math.max(0, heightsVp.length - 1);
}

/** "1-12" style page input: a number in range, counted from 1, to a 0-based index or -1. */
export function parsePageInput(input: string, pageCount: number): number {
  const n = parseInt(input.trim(), 10);
  if (Number.isNaN(n) || n < 1 || n > pageCount) {
    return -1;
  }
  return n - 1;
}

/** Outline entries limited to the expanded branches, for the Contents tree. */
export function visibleOutline(entries: OutlineEntry[], collapsed: Set<number>): number[] {
  const out: number[] = [];
  let hideBelow = -1;
  for (let i = 0; i < entries.length; i++) {
    const level = Number(entries[i].level);
    if (hideBelow >= 0 && level > hideBelow) {
      continue;
    }
    hideBelow = -1;
    out.push(i);
    if (collapsed.has(i)) {
      hideBelow = level;
    }
  }
  return out;
}

/** True when the entry has children (the next entry is one level deeper). */
export function hasChildren(entries: OutlineEntry[], i: number): boolean {
  return i + 1 < entries.length && Number(entries[i + 1].level) > Number(entries[i].level);
}

/** The outline entry for a page: the last entry that starts at or before it. */
export function currentOutlineIndex(entries: OutlineEntry[], page: number): number {
  let best = -1;
  for (let i = 0; i < entries.length; i++) {
    const p = entries[i].page;
    if (p !== undefined && p !== null && Number(p) <= page) {
      best = i;
    }
  }
  return best;
}

// Web page to PDF (DOC-12)

/** Adds https:// to a bare address and rejects anything that is not a web address. */
export function normalizeWebUrl(input: string): string {
  const text = input.trim();
  if (text.length === 0 || /\s/.test(text)) {
    return '';
  }
  if (/^https?:\/\//i.test(text)) {
    return text;
  }
  if (/^[a-z][a-z0-9+.-]*:/i.test(text) && !/^[a-z0-9.-]+:\d/i.test(text)) {
    return '';
  }
  return text.indexOf('.') > 0 ? `https://${text}` : '';
}

/**
 * File name for a page printed to PDF by the web view (the full-page route): the page title, or
 * the host when there is none, without characters file systems refuse, ending in .pdf.
 */
export function webPdfFileName(title: string, url: string): string {
  let name = title.replace(/\s+/g, ' ').trim();
  if (name.length === 0) {
    name = url.replace(/^[a-z][a-z0-9+.-]*:\/\//i, '').split(/[\/?#]/)[0];
  }
  name = name.replace(/[\/\\:*?"<>|\u0000-\u001f]/g, '-').replace(/^[.\s]+/, '').substring(0, 120).trim();
  if (name.length === 0) {
    name = 'Web page';
  }
  return name.toLowerCase().endsWith('.pdf') ? name : `${name}.pdf`;
}

/** The `saved` value of a web page's front matter: UTC to the second, like 2026-10-27T10:00:00Z. */
export function webSavedStamp(ms: number): string {
  return new Date(ms).toISOString().replace(/\.\d+Z$/, 'Z');
}

/**
 * Why a web import stopped: the page did not load ('load'), it had nothing to save ('empty'),
 * or the PDF could not be written ('save').
 */
export type WebImportFailure = 'load' | 'empty' | 'save';

/** The failure a core error stands for: the core refuses a page without readable text. */
export function webImportFailureOf(message: string): WebImportFailure {
  return /no readable text/i.test(message) ? 'empty' : 'save';
}

/** runJavaScript hands results over JSON encoded; a plain string is kept as it is. */
export function decodeScriptResult(result: string | undefined | null): string {
  if (result === undefined || result === null) {
    return '';
  }
  try {
    const v: Object | null = JSON.parse(result) as Object | null;
    if (v === null) {
      return '';
    }
    return typeof v === 'string' ? v as string : `${v}`;
  } catch (e) {
    return result;
  }
}

// Reading position (DOC-01)

/**
 * The page a PDF opens at (0-based, app numbering): a requested page (a #page link or a jump)
 * when it is in the document, else another device's newer position (handoff), else the core's
 * reading page from File.pdf.md, else the first page. -1 means "none" for each input.
 */
export function pdfStartPage(requested: number, handoff: number, reading: number, pageCount: number): number {
  const inRange = (p: number): boolean => p >= 0 && p < pageCount;
  if (inRange(requested)) {
    return requested;
  }
  if (inRange(handoff)) {
    return handoff;
  }
  if (inRange(reading)) {
    return reading;
  }
  return 0;
}

/** The core's reading page in app numbering, -1 when there is none or the core lacks the call. */
export function readingPageOf(doc: InkDocument): number {
  if (typeof doc.readingPage !== 'function') {
    return -1;
  }
  return fromCorePage(doc.readingPage());
}

/** Records the page being read; a no-op on a core without the call. */
export function recordReadingPage(doc: InkDocument, page: number): void {
  if (page >= 0 && typeof doc.setReadingPage === 'function') {
    doc.setReadingPage(toCorePage(page));
  }
}

/** close() writes the reading position too; a core without it gets save(). */
export function closeDocument(doc: InkDocument): void {
  if (typeof doc.close === 'function') {
    doc.close();
  } else {
    doc.save();
  }
}
