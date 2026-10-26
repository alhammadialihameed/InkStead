// SPDX-License-Identifier: GPL-3.0-or-later
// Type declarations for libinkstead_ohos.so (kept by hand; must match src/lib.rs).

export type NotebookKind = 'ink' | 'markdown';

export interface NotebookSummary {
  id: string;
  title: string;
  kind: NotebookKind;
  /** Last change, Unix milliseconds. */
  modifiedMs: number;
}

export class InkLibrary {
  id(): string;
  name(): string;
  deviceId(): string;
  /** Throws an Error with a readable message when the folder can't be read. */
  listNotebooks(): NotebookSummary[];
  createNotebook(title: string): NotebookSummary;
  /** M1. Throws when the notebook is not found. */
  openNotebook(id: string): InkNotebook;
  /** The pen box in order; six defaults until it is first saved. */
  penPresets(): PenPreset[];
  /** Replaces the pen box (at most 24). */
  setPenPresets(presets: PenPreset[]): void;
}

export const coreVersion: () => string;
export const newDeviceId: () => string;
/** Opens (and creates if needed) the library folder. Throws on failure. */
export const openLibrary: (path: string) => InkLibrary;
export const openLibraryAsDevice: (path: string, deviceId: string) => InkLibrary;

// M1: notebooks, pages, strokes and the pen box.

export type PenTool = 'ballpoint' | 'fountain' | 'pencil' | 'highlighter';

/**
 * One pen sample. x, y in pt (origin top left, y down). pressure 0..1, negative or NaN when unknown.
 * altitude in radians (0 flat, pi/2 upright), negative or NaN when unknown. azimuth in radians,
 * clockwise from the page's +x axis, NaN when unknown. tMs since the first sample of the stroke.
 */
export interface InkPoint {
  x: number;
  y: number;
  pressure: number;
  altitude: number;
  azimuth: number;
  tMs: number;
}

export interface StrokeStyle {
  tool: PenTool;
  /** '#RRGGBBAA' ('#RRGGBB' is accepted). */
  color: string;
  /** Base width in pt. */
  width: number;
}

export interface Rect {
  x: number;
  y: number;
  width: number;
  height: number;
}

/** Fill outline (closed polygon x0, y0, x1, y1, ... in pt) with the nonzero rule, at opacity on top of the color's alpha. */
export interface StrokeView {
  id: string;
  style: StrokeStyle;
  bbox: Rect;
  outline: number[];
  opacity: number;
}

/** Remove `removed` first, then draw `added`; a changed stroke is in both. */
export interface PageChange {
  added: StrokeView[];
  removed: string[];
}

/** x' = a*x + c*y + tx, y' = b*x + d*y + ty */
export interface Affine {
  a: number;
  b: number;
  c: number;
  d: number;
  tx: number;
  ty: number;
}

export interface PageSummary {
  id: string;
  index: number;
  /** 'blank' | 'lined' | 'dotted' | 'grid' */
  template: string;
  width: number;
  height: number;
  bookmarked: boolean;
  modifiedMs: number;
}

export interface PenPreset {
  /** Empty for a new preset; the core assigns one when saving. */
  id: string;
  name: string;
  style: StrokeStyle;
}

export class InkNotebook {
  id(): string;
  title(): string;
  pages(): PageSummary[];
  addPage(at: number, template: string): PageSummary;
  movePage(from: number, to: number): void;
  duplicatePage(pageId: string): PageSummary;
  deletePage(pageId: string): void;
  setTemplate(pageId: string, template: string): void;
  setBookmark(pageId: string, bookmarked: boolean): void;
  openPage(pageId: string): InkPage;
  /** The saved SVG preview, for thumbnails. */
  pageSvg(pageId: string): string;
}

export class InkPage {
  summary(): PageSummary;
  /** In draw order (highlights first). */
  strokes(): StrokeView[];
  addStroke(style: StrokeStyle, points: InkPoint[]): StrokeView;
  eraseStrokesAt(path: InkPoint[], radius: number): PageChange;
  erasePartial(path: InkPoint[], radius: number): PageChange;
  selectLasso(polygon: number[]): string[];
  /** Call once when the lasso gesture ends; each call is one undo step. */
  transform(ids: string[], m: Affine): PageChange;
  delete(ids: string[]): PageChange;
  undo(): PageChange;
  redo(): PageChange;
  canUndo(): boolean;
  canRedo(): boolean;
  /** Writes the CRDT log, the .inkj file and the SVG preview. */
  save(): void;
}

/** Outline of the stroke being drawn, from the points so far. */
export const strokeOutline: (style: StrokeStyle, points: InkPoint[]) => number[];
/** 'blank', 'lined', 'dotted', 'grid' */
export const builtinTemplates: () => string[];
