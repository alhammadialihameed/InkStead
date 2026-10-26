// SPDX-License-Identifier: GPL-3.0-or-later

// Functions and classes exported by core/crates/inkstead-ohos through napi-ohos. Names are the
// camelCase form of the Rust names; records arrive as plain objects. Units: points (pt) for
// positions and sizes, radians for angles, milliseconds for time.
//
// The app imports the types below from 'libinkstead_ohos.so'. When the native library is not
// packaged, the default import is undefined and core/CoreBridge.ets falls back to an in-memory stub
// that implements the same interfaces.

/** napi string enum, lowercase like NotebookKind. */
export type PenTool = 'ballpoint' | 'fountain' | 'pencil' | 'highlighter';

export type NotebookKind = 'ink' | 'markdown';

export interface NotebookSummary {
  id: string;
  title: string;
  kind: NotebookKind;
  /** Unix milliseconds. */
  modifiedMs: number;
}

/** One pen sample. pressure 0..1 (-1 unknown), altitude and azimuth in radians, tMs since stroke start. */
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
  /** "#RRGGBBAA" */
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

export interface StrokeView {
  id: string;
  style: StrokeStyle;
  bbox: Rect;
  /** Closed polygon x0, y0, x1, y1, ... in pt. */
  outline: number[];
  opacity: number;
}

export interface PageSummary {
  id: string;
  index: number;
  template: string;
  width: number;
  height: number;
  bookmarked: boolean;
  modifiedMs: number;
}

export interface PenPreset {
  id: string;
  name: string;
  style: StrokeStyle;
}

/** What to redraw after an edit, undo or redo. */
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

export interface InkLibrary {
  id(): string;
  name(): string;
  deviceId(): string;
  listNotebooks(): NotebookSummary[];
  createNotebook(title: string): NotebookSummary;
  openNotebook(id: string): InkNotebook;
  penPresets(): PenPreset[];
  setPenPresets(presets: PenPreset[]): void;
}

export interface InkNotebook {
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

export interface InkPage {
  summary(): PageSummary;
  strokes(): StrokeView[];
  addStroke(style: StrokeStyle, points: InkPoint[]): StrokeView;
  eraseStrokesAt(path: InkPoint[], radius: number): PageChange;
  erasePartial(path: InkPoint[], radius: number): PageChange;
  /** Flat polygon x0, y0, x1, y1, ... in pt. Returns the ids of the strokes inside. */
  selectLasso(polygon: number[]): string[];
  transform(ids: string[], m: Affine): PageChange;
  delete(ids: string[]): PageChange;
  undo(): PageChange;
  redo(): PageChange;
  canUndo(): boolean;
  canRedo(): boolean;
  save(): void;
}

/** Version of the Rust core, for example "0.1.0". */
export const coreVersion: () => string;
export const newDeviceId: () => string;
export const openLibrary: (path: string) => InkLibrary;
export const openLibraryAsDevice: (path: string, deviceId: string) => InkLibrary;
/** Outline of an unfinished stroke, the same geometry addStroke will produce. */
export const strokeOutline: (style: StrokeStyle, points: InkPoint[]) => number[];
/** "blank", "lined", "dotted", "grid", and more when the core has them. */
export const builtinTemplates: () => string[];
