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
  /** Reading view HTML for a note's text; links resolve in this library (block ids hidden). */
  markdownHtml(text: string, notePath: string): string;

  /** Creates or opens <cacheDir>/index.sqlite. */
  attachIndex(cacheDir: string): IndexStatus;
  /** Incremental by size and mtime. */
  reindex(): IndexStatus;
  /** The index's progress without reindexing. */
  indexStatus(): IndexStatus;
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

  // M2b: sync. None of these block on the network; the work runs on the core's own runtime.
  /**
   * Called on the JS thread (a threadsafe function) whenever something changed. null removes it.
   * napi-rs passes (null, change) when the function is error-first (CalleeHandled) and (change)
   * when it is not; core/SyncCenter.ets accepts both.
   */
  setObserver(observer: LibraryObserver | null): void;
  syncStatus(): SyncStatus;
  /** First device: creates the person, device keys, space and library key, uploads everything. */
  enableSync(serverUrl: string, deviceName: string, platform: string): SyncStatus;
  /** Stops syncing on this device; the data stays. */
  disableSync(): void;
  /** On a device that already syncs. */
  pairingOffer(): PairingOffer;
  /**
   * The new device waiting to be added after pairingOffer(), once it answered (SYN-06 step 7),
   * or one that asks through the own cloud folder (SYN-29) without an offer. The observer gets a
   * 'status' change when it appears or goes away.
   */
  pairingRequest(): PairingRequest | null | undefined;
  /** Adds the waiting device (its keys are sent only then), or turns it away. */
  answerPairing(accept: boolean): void;
  devices(): DeviceInfo[];
  /** Rotates the key epoch (SYN-08). */
  revokeDevice(id: string): void;
  recoveryCode(): string;
  /** From the app's network monitor. */
  setOnline(online: boolean): void;
  /** App to the background. */
  pause(): void;
  /** App to the foreground; also rescans the folder for external edits (SYN-02). */
  resume(): void;
  syncNow(): void;
  /** Synced settings (SYN-10). Values are JSON strings. */
  setting(key: string): string | null | undefined;
  setSetting(key: string, value: string): void;
  /** SYN-11: call when an item opens and when the page changes. */
  setPosition(path: string, pageId: string | null | undefined): void;
  /** The latest position from another device, when it is newer than this device's own. */
  handoff(): Handoff | null | undefined;

  // M2b part 2: LAN sync (SYN-09) and sync through your own cloud (SYN-29).
  /**
   * Discovery runs in the app (`@ohos.net.mdns`); the core calls the adapter on the JS thread
   * and gets the results back through lanServiceFound and lanServiceLost. null removes it.
   */
  setLanAdapter(adapter: LanAdapter | null): void;
  /** A `_inkstead._tcp` service the adapter resolved. txt carries only the discovery tag. */
  lanServiceFound(serviceName: string, host: string, port: number, txt: Record<string, string>): void;
  lanServiceLost(serviceName: string): void;
  /** Synced setting, default on; stored per device. */
  setLanEnabled(enabled: boolean): void;
  lanEnabled(): boolean;
  lanPeers(): LanPeer[];
  /** OAuth 2 with PKCE: open `url` in the browser; the redirect comes back to cloudAuthFinish. */
  cloudAuthStart(provider: CloudProvider, clientId: string, redirectUri: string): CloudAuthRequest;
  /**
   * Exchanges the code and starts cloud sync. On a device without sync this also creates the
   * keys under deviceName and platform, like enableSync. The core returns a Promise; the stub
   * returns the status at once.
   */
  cloudAuthFinish(redirectUrl: string, deviceName: string, platform: string): SyncStatus | Promise<SyncStatus>;
  disableCloudSync(provider: CloudProvider): void;

  // M3: PDF and EPUB
  /** A PDF or EPUB in the library, by its library path. */
  openDocument(path: string): InkDocument;
  /** DOC-12, the core's HTML route: turns the page's HTML into `<title>.pdf` in `parent`. */
  importWebPage(url: string, html: string, parent: string): LibraryItem;
  /**
   * Front matter of `File.pdf.md` for a PDF the app made itself (creates the file).
   * Keys: source-url, saved, author, published (web pages), source-original,
   * conversion-method (Office files); other keys are ignored. Throws when the
   * lists differ in length or the path is not a PDF or EPUB.
   */
  setDocumentMeta(path: string, keys: string[], values: string[]): void;
  /** An EPUB's cover image (PDF thumbnails need PDFium). */
  documentThumbnail(path: string, maxPx: number): CoreBytes;
  /** Reader-view Markdown of a web page. */
  webPageMarkdown(url: string, html: string): string;
}

// M2b part 2. napi string enums are lowercase; the app normalizes them (GoogleDrive arrives as
// 'googledrive', and 'google_drive' or 'GoogleDrive' are read the same way).

export type Transport = 'server' | 'lan' | 'googledrive' | 'dropbox';

export type CloudProvider = 'googledrive' | 'dropbox';

export interface LanPeer {
  deviceId: string;
  name: string;
  connected: boolean;
}

/** Called by the core on the JS thread. txt is the TXT record as text values. */
export interface LanAdapter {
  startAdvertising(serviceName: string, port: number, txt: Record<string, string>): void;
  stopAdvertising(): void;
  startBrowsing(): void;
  stopBrowsing(): void;
}

export interface CloudAuthRequest {
  /** Open in the system browser. */
  url: string;
  /** The OAuth state; the redirect carries it back. */
  state: string;
}

// M2b: sync. napi string enums are lowercase, like ItemKind; the app normalizes them anyway.

export type SyncState = 'off' | 'connecting' | 'online' | 'offline' | 'error';

export interface SyncStatus {
  state: SyncState;
  server?: string | null;
  /** Local updates the server has not acknowledged yet. */
  pending: number;
  /** Unix ms, 0 when never. */
  lastSyncedMs: number;
  deviceCount: number;
  /** Human-readable error, English. */
  message?: string | null;
  /** M2b part 2: the transports in use right now. Missing from older cores. */
  transports?: Transport[] | null;
  /** M2b part 2: devices of this library connected over the local network. */
  lanPeers?: number | null;
}

export interface DeviceInfo {
  id: string;
  name: string;
  /** "ipados", "ios", "android", "harmonyos" */
  platform: string;
  lastSeenMs: number;
  thisDevice: boolean;
}

export interface PairingOffer {
  /** Encode as a QR code as is. */
  qrPayload: string;
  /** The typed code for devices without a camera (SYN-06). */
  code: string;
  expiresMs: number;
}

/** A new device waiting to be added; its screen shows the same code. */
export interface PairingRequest {
  deviceName: string;
  platform: string;
  /** Six digits. */
  confirmCode: string;
}

/** A join waiting for the other device's person: show confirmCode(), then call finish(). */
export interface JoinPending {
  /** Six digits, the same as on the other device. */
  confirmCode(): string;
  /**
   * Resolves once the other device added this one and the folder tree is in (up to five
   * minutes); the content keeps arriving in the background. Rejects when the other device
   * turned this one away or the join was cancelled.
   */
  finish(): Promise<InkLibrary>;
  cancel(): void;
}

export interface Handoff {
  path: string;
  pageId?: string | null;
  deviceName: string;
  atMs: number;
}

/** UTF-16 offsets; apply in order. */
export interface TextEdit {
  start: number;
  len: number;
  text: string;
}

/** 'tree' (refresh lists), 'document' (content of path changed), 'status', 'settings', 'handoff'. */
export type ChangeKind = 'tree' | 'document' | 'status' | 'settings' | 'handoff';

export interface LibraryChange {
  kind: ChangeKind;
  path?: string | null;
}

/** See InkLibrary.setObserver for why there are two parameters. */
export type LibraryObserver = (first: LibraryChange | null | undefined, second?: LibraryChange) => void;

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
  /** M2b: strokes added and removed by other devices since the last call. */
  takeRemoteChange(): PageChange;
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
  /** M2b: edits from other devices since the last call, to apply to the text view in order. */
  takeRemoteEdits(): TextEdit[];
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

// M2b
/**
 * Opens the library with the device's secret keys in `appDataDir` (app-private, never inside
 * the library). Creates the library when it is missing.
 */
export const openLibraryWith: (path: string, appDataDir: string, deviceId: string) => InkLibrary;
/**
 * New device: starts joining with a QR payload or the typed code (with `serverUrl`). The device
 * keys go to `appDataDir`, as with openLibraryWith. Resolves once this device's keys are sent;
 * the other device then has to add it (JoinPending.finish).
 */
export const startJoin: (offer: string, serverUrl: string | null | undefined, targetDir: string,
  appDataDir: string, deviceName: string, platform: string) => Promise<JoinPending>;
/** Restores a library from the recovery code. Async like startJoin. */
export const recoverLibrary: (recoveryCode: string, serverUrl: string, targetDir: string,
  appDataDir: string, deviceName: string, platform: string) => Promise<InkLibrary>;

// M2b part 2
/** Second device, before startJoinFromCloud: the sign-in URL for the cloud the library uses. */
export const cloudAuthStartForJoin: (provider: CloudProvider, clientId: string,
  redirectUri: string) => CloudAuthRequest;
/**
 * Second device: starts joining through the cloud folder (a join request file) after its own
 * sign-in. The existing device sees it through pairingRequest() and answers with the same code;
 * then JoinPending.finish resolves, as for startJoin.
 */
export const startJoinFromCloud: (provider: CloudProvider, clientId: string, redirectUrl: string,
  targetDir: string, appDataDir: string, deviceName: string, platform: string) => Promise<JoinPending>;

// M3: PDF and EPUB. Positions are PDF points with the origin at the top left of the visible page
// (CropBox after /Rotate), y down. napi string enums are lowercase like ItemKind; the app
// normalizes them anyway. Page numbers are 0-based in calls and records. The HarmonyOS build has
// no PDFium: pageText, PDF search, renderPage, renderTile, formFields and exportPdf throw, and
// PDF Kit's page size goes in with setPageSize before openInkPage.

export type DocKind = 'pdf' | 'epub';

export interface DocSize {
  width: number;
  height: number;
}

export interface OutlineEntry {
  title: string;
  /** 0 for the top level. */
  level: number;
  page?: number | null;
  /** EPUB: the chapter href, relative to the publication root, maybe with a #fragment. */
  href?: string | null;
}

export interface DocRect {
  x: number;
  y: number;
  width: number;
  height: number;
}

export interface Highlight {
  id: string;
  page?: number | null;
  rects: DocRect[];
  cfi?: string | null;
  quote: string;
  /** "#RRGGBBAA" */
  color: string;
  note: string;
  createdMs: number;
}

/** One line of text in reading order. */
export interface TextRun {
  text: string;
  rects: DocRect[];
}

export interface DocHit {
  page?: number | null;
  href?: string | null;
  rects: DocRect[];
  /** The match is wrapped in U+0002 ... U+0003. */
  snippet: string;
}

export type FieldKind = 'text' | 'checkbox' | 'radio';

export interface FormField {
  id: string;
  name: string;
  kind: FieldKind;
  page: number;
  rect: DocRect;
  /** Text, "true"/"false" for a checkbox, the export value of the chosen button for a radio. */
  value: string;
  /** Radio: the export value of this button first, then the others in its group. */
  options: string[];
  readOnly: boolean;
}

export interface EpubLocation {
  href: string;
  cfi: string;
  /** 0..1 in the whole book. */
  progression: number;
}

/**
 * Bytes cross napi as a Uint8Array (napi Buffer) in this module; core/DocumentBridge.ets also
 * accepts an ArrayBuffer or a number array, in case the binding maps Vec<u8> differently.
 */
export type CoreBytes = Uint8Array;

export interface DocBookmark {
  id: string;
  page?: number | null;
  href?: string | null;
  title: string;
  createdMs: number;
}

export interface InkDocument {
  kind(): DocKind;
  /** The library path. */
  path(): string;
  title(): string;
  pageCount(): number;
  pageSize(page: number): DocSize;
  /** The visible page size from PDF Kit, for a core without PDFium (needed before openInkPage). */
  setPageSize(page: number, width: number, height: number): void;
  isRtl(): boolean;
  outline(): OutlineEntry[];
  /** Empty when the PDF forbids copying text (Q-DOC-6). */
  pageText(page: number): TextRun[];
  search(query: string, limit: number): DocHit[];
  /** PNG. */
  renderPage(page: number, scale: number): CoreBytes;
  /** PNG of `rect` (page points) at `scale` pixels per point. */
  renderTile(page: number, scale: number, rect: DocRect): CoreBytes;
  /** The ink layer of a PDF page in File.pdf.ink/ (same InkPage as notebooks). */
  openInkPage(page: number): InkPage;
  /** Extra margin width in points, on the right of the page (DOC-05). */
  margin(page: number): number;
  setMargin(page: number, widthPt: number): void;
  highlights(): Highlight[];
  addHighlight(page: number | null | undefined, rects: DocRect[], cfi: string | null | undefined, quote: string,
    color: string, note: string): Highlight;
  /** kind: 'highlight' | 'underline' | 'strikethrough' | 'note'. */
  addAnnotation(kind: string, page: number | null | undefined, rects: DocRect[], cfi: string | null | undefined,
    quote: string, color: string, note: string): Highlight;
  /** An empty color keeps it. */
  updateHighlight(id: string, color: string, note: string): void;
  deleteHighlight(id: string): void;
  formFields(page: number): FormField[];
  setFormValue(fieldId: string, value: string): void;
  /** Ink, highlights and form values into a new file; the original stays untouched. */
  exportPdf(destPath: string, flatten: boolean): void;
  /** Appends the image and [[File.pdf#page=N]] to the note; returns the note's path. */
  excerpt(page: number, rect: DocRect, png: CoreBytes, notePath: string): string;
  pageLabel(page: number): string;
  bookmarks(): DocBookmark[];
  /** Returns the bookmark's id. */
  addBookmark(page: number | null | undefined, href: string | null | undefined, title: string): string;
  removeBookmark(id: string): void;
  epubPosition(): EpubLocation | null | undefined;
  setEpubPosition(loc: EpubLocation): void;
  readingPage(): number | null | undefined;
  setReadingPage(page: number): void;
  epubToc(): OutlineEntry[];
  /** A file from the EPUB by its path in the zip (also META-INF/container.xml and the OPF). */
  epubResource(href: string): CoreBytes;
  /** 'en', 'nl' or 'ar': headings in Book.epub.md. */
  setLanguage(lang: string): void;
  /** The annotations as Markdown without anchors, for sharing. */
  annotationsMarkdown(): string;
  /** Writes File.pdf.md / Book.epub.md and the ink; on pause and close. */
  save(): void;
  /** Like save, and always writes the reading position. */
  close(): void;
}

// --- M6 ---
// Knowledge base and productivity. Text offsets are UTF-16 code units; dates are 'YYYY-MM-DD',
// reminders 'YYYY-MM-DD HH:MM[ Zone]'. napi lowercases the enum names as a whole word, so
// MdBlockKind.InkBlock arrives as 'inkblock'. The InkLibrary methods below merge into the class.

/** More values of MdSpan.kind. */
export type MdSpanKindM6 =
  | 'callout' | 'mathblock' | 'mermaid' | 'codelang' | 'div' | 'columnbreak' | 'slidebreak'
  | 'speakernote' | 'taskfield';

export type MdBlockKind =
  | 'math' | 'mermaid' | 'code' | 'callout' | 'columns' | 'div' | 'base' | 'dataview' | 'inkblock';

export interface MdColumn {
  start: number;
  end: number;
  /** Share of the width, 0 to 1. */
  width: number;
}

export interface MdBlock {
  start: number;
  end: number;
  contentStart: number;
  contentEnd: number;
  kind: MdBlockKind;
  /** The fence's language, the callout's type, the div's classes or the embedded file. */
  info: string;
  title: string;
  /** -1 folded, 0 not foldable, 1 foldable and open. */
  fold: number;
  color?: string | null;
  /** From 1. */
  depth: number;
  columns: MdColumn[];
}

export interface CodeSpan {
  start: number;
  end: number;
  /** '#RRGGBB'. */
  color: string;
  bold: boolean;
  italic: boolean;
}

export interface CalloutType {
  name: string;
  aliases: string[];
  /** A Lucide icon name. */
  icon: string;
  color: string;
}

export interface TemplatePrompt {
  /** The answer goes under this key in TemplateContext.answers. */
  key: string;
  question: string;
  /** Empty for free text. */
  options: string[];
}

export interface TemplateContext {
  title: string;
  folder: string;
  /** 0 for now. */
  nowMs: number;
  lang: string;
  clipboard: string;
  answers: Record<string, string>;
}

export interface TemplateResult {
  text: string;
  cursor?: number | null;
  /** Ask these, then call again with the answers. */
  prompts: TemplatePrompt[];
  warning?: string | null;
}

export interface BaseView {
  name: string;
  /** 'table' | 'kanban' | 'list' | 'cards'. */
  kind: string;
  groupBy?: string | null;
}

export interface BaseRow {
  path: string;
  cells: string[];
  group: string;
  cover?: string | null;
}

export interface BaseResult {
  views: BaseView[];
  columns: string[];
  titles: string[];
  rows: BaseRow[];
  groups: string[];
  /** Set when the base uses something unsupported; then there are no rows. */
  unsupported?: string | null;
  readOnly: boolean;
}

export interface InkBlockRef {
  start: number;
  end: number;
  svgPath: string;
  inkjPath: string;
  editable: boolean;
}

export interface TaskItem {
  /** Stable while the task's text and file stay. */
  id: string;
  path: string;
  /** 'markdown' | 'todotxt' | 'notebook' (read only). */
  source: string;
  line: number;
  pageId?: string | null;
  text: string;
  done: boolean;
  due?: string | null;
  scheduled?: string | null;
  start?: string | null;
  doneDate?: string | null;
  recurrence?: string | null;
  reminder?: string | null;
  /** 0 none, 1 highest to 5 lowest. */
  priority: number;
  tags: string[];
  projects: string[];
  contexts: string[];
}

export interface TaskFilter {
  folders: string[];
  tags: string[];
  projects: string[];
  contexts: string[];
  priorities: number[];
  includeDone: boolean;
  query: string;
}

export interface TaskFields {
  due?: string | null;
  scheduled?: string | null;
  start?: string | null;
  recurrence?: string | null;
  reminder?: string | null;
  priority: number;
}

export interface NaturalDate {
  /** Replace start..end with the fields. */
  start: number;
  end: number;
  date: string;
  /** 'HH:MM'. */
  time?: string | null;
  recurrence?: string | null;
}

export interface Reminder {
  /** The same task and time give the same id. */
  id: string;
  taskId: string;
  title: string;
  body: string;
  path: string;
  line: number;
  fireAtMs: number;
}

export interface TxtSpan {
  start: number;
  end: number;
  /** priority|project|context|keyvalue|date|due|overdue|done|time|place|tag|today|weekend|past|week */
  kind: string;
  level: number;
}

export interface CalendarItem {
  text: string;
  start?: string | null;
  end?: string | null;
  place?: string | null;
  projects: string[];
  tags: string[];
}

export interface CalendarDay {
  date: string;
  /** 'w43'. */
  week: string;
  /** 'Sun'. */
  weekday: string;
  line: number;
  items: CalendarItem[];
  /** With calendar.hijri on: '1448-05-14' (Umm al-Qura). */
  hijri?: string | null;
}

export interface AgendaItem {
  date: string;
  start?: string | null;
  end?: string | null;
  title: string;
  source: string;
  path: string;
  line: number;
}

export interface Slide {
  start: number;
  end: number;
  /** The slide's reading view, an HTML fragment. */
  html: string;
  notes: string;
}

export interface SlideDeck {
  /** '16:9', '4:3', ... */
  aspect: string;
  theme: string;
  rtl: boolean;
  slides: Slide[];
}

/** Built-in callout types only; InkLibrary.markdownBlocks adds the library's own. */
export const markdownBlocks: (text: string) => MdBlock[];
/** Lines firstLine..lastLine (from 0; lastLine below firstLine: to the end). Unknown languages: no spans. */
export const highlightCode: (lang: string, code: string, dark: boolean, firstLine: number,
  lastLine: number) => CodeSpan[];
export const codeLanguages: () => string[];
/** Empty when the SVG cannot be read. */
export const svgToPng: (svg: string, scale: number) => Uint8Array;
/** Moment format ('dddd D MMMM YYYY') in 'en', 'nl', 'ar' or 'ar-arab'. */
export const formatDate: (pattern: string, ms: number, lang: string) => string;
/** "tomorrow at 5pm", "morgen om 9 uur", "every Monday" (English, Dutch, Arabic). */
export const parseNaturalDate: (text: string, lang: string, nowMs: number) => NaturalDate | null;
export const todoSpans: (text: string, today: string) => TxtSpan[];
export const calendarSpans: (text: string, today: string) => TxtSpan[];

export interface InkLibrary {
  markdownBlocks(text: string): MdBlock[];
  /** Rendered KaTeX or Mermaid output (app-private storage). */
  renderCacheGet(key: string): string | null;
  renderCachePut(key: string, value: string): void;
  /** kind: 'inline' | 'display' | 'mermaid'; theme counts for Mermaid. Same keys as data-key. */
  renderKey(kind: string, source: string, theme: string): string;
  /** markdownHtml with Mermaid for a theme ('light', 'dark', 'contrast'). */
  markdownHtmlThemed(text: string, notePath: string, theme: string): string;
  calloutTypes(): CalloutType[];
  /** A JSON array of {name, aliases, icon, color}. */
  setCustomCallouts(json: string): void;
  /** A JSON object. */
  katexMacros(): string;
  setKatexMacros(json: string): void;
  templates(): LibraryItem[];
  expandTemplate(templatePath: string, ctx: TemplateContext): TemplateResult;
  /** templatePath '' uses the folder's default. */
  createNoteFromTemplate(parent: string, title: string, templatePath: string,
    ctx: TemplateContext): LibraryItem;
  /** The note's whole new text; apply it with the editor. */
  insertTemplate(notePath: string, at: number, templatePath: string,
    ctx: TemplateContext): TemplateResult;
  /** '' clears it. */
  setFolderTemplate(folder: string, templatePath: string): void;
  /** date '' is today. */
  dailyNote(date: string): LibraryItem;
  /** month 'YYYY-MM'. */
  dailyNoteDates(month: string): string[];
  adjacentDaily(path: string, step: number): LibraryItem | null;
  /** source: 'x.base' or 'note.md#<block index>'; view '' is the first; limit 0 for all. */
  baseQuery(source: string, view: string, offset: number, limit: number): BaseResult;
  /** value '' removes it; a JSON array gives a list. */
  setNoteProperty(path: string, key: string, value: string): void;
  createNoteInGroup(source: string, view: string, group: string, title: string): LibraryItem;
  /** scope '' is the whole library. */
  newBase(parent: string, name: string, scope: string): LibraryItem;
  /** kind 'note' | 'notebook'; via 'widget' | 'shortcut' | 'tile' | 'lockscreen'. */
  quickCapture(kind: string, via: string): LibraryItem;
  inkBlockRefs(notePath: string, text: string): InkBlockRef[];
  tasks(filter: TaskFilter): TaskItem[];
  /** Returns the next task of a recurring one. */
  setTaskDone(id: string, done: boolean): TaskItem | null;
  setTaskFields(id: string, fields: TaskFields): void;
  /** "Later": the new reminder time goes into the file. */
  snoozeTask(id: string, untilMs: number): void;
  reminders(fromMs: number, limit: number): Reminder[];
  todoAdd(path: string, text: string): void;
  todoComplete(path: string, line: number): void;
  /** donePath '' is done.txt next to it. Returns how many moved. */
  todoArchive(path: string, donePath: string): number;
  calendarDays(path: string, from: string, to: string): CalendarDay[];
  calendarAdd(path: string, date: string, text: string): void;
  calendarGenerateYear(path: string, year: number): void;
  calendarSortMerge(path: string): void;
  agenda(from: string, to: string): AgendaItem[];
  newChecklist(parent: string, title: string): LibraryItem;
  /** Ticked items move to the bottom. */
  checklistToggle(path: string, line: number): void;
  slides(notePath: string, text: string): SlideDeck;
}
// --- end M6 ---
