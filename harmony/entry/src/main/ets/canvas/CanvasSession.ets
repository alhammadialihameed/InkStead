// SPDX-License-Identifier: GPL-3.0-or-later

import {
  Affine,
  CoreBytes,
  InkNotebook,
  InkPage,
  InkPoint,
  PageChange,
  PageSummary,
  Rect,
  VideoTime,
  WatercolorPaint
} from 'libinkstead_ohos.so';
import { StickyNote, stickyShownRect } from './StickyNote';
import {
  CanvasNotebook,
  canvasNotebookOf,
  CanvasObject,
  CanvasPage,
  canvasPageOf,
  CanvasTool,
  changeM4,
  CommitOptions,
  CommitResult,
  emptyChange,
  emptySelection,
  EraseFilter,
  LayerInfo,
  Measurement,
  OutlineItem,
  PageChangeM4,
  PageSummaryM4,
  PenStyle,
  SelectKinds,
  Selection,
  ShapeFit,
  SnapResult,
  StrokeViewM4
} from './CanvasApi';
import { fragmentSvg } from './CanvasBridge';
import { layerReadOnly } from './CanvasObjects';
import { activeLayerOf } from './LayerModel';

/**
 * The M4 side of an open notebook page: objects, layers, the outline and every call that edits
 * them. It holds no UI and catches every core error (reported through onError), like the
 * EditorController it belongs to. Stroke changes go back to the controller through onChange, so
 * the stroke list and the object list always move together, also on undo.
 */
export class CanvasSession {
  page: CanvasPage | undefined = undefined;
  book: CanvasNotebook | undefined = undefined;
  pageId: string = '';
  objects: CanvasObject[] = [];
  layers: LayerInfo[] = [];
  outline: OutlineItem[] = [];
  activeLayer: string = '';
  readMode: boolean = false;
  pageLocked: boolean = false;
  pageKind: string = 'paper';

  /** Strokes and objects changed; the controller merges the strokes and redraws. */
  /** Called just before another page opens, while this one is still attached (shapes T10). */
  onLeavingPage: () => void = () => {
  };
  onChange: (change: PageChangeM4) => void = () => {
  };
  /** Layers, outline, read mode or the page lock changed. */
  onMeta: () => void = () => {
  };
  onError: (what: string, e: Error) => void = () => {
  };
  /** Pages changed outside the open page's undo (insert space, items moved to another page). */
  onPagesChanged: (pageIds: string[]) => void = () => {
  };

  /** True when the core (or the stub) has the M4 API. */
  get available(): boolean {
    return this.page !== undefined;
  }

  attachBook(book: InkNotebook | undefined): void {
    this.book = canvasNotebookOf(book);
    this.readMode = this.call('read mode', () => this.book !== undefined && this.book.openInRead(), false);
    this.reloadOutline();
  }

  /** A page was opened: objects, layers and the page's lock and kind. */
  attachPage(page: InkPage | undefined, summary: PageSummary | undefined): void {
    this.page = canvasPageOf(page);
    this.pageId = summary === undefined ? '' : summary.id;
    const s = summary as PageSummaryM4 | undefined;
    this.pageLocked = s !== undefined && s.locked === true;
    this.pageKind = s !== undefined && s.kind === 'whiteboard' ? 'whiteboard' : 'paper';
    this.objects = this.call('load objects', () => this.page === undefined ? [] : this.page.objects(), []);
    this.reloadLayers();
  }

  detach(): void {
    this.page = undefined;
    this.objects = [];
  }

  // Merging changes (also used for undo, redo and remote changes)

  mergeObjects(change: PageChangeM4): void {
    if (change.addedObjects.length === 0 && change.removedObjects.length === 0) {
      return;
    }
    // An object that changed keeps its place in the list; new ones go at the end.
    const next: CanvasObject[] = [];
    for (const o of this.objects) {
      const replaced = change.addedObjects.find((a: CanvasObject) => a.id === o.id);
      if (replaced !== undefined) {
        next.push(replaced);
      } else if (change.removedObjects.indexOf(o.id) < 0) {
        next.push(o);
      }
    }
    for (const a of change.addedObjects) {
      if (next.find((o: CanvasObject) => o.id === a.id) === undefined) {
        next.push(a);
      }
    }
    this.objects = next;
  }

  objectById(id: string): CanvasObject | undefined {
    return this.objects.find((o: CanvasObject) => o.id === id);
  }

  // Ink

  commit(style: PenStyle, points: InkPoint[], opts: CommitOptions): CommitResult | undefined {
    const page = this.page;
    if (page === undefined || points.length === 0) {
      return undefined;
    }
    try {
      const result = page.commit(style, points, opts);
      result.change = changeM4(result.change);
      this.emit(result.change);
      return result;
    } catch (e) {
      this.onError('add stroke', e as Error);
      return undefined;
    }
  }

  addShape(style: PenStyle, fit: ShapeFit): PageChangeM4 {
    return this.edit('add shape', (p: CanvasPage) => p.addShape(style, fit));
  }

  /** A panel shape as the page draws it: a wave started on coordinate axes lies on them (PEN-33). */
  fitShapeToPage(fit: ShapeFit): ShapeFit {
    const page = this.page;
    if (page === undefined || typeof page.fitShapeToPage !== 'function') {
      return fit;
    }
    return this.call('fit shape', () => page.fitShapeToPage(fit), fit);
  }

  /** A shape stroke takes the shape of a handle drag, in one undo step (PEN-33 T11). */
  reshape(id: string, fit: ShapeFit): PageChangeM4 {
    return this.edit('reshape', (p: CanvasPage) => p.reshape(id, fit));
  }

  /** How to draw watercolor stroke `id` (PEN-34); undefined for any other stroke or without a core. */
  watercolorPaint(id: string, darkPage: boolean, eInk: boolean): WatercolorPaint | undefined {
    const page = this.page;
    if (page === undefined || typeof page.watercolorPaint !== 'function') {
      return undefined;
    }
    return this.call('watercolor', () => {
      const p = page.watercolorPaint(id, darkPage, eInk);
      return p === null ? undefined : p;
    }, undefined);
  }

  /**
   * Circle to lasso (PEN-35): what the held loop `points` (page pt, flat) selects by the lasso's rule;
   * undefined when it is no loop, holds nothing or the tool doesn't allow it.
   */
  circleToLasso(tool: CanvasTool, fillMode: boolean, points: number[], kinds: SelectKinds): Selection | undefined {
    const page = this.page;
    if (page === undefined || typeof page.circleToLasso !== 'function') {
      return undefined;
    }
    return this.call('circle to lasso', () => {
      const sel = page.circleToLasso(tool, fillMode, points, true, kinds);
      return sel === null || sel.strokes.length + sel.objects.length === 0 ? undefined : sel;
    }, undefined);
  }

  measure(ids: string[], scale: number): Measurement | undefined {
    return this.call('measure', () => {
      const m = this.page === undefined ? undefined : this.page.measure(ids, scale);
      return m === null ? undefined : m;
    }, undefined);
  }

  // Objects

  addObject(json: string): CanvasObject | undefined {
    const page = this.page;
    if (page === undefined) {
      return undefined;
    }
    try {
      const o = page.addObject(json);
      this.emit({ added: [], removed: [], addedObjects: [o], removedObjects: [] });
      return o;
    } catch (e) {
      this.onError('add object', e as Error);
      return undefined;
    }
  }

  updateObject(id: string, patch: string): PageChangeM4 {
    return this.edit('change object', (p: CanvasPage) => p.updateObject(id, patch));
  }

  objectText(id: string, cell: string | undefined): string {
    return this.call('read text', () => this.page === undefined ? '' : this.page.objectText(id, cell ?? null), '');
  }

  /** One edit of a text box or table cell, merged per character in the core (PAG-15). */
  editText(id: string, cell: string | undefined, start: number, len: number, text: string): void {
    const page = this.page;
    if (page === undefined) {
      return;
    }
    try {
      page.editObjectText(id, cell ?? null, start, len, text);
      this.refreshObject(id);
    } catch (e) {
      this.onError('edit text', e as Error);
    }
  }

  /** Where a video playing on the page is (PAG-27); null when none plays. */
  setVideoPlaying(media: string | null, atMs: number): void {
    const page = this.page;
    if (page !== undefined) {
      this.call('video time', () => {
        page.setVideoPlaying(media, Math.max(0, atMs));
        return true;
      }, false);
    }
  }

  /** The video time of the ink at a page point (PAG-27). */
  videoTimeAt(x: number, y: number, r: number): VideoTime | undefined {
    const page = this.page;
    if (page === undefined) {
      return undefined;
    }
    const t = this.call('video time at', () => page.videoTimeAt(x, y, r), null);
    return t === null || t === undefined ? undefined : t;
  }

  /** Ungroup on a sticky note (PAG-26). */
  ungroupSticky(id: string): PageChangeM4 {
    return this.edit('ungroup', (p: CanvasPage) => p.ungroupSticky(id));
  }

  /** Ticks or unticks a checkbox (PAG-17). */
  toggleCheckbox(id: string): PageChangeM4 {
    return this.edit('tick', (p: CanvasPage) => p.toggleCheckbox(id));
  }

  tableEdit(id: string, op: string, index: number, to: number): PageChangeM4 {
    return this.edit('edit table', (p: CanvasPage) => p.tableEdit(id, op, index, to));
  }

  tableMarkdown(id: string): string {
    return this.call('copy table', () => this.page === undefined ? '' : this.page.tableMarkdown(id), '');
  }

  tableTsv(id: string): string {
    return this.call('copy table', () => this.page === undefined ? '' : this.page.tableTsv(id), '');
  }

  connect(fromId: string, fromAnchor: string, fx: number, fy: number, toId: string, toAnchor: string, tx: number,
    ty: number, route: string, heads: string): CanvasObject | undefined {
    const page = this.page;
    if (page === undefined) {
      return undefined;
    }
    try {
      const o = page.connect({ objectId: fromId.length > 0 ? fromId : null, anchor: fromAnchor, x: fx, y: fy },
        { objectId: toId.length > 0 ? toId : null, anchor: toAnchor, x: tx, y: ty }, route, heads);
      this.emit({ added: [], removed: [], addedObjects: [o], removedObjects: [] });
      return o;
    } catch (e) {
      this.onError('connect', e as Error);
      return undefined;
    }
  }

  /** The nearest anchor of an object or shape within `reach`, as [name, x, y], or undefined. */
  nearestAnchor(id: string, x: number, y: number, reach: number): string[] | undefined {
    const anchors = this.call('anchors', () => this.page === undefined ? [] : this.page.anchors(id), []);
    let best: string[] | undefined = undefined;
    let bestD = reach;
    for (const a of anchors) {
      const d = Math.hypot(a.x - x, a.y - y);
      if (d <= bestD) {
        bestD = d;
        best = [a.name, `${a.x}`, `${a.y}`];
      }
    }
    return best;
  }

  mermaid(sel: Selection): string {
    return this.call('copy as Mermaid', () => this.page === undefined ? '' : this.page.mermaid(sel), '');
  }

  // Selecting

  select(polygon: number[], kinds: SelectKinds): Selection {
    return this.call('select', () => this.page === undefined ? emptySelection() :
      this.page.select(polygon, true, kinds), emptySelection());
  }

  selectRect(rect: Rect, kinds: SelectKinds): Selection {
    return this.call('select', () => this.page === undefined ? emptySelection() :
      this.page.selectRect(rect, false, kinds), emptySelection());
  }

  hit(x: number, y: number, r: number): Selection {
    return this.call('select', () => this.page === undefined ? emptySelection() : this.page.hit(x, y, r),
      emptySelection());
  }

  mirrorGroup(id: string): Selection {
    return this.call('select mirror group', () => this.page === undefined ? emptySelection() :
      this.page.mirrorGroup(id), emptySelection());
  }

  /** Objects hit at a point, topmost first, without the core (for taps on tape, links, checkboxes). */
  objectsAt(x: number, y: number): CanvasObject[] {
    const out: CanvasObject[] = [];
    for (let i = this.objects.length - 1; i >= 0; i--) {
      const o = this.objects[i];
      const h = o.h < 0 ? 24 : o.h;
      const note = StickyNote.of(o);
      if (note !== undefined) {
        // A note shows its open box, or the small square when folded (PAG-26).
        const r = stickyShownRect(o, note);
        if (x >= r[0] && x <= r[0] + r[2] && y >= r[1] && y <= r[1] + r[3]) {
          out.push(o);
        }
        continue;
      }
      if (x >= o.x && x <= o.x + o.w && y >= o.y && y <= o.y + h) {
        out.push(o);
      }
    }
    return out;
  }

  // Arranging

  transform(sel: Selection, m: Affine): PageChangeM4 {
    return this.edit('move selection', (p: CanvasPage) => p.transformItems(sel, m));
  }

  reorder(sel: Selection, op: string): PageChangeM4 {
    return this.edit('arrange', (p: CanvasPage) => p.reorder(sel, op));
  }

  group(sel: Selection): string {
    const page = this.page;
    if (page === undefined) {
      return '';
    }
    try {
      const id = page.group(sel);
      this.reloadObjects();
      return id;
    } catch (e) {
      this.onError('group', e as Error);
      return '';
    }
  }

  ungroup(id: string): PageChangeM4 {
    return this.edit('ungroup', (p: CanvasPage) => p.ungroup(id));
  }

  setLocked(sel: Selection, locked: boolean): PageChangeM4 {
    return this.edit('lock', (p: CanvasPage) => p.setLocked(sel, locked));
  }

  setStyle(sel: Selection, color: string | undefined, width: number | undefined): PageChangeM4 {
    return this.edit('change style', (p: CanvasPage) => p.setStyle(sel, color ?? null, width ?? null));
  }

  moveToLayer(sel: Selection, layerId: string): PageChangeM4 {
    return this.edit('move to layer', (p: CanvasPage) => p.moveToLayer(sel, layerId));
  }

  snap(sel: Selection, dx: number, dy: number, grid: boolean, objects: boolean): SnapResult {
    const none: SnapResult = { dx: dx, dy: dy, guides: [] };
    return this.call('snap', () => this.page === undefined ? none : this.page.snap(sel, dx, dy, grid, objects), none);
  }

  align(sel: Selection, how: string): PageChangeM4 {
    return this.edit('align', (p: CanvasPage) => p.align(sel, how));
  }

  distribute(sel: Selection, axis: string): PageChangeM4 {
    return this.edit('distribute', (p: CanvasPage) => p.distribute(sel, axis));
  }

  straighten(sel: Selection): PageChangeM4 {
    return this.edit('straighten', (p: CanvasPage) => p.straighten(sel));
  }

  reflow(sel: Selection, width: number, rtl: boolean | undefined): PageChangeM4 {
    return this.edit('reflow', (p: CanvasPage) => p.reflow(sel, width, rtl ?? null));
  }

  restyle(sel: Selection, amount: number): PageChangeM4 {
    return this.edit('restyle', (p: CanvasPage) => p.restyle(sel, amount));
  }

  restoreOriginal(sel: Selection): PageChangeM4 {
    return this.edit('restore original', (p: CanvasPage) => p.restoreOriginal(sel));
  }

  restylePreview(sel: Selection, amount: number): StrokeViewM4[] {
    return this.call('preview restyle', () => this.page === undefined ? [] : this.page.restylePreview(sel, amount),
      []);
  }

  // Erasing (PEN-10, PEN-11)

  erase(path: InkPoint[], radius: number, partial: boolean, filter: EraseFilter): PageChangeM4 {
    return this.edit('erase', (p: CanvasPage) => partial ? p.erasePartialFiltered(path, radius, filter) :
      p.eraseStrokesFiltered(path, radius, filter));
  }

  eraseAll(filter: EraseFilter): PageChangeM4 {
    return this.edit('erase', (p: CanvasPage) => p.eraseAll(filter));
  }

  countMatching(filter: EraseFilter): number {
    return this.call('count', () => this.page === undefined ? 0 : this.page.countMatching(filter), 0);
  }

  // Clipboard

  copy(sel: Selection): string {
    return this.call('copy', () => this.page === undefined ? '' : this.page.copy(sel), '');
  }

  paste(fragment: string, x: number, y: number): PageChangeM4 {
    return this.edit('paste', (p: CanvasPage) => p.paste(fragment, x, y));
  }

  fragmentSvg(fragment: string): string {
    return this.call('copy as SVG', () => fragment.length === 0 ? '' : fragmentSvg(fragment), '');
  }

  contentBounds(): Rect | undefined {
    return this.call('content bounds', () => this.page === undefined ? undefined : this.page.contentBounds(),
      undefined);
  }

  // Across pages (PEN-25, PEN-13 step 2)

  /** Inserts (or removes, with a negative dy) space below y; overflow moves to the next page. */
  insertSpace(y: number, dy: number, pushToNext: boolean): void {
    const book = this.book;
    if (book === undefined || this.pageId.length === 0) {
      return;
    }
    try {
      this.onPagesChanged(book.insertSpace(this.pageId, y, dy, pushToNext));
    } catch (e) {
      this.onError('insert space', e as Error);
    }
  }

  /** Moves the selection to another page with a transform (dragged past the page edge). */
  moveItemsTo(sel: Selection, toPage: string, m: Affine): void {
    const book = this.book;
    if (book === undefined || this.pageId.length === 0) {
      return;
    }
    try {
      book.moveItems(this.pageId, sel, toPage, m);
      this.onPagesChanged([this.pageId, toPage]);
    } catch (e) {
      this.onError('move to page', e as Error);
    }
  }

  // Layers (PEN-20)

  reloadLayers(): void {
    const book = this.book;
    this.layers = this.call('load layers', () => book === undefined || this.pageId.length === 0 ? [] :
      book.layers(this.pageId), []);
    const active = activeLayerOf(this.layers, this.activeLayer);
    if (active !== this.activeLayer) {
      this.setActiveLayer(active);
    }
    this.onMeta();
  }

  setActiveLayer(id: string): void {
    this.activeLayer = id;
    const page = this.page;
    if (page !== undefined && id.length > 0) {
      this.call('set layer', () => {
        page.setActiveLayer(id);
        return true;
      }, false);
    }
    this.onMeta();
  }

  /** True when new ink would land on a hidden or locked layer. */
  activeLayerBlocked(): boolean {
    return layerReadOnly(this.layers, this.activeLayer);
  }

  layerAction(what: string, action: (b: CanvasNotebook) => void): void {
    const book = this.book;
    if (book === undefined) {
      return;
    }
    try {
      action(book);
    } catch (e) {
      this.onError(what, e as Error);
    }
    this.reloadLayers();
  }

  // Page lock and read mode (PAG-20)

  setPageLocked(locked: boolean): void {
    const book = this.book;
    if (book === undefined || this.pageId.length === 0) {
      return;
    }
    try {
      book.setPageLocked(this.pageId, locked);
      this.pageLocked = locked;
    } catch (e) {
      this.onError('lock page', e as Error);
    }
    this.onMeta();
  }

  /** How the pages follow each other (PAG-09): 'vertical' (default) or 'horizontal'. */
  pageFlow(): string {
    const book = this.book;
    if (book === undefined || book.pageFlow === undefined) {
      return 'vertical';
    }
    return this.call('page flow', () => book.pageFlow !== undefined ? book.pageFlow() : 'vertical', 'vertical');
  }

  setPageFlow(flow: string): void {
    this.call('set page flow', () => {
      this.book?.setPageFlow?.(flow);
      return true;
    }, false);
  }

  setOpenInRead(read: boolean): void {
    this.call('open in read mode', () => {
      this.book?.setOpenInRead(read);
      return true;
    }, false);
  }

  // Outline (PAG-11)

  reloadOutline(): void {
    const book = this.book;
    this.outline = this.call('load outline', () => book === undefined ? [] : book.outline(), []);
    this.onMeta();
  }

  outlineAction(what: string, action: (b: CanvasNotebook) => void): void {
    const book = this.book;
    if (book === undefined) {
      return;
    }
    try {
      action(book);
    } catch (e) {
      this.onError(what, e as Error);
    }
    this.reloadOutline();
  }

  // Assets

  addAsset(bytes: CoreBytes, ext: string): string {
    const book = this.book;
    if (book === undefined) {
      return '';
    }
    try {
      return book.addAsset(bytes, ext);
    } catch (e) {
      this.onError('add image', e as Error);
      return '';
    }
  }

  assetPath(src: string): string {
    return this.call('find image', () => this.book === undefined ? '' : this.book.assetPath(src), '');
  }

  // Internals

  reloadObjects(): void {
    this.objects = this.call('load objects', () => this.page === undefined ? [] : this.page.objects(), this.objects);
    this.onChange(emptyChange());
  }

  private refreshObject(id: string): void {
    const page = this.page;
    if (page === undefined) {
      return;
    }
    const fresh = page.objects().find((o: CanvasObject) => o.id === id);
    if (fresh !== undefined) {
      this.emit({ added: [], removed: [], addedObjects: [fresh], removedObjects: [] });
    }
  }

  private edit(what: string, action: (p: CanvasPage) => PageChange): PageChangeM4 {
    const page = this.page;
    if (page === undefined) {
      return emptyChange();
    }
    try {
      const change = changeM4(action(page));
      this.emit(change);
      return change;
    } catch (e) {
      this.onError(what, e as Error);
      return emptyChange();
    }
  }

  private emit(change: PageChangeM4): void {
    this.mergeObjects(change);
    this.onChange(change);
  }

  private call<T>(what: string, action: () => T, fallback: T): T {
    try {
      return action();
    } catch (e) {
      this.onError(what, e as Error);
      return fallback;
    }
  }
}
