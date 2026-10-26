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

  // M2
  /** Hides .inkstead, dotfiles and .inksteadignore matches. */
  listFolder(path: string, sort: SortOrder): LibraryItem[];
  item(path: string): LibraryItem;
  /** "New folder (2)" on a clash. */
  createFolder(parent: string, name: string): LibraryItem;
  createNote(parent: string, title: string): LibraryItem;
  createNotebookIn(parent: string, title: string): LibraryItem;
  /** Updates [[links]] and relative links in other notes. */
  renameItem(path: string, newName: string): LibraryItem;
  /** Refuses moving a folder into itself; updates relative links. */
  moveItem(path: string, newParent: string): LibraryItem;
  /** Copies the file; unique name on a clash. */
  importFile(sourcePath: string, parent: string): LibraryItem;
  trashItem(path: string): TrashEntry;
  listTrash(): TrashEntry[];
  /** Back to the original folder, or the root when that is gone. */
  restoreTrash(id: string): LibraryItem;
  deleteTrash(id: string): void;
  emptyTrash(): void;
  /** Returns the number of entries deleted. */
  purgeTrash(retentionDays: number): number;
  openNote(path: string): InkNote;

  /** Creates or opens <cacheDir>/index.sqlite. */
  attachIndex(cacheDir: string): IndexStatus;
  /** Incremental by size and mtime. */
  reindex(): IndexStatus;
  search(query: string, limit: number): SearchHit[];
  /** Fuzzy on names; an empty query gives the recently opened items. */
  quickSwitch(query: string, limit: number): LibraryItem[];
  markOpened(path: string): void;
  recent(limit: number): LibraryItem[];
  backlinks(path: string): LinkRef[];
  unlinkedMentions(path: string): LinkRef[];
  /** Obsidian rules: shortest path match. */
  resolveLink(target: string, fromPath: string): string | null | undefined;
  tags(): TagCount[];
  /** Includes nested tags. */
  itemsWithTag(tag: string): LibraryItem[];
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

// M2: library tree, trash, Markdown notes, index and search. Items are addressed by their path
// relative to the library root, with "/" separators and NFC-normalized ("" is the root).

/** napi string enum, lowercase. */
export type ItemKind = 'folder' | 'notebook' | 'note' | 'file';

export type SortField = 'name' | 'modified' | 'created' | 'size' | 'kind';

export interface SortOrder {
  field: SortField;
  ascending: boolean;
  foldersFirst: boolean;
}

export interface LibraryItem {
  path: string;
  /** Display name: the file stem for notes, the title for notebooks. */
  name: string;
  kind: ItemKind;
  parent: string;
  modifiedMs: number;
  createdMs: number;
  /** Bytes. */
  size: number;
  /** Folders only. */
  childCount: number;
  /** Notebooks only, for openNotebook. */
  notebookId?: string | null;
}

export interface TrashEntry {
  id: string;
  name: string;
  kind: ItemKind;
  originalParent: string;
  trashedMs: number;
  daysLeft: number;
}

/**
 * Lowercase name of the Rust MdSpanKind variant: 'heading', 'bold', 'italic', 'strike',
 * 'highlight', 'inlinecode', 'codeblock', 'quote', 'listmarker', 'taskopen', 'taskdone', 'link',
 * 'wikilink', 'embed', 'tag', 'url', 'frontmatter', 'rule', 'table', 'math', 'comment', 'syntax'.
 * The app also accepts snake_case and camelCase forms (core/CoreBridge.ets normalizes them).
 */
export type MdSpanKind = string;

/** Offsets in UTF-16 code units, end exclusive. */
export interface MdSpan {
  start: number;
  end: number;
  kind: MdSpanKind;
  /** Heading level, list depth, else 0. */
  level: number;
}

export interface NoteProperty {
  key: string;
  /** A YAML scalar as text, or a list joined as JSON. */
  value: string;
}

export interface IndexStatus {
  indexed: number;
  total: number;
  ready: boolean;
}

export interface SearchHit {
  path: string;
  title: string;
  kind: ItemKind;
  /** The matched words are wrapped in U+0002 ... U+0003. */
  snippet: string;
  line: number;
}

export interface LinkRef {
  sourcePath: string;
  sourceTitle: string;
  line: number;
  /** The line text. */
  context: string;
}

export interface TagCount {
  /** "a/b", without the #. */
  tag: string;
  count: number;
}

export interface InkNote {
  path(): string;
  title(): string;
  text(): string;
  /** UTF-16 offsets; one undo step, like a text view edit. */
  replace(start: number, len: number, text: string): void;
  /** Whole-text replace, diffed into minimal edits. */
  setText(text: string): void;
  undo(): boolean;
  redo(): boolean;
  canUndo(): boolean;
  canRedo(): boolean;
  /** Atomic write; updates the index when one is attached. */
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
/** Spans for source and live styling. */
export const markdownSpans: (text: string) => MdSpan[];
/**
 * Reading view body (no <html> wrapper). Wikilinks are <a href="inkstead://open?path=...">, or
 * ?create=Name with class "unresolved"; tags are <a href="inkstead://tag/a/b" class="tag">.
 */
export const markdownHtml: (text: string, notePath: string) => string;
export const noteProperties: (text: string) => NoteProperty[];
