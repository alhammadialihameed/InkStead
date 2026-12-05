// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { image } from '@kit.ImageKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  Affine,
  DocBookmark,
  DocHit,
  DocRect,
  DocSize,
  FormField,
  Highlight,
  InkDocument,
  InkLibrary,
  InkPage,
  InkPoint,
  OutlineEntry,
  OwnOutlineEntry,
  PageChange,
  ReadingPage,
  StrokeStyle,
  StrokeView,
  TextRun
} from 'libinkstead_ohos.so';
import { appLibrary, errorText, isNativeLibrary, libraryRootPath } from '../core/CoreBridge';
import { bytesOf, coreBytes, openInkDocument } from '../core/DocumentBridge';
import {
  closeDocument,
  fromCorePage,
  freshHighlight,
  normField,
  normHighlight,
  normHit,
  normOutline,
  normRect,
  normRun,
  normSize,
  readingPageOf,
  recordReadingPage,
  saveHighlightEdit,
  toCorePage
} from './DocModel';
import { DocumentVersionSource, VersionSource } from '../history/HistoryLogic';
import { PkOverlay } from './PdfKitDuck';
import { PdfKitEngine } from './PdfKitEngine';
import { findInRuns, snippetFor, TextSelection } from './PdfText';
import { recognizedRuns } from '../scan/ScanOcr';
import { INSERTED_PAPER, markColorFor, markColorOf, markKindOf } from './MarkKinds';

// An open PDF (DOC-01 to DOC-06, DOC-10, DOC-14, DOC-15): the core's InkDocument for
// annotations, ink, margins, forms and export, and a renderer for page bitmaps. The core renders
// with PDFium when it was built with it; otherwise PDF Kit renders and also supplies text for
// selection and search. Every core call is caught here, so the screens only see results.

/** Bitmaps kept in memory (DOC-14: bounded, far pages are dropped). */
const BITMAP_CACHE = 10;
const SAVE_DELAY_MS = 1000;
const THUMB_CACHE = 48;
/** Longest side of a page bitmap in pixels; zoomed views add tiles for the visible part. */
export const MAX_PAGE_PX = 2600;

export class PageBitmap {
  page: number;
  /** Pixels per point. */
  scale: number;
  map: image.PixelMap;
  /** The part of the page the bitmap covers (the whole page, or a tile). */
  rect: DocRect;

  constructor(page: number, scale: number, map: image.PixelMap, rect: DocRect) {
    this.page = page;
    this.scale = scale;
    this.map = map;
    this.rect = rect;
  }
}

/** One undo step: the page whose ink changed. */
class InkStep {
  page: number;

  constructor(page: number) {
    this.page = page;
  }
}

export class PdfSession {
  readonly path: string;
  readonly native: boolean;
  title: string = '';
  pageCount: number = 0;
  sizes: DocSize[] = [];
  margins: number[] = [];
  highlights: Highlight[] = [];
  /** The ink of inserted pages opened here, by their ink page id. */
  private insertedInk: Map<string, InkPage> = new Map<string, InkPage>();
  /** Set when a core call failed in a way the user should hear about. */
  onError: (message: string) => void = () => {
  };

  private lib: InkLibrary;
  private doc: InkDocument;
  private kit: PdfKitEngine | undefined = undefined;
  private coreRenders: boolean = true;
  private coreText: boolean = true;
  private textCache: Map<number, TextRun[]> = new Map();
  /** Flow 10 (DOC-13): the PDF's own text per page, before recognized text fills a scanned page. */
  private ownTextCache: Map<number, TextRun[]> = new Map();
  private fieldCache: Map<number, FormField[]> = new Map();
  private bitmaps: PageBitmap[] = [];
  private pending: Set<string> = new Set();
  private thumbs: Map<number, image.PixelMap> = new Map();
  private inkPages: Map<number, InkPage> = new Map();
  private strokeCache: Map<number, StrokeView[]> = new Map();
  private undoSteps: InkStep[] = [];
  private redoSteps: InkStep[] = [];
  private saveTimer: number = -1;
  private dirty: boolean = false;
  /** The page being read (0-based), -1 until the reader reports one. */
  private readPage: number = -1;

  private constructor(lib: InkLibrary, path: string, doc: InkDocument, native: boolean) {
    this.lib = lib;
    this.path = path;
    this.doc = doc;
    this.native = native;
  }

  /** Opens the PDF at a library path. Throws when neither the core nor PDF Kit can open it. */
  static open(context: common.Context, path: string): PdfSession {
    const lib = appLibrary(context);
    const doc = openInkDocument(lib, path);
    const session = new PdfSession(lib, path, doc, isNativeLibrary());
    session.load();
    return session;
  }

  /** Absolute path of the PDF on disk, '' for the stub. */
  absolutePath(): string {
    const root = libraryRootPath();
    return root.length === 0 ? '' : `${root}/${this.path}`;
  }

  /** Absolute path of a library path, '' for the stub. */
  absoluteOf(libraryPath: string): string {
    const root = libraryRootPath();
    return root.length === 0 ? '' : `${root}/${libraryPath}`;
  }

  private load(): void {
    try {
      this.title = this.doc.title();
    } catch (e) {
      this.title = this.path.substring(this.path.lastIndexOf('/') + 1);
    }
    let count = 0;
    try {
      count = Number(this.doc.pageCount());
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'doc: pageCount: %{public}s', errorText(e));
    }
    const abs = this.absolutePath();
    if (abs.length > 0) {
      // PDF Kit draws the pages unless the core has PDFium; it is cheap to keep open.
      this.kit = PdfKitEngine.open(abs);
      if (count <= 0 && this.kit !== undefined) {
        count = this.kit.pageCount();
      }
    }
    this.pageCount = count;
    this.sizes = [];
    this.margins = [];
    for (let i = 0; i < count; i++) {
      this.sizes.push(this.readSize(i));
      this.margins.push(this.readMargin(i));
    }
    this.reloadHighlights();
  }

  private readSize(page: number): DocSize {
    try {
      return normSize(this.doc.pageSize(toCorePage(page)));
    } catch (e) {
      const s = this.kit?.pageSize(page);
      if (s === undefined) {
        return { width: 595.28, height: 841.89 };
      }
      // A core without PDFium needs PDF Kit's size for the ink page and the margin.
      try {
        this.doc.setPageSize(toCorePage(page), s.width, s.height);
      } catch (e2) {
        // A core from before setPageSize.
      }
      return s;
    }
  }

  private readMargin(page: number): number {
    try {
      return Math.max(0, Number(this.doc.margin(toCorePage(page))));
    } catch (e) {
      return 0;
    }
  }

  // Bitmaps

  /** A cached bitmap of the page at or above `scale`, or a smaller one while a better one loads. */
  cachedBitmap(page: number, scale: number): PageBitmap | undefined {
    let best: PageBitmap | undefined = undefined;
    for (const b of this.bitmaps) {
      if (b.page !== page || b.rect.x !== 0 || b.rect.y !== 0 || b.rect.width < this.sizes[page].width - 0.5) {
        continue;
      }
      if (best === undefined || Math.abs(b.scale - scale) < Math.abs(best.scale - scale)) {
        best = b;
      }
    }
    return best;
  }

  /** The latest tile for a page, if it covers `rect` at `scale` or better. */
  cachedTile(page: number, rect: DocRect, scale: number): PageBitmap | undefined {
    for (const b of this.bitmaps) {
      const full = b.rect.x === 0 && b.rect.y === 0 && b.rect.width >= this.sizes[page].width - 0.5;
      if (b.page === page && !full && b.scale >= scale * 0.95 && b.rect.x <= rect.x + 0.5 && b.rect.y <= rect.y + 0.5 &&
        b.rect.x + b.rect.width >= rect.x + rect.width - 0.5 && b.rect.y + b.rect.height >= rect.y + rect.height - 0.5) {
        return b;
      }
    }
    return undefined;
  }

  /** True when there is a renderer at all (the stub has none and draws plain paper). */
  canRender(): boolean {
    return (this.native && this.coreRenders) || this.kit !== undefined;
  }

  /** True when tiles can be rendered (PDFium in the core). */
  canTile(): boolean {
    return this.native && this.coreRenders;
  }

  /** Renders the page at `scale` pixels per point in the background; `done` runs on success. */
  requestBitmap(page: number, scale: number, done: () => void): void {
    const key = `p${page}@${scale.toFixed(2)}`;
    if (this.pending.has(key) || page < 0 || page >= this.pageCount) {
      return;
    }
    this.pending.add(key);
    const size = this.sizes[page];
    const whole: DocRect = { x: 0, y: 0, width: size.width, height: size.height };
    this.renderPixels(page, scale, undefined).then((map: image.PixelMap | undefined) => {
      this.pending.delete(key);
      if (map !== undefined) {
        this.remember(new PageBitmap(page, scale, map, whole));
        done();
      }
    }).catch((e: Error) => {
      this.pending.delete(key);
      hilog.warn(0x0000, 'Inkstead', 'doc: render %{public}d: %{public}s', page, e.message);
    });
  }

  /** Renders a sharp tile of `rect` (page points) for a zoomed view (DOC-14). Core only. */
  requestTile(page: number, scale: number, rect: DocRect, done: () => void): void {
    if (!this.canTile()) {
      return;
    }
    const key = `t${page}@${scale.toFixed(2)}:${rect.x.toFixed(0)},${rect.y.toFixed(0)},${rect.width.toFixed(0)}`;
    if (this.pending.has(key)) {
      return;
    }
    this.pending.add(key);
    this.renderPixels(page, scale, rect).then((map: image.PixelMap | undefined) => {
      this.pending.delete(key);
      if (map !== undefined) {
        // One tile per page is enough: drop older tiles of this page.
        this.bitmaps = this.bitmaps.filter((b: PageBitmap) => b.page !== page || (b.rect.x === 0 && b.rect.y === 0 &&
          b.rect.width >= this.sizes[page].width - 0.5));
        this.remember(new PageBitmap(page, scale, map, rect));
        done();
      }
    }).catch((e: Error) => {
      this.pending.delete(key);
    });
  }

  private remember(b: PageBitmap): void {
    this.bitmaps = this.bitmaps.filter((x: PageBitmap) => !(x.page === b.page && x.scale === b.scale &&
      x.rect.x === b.rect.x && x.rect.y === b.rect.y && x.rect.width === b.rect.width));
    this.bitmaps.push(b);
    while (this.bitmaps.length > BITMAP_CACHE) {
      this.bitmaps.shift();
    }
  }

  /** Drops bitmaps far from the pages in view (and on a memory warning, all but those). */
  trimBitmaps(keepPages: number[]): void {
    this.bitmaps = this.bitmaps.filter((b: PageBitmap) => keepPages.some((p: number) => Math.abs(p - b.page) <= 2));
  }

  private async renderPixels(page: number, scale: number, rect: DocRect | undefined): Promise<image.PixelMap | undefined> {
    if (this.native && this.coreRenders) {
      try {
        const png = rect === undefined ? this.doc.renderPage(toCorePage(page), scale) :
          this.doc.renderTile(toCorePage(page), scale, rect);
        const buffer = bytesOf(png);
        if (buffer.byteLength > 0) {
          const source = image.createImageSource(buffer);
          const map = await source.createPixelMap();
          source.release();
          return map;
        }
      } catch (e) {
        // A core without PDFium on this platform: PDF Kit draws from now on.
        hilog.info(0x0000, 'Inkstead', 'doc: core render unavailable: %{public}s', errorText(e));
        this.coreRenders = false;
      }
    }
    if (rect === undefined && this.kit !== undefined) {
      return this.kit.pixelMap(page, scale);
    }
    return undefined;
  }

  /** A small page image for the Pages tab (DOC-04, DOC-14: rendered on demand, kept apart). */
  async thumbnail(page: number, widthPx: number): Promise<image.PixelMap | undefined> {
    const cached = this.thumbs.get(page);
    if (cached !== undefined) {
      return cached;
    }
    if (page < 0 || page >= this.pageCount || !this.canRender()) {
      return undefined;
    }
    const map = await this.renderPixels(page, widthPx / Math.max(1, this.sizes[page].width), undefined);
    if (map !== undefined) {
      this.thumbs.set(page, map);
      if (this.thumbs.size > THUMB_CACHE) {
        const first = this.thumbs.keys().next();
        if (!first.done) {
          this.thumbs.delete(first.value);
        }
      }
    }
    return map;
  }

  /** PNG bytes of a page area for an excerpt (DOC-10), from the core or cropped from a bitmap. */
  async excerptPng(page: number, rect: DocRect, scale: number): Promise<ArrayBuffer> {
    if (this.native && this.coreRenders) {
      try {
        const buffer = bytesOf(this.doc.renderTile(toCorePage(page), scale, rect));
        if (buffer.byteLength > 0) {
          return buffer;
        }
      } catch (e) {
        this.coreRenders = false;
      }
    }
    const map = this.kit?.pixelMap(page, scale);
    if (map === undefined) {
      return new ArrayBuffer(0);
    }
    const info = await map.getImageInfo();
    const size = this.sizes[page];
    const kx = info.size.width / size.width;
    const ky = info.size.height / size.height;
    await map.crop({
      x: Math.round(rect.x * kx),
      y: Math.round(rect.y * ky),
      size: { width: Math.max(1, Math.round(rect.width * kx)), height: Math.max(1, Math.round(rect.height * ky)) }
    });
    const packer = image.createImagePacker();
    const data = await packer.packing(map, { format: 'image/png', quality: 100 });
    packer.release();
    map.release();
    return data;
  }

  // Text

  /**
   * Lines of text on a page; for a scanned page without text of its own the recognized words
   * (Result A3), so selection, copy and search work on them. Empty when copying is not allowed
   * (Q-DOC-6).
   */
  pageText(page: number): TextRun[] {
    const cached = this.textCache.get(page);
    if (cached !== undefined) {
      return cached;
    }
    let runs = this.ownText(page);
    if (runs.length === 0) {
      runs = this.recognizedText(page);
    }
    this.textCache.set(page, runs);
    return runs;
  }

  /** True when the page has text of its own (a text layer), not from recognition. */
  hasOwnText(page: number): boolean {
    return this.ownText(page).some((r: TextRun) => r.text.trim().length > 0);
  }

  /** Reads the page's recognized text again, after recognition finished it. */
  forgetText(page: number): void {
    this.textCache.delete(page);
  }

  /** The words recognized on a page (`<file>.ocr.json`), as text runs. */
  private recognizedText(page: number): TextRun[] {
    try {
      return recognizedRuns(this.lib.ocrText(this.path, page));
    } catch (e) {
      return [];
    }
  }

  /** True when at least one page of this file was recognized, so search looks at recognized text too. */
  private hasRecognized(): boolean {
    try {
      return Number(this.lib.ocrProgress(this.path, this.pageCount, []).done) > 0;
    } catch (e) {
      return false;
    }
  }

  private ownText(page: number): TextRun[] {
    const cached = this.ownTextCache.get(page);
    if (cached !== undefined) {
      return cached;
    }
    let runs: TextRun[] = [];
    if (this.coreText) {
      try {
        runs = this.doc.pageText(toCorePage(page)).map((r: TextRun) => normRun(r));
      } catch (e) {
        hilog.info(0x0000, 'Inkstead', 'doc: core text unavailable: %{public}s', errorText(e));
        this.coreText = false;
      }
    }
    if (!this.coreText && this.kit !== undefined) {
      runs = this.kit.pageText(page);
    }
    this.ownTextCache.set(page, runs);
    return runs;
  }

  /**
   * DOC-04 search. The core searches with PDFium; without it each page's PDF Kit text is
   * searched here, a few pages per tick so the screen stays responsive. `onHits` gets each batch.
   */
  search(query: string, limit: number, onHits: (hits: DocHit[], done: boolean) => void): () => void {
    let cancelled = false;
    if (this.coreText) {
      try {
        const hits = this.doc.search(query, limit).map((h: DocHit) => normHit(h));
        // The core searches the PDF's own text; scanned pages add their recognized words.
        if (this.hasRecognized() && hits.length < limit) {
          const withText = new Set<number>(hits.map((h: DocHit) => Number(h.page ?? -1)));
          for (let p = 0; p < this.pageCount && hits.length < limit; p++) {
            if (withText.has(p) || this.hasOwnText(p)) {
              continue;
            }
            const runs = this.recognizedText(p);
            for (const sel of findInRuns(runs, query, limit - hits.length)) {
              hits.push({ page: p, href: null, rects: sel.rects, snippet: snippetFor(runs[sel.start.run], sel, 40) });
            }
          }
          hits.sort((a: DocHit, b: DocHit) => Number(a.page ?? 0) - Number(b.page ?? 0));
        }
        onHits(hits, true);
        return () => {
        };
      } catch (e) {
        this.coreText = false;
      }
    }
    let page = 0;
    let found = 0;
    const step = () => {
      if (cancelled) {
        return;
      }
      const batch: DocHit[] = [];
      const end = Math.min(this.pageCount, page + 20);
      for (; page < end && found < limit; page++) {
        const runs = this.pageText(page);
        for (const sel of findInRuns(runs, query, limit - found)) {
          batch.push({ page: page, href: null, rects: sel.rects, snippet: snippetFor(runs[sel.start.run], sel, 40) });
          found++;
        }
      }
      const done = page >= this.pageCount || found >= limit;
      onHits(batch, done);
      if (!done) {
        setTimeout(step, 0);
      }
    };
    step();
    return () => {
      cancelled = true;
    };
  }

  outline(): OutlineEntry[] {
    try {
      return this.doc.outline().map((e: OutlineEntry) => normOutline(e));
    } catch (e) {
      return [];
    }
  }

  // Ink (DOC-02)

  inkPage(page: number): InkPage | undefined {
    let ink = this.inkPages.get(page);
    if (ink === undefined) {
      try {
        ink = this.doc.openInkPage(toCorePage(page));
        this.inkPages.set(page, ink);
      } catch (e) {
        hilog.warn(0x0000, 'Inkstead', 'doc: openInkPage %{public}d: %{public}s', page, errorText(e));
        return undefined;
      }
    }
    return ink;
  }

  /** Strokes of a page; loaded once, then kept up to date by the edits. */
  strokes(page: number): StrokeView[] {
    const cached = this.strokeCache.get(page);
    if (cached !== undefined) {
      return cached;
    }
    const ink = this.inkPage(page);
    let list: StrokeView[] = [];
    if (ink !== undefined) {
      try {
        list = ink.strokes();
      } catch (e) {
        list = [];
      }
    }
    this.strokeCache.set(page, list);
    return list;
  }

  /** True when the page's strokes are already loaded (drawing never loads ink files). */
  hasStrokesLoaded(page: number): boolean {
    return this.strokeCache.has(page);
  }

  addStroke(page: number, style: StrokeStyle, points: InkPoint[]): void {
    const ink = this.inkPage(page);
    if (ink === undefined || points.length === 0) {
      return;
    }
    try {
      const view = ink.addStroke(style, points);
      this.strokeCache.set(page, this.strokes(page).concat([view]));
      this.pushStep(page);
    } catch (e) {
      this.fail('addStroke', e);
    }
  }

  erase(page: number, path: InkPoint[], radius: number, partial: boolean): void {
    const ink = this.inkPage(page);
    if (ink === undefined || path.length === 0) {
      return;
    }
    try {
      const change = partial ? ink.erasePartial(path, radius) : ink.eraseStrokesAt(path, radius);
      if (this.apply(page, change)) {
        this.pushStep(page);
      }
    } catch (e) {
      this.fail('erase', e);
    }
  }

  selectLasso(page: number, polygon: number[]): string[] {
    try {
      return this.inkPage(page)?.selectLasso(polygon) ?? [];
    } catch (e) {
      return [];
    }
  }

  transform(page: number, ids: string[], m: Affine): string[] {
    const ink = this.inkPage(page);
    if (ink === undefined) {
      return [];
    }
    try {
      const change = ink.transform(ids, m);
      this.apply(page, change);
      this.pushStep(page);
      return change.added.map((s: StrokeView) => s.id);
    } catch (e) {
      this.fail('transform', e);
      return [];
    }
  }

  deleteStrokes(page: number, ids: string[]): void {
    const ink = this.inkPage(page);
    if (ink === undefined || ids.length === 0) {
      return;
    }
    try {
      if (this.apply(page, ink.delete(ids))) {
        this.pushStep(page);
      }
    } catch (e) {
      this.fail('delete', e);
    }
  }

  canUndo(): boolean {
    return this.undoSteps.length > 0;
  }

  canRedo(): boolean {
    return this.redoSteps.length > 0;
  }

  /** Undoes the last ink edit on any page; returns that page, or -1. */
  undo(): number {
    const step = this.undoSteps.pop();
    if (step === undefined) {
      return -1;
    }
    try {
      this.apply(step.page, this.inkPage(step.page)?.undo() ?? { added: [], removed: [], addedObjects: [], removedObjects: [] });
      this.redoSteps.push(step);
      this.saveSoon();
    } catch (e) {
      this.fail('undo', e);
    }
    return step.page;
  }

  redo(): number {
    const step = this.redoSteps.pop();
    if (step === undefined) {
      return -1;
    }
    try {
      this.apply(step.page, this.inkPage(step.page)?.redo() ?? { added: [], removed: [], addedObjects: [], removedObjects: [] });
      this.undoSteps.push(step);
      this.saveSoon();
    } catch (e) {
      this.fail('redo', e);
    }
    return step.page;
  }

  /** The versions of the annotations and the ink (ORG-12). */
  versionSource(): VersionSource {
    return new DocumentVersionSource(this.doc);
  }

  /** Strokes from other devices on the pages that are open (M2b sync). Returns true on a change. */
  pullRemote(): boolean {
    let changed = false;
    this.inkPages.forEach((ink: InkPage, page: number) => {
      try {
        if (this.apply(page, ink.takeRemoteChange())) {
          changed = true;
        }
      } catch (e) {
        // Older cores have no remote changes for document pages.
      }
    });
    const before = JSON.stringify(this.highlights);
    this.reloadHighlights();
    return changed || before !== JSON.stringify(this.highlights);
  }

  private apply(page: number, change: PageChange): boolean {
    if (change.added.length === 0 && change.removed.length === 0) {
      return false;
    }
    const removed = new Set<string>(change.removed);
    const kept = this.strokes(page).filter((s: StrokeView) => !removed.has(s.id));
    this.strokeCache.set(page, kept.concat(change.added));
    return true;
  }

  private pushStep(page: number): void {
    this.undoSteps.push(new InkStep(page));
    this.redoSteps = [];
    this.saveSoon();
  }

  // Margin (DOC-05)

  setMargin(pages: number[], widthPt: number): void {
    for (const page of pages) {
      try {
        this.doc.setMargin(toCorePage(page), widthPt);
        this.margins[page] = this.readMargin(page);
      } catch (e) {
        this.fail('setMargin', e);
        return;
      }
    }
    this.saveSoon();
  }

  // Bookmarks (DOC-04, flow 4 Read A1 and Nav A2)

  bookmarks(): DocBookmark[] {
    try {
      return this.doc.bookmarks();
    } catch (e) {
      return [];
    }
  }

  /** The pages with a bookmark, 0-based. */
  bookmarkedPages(): number[] {
    return this.bookmarks()
      .map((b: DocBookmark) => fromCorePage(b.page))
      .filter((p: number) => p >= 0);
  }

  /** Bookmarks [page], or removes its bookmarks; true when the page is bookmarked after. */
  toggleBookmark(page: number, title: string): boolean {
    try {
      const existing = this.bookmarks().filter((b: DocBookmark) => fromCorePage(b.page) === page);
      if (existing.length > 0) {
        existing.forEach((b: DocBookmark) => this.doc.removeBookmark(b.id));
        this.saveSoon();
        return false;
      }
      this.doc.addBookmark(toCorePage(page), null, title);
      this.saveSoon();
      return true;
    } catch (e) {
      this.fail('bookmark', e);
      return false;
    }
  }

  // Highlights (DOC-03)

  reloadHighlights(): void {
    try {
      this.highlights = this.doc.highlights().map((h: Highlight) => {
        const n = normHighlight(h);
        n.kind = markKindOf(n);
        return n;
      });
    } catch (e) {
      this.highlights = [];
    }
  }

  /**
   * Mark A2: turns a mark into a highlight, an underline or a strikethrough; a line takes its own
   * color, a highlight the yellow marker.
   */
  setMarkKind(h: Highlight, kind: string): void {
    try {
      this.doc.setHighlightKind(h.id, kind);
      const color = markColorFor(kind, h.color);
      if (color !== h.color) {
        // Only the color: the editor's copy of the note may be older (CMT-8).
        this.doc.updateHighlightColor(h.id, color);
      }
      this.reloadHighlights();
      this.saveSoon();
    } catch (e) {
      this.fail('setHighlightKind', e);
    }
  }

  /** The ink of an inserted page, to write on (flow 4, Main). */
  openInsertedInk(id: string): InkPage | undefined {
    const known = this.insertedInk.get(id);
    if (known !== undefined) {
      return known;
    }
    try {
      const page = this.doc.openInsertedPage(id);
      this.insertedInk.set(id, page);
      return page;
    } catch (e) {
      this.fail('openInsertedPage', e);
      return undefined;
    }
  }

  /** Underline or Strikethrough on the selection (flow 4, Mark A1), in its line color. */
  addMark(kind: string, page: number, rects: DocRect[], quote: string): Highlight | undefined {
    try {
      const h = normHighlight(this.doc.addAnnotation(kind, toCorePage(page), rects.map((r: DocRect) => normRect(r)), null,
        quote, markColorOf(kind), ''));
      this.reloadHighlights();
      this.saveSoon();
      return h;
    } catch (e) {
      this.fail('addAnnotation', e);
      return undefined;
    }
  }

  // "Your outline" (flow 4, Nav A1) and "Insert page after" (Main, Nav A2)

  /** The reader's own headings, in page order. */
  ownOutline(): OwnOutlineEntry[] {
    try {
      return this.doc.ownOutline().map((e: OwnOutlineEntry): OwnOutlineEntry => {
        const page = fromCorePage(e.page);
        return {
          id: e.id, title: e.title, level: Number(e.level), page: page >= 0 ? page : null,
          href: e.href ?? null, createdMs: Number(e.createdMs)
        };
      });
    } catch (e) {
      return [];
    }
  }

  /** Adds a heading at [page] (id ''), or renames it or makes it a (sub)heading. False when it failed. */
  setOwnOutline(id: string, title: string, level: number, page: number): boolean {
    try {
      this.doc.setOwnOutlineEntry(id.length > 0 ? id : null, title, level, page >= 0 ? toCorePage(page) : null, null);
      this.saveSoon();
      return true;
    } catch (e) {
      this.fail('ownOutline', e);
      return false;
    }
  }

  removeOwnOutline(id: string): boolean {
    try {
      this.doc.removeOwnOutlineEntry(id);
      this.saveSoon();
      return true;
    } catch (e) {
      this.fail('ownOutline', e);
      return false;
    }
  }

  /** PDF pages and inserted pages in reading order. */
  readingOrder(): ReadingPage[] {
    try {
      return this.doc.readingOrder().map((r: ReadingPage): ReadingPage => {
        const page = fromCorePage(r.pdfPage);
        return { pdfPage: page >= 0 ? page : null, inkPage: r.inkPage ?? null };
      });
    } catch (e) {
      return [];
    }
  }

  /** "Insert page after": a lined page after PDF page [page]; its ink page id, or '' when it failed. */
  insertPageAfter(page: number): string {
    try {
      const id = this.doc.insertPageAfter(toCorePage(page), INSERTED_PAPER);
      this.saveSoon();
      return id;
    } catch (e) {
      this.fail('insertPageAfter', e);
      return '';
    }
  }

  deleteInsertedPage(id: string): boolean {
    try {
      this.doc.deleteInsertedPage(id);
      this.saveSoon();
      return true;
    } catch (e) {
      this.fail('deleteInsertedPage', e);
      return false;
    }
  }

  addHighlight(page: number, rects: DocRect[], quote: string, color: string, note: string): Highlight | undefined {
    try {
      const h = normHighlight(this.doc.addHighlight(toCorePage(page), rects.map((r: DocRect) => normRect(r)), null,
        quote, color, note));
      this.reloadHighlights();
      this.saveSoon();
      return h;
    } catch (e) {
      this.fail('addHighlight', e);
      return undefined;
    }
  }

  updateHighlight(id: string, color: string, note: string): void {
    try {
      this.doc.updateHighlight(id, color, note);
      this.reloadHighlights();
      this.saveSoon();
    } catch (e) {
      this.fail('updateHighlight', e);
    }
  }

  /**
   * Saves an edit from the highlight popup: only the fields changed there are written, the rest
   * stay as the document has them now (a note changed on another device is not put back), and a
   * changed note only while the stored one is still the one the popup started from (CMT-8).
   * 'saved', 'changed' (nothing written) or 'failed'.
   */
  saveHighlightEdit(shown: Highlight, color: string, note: string): string {
    try {
      if (!saveHighlightEdit(this.doc, shown, color, note)) {
        return 'changed';
      }
      this.reloadHighlights();
      this.saveSoon();
    } catch (e) {
      this.fail('updateHighlight', e);
      return 'failed';
    }
    return 'saved';
  }

  /** [h] as the document has it now, for opening the popup with the current note. */
  freshHighlight(h: Highlight): Highlight {
    return freshHighlight(this.doc, h);
  }

  deleteHighlight(id: string): void {
    try {
      this.doc.deleteHighlight(id);
      this.reloadHighlights();
      this.saveSoon();
    } catch (e) {
      this.fail('deleteHighlight', e);
    }
  }

  highlightsOn(page: number): Highlight[] {
    return this.highlights.filter((h: Highlight) => h.page === page);
  }

  // Forms (DOC-15)

  formFields(page: number): FormField[] {
    const cached = this.fieldCache.get(page);
    if (cached !== undefined) {
      return cached;
    }
    let fields: FormField[] = [];
    try {
      fields = this.doc.formFields(toCorePage(page)).map((f: FormField) => normField(f));
    } catch (e) {
      fields = [];
    }
    this.fieldCache.set(page, fields);
    return fields;
  }

  /** Sets a value; fields that share a name on loaded pages pick it up (AcroForm). */
  setFormValue(field: FormField, value: string): void {
    try {
      this.doc.setFormValue(field.id, value);
      this.fieldCache.clear();
      this.saveSoon();
    } catch (e) {
      this.fail('setFormValue', e);
    }
  }

  /** True when the first pages have fillable fields (shows the form bar). */
  hasForm(): boolean {
    for (let i = 0; i < Math.min(this.pageCount, 8); i++) {
      if (this.formFields(i).length > 0) {
        return true;
      }
    }
    return false;
  }

  // Export (DOC-06) and excerpts (DOC-10)

  /** A flattened copy at an absolute path outside the library (Share, flow 4 P3). Throws as exportWithCore does. */
  exportFileWithCore(absPath: string): void {
    this.saveNow();
    this.doc.exportPdf(absPath, true);
  }

  /** As exportWithKit, to an absolute path outside the library. */
  exportFileWithKit(absPath: string, overlays: PkOverlay[]): boolean {
    const abs = this.absolutePath();
    if (this.kit === undefined || abs.length === 0) {
      return false;
    }
    return this.kit.exportFlattened(abs, overlays, absPath);
  }

  /** Writes the export with the core. Throws with the core's message (e.g. a restricted PDF). */
  exportWithCore(destLibraryPath: string, flatten: boolean): void {
    this.saveNow();
    this.doc.exportPdf(this.absoluteOf(destLibraryPath), flatten);
  }

  exportWithKit(destLibraryPath: string, overlays: PkOverlay[]): boolean {
    const abs = this.absolutePath();
    if (this.kit === undefined || abs.length === 0) {
      return false;
    }
    return this.kit.exportFlattened(abs, overlays, this.absoluteOf(destLibraryPath));
  }

  /** Appends the excerpt to the note and returns the note's path. */
  excerpt(page: number, rect: DocRect, png: ArrayBuffer, notePath: string): string {
    this.saveNow();
    return this.doc.excerpt(toCorePage(page), normRect(rect), coreBytes(png), notePath);
  }

  library(): InkLibrary {
    return this.lib;
  }

  // Saving

  saveSoon(): void {
    this.dirty = true;
    if (this.saveTimer >= 0) {
      clearTimeout(this.saveTimer);
    }
    this.saveTimer = setTimeout(() => {
      this.saveTimer = -1;
      this.saveNow();
    }, SAVE_DELAY_MS);
  }

  saveNow(): void {
    if (this.saveTimer >= 0) {
      clearTimeout(this.saveTimer);
      this.saveTimer = -1;
    }
    if (!this.dirty) {
      return;
    }
    this.dirty = false;
    this.inkPages.forEach((ink: InkPage) => {
      try {
        ink.save();
      } catch (e) {
        hilog.warn(0x0000, 'Inkstead', 'doc: ink save: %{public}s', errorText(e));
      }
    });
    try {
      this.doc.save();
    } catch (e) {
      this.fail('save', e);
    }
  }

  /** The core's reading page (DOC-01), -1 when there is none. */
  readingPage(): number {
    try {
      const p = readingPageOf(this.doc);
      return p >= 0 && p < this.pageCount ? p : -1;
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'doc: readingPage: %{public}s', errorText(e));
      return -1;
    }
  }

  /** The reader is on this page now; it goes into File.pdf.md with the next save or close. */
  setReadingPage(page: number): void {
    if (page < 0 || page === this.readPage) {
      return;
    }
    this.readPage = page;
    try {
      recordReadingPage(this.doc, page);
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'doc: setReadingPage: %{public}s', errorText(e));
    }
  }

  /** Saves the ink, then closes the document, which also writes the reading position. */
  close(): void {
    if (this.saveTimer >= 0) {
      clearTimeout(this.saveTimer);
      this.saveTimer = -1;
    }
    this.dirty = false;
    this.inkPages.forEach((ink: InkPage) => {
      try {
        ink.save();
      } catch (e) {
        hilog.warn(0x0000, 'Inkstead', 'doc: ink save: %{public}s', errorText(e));
      }
    });
    try {
      if (this.readPage >= 0) {
        recordReadingPage(this.doc, this.readPage);
      }
      closeDocument(this.doc);
    } catch (e) {
      this.fail('close', e);
    }
    this.kit?.close();
    this.kit = undefined;
    this.bitmaps = [];
  }

  private fail(call: string, e: Object): void {
    const message = errorText(e);
    hilog.error(0x0000, 'Inkstead', 'doc: %{public}s failed: %{public}s', call, message);
    this.onError(message);
  }
}

/** Selection rectangles and quote of a text selection, ready for addHighlight. */
export function selectionRects(sel: TextSelection): DocRect[] {
  return sel.rects.map((r: DocRect) => normRect(r));
}
