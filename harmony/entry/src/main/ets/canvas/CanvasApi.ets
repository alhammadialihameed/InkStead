// SPDX-License-Identifier: GPL-3.0-or-later

import {
  Affine,
  Anchor,
  VideoTime,
  ArtPath,
  ArtText,
  CanvasObject,
  CommitOptions,
  CommitResult,
  ConnectorEnd,
  CoreBytes,
  DaySlot,
  EraseFilter,
  Hotspot,
  InkBlockInfo,
  InkLibrary,
  InkNotebook,
  InkPage,
  InkPoint,
  LayerInfo,
  LibraryItem,
  LineStyle,
  LinkRef,
  LinkTarget,
  Measurement,
  MirrorAxis,
  ObjectKind,
  OutlineItem,
  PageChange,
  PageSummary,
  PenStyle,
  PenToolM4,
  PlannerSpec,
  Rect,
  RulerPose,
  SelectKinds,
  Selection,
  ShapeFit,
  SnapResult,
  Sticker,
  StickerPack,
  StrokeView,
  TemplateArt,
  WatercolorPaint
} from 'libinkstead_ohos.so';

// The M4 part of the core's API (pen and canvas), as the core exports it through napi-ohos:
// camelCase names and lowercase string enums, the same as the M4 block of index.d.ts. The
// in-memory stub (core/StubCore.ets) implements all of it.

// Types the core's M4 block of index.d.ts declares are re-exported from there, so the app, the stub
// and the native core share one nominal type each (ArkTS has no structural typing).
export {
  Anchor,
  ArtPath,
  ArtText,
  CanvasObject,
  CommitOptions,
  CommitResult,
  ConnectorEnd,
  DaySlot,
  EraseFilter,
  Hotspot,
  InkBlockInfo,
  LayerInfo,
  LineStyle,
  LinkTarget,
  Measurement,
  MirrorAxis,
  ObjectKind,
  OutlineItem,
  PenStyle,
  PlannerSpec,
  RulerPose,
  SelectKinds,
  Selection,
  ShapeFit,
  SnapResult,
  Sticker,
  StickerPack,
  TemplateArt
};

/** PenTool plus the M4 pens. Older cores draw the new ones as ballpoint. */
export type CanvasTool = PenToolM4;
/** StrokeView with the M4 fields (layer, z, fill, pattern, mirror and group). */
export type StrokeViewM4 = StrokeView;
/** PageChange with the objects the core adds and removes. */
export type PageChangeM4 = PageChange;
/** PageSummary with kind, lock and planner date. */
export type PageSummaryM4 = PageSummary;

/** InkPage, M4 methods. */
export interface CanvasPage {
  commit(style: PenStyle, points: InkPoint[], opts: CommitOptions): CommitResult;
  addShape(style: PenStyle, fit: ShapeFit): PageChangeM4;
  /** PEN-33: a panel shape fitted to the page (a wave started on axes lies on them). */
  fitShapeToPage(fit: ShapeFit): ShapeFit;
  /** PEN-33: a shape stroke takes the shape of a handle drag. One undo step. */
  reshape(id: string, fit: ShapeFit): PageChangeM4;
  /** PEN-34: how to draw watercolor stroke `id`; null for any other stroke. */
  watercolorPaint(id: string, darkPage: boolean, eInk: boolean): WatercolorPaint | null;
  /** PEN-35: what a held closed loop selects by the lasso's rule; null: hold to shape goes on. */
  circleToLasso(tool: PenToolM4, fillMode: boolean, points: number[], mostly: boolean,
    kinds: SelectKinds): Selection | null;
  measure(ids: string[], scale: number): Measurement | null;
  objects(): CanvasObject[];
  objectsIn(rect: Rect): CanvasObject[];
  strokesIn(rect: Rect): StrokeViewM4[];
  addObject(json: string): CanvasObject;
  /** RFC 7386 merge patch. */
  updateObject(id: string, patch: string): PageChangeM4;
  objectText(id: string, cell: string | null | undefined): string;
  /** cell: 'rowId:colId' of a table cell (the key in `cells`). */
  editObjectText(id: string, cell: string | null | undefined, start: number, len: number, text: string): PageChangeM4;
  /** insertRow, insertCol, deleteRow, deleteCol, moveRow or moveCol */
  tableEdit(id: string, op: string, index: number, to: number): PageChangeM4;
  tableMarkdown(id: string): string;
  tableTsv(id: string): string;
  toggleCheckbox(id: string): PageChangeM4;
  /** Ungroup on a sticky note (PAG-26): its text and pictures loose objects, its ink loose ink. */
  ungroupSticky(id: string): PageChangeM4;
  /** A video on the page plays from atMs, or none plays (null): ink written meanwhile is tied to it (PAG-27). */
  setVideoPlaying(media: string | null, atMs: number): void;
  /** The video time of the ink at a page point (PAG-27). */
  videoTimeAt(x: number, y: number, r: number): VideoTime | null | undefined;
  anchors(id: string): Anchor[];
  connect(from: ConnectorEnd, to: ConnectorEnd, route: string, heads: string): CanvasObject;
  mermaid(sel: Selection): string;
  select(polygon: number[], mostly: boolean, kinds: SelectKinds): Selection;
  selectRect(rect: Rect, mostly: boolean, kinds: SelectKinds): Selection;
  hit(x: number, y: number, r: number): Selection;
  mirrorGroup(id: string): Selection;
  transformItems(sel: Selection, m: Affine): PageChangeM4;
  /** front, back, forward or backward */
  reorder(sel: Selection, op: string): PageChangeM4;
  group(sel: Selection): string;
  ungroup(id: string): PageChangeM4;
  setLocked(sel: Selection, locked: boolean): PageChangeM4;
  setStyle(sel: Selection, color: string | null | undefined, width: number | null | undefined): PageChangeM4;
  moveToLayer(sel: Selection, layerId: string): PageChangeM4;
  setActiveLayer(layerId: string): void;
  snap(sel: Selection, dx: number, dy: number, grid: boolean, objects: boolean): SnapResult;
  /** left, center, right, top, middle or bottom */
  align(sel: Selection, how: string): PageChangeM4;
  /** horizontal or vertical */
  distribute(sel: Selection, axis: string): PageChangeM4;
  straighten(sel: Selection): PageChangeM4;
  reflow(sel: Selection, width: number, rtl: boolean | null | undefined): PageChangeM4;
  restyle(sel: Selection, amount: number): PageChangeM4;
  restoreOriginal(sel: Selection): PageChangeM4;
  restylePreview(sel: Selection, amount: number): StrokeViewM4[];
  eraseStrokesFiltered(path: InkPoint[], radius: number, filter: EraseFilter): PageChangeM4;
  erasePartialFiltered(path: InkPoint[], radius: number, filter: EraseFilter): PageChangeM4;
  eraseAll(filter: EraseFilter): PageChangeM4;
  countMatching(filter: EraseFilter): number;
  /** An org.inkstead.inkj fragment. */
  copy(sel: Selection): string;
  paste(fragment: string, x: number, y: number): PageChangeM4;
  contentBounds(): Rect;
  minimapSvg(): string;
}

/** InkNotebook, M4 methods. */
export interface CanvasNotebook {
  layers(pageId: string): LayerInfo[];
  addLayer(name: string, above: string | null | undefined): LayerInfo;
  updateLayer(info: LayerInfo): void;
  setLayerHiddenOn(id: string, pageId: string, hidden: boolean): void;
  moveLayer(id: string, to: number): void;
  duplicateLayer(id: string): LayerInfo;
  deleteLayer(id: string): void;
  restoreLayer(id: string): void;
  mergeLayerDown(id: string): void;
  moveItems(fromPage: string, sel: Selection, toPage: string, m: Affine): PageChangeM4;
  /** Returns the ids of the pages that changed. */
  insertSpace(pageId: string, y: number, dy: number, pushToNext: boolean): string[];
  setPageLocked(pageId: string, locked: boolean): void;
  openInRead(): boolean;
  setOpenInRead(read: boolean): void;
  /** PAG-09: 'vertical' or 'horizontal'. Missing from older cores. */
  pageFlow?: () => string;
  setPageFlow?: (flow: string) => void;
  addWhiteboardPage(at: number): PageSummaryM4;
  outline(): OutlineItem[];
  addOutline(title: string, pageId: string, y: number, parent: string): OutlineItem;
  updateOutline(item: OutlineItem): void;
  deleteOutline(id: string): void;
  sortOutlineByPage(): void;
  /** Returns the src, assets/<hash>.<ext>. */
  addAsset(bytes: CoreBytes, ext: string): string;
  /** Absolute path of an asset src. */
  assetPath(src: string): string;
  exportPdf(dest: string, pageIds: string[], layerIds: string[], tape: boolean): void;
  plannerPage(date: string): string | null | undefined;
  templateArt(pageId: string): TemplateArt | null | undefined;
  /** Returns the asset src for a sticker object. */
  placeSticker(packId: string, stickerId: string): string;
}

/** InkLibrary, M4 methods. */
export interface CanvasLibrary {
  resolveInkLink(target: string, fromPath: string): LinkTarget;
  pageBacklinks(notebookPath: string, pageId: string): LinkRef[];
  createWhiteboard(parent: string, title: string): LibraryItem;
  stickerPacks(): StickerPack[];
  stickers(packId: string, query: string, lang: string): Sticker[];
  setPackHidden(id: string, hidden: boolean): void;
  exportPack(id: string, dest: string): void;
  importPack(zip: string): StickerPack;
  stickerFromSelection(notebookId: string, pageId: string, sel: Selection, name: string, packId: string): Sticker;
  stickerFromImage(png: CoreBytes, name: string, packId: string): Sticker;
  createPlanner(parent: string, spec: PlannerSpec): LibraryItem;
  createInkBlock(notePath: string, width: number, height: number, background: string): InkBlockInfo;
  openInkBlock(inkjPath: string): InkPage;
  setInkBlockSize(inkjPath: string, width: number, height: number): void;
}

/** Module functions of the M4 core. */
export interface CanvasFunctions {
  recognizeShape(style: PenStyle, points: InkPoint[], always: boolean): ShapeFit | null | undefined;
  adjustShape(fit: ShapeFit, x: number, y: number): ShapeFit;
  panelShape(kind: string, rect: Rect): ShapeFit;
  snapRulerAngle(deg: number): number;
  fragmentSvg(fragment: string): string;
}

/** The page's M4 methods, or undefined with a core from before M4. */
export function canvasPageOf(page: InkPage | undefined): CanvasPage | undefined {
  if (page === undefined) {
    return undefined;
  }
  const p = page as Object as CanvasPage;
  return typeof p.commit === 'function' && typeof p.objects === 'function' ? p : undefined;
}

export function canvasNotebookOf(book: InkNotebook | undefined): CanvasNotebook | undefined {
  if (book === undefined) {
    return undefined;
  }
  const b = book as Object as CanvasNotebook;
  return typeof b.layers === 'function' && typeof b.outline === 'function' ? b : undefined;
}

export function canvasLibraryOf(lib: InkLibrary | undefined): CanvasLibrary | undefined {
  if (lib === undefined) {
    return undefined;
  }
  const l = lib as Object as CanvasLibrary;
  return typeof l.stickerPacks === 'function' && typeof l.createInkBlock === 'function' ? l : undefined;
}

/** Everything that selectable content can be; the lasso default. */
export function allKinds(): SelectKinds {
  return { ink: true, highlights: true, shapes: true, tape: true, images: true, text: true, stickers: true };
}

export function emptySelection(): Selection {
  return { strokes: [], objects: [], lockedSkipped: 0 };
}

export function selectionSize(sel: Selection): number {
  return sel.strokes.length + sel.objects.length;
}

export function noFilter(): EraseFilter {
  return { ink: false, highlights: false, shapes: false, tape: false };
}

/** True when the filter limits the eraser at all (PEN-11 badge). */
export function filterActive(f: EraseFilter): boolean {
  return f.ink || f.highlights || f.shapes || f.tape || (f.color !== undefined && f.color !== null) ||
    (f.layer !== undefined && f.layer !== null);
}

/** A change with nothing in it. */
export function emptyChange(): PageChangeM4 {
  return { added: [], removed: [], addedObjects: [], removedObjects: [] };
}

/** Normalizes a change from any core: M1 cores leave out the object lists. */
export function changeM4(change: PageChange): PageChangeM4 {
  const c = change as PageChangeM4;
  return {
    added: c.added as StrokeViewM4[],
    removed: c.removed,
    addedObjects: c.addedObjects === undefined || c.addedObjects === null ? [] : c.addedObjects,
    removedObjects: c.removedObjects === undefined || c.removedObjects === null ? [] : c.removedObjects
  };
}

/** The pen as a full PenStyle, with the defaults of the M1 pens. */
export function penStyle(tool: CanvasTool, color: string, width: number): PenStyle {
  return {
    tool: tool,
    color: color,
    width: width,
    lineStyle: 'solid',
    opacity: 1,
    nibAngle: 30,
    ratio: 6,
    fill: null,
    heads: 'none',
    pattern: tool === 'tape' ? 'solid' : ''
  };
}
