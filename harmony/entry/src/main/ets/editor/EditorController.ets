// SPDX-License-Identifier: GPL-3.0-or-later

import { fileIo } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  Affine,
  DeletedPage,
  InkLibrary,
  InkNotebook,
  InkPage,
  InkPoint,
  NotebookSummary,
  PageChange,
  AiViewCopy,
  PageSummary,
  StrokeStyle,
  StrokeView
} from 'libinkstead_ohos.so';
import { changeM4, PageChangeM4 } from '../canvas/CanvasApi';
import { NotebookVersionSource, VersionSource } from '../history/HistoryLogic';
import { InkHost } from '../canvas/CanvasInput';
import { CanvasSession } from '../canvas/CanvasSession';
import { WindowSync } from '../common/WindowSync';
import { HandwritingEdits, QueueEditor } from '../common/HandwritingEdits';
import { inlinePictures } from '../search/NotebookPictures';
import { HandwritingHeading, PagePaper } from 'libinkstead_ohos.so';
import { copyPaper, hasPaperCalls, plainPaper, readDirection, readHeadings, readPapers } from './Paper';
import { PerfTrace } from '../perf/PerfTrace';

const DOMAIN = 0x0000;
const TAG = 'Inkstead';
/** PEN-01: write the page after 500 ms without new edits. */
const SAVE_DELAY_MS = 500;

function describe(e: Error): string {
  return e.message !== undefined && e.message.length > 0 ? e.message : JSON.stringify(e);
}

/**
 * State of one open notebook in the editor: the page list, the open page and its strokes, undo
 * and saving. It holds no UI; the canvas and the editor screen subscribe to its callbacks.
 * Every core call is caught, logged and reported through onError, so a failing call never takes
 * the editor down.
 */
export class EditorController implements InkHost, QueueEditor {
  notebook: InkNotebook | undefined = undefined;
  /**
   * Something in the notebook changed since it opened: ink, a page added, moved or set up. Back saves
   * a version of the changed pages only then, so a Back with nothing written doesn't wait on it (Ali's
   * iPad beta notes 2026-11-27, as on Apple). Pages left unversioned are taken at the next close.
   */
  changedSinceOpen: boolean = false;
  pages: PageSummary[] = [];
  /** Deleted pages, kept 30 days (PAG-08); the newest first. */
  deletedPages: DeletedPage[] = [];
  pageIndex: number = 0;
  page: InkPage | undefined = undefined;
  strokes: StrokeView[] = [];
  title: string = '';
  /** M4: objects, layers, outline and the new editing calls of the open page. */
  canvas: CanvasSession = new CanvasSession();
  /** M9: tells this editor's edits from those of the same notebook in another window. */
  readonly token: number = WindowSync.token();
  notebookId: string = '';
  /** Paper of each page by id, the reading direction and the headings in the handwriting (flow 2). */
  papers: Map<string, PagePaper> = new Map();
  direction: string = 'ltr';
  headings: HandwritingHeading[] = [];

  /** Strokes changed; the canvas redraws its dry layer. */
  onStrokesChanged: () => void = () => {
  };
  /** Page list, current page, undo state or bookmarks changed; the screen refreshes. */
  onStateChanged: () => void = () => {
  };
  onError: (message: string) => void = () => {
  };
  /** A page was saved; the screen reader hears "Saved" (UI-20). */
  onSaved: () => void = () => {
  };

  private library: InkLibrary;
  private thumbDir: string;
  private saveTimer: number = -1;
  private dirty: boolean = false;
  /** Bumped when a page is saved, so its thumbnail file name changes and Image reloads it. */
  private thumbVersions: Map<string, number> = new Map();

  constructor(library: InkLibrary, cacheDir: string) {
    this.library = library;
    this.thumbDir = `${cacheDir}/thumbnails`;
    this.canvas.onChange = (change: PageChangeM4) => this.canvasChanged(change);
    this.canvas.onError = (what: string, e: Error) => this.fail(what, e);
    this.canvas.onMeta = () => this.onStateChanged();
    this.canvas.onPagesChanged = (ids: string[]) => this.pagesChanged(ids);
  }

  /** The library this notebook belongs to. */
  get libraryHandle(): InkLibrary {
    return this.library;
  }

  /** Opens the notebook on the page with `pageId` (from "Continue where you left off"), else the first. */
  open(notebookId: string, pageId?: string): boolean {
    PerfTrace.begin('open notebook');
    try {
      this.notebook = this.library.openNotebook(notebookId);
      this.changedSinceOpen = false;
      this.notebookId = notebookId;
      this.title = this.notebook.title();
      this.canvas.attachBook(this.notebook);
      this.pages = this.notebook.pages();
      if (this.pages.length === 0) {
        this.notebook.addPage(0, 'lined');
        this.pages = this.notebook.pages();
      }
      try {
        this.deletedPages = this.notebook.deletedPages();
      } catch (e) {
        this.deletedPages = [];
      }
      this.papers = readPapers(this.notebook);
      this.direction = readDirection(this.notebook);
      this.openPageAt(pageId === undefined ? 0 : this.indexOfPage(pageId, 0));
      HandwritingEdits.editors.add(this);
      PerfTrace.endAtNextFrame('open notebook');
      return true;
    } catch (e) {
      this.fail('open notebook', e as Error);
      return false;
    }
  }

  get currentPage(): PageSummary | undefined {
    return this.pageIndex < this.pages.length ? this.pages[this.pageIndex] : undefined;
  }

  get canUndo(): boolean {
    try {
      return this.page !== undefined && this.page.canUndo();
    } catch (e) {
      return false;
    }
  }

  get canRedo(): boolean {
    try {
      return this.page !== undefined && this.page.canRedo();
    } catch (e) {
      return false;
    }
  }

  // Pages

  openPageAt(index: number): void {
    if (this.notebook === undefined || this.pages.length === 0) {
      return;
    }
    const target = Math.max(0, Math.min(this.pages.length - 1, index));
    if (this.page !== undefined && this.pages[target].id !== this.canvas.pageId) {
      // A shape made point by point is finished on its own page first (shapes T10).
      this.canvas.onLeavingPage();
    }
    this.saveNow();
    if (this.page !== undefined && target !== this.pageIndex) {
      this.trimEndless(this.currentPageId());
    }
    try {
      this.page = this.notebook.openPage(this.pages[target].id);
      this.pageIndex = target;
      this.strokes = this.page.strokes();
      this.canvas.attachPage(this.page, this.pages[target]);
    } catch (e) {
      this.fail('open page', e as Error);
      this.page = undefined;
      this.strokes = [];
      this.canvas.attachPage(undefined, undefined);
    }
    this.onStrokesChanged();
    this.onStateChanged();
  }

  /** Adds a page at `at` (0-based) and opens it. */
  addPage(at: number, template: string): void {
    const book = this.notebook;
    if (book === undefined) {
      return;
    }
    this.saveNow();
    try {
      const added = book.addPage(at, template);
      this.reloadPages();
      this.openPageAt(this.indexOfPage(added.id, at));
    } catch (e) {
      this.fail('add page', e as Error);
    }
  }

  duplicatePage(pageId: string): void {
    const book = this.notebook;
    if (book === undefined) {
      return;
    }
    this.saveNow();
    try {
      const copy = book.duplicatePage(pageId);
      this.reloadPages();
      this.openPageAt(this.indexOfPage(copy.id, this.pageIndex + 1));
    } catch (e) {
      this.fail('duplicate page', e as Error);
    }
  }

  deletePage(pageId: string): void {
    const book = this.notebook;
    if (book === undefined) {
      return;
    }
    const currentId = this.currentPageId();
    const wasCurrent = currentId === pageId;
    const oldIndex = this.pageIndex;
    if (wasCurrent) {
      this.saveNow();
      this.page = undefined;
    }
    try {
      book.deletePage(pageId);
      this.reloadPages();
    } catch (e) {
      this.fail('delete page', e as Error);
    }
    if (wasCurrent) {
      this.openPageAt(Math.min(oldIndex, this.pages.length - 1));
    } else {
      this.pageIndex = this.indexOfPage(currentId, this.pageIndex);
      this.onStateChanged();
    }
  }

  /** Moves several pages to Deleted pages (the overview's Delete). */
  deletePages(pageIds: string[]): void {
    const book = this.notebook;
    if (book === undefined || pageIds.length === 0) {
      return;
    }
    const currentId = this.currentPageId();
    this.saveNow();
    try {
      for (let i = pageIds.length - 1; i >= 0; i--) {
        book.deletePage(pageIds[i]);
      }
      this.reloadPages();
    } catch (e) {
      this.fail('delete pages', e as Error);
    }
    if (pageIds.indexOf(currentId) >= 0) {
      this.page = undefined;
      this.openPageAt(Math.min(this.pageIndex, this.pages.length - 1));
    } else {
      this.pageIndex = this.indexOfPage(currentId, this.pageIndex);
      this.onStateChanged();
    }
  }

  /** The notebooks the overview can move pages to: every other one, newest first. */
  otherNotebooks(): NotebookSummary[] {
    try {
      return this.library.listNotebooks()
        .filter((n: NotebookSummary) => n.id !== this.notebookId && n.kind === 'ink')
        .sort((a: NotebookSummary, b: NotebookSummary) => b.modifiedMs - a.modifiedMs);
    } catch (e) {
      return [];
    }
  }

  /** The overview's Move to (PAG-08): the pages go to the end of `to` and wait in Deleted pages here. */
  movePages(pageIds: string[], to: string): boolean {
    if (this.notebook === undefined || pageIds.length === 0) {
      return false;
    }
    const currentId = this.currentPageId();
    this.saveNow();
    try {
      this.library.movePages(this.notebookId, pageIds, to);
      this.reloadPages();
    } catch (e) {
      this.fail('move pages', e as Error);
      return false;
    }
    if (pageIds.indexOf(currentId) >= 0) {
      this.page = undefined;
      this.openPageAt(Math.min(this.pageIndex, this.pages.length - 1));
    } else {
      this.pageIndex = this.indexOfPage(currentId, this.pageIndex);
      this.onStateChanged();
    }
    return true;
  }

  /** Move to › New notebook…: makes it, then moves the pages; returns its title, or '' on failure. */
  movePagesToNew(pageIds: string[], title: string): string {
    try {
      const made = this.library.createNotebook(title);
      return this.movePages(pageIds, made.id) ? made.title : '';
    } catch (e) {
      this.fail('new notebook', e as Error);
      return '';
    }
  }

  /** Copies several pages, each right after itself (the overview's Duplicate). */
  duplicatePages(pageIds: string[]): void {
    const book = this.notebook;
    if (book === undefined) {
      return;
    }
    const currentId = this.currentPageId();
    this.saveNow();
    try {
      for (let i = pageIds.length - 1; i >= 0; i--) {
        book.duplicatePage(pageIds[i]);
      }
      this.reloadPages();
      this.pageIndex = this.indexOfPage(currentId, this.pageIndex);
    } catch (e) {
      this.fail('duplicate pages', e as Error);
    }
    this.onStateChanged();
  }

  /**
   * Turns pages a quarter, clockwise when quarters is positive (PAG-28, Rotate left and Rotate right in
   * the overview and the page menu). Everything on them turns with them. Returns the pages that turned
   * (whiteboards don't); turning them by -quarters undoes it.
   */
  rotatePages(pageIds: string[], quarters: number): string[] {
    const book = this.notebook;
    const turnable = this.pages.filter((p: PageSummary) => pageIds.indexOf(p.id) >= 0 && p.kind !== 'whiteboard')
      .map((p: PageSummary) => p.id);
    if (book === undefined || turnable.length === 0 || ((quarters % 4) + 4) % 4 === 0) {
      return [];
    }
    const currentId = this.currentPageId();
    this.saveNow();
    try {
      book.rotatePages(turnable, quarters);
      // A turn does not change a page's modification time: its thumbnail is made again here.
      turnable.forEach((id: string) => this.bumpThumb(id));
      this.reloadPages();
      this.pageIndex = this.indexOfPage(currentId, this.pageIndex);
    } catch (e) {
      this.fail('rotate pages', e as Error);
      return [];
    }
    this.onStateChanged();
    return turnable;
  }

  /** Bookmarks several pages, or removes their bookmarks (the overview's Bookmark). */
  setBookmarks(pageIds: string[], on: boolean): void {
    const book = this.notebook;
    if (book === undefined) {
      return;
    }
    try {
      for (const p of this.pages) {
        if (pageIds.indexOf(p.id) >= 0 && p.bookmarked !== on) {
          book.setBookmark(p.id, on);
        }
      }
      this.reloadPages();
    } catch (e) {
      this.fail('bookmark pages', e as Error);
    }
    this.onStateChanged();
  }

  /** Puts a deleted page back in its old place and opens it (PAG-08). */
  restorePage(pageId: string): void {
    const book = this.notebook;
    if (book === undefined) {
      return;
    }
    this.saveNow();
    try {
      const back = book.restorePage(pageId);
      this.reloadPages();
      this.page = undefined;
      this.openPageAt(this.indexOfPage(back.id, back.index));
    } catch (e) {
      this.fail('restore page', e as Error);
    }
  }

  movePage(from: number, to: number): void {
    const book = this.notebook;
    if (book === undefined || to < 0 || to >= this.pages.length || from === to) {
      return;
    }
    const currentId = this.currentPageId();
    try {
      book.movePage(from, to);
      this.reloadPages();
      this.pageIndex = this.indexOfPage(currentId, this.pageIndex);
    } catch (e) {
      this.fail('move page', e as Error);
    }
    this.onStateChanged();
  }

  setBookmark(pageId: string, bookmarked: boolean): void {
    try {
      this.notebook?.setBookmark(pageId, bookmarked);
      this.reloadPages();
    } catch (e) {
      this.fail('bookmark page', e as Error);
    }
    this.onStateChanged();
  }

  setTemplate(pageId: string, template: string): void {
    try {
      this.notebook?.setTemplate(pageId, template);
      this.reloadPages();
      this.bumpThumb(pageId);
    } catch (e) {
      this.fail('change paper', e as Error);
    }
    this.onStrokesChanged();
    this.onStateChanged();
  }

  // Strokes. Each call is one undo step in the core.

  addStroke(style: StrokeStyle, points: InkPoint[]): StrokeView | undefined {
    if (this.page === undefined || points.length === 0) {
      return undefined;
    }
    try {
      const view = this.page.addStroke(style, points);
      this.strokes.push(view);
      this.edited();
      return view;
    } catch (e) {
      this.fail('add stroke', e as Error);
      return undefined;
    }
  }

  erase(path: InkPoint[], radius: number, partial: boolean): void {
    const page = this.page;
    if (page === undefined || path.length === 0) {
      return;
    }
    try {
      this.apply(partial ? page.erasePartial(path, radius) : page.eraseStrokesAt(path, radius));
    } catch (e) {
      this.fail('erase', e as Error);
    }
  }

  selectLasso(polygon: number[]): string[] {
    if (this.page === undefined || polygon.length < 6) {
      return [];
    }
    try {
      return this.page.selectLasso(polygon);
    } catch (e) {
      this.fail('select', e as Error);
      return [];
    }
  }

  /** Returns the ids of the transformed strokes, which may be new ids. */
  transform(ids: string[], m: Affine): string[] {
    if (this.page === undefined || ids.length === 0) {
      return ids;
    }
    try {
      const change = this.page.transform(ids, m);
      this.apply(change);
      return change.added.map((s: StrokeView) => s.id);
    } catch (e) {
      this.fail('move selection', e as Error);
      return ids;
    }
  }

  deleteStrokes(ids: string[]): void {
    if (this.page === undefined || ids.length === 0) {
      return;
    }
    try {
      this.apply(this.page.delete(ids));
    } catch (e) {
      this.fail('delete', e as Error);
    }
  }

  undo(): void {
    if (this.page === undefined) {
      return;
    }
    try {
      this.apply(this.page.undo());
    } catch (e) {
      this.fail('undo', e as Error);
    }
  }

  redo(): void {
    if (this.page === undefined) {
      return;
    }
    try {
      this.apply(this.page.redo());
    } catch (e) {
      this.fail('redo', e as Error);
    }
  }

  /**
   * Pages and strokes that arrived from another device. The core has merged them already, so
   * nothing is marked unsaved; the canvas and the page list just catch up. When the open page
   * was deleted elsewhere, the nearest page opens.
   */
  pullRemote(): number {
    const book = this.notebook;
    if (book === undefined) {
      return 0;
    }
    const currentId = this.currentPageId();
    try {
      this.title = book.title();
      this.reloadPages();
    } catch (e) {
      this.fail('reload pages', e as Error);
      return 0;
    }
    const index = this.pages.findIndex((p: PageSummary) => p.id === currentId);
    if (index < 0) {
      this.page = undefined;
      this.dirty = false;
      this.openPageAt(Math.min(this.pageIndex, this.pages.length - 1));
      return 0;
    }
    this.pageIndex = index;
    const arrived = this.pullRemoteStrokes();
    this.onStateChanged();
    return arrived;
  }

  /**
   * Strokes and objects other devices changed on the open page, if any arrived. Cheap when nothing
   * did, so the editor also calls it on a timer while sync is on, in case a document event was
   * missed. Returns how many strokes and objects arrived, for "New content from …".
   */
  pullRemoteStrokes(): number {
    const page = this.page;
    if (page === undefined || typeof page.takeRemoteChange !== 'function') {
      return 0;
    }
    try {
      const change = page.takeRemoteChange();
      const m4 = changeM4(change);
      if (change.added.length > 0 || change.removed.length > 0 || m4.addedObjects.length > 0 ||
        m4.removedObjects.length > 0) {
        this.merge(change);
        this.bumpThumb(this.currentPageId());
        this.onStrokesChanged();
        // The core gave the strokes to this window only; the others follow (M9).
        WindowSync.post(windowKey(this.notebookId), this.token);
      }
      return change.added.length + m4.addedObjects.length;
    } catch (e) {
      this.fail('apply remote strokes', e as Error);
      return 0;
    }
  }

  strokesById(ids: string[]): StrokeView[] {
    return this.strokes.filter((s: StrokeView) => ids.indexOf(s.id) >= 0);
  }

  // Saving

  /** Saves the open page now if it has edits. Called on page change, pause and close. */
  saveNow(): void {
    if (this.saveTimer >= 0) {
      clearTimeout(this.saveTimer);
      this.saveTimer = -1;
    }
    if (!this.dirty || this.page === undefined) {
      return;
    }
    try {
      this.page.save();
      this.dirty = false;
      const id = this.currentPageId();
      this.reloadPages();
      this.bumpThumb(id);
      this.onStateChanged();
      this.onSaved();
    } catch (e) {
      this.fail('save page', e as Error);
    }
  }

  close(): void {
    HandwritingEdits.editors.delete(this);
    this.saveNow();
    if (this.changedSinceOpen) {
      this.checkpointVersions();
    }
    this.changedSinceOpen = false;
    this.page = undefined;
    this.notebook = undefined;
    this.strokes = [];
    this.canvas.detach();
  }

  // Version history (ORG-12)

  /** The versions of the notebook's pages. */
  versionSource(): VersionSource | null {
    return this.notebook === undefined ? null : new NotebookVersionSource(this.notebook);
  }

  /** A page was restored from version history: shows the change, on that page. */
  pageRestored(pageId: string): void {
    this.refreshPages();
    this.bumpThumb(pageId);
    if (pageId === this.currentPageId()) {
      this.pullRemoteStrokes();
    } else if (pageId.length > 0) {
      this.openPageById(pageId);
    }
  }

  /** Saves a version of every page changed since its newest version; when the notebook closes. */
  private checkpointVersions(): void {
    try {
      this.notebook?.checkpointPages();
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'checkpointPages failed: %{public}s', (e as Error).message);
    }
  }

  /** Reloads the page list (after a lock, a whiteboard page or a planner change). */
  refreshPages(): void {
    const currentId = this.currentPageId();
    try {
      this.reloadPages();
      this.pageIndex = this.indexOfPage(currentId, this.pageIndex);
    } catch (e) {
      this.fail('reload pages', e as Error);
    }
    this.onStateChanged();
  }

  /**
   * Copy to notes (flow 14, core/ai-view-sources): the view went on a page as one undo step. On the
   * open page its change is drawn; on a new page the list reloads and that page opens.
   */
  applyViewCopy(copy: AiViewCopy): void {
    if (copy.newPage || copy.pageId !== this.currentPageId()) {
      this.refreshPages();
      this.openPageAt(this.indexOfPage(copy.pageId, this.pageIndex));
      return;
    }
    this.apply(copy.change);
  }

  /** The page before (-1) or after (1) the open one, or '' at either end. */
  neighborPageId(direction: number): string {
    const i = this.pageIndex + (direction < 0 ? -1 : 1);
    return i >= 0 && i < this.pages.length ? this.pages[i].id : '';
  }

  /** Pages the notebook changed outside the page's undo (insert space, items moved across pages). */
  private pagesChanged(ids: string[]): void {
    const current = this.currentPageId();
    this.refreshPages();
    ids.forEach((id: string) => this.bumpThumb(id));
    if (ids.indexOf(current) >= 0) {
      // Saves first, then reads the page back with the moved items.
      this.dirty = true;
      this.openPageAt(this.pageIndex);
    }
  }

  /** Opens the page with this id, if it is in the notebook. */
  openPageById(pageId: string): boolean {
    const index = this.pages.findIndex((p: PageSummary) => p.id === pageId);
    if (index < 0) {
      return false;
    }
    this.openPageAt(index);
    return true;
  }

  // Thumbnails (PAG-08). The core writes an SVG preview on save; Image shows it from a cache file.

  /** Bumped each time a page's thumbnail has to be made again; part of its file name. */
  thumbnailVersion(pageId: string): number {
    return this.thumbVersions.get(pageId) ?? 0;
  }

  thumbnailUri(pageId: string): string {
    const book = this.notebook;
    if (book === undefined) {
      return '';
    }
    const version = this.thumbVersions.get(pageId) ?? 0;
    const path = `${this.thumbDir}/${pageId}-${version}.svg`;
    try {
      if (!fileIo.accessSync(path)) {
        if (!fileIo.accessSync(this.thumbDir)) {
          fileIo.mkdirSync(this.thumbDir, true);
        }
        // The preview names its pictures relative to the notebook; the copy here carries them along.
        const svg = inlinePictures(book.pageSvg(pageId), (src: string) => book.assetPath(src));
        if (svg.length === 0) {
          return '';
        }
        const file = fileIo.openSync(path, fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC);
        fileIo.writeSync(file.fd, svg);
        fileIo.closeSync(file);
      }
      return `file://${path}`;
    } catch (e) {
      hilog.warn(DOMAIN, TAG, 'thumbnail for %{public}s failed: %{public}s', pageId, describe(e as Error));
      return '';
    }
  }

  // Internals

  private apply(change: PageChange): void {
    const m4 = changeM4(change);
    if (change.added.length === 0 && change.removed.length === 0 && m4.addedObjects.length === 0 &&
      m4.removedObjects.length === 0) {
      this.onStateChanged();
      return;
    }
    this.merge(change);
    this.edited();
  }

  private canvasChanged(change: PageChangeM4): void {
    if (change.added.length === 0 && change.removed.length === 0 && change.addedObjects.length === 0 &&
      change.removedObjects.length === 0) {
      this.onStrokesChanged();
      this.onStateChanged();
      return;
    }
    this.mergeStrokes(change);
    this.edited();
  }

  private merge(change: PageChange): void {
    this.canvas.mergeObjects(changeM4(change));
    this.mergeStrokes(change);
  }

  private mergeStrokes(change: PageChange): void {
    // Put replacements where the first removed stroke was, so a moved or split stroke keeps its
    // place in the drawing order.
    let at = this.strokes.length;
    if (change.removed.length > 0) {
      const first = this.strokes.findIndex((s: StrokeView) => change.removed.indexOf(s.id) >= 0);
      if (first >= 0) {
        at = first;
      }
    }
    // A stroke that is already shown is replaced, never drawn twice.
    const addedIds = change.added.map((s: StrokeView) => s.id);
    const kept = this.strokes.filter((s: StrokeView) =>
      change.removed.indexOf(s.id) < 0 && addedIds.indexOf(s.id) < 0);
    at = Math.min(at, kept.length);
    this.strokes = kept.slice(0, at).concat(change.added).concat(kept.slice(at));
  }

  /**
   * M9: another window changed this notebook. The windows share the core's page, so the strokes
   * and objects are read again; then the page list catches up.
   */
  followOtherWindow(): void {
    const page = this.page;
    if (page !== undefined) {
      try {
        this.strokes = page.strokes();
        this.canvas.reloadObjects();
        this.bumpThumb(this.currentPageId());
      } catch (e) {
        this.fail('follow other window', e as Error);
      }
    }
    this.pullRemote();
  }

  private edited(): void {
    this.fitEndless();
    WindowSync.post(windowKey(this.notebookId), this.token);
    // The page's handwriting is read for search again once writing stops (flow 5).
    HandwritingEdits.edited(this.notebookId);
    this.dirty = true;
    this.changedSinceOpen = true;
    if (this.saveTimer >= 0) {
      clearTimeout(this.saveTimer);
    }
    this.saveTimer = setTimeout(() => {
      this.saveTimer = -1;
      this.saveNow();
    }, SAVE_DELAY_MS);
    this.onStrokesChanged();
    this.onStateChanged();
  }

  private reloadPages(): void {
    // Every page action reads the page list back after it changed the notebook.
    this.changedSinceOpen = true;
    if (this.notebook !== undefined) {
      this.pages = this.notebook.pages();
      try {
        this.deletedPages = this.notebook.deletedPages();
      } catch (e) {
        this.deletedPages = [];
      }
      try {
        this.papers = readPapers(this.notebook);
        this.direction = readDirection(this.notebook);
      } catch (e) {
        this.fail('read paper', e as Error);
      }
    }
  }

  // Paper options and notebook settings (flow 2)

  get hasPaper(): boolean {
    return hasPaperCalls(this.notebook);
  }

  paperOf(pageId: string): PagePaper {
    const p = this.papers.get(pageId);
    if (p !== undefined) {
      return p;
    }
    const page = this.pages.find((s: PageSummary) => s.id === pageId);
    return plainPaper(page === undefined ? 'blank' : page.template);
  }

  /** The paper a page added at `at` gets: the notebook's paper, or the page before. */
  newPagePaper(at: number): PagePaper {
    const book = this.notebook;
    if (book !== undefined && hasPaperCalls(book)) {
      try {
        return book.newPagePaper(at);
      } catch (e) {
        this.fail('read paper', e as Error);
      }
    }
    const near = this.pages[Math.max(0, Math.min(this.pages.length, at) - 1)];
    return plainPaper(near === undefined ? 'lined' : near.template);
  }

  /** Adds a page of `paper`; with `useForNew` it also becomes the paper for new pages. */
  addPageWith(at: number, paper: PagePaper, useForNew: boolean): void {
    const book = this.notebook;
    if (book === undefined) {
      return;
    }
    if (!hasPaperCalls(book)) {
      this.addPage(at, paper.template);
      return;
    }
    this.saveNow();
    try {
      if (useForNew) {
        book.setPageDefaults(copyPaper(paper));
      }
      const added = book.addPageWith(at, copyPaper(paper));
      this.reloadPages();
      this.openPageAt(this.indexOfPage(added.id, at));
    } catch (e) {
      this.fail('add page', e as Error);
    }
  }

  /** "Change paper": template and color; the ink stays where it is. */
  setPaper(pageId: string, template: string, color: string): void {
    const book = this.notebook;
    if (book === undefined) {
      return;
    }
    if (!hasPaperCalls(book)) {
      this.setTemplate(pageId, template);
      return;
    }
    try {
      book.setPagePaper(pageId, template, color);
      this.reloadPages();
      this.bumpThumb(pageId);
    } catch (e) {
      this.fail('change paper', e as Error);
    }
    this.onStrokesChanged();
    this.onStateChanged();
  }

  pageDefaults(): PagePaper | null {
    const book = this.notebook;
    return book !== undefined && hasPaperCalls(book) ? book.pageDefaults() : null;
  }

  setPageDefaults(paper: PagePaper | null): void {
    try {
      const book = this.notebook;
      if (book !== undefined && hasPaperCalls(book)) {
        book.setPageDefaults(paper === null ? null : copyPaper(paper));
      }
    } catch (e) {
      this.fail('set paper for new pages', e as Error);
    }
    this.onStateChanged();
  }

  setRightToLeft(rtl: boolean): void {
    const book = this.notebook;
    if (book === undefined || typeof book.setDirection !== 'function' || (this.direction === 'rtl') === rtl) {
      return;
    }
    this.saveNow();
    try {
      book.setDirection(rtl ? 'rtl' : 'ltr');
      this.reloadPages();
      this.pages.forEach((p: PageSummary) => this.bumpThumb(p.id));
    } catch (e) {
      this.fail('set direction', e as Error);
    }
    this.onStrokesChanged();
    this.onStateChanged();
  }

  /** Reads the headings in the handwriting again (the pages panel opens). */
  refreshHeadings(): void {
    try {
      this.saveNow();
      this.headings = readHeadings(this.notebook);
    } catch (e) {
      this.fail('read headings', e as Error);
    }
    this.onStateChanged();
  }

  /** Grows the open endless page under its ink (after each edit). */
  private fitEndless(): void {
    const id = this.currentPageId();
    const book = this.notebook;
    const p = this.papers.get(id);
    if (book === undefined || p === undefined || p.size !== 'endless-v') {
      return;
    }
    try {
      if (book.fitEndlessPage(id, false) !== null) {
        this.pagesChanged([id]);
      }
    } catch (e) {
      this.fail('grow page', e as Error);
    }
  }

  /** Trims an endless page back to its ink when it is left. */
  private trimEndless(id: string): void {
    const book = this.notebook;
    const p = this.papers.get(id);
    if (book === undefined || p === undefined || p.size !== 'endless-v') {
      return;
    }
    try {
      if (book.fitEndlessPage(id, true) !== null) {
        this.reloadPages();
        this.bumpThumb(id);
      }
    } catch (e) {
      this.fail('trim page', e as Error);
    }
  }

  private currentPageId(): string {
    const page = this.currentPage;
    return page === undefined ? '' : page.id;
  }

  private indexOfPage(id: string, fallback: number): number {
    const index = this.pages.findIndex((p: PageSummary) => p.id === id);
    return index >= 0 ? index : Math.max(0, Math.min(this.pages.length - 1, fallback));
  }

  private bumpThumb(pageId: string): void {
    const old = this.thumbVersions.get(pageId) ?? 0;
    this.thumbVersions.set(pageId, old + 1);
    const oldPath = `${this.thumbDir}/${pageId}-${old}.svg`;
    try {
      if (fileIo.accessSync(oldPath)) {
        fileIo.unlinkSync(oldPath);
      }
    } catch (e) {
      // A stale thumbnail in the cache is harmless.
    }
  }

  private fail(what: string, e: Error): void {
    const message = describe(e);
    hilog.error(DOMAIN, TAG, '%{public}s failed: %{public}s', what, message);
    this.onError(`Could not ${what}`);
  }
}

/** The key other windows of a notebook listen on. */
export function windowKey(notebookId: string): string {
  return `notebook:${notebookId}`;
}
