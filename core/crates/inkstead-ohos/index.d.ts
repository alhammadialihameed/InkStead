// SPDX-License-Identifier: GPL-3.0-or-later
// Type declarations for libinkstead_ohos.so (kept by hand; must match src/*.rs).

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
  /** Moves pages to the end of another notebook (PAG-08, Move to); returns the copies' ids. */
  movePages(from: string, pageIds: string[], to: string): string[];
  /** Undoes a move: the pages come back in their places and the copies go. */
  undoMovePages(from: string, pageIds: string[], to: string, copies: string[]): void;
  /** The pen box in order; six defaults until it is first saved. */
  penPresets(): PenPreset[];
  /** Replaces the pen box (at most 24). */
  setPenPresets(presets: PenPreset[]): void;

  // M2: the library tree, trash, notes and search. Paths are relative to the
  // library root with '/', '' is the root. Methods marked "throws" throw an
  // Error with a readable message.
  /** Throws. */
  listFolder(path: string, sort: SortOrder): LibraryItem[];
  /** Throws when the item is not there. */
  item(path: string): LibraryItem;
  // M9: folder colors and symbols, notebook covers, pins (stored in the manifest, synced).
  /** A name from folderColors(), or null to remove it. Throws for anything but a folder. */
  setFolderColor(path: string, color: string | null): LibraryItem;
  /** A name from folderSymbols(), or null to remove it. */
  setFolderSymbol(path: string, symbol: string | null): LibraryItem;
  /** Pins a note, notebook, file or folder to the top of its folder and the home screen. */
  setPinned(path: string, pinned: boolean): LibraryItem;
  /** The pinned items, in the order they were pinned. */
  pinnedItems(): LibraryItem[];
  /** M9: locked notebooks (PAG-25). */
  notebookAccess(path: string): 'open' | 'authenticate' | 'unlock';
  grantNotebook(path: string): void;
  lockNotebook(path: string): Promise<LibraryItem>;
  removeNotebookLock(path: string): Promise<LibraryItem>;
  lockNotebooks(): void;
  /** Show the titles of locked notebooks that may not open now (synced; see EncryptionStatus). */
  setShowLockedTitles(show: boolean): void;
  /** 'page', 'builtin:<id>' or null for the default. Throws for an encrypted notebook. */
  setNotebookCover(path: string, cover: string | null): LibraryItem;
  /** PNG, JPEG or WebP, at most 8 MB; ext may be ''. */
  setNotebookCoverImage(path: string, bytes: Uint8Array, ext: string): LibraryItem;
  /** The cover as PNG (or the stored JPEG/WebP); null for the default cover or an encrypted notebook. */
  notebookCover(path: string, widthPx: number): Uint8Array | null;
  createFolder(parent: string, name: string): LibraryItem;
  /** A new note '<title>.md' that starts with '# <title>'. */
  createNote(parent: string, title: string): LibraryItem;
  createNotebookIn(parent: string, title: string): LibraryItem;
  /** Links to the item in other notes are updated. Throws when the name is taken. */
  renameItem(path: string, newName: string): LibraryItem;
  /** Renames a note still named `untitled` (or `untitled (N)`) after its first heading; null when the name stays. */
  titleFromHeading(path: string, untitled: string): LibraryItem | null;
  /** Links are updated; a taken name gets ' (2)'. */
  moveItem(path: string, newParent: string): LibraryItem;
  /** Copies a file into the library; .md, .markdown and .txt become notes. */
  importFile(sourcePath: string, parent: string): LibraryItem;
  /** "Add the Welcome notebook again": the bundled `inkstead-sample` JSON becomes a notebook in `parent`. */
  addSampleNotebook(parent: string, sampleJson: string): LibraryItem;
  trashItem(path: string): TrashEntry;
  listTrash(): TrashEntry[];
  /** Back to the original folder, or to the root when that folder is gone. */
  restoreTrash(id: string): LibraryItem;
  deleteTrash(id: string): void;
  emptyTrash(): void;
  /** Deletes entries older than retentionDays; returns how many. */
  purgeTrash(retentionDays: number): number;
  /** One shared instance per path; it follows renames and moves. */
  openNote(path: string): InkNote;
  /** Reading view HTML for a note's text; links resolve in this library. */
  markdownHtml(text: string, notePath: string): string;
  /** The index lives in cacheDir, never inside the library. */
  attachIndex(cacheDir: string): IndexStatus;
  reindex(): IndexStatus;
  indexStatus(): IndexStatus;
  /** Query syntax: words, "phrase", a OR b, -word, pre*, tag:, path:, kind:, title:. */
  search(query: string, limit: number): SearchHit[];
  /** Fuzzy match on names; an empty query gives recent items. */
  quickSwitch(query: string, limit: number): LibraryItem[];
  markOpened(path: string): void;
  recent(limit: number): LibraryItem[];
  backlinks(path: string): LinkRef[];
  unlinkedMentions(path: string): LinkRef[];
  /** The path a link target points to, or null. */
  resolveLink(target: string, fromPath: string): string | null;
  /** Every tag with its count; parents of nested tags are counted too. */
  tags(): TagCount[];
  /** Items with the tag or one of its children. */
  itemsWithTag(tag: string): LibraryItem[];
  /** Renames a tag and its descendants in accessible Markdown notes. */
  renameTag(oldTag: string, newTag: string): TagOperationReport;
  /** Merges a tag and its descendants, deduplicating the resulting tags. */
  mergeTags(sourceTag: string, targetTag: string): TagOperationReport;
  /** Removes the exact tag, returning whether the note changed. Throws when locked. */
  removeTagFromNote(path: string, tag: string): boolean;
  listSavedSearches(): SavedSearch[];
  /** Creates a search with an empty id or saves it under its existing id. */
  saveSearch(search: SavedSearch): SavedSearch;
  deleteSavedSearch(id: string): void;

  // M2b: sync. Needs a library opened with openLibraryWith.
  /** Called on the JS thread; null removes it. */
  setObserver(observer: ((change: LibraryChange) => void) | null): void;
  syncStatus(): SyncStatus;
  /** First device. platform: 'ios' | 'ipados' | 'android' | 'harmonyos'. Throws. */
  enableSync(serverUrl: string, deviceName: string, platform: string): SyncStatus;
  /** Stops syncing on this device and forgets its keys; files stay. */
  disableSync(): void;
  /** Moves a synced library to another inkstead-sync server (SYN-27). */
  moveSyncServer(serverUrl: string, inviteToken: string | null, deleteFromOldServer: boolean): Promise<MoveServerResult>;
  /** Deletes this library's data from a previous sync server after moving (SYN-27). */
  deleteOldSyncServer(oldServerUrl: string): Promise<void>;
  /** Valid for a few minutes; show qrPayload as a QR code and code as text. */
  pairingOffer(): PairingOffer;
  devices(): DeviceInfo[];
  /** Detailed information for one paired device (SYN-07), or null when unknown. */
  deviceDetails(id: string): DeviceDetails | null;
  /** Recent sync notices for Diagnostics › Recent notices, newest first. */
  syncNotices(): SyncNotice[];
  /** Clears all stored recent sync notices for this library. */
  clearSyncNotices(): void;
  revokeDevice(id: string): void;
  /** 12 groups; show once. */
  recoveryCode(): string;
  setOnline(online: boolean): void;
  /** App goes to the background. */
  pause(): void;
  /** App comes back: picks up outside changes and reconnects. */
  resume(): void;
  syncNow(): void;
  // M8: a library in a cloud folder (docs/cloud-folders.md).
  isCloudFolder(): boolean;
  /** Reads other devices' log records, then the folder. */
  rescan(): CloudFolderStatus;
  cloudFolderStatus(): CloudFolderStatus;
  /** A synced setting as a JSON string, or null. */
  setting(key: string): string | null;
  setSetting(key: string, value: string): void;
  /** Call when an item (and notebook page) opens. */
  setPosition(path: string, pageId: string | null): void;
  /** Another device's newer position, or null. */
  handoff(): Handoff | null;
  // M2b part 2 (see the end of this file).
  setLanAdapter(adapter: LanAdapter | null): void;
  lanServiceFound(serviceName: string, host: string, port: number, txt: Record<string, string>): void;
  lanServiceLost(serviceName: string): void;
  /** Per device, on by default. */
  setLanEnabled(enabled: boolean): void;
  lanEnabled(): boolean;
  lanPeers(): LanPeer[];
  /** Throws "... is not configured in this build" when clientId is empty. */
  cloudAuthStart(provider: CloudProvider, clientId: string, redirectUri: string): CloudAuthRequest;
  /** Turns sync on (no server) when it was off. */
  cloudAuthFinish(redirectUrl: string, deviceName: string, platform: string): Promise<SyncStatus>;
  disableCloudSync(provider: CloudProvider): void;
  // M8: WebDAV and Nextcloud backups
  backupSettings(): BackupSettings;
  /** Checks the sign-in, makes the Inkstead folder, keeps the address and user (not the password). */
  connectWebdav(url: string, user: string, password: string): Promise<BackupSettings>;
  /** Forgets the server; the backups on it stay. */
  disconnectWebdav(): void;
  /** "Encrypt backup"; turning it on throws until the password for encrypted notes is set up. */
  setBackupEncryption(on: boolean): void;
  setBackupSchedule(schedule: BackupSchedule): void;
  /** A scheduled backup should run now. */
  backupDue(): boolean;
  backUpNow(password: string): Promise<BackupEntry>;
  /** Backups on the server, newest first. */
  listBackups(password: string): Promise<BackupEntry[]>;

  // SYN-19: backups to a folder, and folder sync over WebDAV or Nextcloud. Optional: older
  // builds of the core and the stub may lack them.
  /** Makes the folder at `folder` (a path) the backup place instead of a server. */
  setBackupFolder?(folder: string, label: string): BackupSettings;
  /** Starts folder sync over WebDAV or Nextcloud; again with a new app password to sign in again. */
  enableWebdavSync?(url: string, user: string, password: string, deviceName: string,
    platform: string): Promise<SyncStatus>;
  /** The WebDAV folder this library syncs through, or null. */
  webdavSyncAccount?(): WebDavAccount | null;
  /** The device waiting to be added (server, LAN or cloud), if any. */
  pairingRequest(): PairingRequest | null;
  /** Answers request `id` and no other; throws when it was answered or ended. */
  answerPairing(id: string, accept: boolean): void;
  /** 'waiting', 'answered', 'withdrawn', 'expired' or 'unknown'. */
  pairingState(id: string): string;

  // M3: PDF and EPUB (see InkDocument).
  /** A PDF or EPUB by library path; the same object while it is open. Throws. */
  openDocument(path: string): InkDocument;
  /** DOC-12 core route: a text-only PDF in Inkstead Text (Arabic shaped), written without PDFium; works on HarmonyOS. */
  importWebPage(url: string, html: string, parent: string): LibraryItem;
  /**
   * DOC-11: a Word, Excel or PowerPoint file (.docx, .xlsx, .pptx and the 97-2003 .doc, .xls,
   * .ppt) as a text PDF in `parent`, with source-original and conversion-method in its
   * `.pdf.md`. The original is not copied. Throws a message containing `office:` when the
   * file is password protected, not supported, damaged or has no text.
   */
  importOffice(path: string, parent: string): LibraryItem;
  /**
   * Front matter of `File.pdf.md` for a PDF the app made itself (creates the file).
   * Keys: source-url, saved, author, published (web pages), source-original,
   * conversion-method (Office files); other keys are ignored. Throws when the
   * lists differ in length or the path is not a PDF or EPUB.
   */
  setDocumentMeta(path: string, keys: string[], values: string[]): void;
  /** An EPUB's cover image (PDF thumbnails need PDFium). */
  documentThumbnail(path: string, maxPx: number): Uint8Array;
  /** Reader-view Markdown of a web page. */
  webPageMarkdown(url: string, html: string): string;
  /** Stores the words found on a page rendered as 8-bit gray pixels in <file>.ocr.json. */
  finishOcrPage(input: OcrInput, pixels: Uint8Array, engine: RecognizerInfo, words: RecognizerWord[],
    langs: string[]): OcrPageText;
  /** Pages still to recognize, open page first; textLayer lists pages with their own text. */
  ocrPlan(path: string, pageCount: number, openPage: number, textLayer: number[]): number[];
  ocrProgress(path: string, pageCount: number, textLayer: number[]): OcrProgress;
  ocrText(path: string, page: number): OcrPageText | null;
}

export type SyncState = 'off' | 'connecting' | 'online' | 'offline' | 'error';

export interface SyncStatus {
  state: SyncState;
  server: string | null;
  /** Local changes the server has not confirmed yet. */
  pending: number;
  /** Unix milliseconds, 0 when never. */
  lastSyncedMs: number;
  deviceCount: number;
  message: string | null;
  /** M2b part 2. The transports connected right now. */
  transports: Transport[];
  /** Devices connected over the local network. */
  lanPeers: number;
  /** The device whose change arrived last, as in `DeviceInfo.id`. */
  lastChangeDevice: string | null;
  /** When that change arrived, Unix ms; 0 when never. */
  lastChangeMs: number;
}

export interface DeviceInfo {
  id: string;
  name: string;
  platform: string;
  lastSeenMs: number;
  thisDevice: boolean;
  /** Deterministic cryptographic fingerprint: 6 groups of 4 uppercase hex characters (SYN-07). */
  fingerprint: string;
  /** Unix milliseconds when this device joined sync; 0 when unknown. */
  joinedMs: number;
}

export interface DeviceDetails {
  id: string;
  name: string;
  platform: string;
  lastSeenMs: number;
  thisDevice: boolean;
  /** Deterministic cryptographic fingerprint: 6 groups of 4 uppercase hex characters (SYN-07). */
  fingerprint: string;
  /** Unix milliseconds when this device joined sync; 0 when unknown. */
  joinedMs: number;
  transports: Transport[];
  pending: number;
  online: boolean;
}

export interface MoveServerResult {
  previousServer: string | null;
  newServer: string;
  /** Library-relative paths of files missing locally that could not be uploaded. */
  unmovableFiles: string[];
  oldServerDeleted: boolean;
  oldServerDeleteError: string | null;
  status: SyncStatus;
}

export type SyncNoticeLevel = 'info' | 'warning' | 'error';

export interface SyncNotice {
  id: number;
  timestampMs: number;
  level: SyncNoticeLevel;
  code: string;
  message: string;
  detail: string | null;
}

export interface PairingOffer {
  qrPayload: string;
  code: string;
  expiresMs: number;
}

export interface Handoff {
  path: string;
  pageId: string | null;
  deviceName: string;
  atMs: number;
}

/** UTF-16 offsets. */
export interface TextEdit {
  start: number;
  len: number;
  text: string;
}

export type ChangeKind = 'tree' | 'document' | 'status' | 'settings' | 'handoff' | 'presence' | 'members';

export interface LibraryChange {
  kind: ChangeKind;
  path: string | null;
}

export const coreVersion: () => string;
export const newDeviceId: () => string;
/** Opens (and creates if needed) the library folder. Throws on failure. */
export const openLibrary: (path: string) => InkLibrary;
export const openLibraryAsDevice: (path: string, deviceId: string) => InkLibrary;
/** M2b. appDataDir is app-private storage (cache, sync keys); deviceId null keeps the library's. */
export const openLibraryWith: (path: string, appDataDir: string, deviceId: string | null) => InkLibrary;
/** M8. A library in a folder a cloud provider syncs (a folder picked with the DocumentViewPicker). */
export const openLibraryInCloudFolder: (path: string, appDataDir: string, deviceId: string | null) => InkLibrary;
/** M8. `Notes/Diagram (conflict Tablet 2026-10-31 1405).png`. */
export const conflictCopyName: (path: string, deviceName: string, atMs: number) => string;

export interface CloudFolderStatus {
  /** Items the provider has not brought to this device yet. */
  notLocal: string[];
  /** Items that changed outside and wait to settle. */
  waiting: string[];
}
export const recoverLibrary: (recoveryCode: string, serverUrl: string, targetDir: string, appDataDir: string,
  deviceName: string, platform: string) => Promise<InkLibrary>;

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

/** A page in the notebook's Deleted pages (PAG-08). */
export interface DeletedPage {
  /** The page; its index is where it comes back when restored now. */
  page: PageSummary;
  deletedMs: number;
  /** Whole days until it is removed for good; 0 when due. */
  daysLeft: number;
}

export class InkNotebook {
  id(): string;
  title(): string;
  pages(): PageSummary[];
  addPage(at: number, template: string): PageSummary;
  movePage(from: number, to: number): void;
  duplicatePage(pageId: string): PageSummary;
  deletePage(pageId: string): void;
  /** The pages in Deleted pages, the most recently deleted first. */
  deletedPages(): DeletedPage[];
  /** Puts a deleted page back in its old place. */
  restorePage(pageId: string): PageSummary;
  setTemplate(pageId: string, template: string): void;
  setBookmark(pageId: string, bookmarked: boolean): void;
  openPage(pageId: string): InkPage;
  /** The saved SVG preview, for thumbnails. */
  pageSvg(pageId: string): string;
  /** Pages whose recognized text is missing or stale. */
  pagesToRecognize(ignoreMarks: boolean): string[];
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
  /** Deletes strokes and (M4) objects by id; locked objects stay. One undo step. */
  delete(ids: string[]): PageChange;
  undo(): PageChange;
  redo(): PageChange;
  canUndo(): boolean;
  canRedo(): boolean;
  /** Writes the CRDT log, the .inkj file and the SVG preview. */
  save(): void;
  /** M2b. Applies changes from other devices since the last call; returns what to redraw. */
  takeRemoteChange(): PageChange;
  /** "To text" on a lasso selection. Nothing is stored. */
  prepareSelection(ids: string[], input: RecognizerInput, settings: RecognizeSettings): TextRecognition;
  /** Background recognition for search; null when the stored result is current. */
  prepareForSearch(input: RecognizerInput, settings: RecognizeSettings): TextRecognition | null;
  /** The stored result ("Show recognized text"), or null. */
  recognizedText(ignoreMarks: boolean): RecognizedText | null;
  /** "Correct" under "Read as": `text` for the word written with `strokes`; empty takes it off. Null when no such word. */
  correctRecognizedWord(strokes: string[], text: string): RecognizedText | null;
}

/** Outline of the stroke being drawn, from the points so far. */
export const strokeOutline: (style: StrokeStyle, points: InkPoint[]) => number[];

/** What one touch event adds to the wet ink (#190, #182); polygons are x0, y0, x1, y1, ... in pt. */
export interface WetInk {
  /** Drop the pieces kept so far. Rare. */
  restart: boolean;
  /** A new final piece, or empty: keep it until the pen lifts. */
  piece: number[];
  /** Replaces the previous live polygon. */
  live: number[];
}

/** The stroke the pen is drawing, as wet ink: each event costs the same however long the stroke is. */
export class WetStroke {
  constructor(style: StrokeStyle);
  /** The points since the last call; predicted points are drawn this once. */
  add(points: InkPoint[], predicted: InkPoint[]): WetInk;
}
/** 'blank', 'lined', 'dotted', 'grid' */
export const builtinTemplates: () => string[];
/** M9: folder colors as palette names. */
export const folderColors: () => string[];
/** M9: folder symbols. */
export const folderSymbols: () => string[];
/** M9: one built-in notebook cover; color is '#RRGGBB'. */
export interface BuiltinCover {
  id: string;
  name: string;
  color: string;
}
export const builtinCovers: () => BuiltinCover[];
/** M9: a built-in cover as PNG, widthPx wide; empty for an unknown id. */
export const builtinCoverPng: (id: string, widthPx: number) => Uint8Array;

// M2: the library tree, trash, Markdown notes and search.

export type ItemKind = 'folder' | 'notebook' | 'note' | 'file';

export interface LibraryItem {
  /** Relative to the library root, '/' between names. */
  path: string;
  name: string;
  kind: ItemKind;
  parent: string;
  modifiedMs: number;
  createdMs: number;
  /** Bytes; for a notebook all its files, for a folder 0. */
  size: number;
  childCount: number;
  /** Set for notebooks. */
  notebookId?: string;
  /** An encrypted note, notebook or folder (SYN-23). */
  encrypted: boolean;
  /** M9: a folder's color, a name from folderColors(). */
  color?: string | null;
  /** M9: a folder's symbol, a name from folderSymbols(). */
  symbol?: string | null;
  /** M9: a notebook's cover: 'page', 'builtin:<id>' or 'image:assets/...'; null for the default. */
  cover?: string | null;
  /** M9: pinned to the top of its folder and the home screen. */
  pinned?: boolean;
  /** M9: a locked notebook (PAG-25), encrypted too. */
  locked?: boolean;
  /** M9: a closed locked notebook while titles are hidden: show "Locked notebook" instead of name. */
  titleHidden?: boolean;
}

export type SortField = 'name' | 'modified' | 'created' | 'size' | 'kind';

export interface SortOrder {
  field: SortField;
  ascending: boolean;
  foldersFirst: boolean;
}

export interface TrashEntry {
  id: string;
  name: string;
  kind: ItemKind;
  originalParent: string;
  trashedMs: number;
  daysLeft: number;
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
  /** Matches are wrapped in U+0002 ... U+0003. */
  snippet: string;
  /** From 0. */
  line: number;
}

export interface LinkRef {
  sourcePath: string;
  sourceTitle: string;
  /** From 0. */
  line: number;
  context: string;
}

export interface TagCount {
  /** Without '#'; nested tags use '/'. */
  tag: string;
  count: number;
}

export interface TagOperationReport {
  changedNotes: number;
  /** Every locked note is counted because its tags cannot be checked. */
  skippedLockedNotes: number;
}

export interface SavedSearch {
  /** Empty to create a search. Keep the assigned id to update it. */
  id: string;
  name: string;
  query: string;
  folder?: string;
  tag?: string;
  kind?: string;
}

export interface NoteProperty {
  key: string;
  value: string;
}

export type MdSpanKind =
  | 'heading' | 'bold' | 'italic' | 'strike' | 'highlight' | 'inlineCode' | 'codeBlock'
  | 'quote' | 'listMarker' | 'taskOpen' | 'taskDone' | 'link' | 'wikilink' | 'embed'
  | 'tag' | 'url' | 'frontMatter' | 'rule' | 'table' | 'math' | 'comment' | 'syntax';

/** start and end are UTF-16 offsets; level is the heading level, else 0. */
export interface MdSpan {
  start: number;
  end: number;
  kind: MdSpanKind;
  level: number;
}

/** Offsets are UTF-16 code units. */
export class InkNote {
  path(): string;
  title(): string;
  text(): string;
  /** Throws when the range is outside the text. */
  replace(start: number, len: number, text: string): void;
  setText(text: string): void;
  undo(): boolean;
  redo(): boolean;
  canUndo(): boolean;
  canRedo(): boolean;
  /** Writes the CRDT log and the .md file. Throws on failure. */
  save(): void;
  /** M2b. Applies changes from other devices since the last call; apply the edits in order. */
  takeRemoteEdits(): TextEdit[];
}

/** Style ranges for the editors. */
export const markdownSpans: (text: string) => MdSpan[];
/** Reading view HTML; links resolve in the library opened last. */
export const markdownHtml: (text: string, notePath: string) => string;
/** Front matter properties, in order. */
export const noteProperties: (text: string) => NoteProperty[];

// M2b part 2: sync without a server (LAN, SYN-09) and through the
// person's own cloud folder (SYN-29).

export type Transport = 'server' | 'lan' | 'googledrive' | 'dropbox' | 'onedrive' | 'icloud' | 'webdav';
/** 'webdav' is turned on with enableWebdavSync, not by signing in. */
export type CloudProvider = 'googledrive' | 'dropbox' | 'onedrive' | 'webdav';

export interface CloudAuthRequest {
  /** Open in the browser; the provider sends the person back to the redirect URI. */
  url: string;
  state: string;
}

export interface LanPeer {
  deviceId: string;
  name: string;
  connected: boolean;
}

/** LAN discovery done by the app with mDNS for '_inkstead._tcp'. Called on the JS thread. */
export interface LanAdapter {
  /** Called again every hour with a new TXT record: replace the old advertisement. */
  startAdvertising(serviceName: string, port: number, txt: Record<string, string>): void;
  stopAdvertising(): void;
  /** Report results with lanServiceFound and lanServiceLost. */
  startBrowsing(): void;
  stopBrowsing(): void;
}

/** A join waiting for the other device's user: show confirmCode(), then finish(). */
export class JoinPending {
  confirmCode(): string;
  finish(): Promise<InkLibrary>;
  cancel(): void;
}

export interface PairingRequest {
  id: string;
  deviceName: string;
  platform: string;
  confirmCode: string;
}

/** Starts joining with a QR payload (server or LAN) or a typed code plus serverUrl. */
export const startJoin: (offer: string, serverUrl: string | null, targetDir: string, appDataDir: string,
  deviceName: string, platform: string) => Promise<JoinPending>;
/** Deterministic cryptographic fingerprint of a device's base64url public key (SYN-07). */
export const deviceFingerprint: (deviceId: string) => string;
export const cloudAuthStartForJoin: (provider: CloudProvider, clientId: string, redirectUri: string) => CloudAuthRequest;
export const startJoinFromCloud: (provider: CloudProvider, clientId: string, redirectUrl: string, targetDir: string,
  appDataDir: string, deviceName: string, platform: string) => Promise<JoinPending>;

// M3: PDF and EPUB. Rectangles are PDF points, origin at the top left of the visible page
// (crop box after /Rotate), y down. Pages count from 0; `#page=N` links in notes count from 1.
// EPUB hrefs are paths from the zip root. For EPUBs, `cfi` carries a Readium Locator as JSON
// (or a CFI). This build has no PDFium: pageText, PDF search, renderPage, renderTile,
// formFields and exportPdf throw; call setPageSize with PDF Kit's size before openInkPage.

export type DocKind = 'pdf' | 'epub';
export type FieldKind = 'text' | 'checkbox' | 'radio';

export interface DocSize { width: number; height: number; }
export interface DocRect { x: number; y: number; width: number; height: number; }

export interface OutlineEntry {
  title: string;
  level: number;
  page: number | null;
  href: string | null;
}

export interface Highlight {
  id: string;
  /** `highlight`, `underline`, `strikethrough` or `note`. */
  kind: string;
  page: number | null;
  rects: DocRect[];
  cfi: string | null;
  quote: string;
  /** "#RRGGBBAA" */
  color: string;
  note: string;
  createdMs: number;
}

/** One line in reading order; one rect per character (code point) of text. */
export interface TextRun { text: string; rects: DocRect[]; }

/** The match in snippet sits between U+0002 and U+0003. */
export interface DocHit {
  page: number | null;
  href: string | null;
  rects: DocRect[];
  snippet: string;
}

/** A radio button's id is "<name>#<export value>"; options start with its own export value. */
export interface FormField {
  id: string;
  name: string;
  kind: FieldKind;
  page: number;
  rect: DocRect;
  value: string;
  options: string[];
  readOnly: boolean;
}

export interface EpubLocation { href: string; cfi: string; progression: number; }

export interface DocBookmark {
  id: string;
  page: number | null;
  href: string | null;
  title: string;
  createdMs: number;
}

export class InkDocument {
  kind(): DocKind;
  path(): string;
  title(): string;
  /** PDF pages; for an EPUB the number of Readium positions. */
  pageCount(): number;
  pageSize(page: number): DocSize;
  setPageSize(page: number, width: number, height: number): void;
  isRtl(): boolean;
  outline(): OutlineEntry[];
  pageText(page: number): TextRun[];
  search(query: string, limit: number): DocHit[];
  renderPage(page: number, scale: number): Uint8Array;
  renderTile(page: number, scale: number, rect: DocRect): Uint8Array;
  openInkPage(page: number): InkPage;
  margin(page: number): number;
  setMargin(page: number, widthPt: number): void;
  highlights(): Highlight[];
  addHighlight(page: number | null, rects: DocRect[], cfi: string | null, quote: string,
    color: string, note: string): Highlight;
  /** kind: 'highlight' | 'underline' | 'strikethrough' | 'note'. */
  addAnnotation(kind: string, page: number | null, rects: DocRect[], cfi: string | null,
    quote: string, color: string, note: string): Highlight;
  /** An empty color keeps it. */
  updateHighlight(id: string, color: string, note: string): void;
  /** Changes the note only while it is still `expected`, and the color (empty keeps it). False when the note changed. */
  updateHighlightIf(id: string, color: string, note: string, expected: string): boolean;
  /** Changes only the color; the note stays as it is. */
  updateHighlightColor(id: string, color: string): void;
  /** Turns a highlight into `underline` or `strikethrough`, or back to `highlight`. Notes keep their kind. */
  setHighlightKind(id: string, kind: string): void;
  deleteHighlight(id: string): void;
  formFields(page: number): FormField[];
  setFormValue(fieldId: string, value: string): void;
  exportPdf(destPath: string, flatten: boolean): void;
  /** Returns the note path. */
  excerpt(page: number, rect: DocRect, png: Uint8Array, notePath: string): string;
  pageLabel(page: number): string;
  bookmarks(): DocBookmark[];
  addBookmark(page: number | null, href: string | null, title: string): string;
  removeBookmark(id: string): void;
  /** "Your outline": the reader's own headings, in page order. */
  ownOutline(): OwnOutlineEntry[];
  /** Adds a heading of your own (`id` null) or changes one; returns its id. */
  setOwnOutlineEntry(id: string | null, title: string, level: number, page: number | null, href: string | null): string;
  removeOwnOutlineEntry(id: string): void;
  /** "Insert page after": a page of your own after PDF page `page` (from 0); `paper` is `blank`, `lined`, `dotted` or `grid`. Returns its ink page id. */
  insertPageAfter(page: number, paper: string): string;
  /** PDF pages and inserted pages in reading order. */
  readingOrder(): ReadingPage[];
  /** The ink of a page made by `insertPageAfter`, to write on it. */
  openInsertedPage(inkPage: string): InkPage;
  deleteInsertedPage(inkPage: string): void;
  epubPosition(): EpubLocation | null;
  setEpubPosition(loc: EpubLocation): void;
  readingPage(): number | null;
  setReadingPage(page: number): void;
  epubToc(): OutlineEntry[];
  epubResource(href: string): Uint8Array;
  /** 'en', 'nl' or 'ar': headings in Book.epub.md. */
  setLanguage(lang: string): void;
  /** The annotations as Markdown without anchors, for sharing. */
  annotationsMarkdown(): string;
  /** Writes File.pdf.md / Book.epub.md and the ink; on pause. */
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
  /** For notebook checkboxes: the checkbox object, for InkPage.toggleCheckbox. */
  objectId?: string | null;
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

/** A part of the library whose tasks couldn't be read (R-14). The path is for matching only, never for showing. */
export interface UnreadPart {
  /** An empty path denotes the library root and matches every reminder path in the library. */
  path: string;
  /** 'folder', 'unreadable', 'partial' or 'protected'. */
  reason: string;
}

/** Keep every planned reminder in or under an unread path. An empty unread path covers the whole library. */
export interface ReminderList {
  reminders: Reminder[];
  unread: UnreadPart[];
}

export interface Reminder {
  /** The scheduling id used by current clients. */
  id: string;
  /** The id to cancel after publishing a replacement using scopedId. */
  legacyId?: string;
  /** The R-15 id, scoped to the library, task and fire time. */
  scopedId?: string;
  /** The lasting id of the library the task is in. Only the open library's reminders are planned. */
  libraryId?: string;
  taskId: string;
  title: string;
  body: string;
  path: string;
  line: number;
  fireAtMs: number;
}

export type ReminderTaskState = 'found' | 'wrongLibrary' | 'gone' | 'unknown';

export interface ReminderTask {
  state: ReminderTaskState;
  /** Present only when the task was found in the open library. */
  task?: TaskItem | null;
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
  /** Like reminders, with what couldn't be read (R-14): keep every planned reminder in or under an unread path. */
  remindersChecked?(fromMs: number, limit: number): ReminderList;
  /** Resolves a reminder action in its owning library. Keep the reminder when its state is unknown. */
  reminderTask?(libraryId: string, taskId: string): ReminderTask;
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
// --- M4 ---
// Advanced pen and canvas. Interfaces below merge with the ones above (new fields and
// methods). PenStyle.tool takes the wider PenToolM4; StrokeView.style.tool can now also
// carry one of the four new pens.
export type PenToolM4 = PenTool | 'calligraphy' | 'softpaint' | 'brush' | 'tape' | 'watercolor';
export type LineStyle = 'solid' | 'dashed' | 'dotted';

/**
 * The full M4 pen. opacity 0..1; nibAngle (degrees) and ratio: calligraphy only;
 * fill: '#RRGGBBAA' for closed shapes; heads: '' | 'none' | 'start' | 'end' | 'both',
 * optionally with ':open', ':closed' or ':circle'; pattern: tape only, '' for none.
 */
export interface PenStyle {
  tool: PenToolM4;
  color: string;
  width: number;
  lineStyle: LineStyle;
  opacity: number;
  nibAngle: number;
  ratio: number;
  fill?: string | null;
  heads: string;
  pattern: string;
  /** Watercolor only (PEN-34): 0 (dry) to 1 (wet); medium when missing. */
  wetness?: number | null;
  /** Watercolor only: the paper texture; on when missing. */
  texture?: boolean | null;
}

export interface StrokeView {
  layer: string;
  z: string;
  shape?: string | null;
  /** Fill polygon of a filled shape, drawn under outline; empty without fill. */
  fillOutline: number[];
  fillColor?: string | null;
  pattern?: string | null;
  mirrorOf?: string | null;
  group?: string | null;
}

export interface PageChange {
  addedObjects: CanvasObject[];
  removedObjects: string[];
}

export interface PageSummary {
  /** 'paper' | 'whiteboard' */
  kind: string;
  locked: boolean;
  /** '2027', '2027-03', '2027-W11' or '2027-03-15' on planner pages. */
  plannerDate?: string | null;
}

/** params: the shape JSON; outline: the centerline to stroke while adjusting. */
export interface ShapeFit {
  kind: string;
  params: string;
  outline: number[];
}

/** kind: 'vertical' | 'horizontal' | 'both' | 'radial:N'. */
export interface MirrorAxis { kind: string; x: number; y: number; angleDeg: number; }
/** kind: 'ruler' | 'setsquare' | 'protractor'. */
export interface RulerPose { kind: string; x: number; y: number; angleDeg: number; scale: number; }
export interface CommitOptions {
  scribble: boolean;
  mirror?: MirrorAxis | null;
  ruler?: RulerPose | null;
  /** The new stroke's id, from newStrokeId() at pen-down (pencil T3); empty: the core makes one. */
  id?: string | null;
}
/** A fresh stroke id for the stroke the pen starts (pencil T3). */
export const newStrokeId: () => string;
/** kind: 'stroke' | 'scribble' | 'ruled' | 'check'. */
export interface CommitResult { change: PageChange; kind: string; lengthPt: number; }
/** kind: 'length' (cm) | 'angle' (degrees) | 'area' (cm²) | 'perimeter' (cm). */
export interface Measurement { kind: string; value: number; label: string; }

/** napi string enum, lowercase: LinkCard is 'linkcard'. */
export type ObjectKind = 'text' | 'table' | 'image' | 'sticker' | 'link' | 'linkcard' | 'frame' |
  'connector' | 'checkbox' | 'unknown';

/** w or h below 0: the box grows with its content. path: routed line of a connector. */
export interface CanvasObject {
  id: string;
  kind: ObjectKind;
  layer: string;
  z: string;
  x: number;
  y: number;
  w: number;
  h: number;
  rot: number;
  locked: boolean;
  group?: string | null;
  link?: string | null;
  json: string;
  path: number[];
}

export interface Anchor { name: string; x: number; y: number; }
/** An empty anchor picks the anchor nearest to (x, y). */
export interface ConnectorEnd { objectId?: string | null; anchor: string; x: number; y: number; }

export interface SelectKinds {
  ink: boolean;
  highlights: boolean;
  shapes: boolean;
  tape: boolean;
  images: boolean;
  text: boolean;
  stickers: boolean;
}
export interface Selection { strokes: string[]; objects: string[]; lockedSkipped: number; }
/** guides: x0, y0, x1, y1 per guide line. */
export interface SnapResult { dx: number; dy: number; guides: number[]; spacing?: number | null; }
export interface EraseFilter {
  ink: boolean;
  highlights: boolean;
  shapes: boolean;
  tape: boolean;
  color?: string | null;
  layer?: string | null;
}

export interface LayerInfo {
  id: string;
  name: string;
  order: string;
  visible: boolean;
  locked: boolean;
  opacity: number;
  hiddenOnPage: boolean;
  deletedAtMs?: number | null;
}

/** parent: '' at the top level. */
export interface OutlineItem {
  id: string;
  title: string;
  pageId: string;
  y: number;
  parent: string;
  order: string;
  pageDeleted: boolean;
}

export interface InkPage {
  commit(style: PenStyle, points: InkPoint[], opts: CommitOptions): CommitResult;
  addShape(style: PenStyle, fit: ShapeFit): PageChange;
  measure(ids: string[], scale: number): Measurement | null;
  objects(): CanvasObject[];
  objectsIn(rect: Rect): CanvasObject[];
  strokesIn(rect: Rect): StrokeView[];
  addObject(json: string): CanvasObject;
  /** patch: JSON merge patch. */
  updateObject(id: string, patch: string): PageChange;
  /** cell: 'rowId:colId' for a table cell. */
  objectText(id: string, cell: string | null): string;
  /** start and len in UTF-16 units. */
  editObjectText(id: string, cell: string | null, start: number, len: number, text: string): PageChange;
  /** op: 'insertRow' | 'insertCol' | 'deleteRow' | 'deleteCol' | 'moveRow' | 'moveCol'. */
  tableEdit(id: string, op: string, index: number, to: number): PageChange;
  tableMarkdown(id: string): string;
  tableTsv(id: string): string;
  toggleCheckbox(id: string): PageChange;
  anchors(id: string): Anchor[];
  /** route: 'straight' | 'elbow' | 'curved'. */
  connect(from: ConnectorEnd, to: ConnectorEnd, route: string, heads: string): CanvasObject;
  mermaid(sel: Selection): string;
  select(polygon: number[], mostly: boolean, kinds: SelectKinds): Selection;
  selectRect(rect: Rect, mostly: boolean, kinds: SelectKinds): Selection;
  hit(x: number, y: number, r: number): Selection;
  mirrorGroup(id: string): Selection;
  transformItems(sel: Selection, m: Affine): PageChange;
  /** op: 'front' | 'back' | 'forward' | 'backward'. */
  reorder(sel: Selection, op: string): PageChange;
  group(sel: Selection): string;
  ungroup(id: string): PageChange;
  setLocked(sel: Selection, locked: boolean): PageChange;
  setStyle(sel: Selection, color: string | null, width: number | null): PageChange;
  moveToLayer(sel: Selection, layerId: string): PageChange;
  setActiveLayer(layerId: string): void;
  snap(sel: Selection, dx: number, dy: number, grid: boolean, objects: boolean): SnapResult;
  /** how: 'left' | 'center' | 'right' | 'top' | 'middle' | 'bottom'. */
  align(sel: Selection, how: string): PageChange;
  /** axis: 'horizontal' | 'vertical'. */
  distribute(sel: Selection, axis: string): PageChange;
  straighten(sel: Selection): PageChange;
  reflow(sel: Selection, width: number, rtl: boolean | null): PageChange;
  restyle(sel: Selection, amount: number): PageChange;
  restylePreview(sel: Selection, amount: number): StrokeView[];
  restoreOriginal(sel: Selection): PageChange;
  eraseStrokesFiltered(path: InkPoint[], radius: number, filter: EraseFilter): PageChange;
  erasePartialFiltered(path: InkPoint[], radius: number, filter: EraseFilter): PageChange;
  eraseAll(filter: EraseFilter): PageChange;
  countMatching(filter: EraseFilter): number;
  /** An .inkj fragment (clipboard type org.inkstead.inkj). */
  copy(sel: Selection): string;
  paste(fragment: string, x: number, y: number): PageChange;
  contentBounds(): Rect;
  minimapSvg(): string;
}

export interface InkNotebook {
  layers(pageId: string): LayerInfo[];
  addLayer(name: string, above: string | null): LayerInfo;
  updateLayer(info: LayerInfo): void;
  setLayerHiddenOn(id: string, pageId: string, hidden: boolean): void;
  moveLayer(id: string, to: number): void;
  duplicateLayer(id: string): LayerInfo;
  deleteLayer(id: string): void;
  restoreLayer(id: string): void;
  mergeLayerDown(id: string): void;
  moveItems(fromPage: string, sel: Selection, toPage: string, m: Affine): PageChange;
  /** Returns the ids of the pages that changed. */
  insertSpace(pageId: string, y: number, dy: number, pushToNext: boolean): string[];
  setPageLocked(pageId: string, locked: boolean): void;
  openInRead(): boolean;
  setOpenInRead(read: boolean): void;
  addWhiteboardPage(at: number): PageSummary;
  outline(): OutlineItem[];
  addOutline(title: string, pageId: string, y: number, parent: string): OutlineItem;
  updateOutline(item: OutlineItem): void;
  deleteOutline(id: string): void;
  sortOutlineByPage(): void;
  /** Stores bytes once; returns the src 'assets/<hash>.<ext>'. */
  addAsset(bytes: Uint8Array, ext: string): string;
  assetPath(src: string): string;
  assetArt(src: string): TemplateArt | null;
  /** Empty pageIds: every page; empty layerIds: the visible layers. */
  exportPdf(dest: string, pageIds: string[], layerIds: string[], tape: boolean): void;
  placeSticker(packId: string, stickerId: string): string;
  plannerPage(date: string): string | null;
  templateArt(pageId: string): TemplateArt | null;
}

export interface ArtPath {
  /** x0, y0, x1, y1, ... in pt. */
  outline: number[];
  color: string;
  fill: boolean;
}

export interface ArtText {
  x: number;
  y: number;
  size: number;
  text: string;
  weight: number;
  /** 'start' | 'center' | 'end' in the writing direction. */
  align: string;
  rtl: boolean;
}

export interface Hotspot {
  rect: Rect;
  pageId: string;
}

export interface DaySlot {
  date: string;
  rect: Rect;
}

export interface TemplateArt {
  paths: ArtPath[];
  texts: ArtText[];
  hotspots: Hotspot[];
  slots: DaySlot[];
}

export interface PlannerSpec {
  title: string;
  /** '2027', '2027-03' or '2027-03-15'. */
  from: string;
  to: string;
  /** Any of 'year', 'month', 'week', 'day'. */
  pages: string[];
  /** 'monday' | 'sunday' | 'saturday'. */
  weekStart: string;
  /** 'en' | 'nl' | 'ar'. */
  locale: string;
  hijri: boolean;
  /** 'classic' | 'warm' | 'mono'. */
  style: string;
  /** 'A4' | 'A5' | 'Letter'. */
  paper: string;
  /** 'rows' | 'columns'. */
  weekLayout: string;
}

export interface LinkTarget {
  /** 'page' | 'note' | 'document' | 'web' | 'missing'. */
  kind: string;
  path: string;
  pageId?: string;
  heading?: string;
  /** Document page, from 0. */
  page?: number;
  url?: string;
}

export interface StickerPack {
  id: string;
  name: string;
  builtin: boolean;
  hidden: boolean;
}

export interface Sticker {
  id: string;
  name: string;
  keywords: string[];
  /** 'ink' | 'svg' | 'png'. */
  kind: string;
  path: string;
}

export interface InkBlockInfo {
  svgPath: string;
  inkjPath: string;
  embed: string;
  width: number;
  height: number;
}

export interface InkLibrary {
  resolveInkLink(target: string, fromPath: string): LinkTarget;
  pageBacklinks(notebookPath: string, pageId: string): LinkRef[];
  createWhiteboard(parent: string, title: string): LibraryItem;
  createPlanner(parent: string, spec: PlannerSpec): LibraryItem;
  stickerPacks(): StickerPack[];
  stickers(packId: string, query: string, lang: string): Sticker[];
  setPackHidden(packId: string, hidden: boolean): void;
  exportPack(packId: string, dest: string): void;
  importPack(zip: string): StickerPack;
  stickerFromSelection(notebookId: string, pageId: string, sel: Selection, name: string, packId: string): Sticker;
  stickerFromImage(png: Uint8Array, name: string, packId: string): Sticker;
  stickerArt(packId: string, stickerId: string, size: number): TemplateArt;
  /** background: 'blank' | 'lined' | 'dotted' | 'grid'. */
  createInkBlock(notePath: string, width: number, height: number, background: string): InkBlockInfo;
  /** Saving the page also rewrites the .svg. */
  openInkBlock(inkjPath: string): InkPage;
  setInkBlockSize(inkjPath: string, width: number, height: number): void;
}

export const recognizeShape: (style: PenStyle, points: InkPoint[], always: boolean) => ShapeFit | null;
export const adjustShape: (fit: ShapeFit, x: number, y: number) => ShapeFit;
export const panelShape: (kind: string, rect: Rect) => ShapeFit;
export const snapRulerAngle: (deg: number) => number;
export const fragmentSvg: (fragment: string) => string;
// --- end M4 ---

// Text recognition (M5, AUD-12 and AUD-13). Core Vision Kit answers with a promise, so it runs in
// two steps: prepare the input, run textRecognition.recognizeText on it, then finish with the words.

export type RecognizerInput = 'image' | 'ink';

/** The engine that read the input, for example id "harmony-vision". */
export interface RecognizerInfo {
  id: string;
  version: string;
}

/** pt on the page; tMs in Unix milliseconds. */
export interface RecognizerPoint {
  x: number;
  y: number;
  tMs: number;
}

export interface RecognizerTrace {
  points: RecognizerPoint[];
}

/** A word as the engine reports it. rect in image pixels for an image, pt for ink. */
export interface RecognizerWord {
  text: string;
  alt: string[];
  conf: number;
  rect?: Rect;
  line?: number;
}

/** langs are BCP 47 tags in order of preference; context is the text before the selection. */
export interface RecognizeSettings {
  langs: string[];
  ignoreMarks: boolean;
  context?: string;
}

/** rect in pt on the page (or in the file's unit for OCR); strokes empty for OCR. */
export interface RecognizedWord {
  text: string;
  alt: string[];
  conf: number;
  lowConfidence: boolean;
  rect: Rect;
  line: number;
  strokes: string[];
}

/** text: lines joined by newlines, words by spaces. current is false when the page changed since. */
export interface RecognizedText {
  engine: string;
  engineVersion: string;
  langs: string[];
  words: RecognizedWord[];
  text: string;
  looksLikeMath: boolean;
  current: boolean;
}

/** Input for the engine: image() is 8-bit gray, imageWidth by imageHeight; or traces() for ink. */
export class TextRecognition {
  readonly isEmpty: boolean;
  readonly imageWidth: number;
  readonly imageHeight: number;
  image(): Uint8Array | null;
  traces(): RecognizerTrace[];
  /** The result; for background recognition also stored next to the page. */
  finish(engine: RecognizerInfo, words: RecognizerWord[]): RecognizedText;
}

/** page from 0 (0 for an image); handwritten offers the handwriting route. */
export interface OcrPageText {
  page: number;
  engine: string;
  words: RecognizedWord[];
  text: string;
  handwritten: boolean;
}

/** path is the item path of the PDF or image; unit 'pt' for a PDF page, 'px' for an image. */
export interface OcrInput {
  path: string;
  page: number;
  unit: string;
  width: number;
  height: number;
  imageWidth: number;
  imageHeight: number;
}

export interface OcrProgress {
  done: number;
  total: number;
}
// --- M5 ---
// Audio recorded with the pen (AUD-01 to AUD-06). Times are milliseconds within a recording,
// pauses left out. The app records ADTS-AAC (AAC-LC, 48 kHz mono) into the chunk file the core
// names and calls nextRecordingChunk after chunkMs of audio. Methods throw an Error with a
// readable message.
export type ReplayMode = 'follow' | 'dimfuture' | 'buildup' | 'off';

export interface RecordingSegment {
  /** RFC 3339 UTC with milliseconds. */
  wallStart: string;
  fromMs: number;
  toMs: number;
}

/** kind: 'page' | 'marker' | 'interrupted' | 'route-change' or newer; detail: page id, label, reason or route. */
export interface RecordingEvent {
  atMs: number;
  kind: string;
  detail: string;
}

export interface RecordingInfo {
  id: string;
  title: string;
  /** File name in the notebook's audio/ folder. */
  file: string;
  sha256: string;
  started: string;
  durationMs: number;
  sampleRate: number;
  channels: number;
  bitrate: number;
  /** 'import' for an imported file. */
  source: string | null;
  originalName: string | null;
  transcript: string | null;
  segments: RecordingSegment[];
  events: RecordingEvent[];
}

export interface RecordingSize {
  recording: RecordingInfo;
  /** 0 when the file is not on this device (yet). */
  bytes: number;
  local: boolean;
}

export interface RecordingStart {
  id: string;
  chunkPath: string;
  chunkMs: number;
}

export interface RecordingStatus {
  id: string;
  notebookId: string;
  title: string;
  elapsedMs: number;
  paused: boolean;
  chunk: number;
  chunkPath: string;
}

export interface RepairedRecording {
  notebookId: string;
  notebookPath: string;
  recording: RecordingInfo;
  droppedBytes: number;
}

export interface AudioStamp { rec: string; atMs: number; }
export interface StampedItem { id: string; rec: string; atMs: number; }

/** atMs: the item's time (a group's earliest); playFromMs: atMs minus the lead-in. */
export interface AudioHit {
  id: string;
  rec: string;
  atMs: number;
  playFromMs: number;
}

/** audioReplay in book.json. futureOpacity 0.1..0.5, highlightMs 1000..10000. */
export interface ReplaySettings {
  mode: ReplayMode;
  followPage: boolean;
  futureOpacity: number;
  highlightMs: number;
  showUntimestamped: boolean;
}

/** opacity multiplies the item's own; highlight 0..1 in the accent color; points null = all. */
export interface ItemReplay {
  id: string;
  visible: boolean;
  opacity: number;
  highlight: number;
  outline: boolean;
  points: number | null;
}

export interface PageMoment { atMs: number; pageId: string; }
export interface AudioUsage { notebookId: string; path: string; recordings: number; bytes: number; }

export interface TimeLink {
  notebook: string;
  rec: string;
  /** 'm4a' or 'aac'. */
  ext: string;
  atMs: number;
  filePath: string;
}

export interface InkLibrary {
  /** bitrate 48000, 64000 or 128000. One recording per device. */
  startRecording(notebookId: string, title: string, bitrate: number, pageId: string | null): RecordingStart;
  pauseRecording(): RecordingStatus;
  resumeRecording(): RecordingStatus;
  recordingStatus(): RecordingStatus | null;
  markRecording(label: string): number;
  labelRecordingMark(atMs: number, label: string): void;
  recordingPage(pageId: string): number;
  /** Logs an 'interrupted' event and pauses. */
  interruptRecording(reason: string): RecordingStatus;
  recordingRouteChange(to: string): number;
  nextRecordingChunk(): string;
  /** Close the chunk file first. Joins the chunks into r_<ULID>.m4a without re-encoding. */
  stopRecording(): RecordingInfo;
  cancelRecording(): void;
  /** At launch: chunks a crash left behind become recordings, up to the last whole frame. */
  repairRecordings(): RepairedRecording[];
  audioStamp(notebookId: string, durationMs: number): AudioStamp | null;
  startWriteAlong(notebookId: string, rec: string, positionMs: number): void;
  updateWriteAlong(positionMs: number, playing: boolean, rate: number): void;
  stopWriteAlong(): void;
  /** To the library trash; restoreTrash brings it back. */
  deleteRecording(notebookId: string, rec: string, removeTimestamps: boolean): TrashEntry;
  /** M4A (AAC-LC) or ADTS-AAC, kept as it is. */
  importRecording(notebookId: string, path: string, title: string): RecordingInfo;
  audioUsage(): AudioUsage[];
  playbackPosition(rec: string): number | null;
  setPlaybackPosition(rec: string, atMs: number): void;
}

export interface InkNotebook {
  recordings(): RecordingInfo[];
  recordingSizes(): RecordingSize[];
  audioPath(rec: string): string;
  renameRecording(rec: string, title: string): RecordingInfo;
  labelMark(rec: string, atMs: number, label: string): RecordingInfo;
  audioReplay(): ReplaySettings;
  setAudioReplay(settings: ReplaySettings): void;
  /** Returns how many items lost their stamp; open pages hand it out with takeRemoteChange. */
  clearAudioTimestamps(rec: string): number;
  recordingMoments(rec: string): PageMoment[];
}

export interface InkPage {
  stampedItems(): StampedItem[];
  /** A finger tap in pt; finds a stamped item within 12 pt. */
  audioHit(x: number, y: number, leadMs: number): AudioHit | null;
  audioReplay(rec: string, tMs: number, settings: ReplaySettings): ItemReplay[];
}

export const audioTimeLink: (notebookPath: string, rec: string, ext: string, atMs: number) => string;
export const parseAudioTimeLink: (link: string) => TimeLink | null;
export const followPage: (moments: PageMoment[], tMs: number) => string | null;
// --- end M5 ---

// --- M5 speech ---
// Voice notes (AUD-07), transcription on the device (AUD-08), speech models (AUD-09), speakers
// (AUD-10) and transcripts (AUD-11). Recordings are named by their library path:
// 'Courses/Biology.ink/audio/r_….m4a' or 'Voice notes/audio/2026-10-25 091402.m4a'. Times are
// milliseconds within the recording. The speech engine is the core's own whisper.cpp (built with
// the 'whisper' feature); runSpeechJob, downloadSpeechModel and refreshSpeechManifest run on a
// worker thread and return Promises. Methods throw an Error with a readable message.

export interface VoiceConversation {
  /** Library path of the conversation's Markdown note. */
  path: string;
  title: string;
  messages: number;
  /** Newest message, Unix ms (0 when empty). */
  lastMs: number;
}

export type VoiceMessageKind = 'voice' | 'text' | 'photo';

export type TranscriptState =
  'notstarted' | 'queued' | 'running' | 'waitingmodel' | 'paused' | 'nospeech' | 'done' | 'failed';

export interface VoiceMessage {
  id: string;
  kind: VoiceMessageKind;
  /** Unix ms. */
  atMs: number;
  /** The local time when it was made, 'Oct 25, 2026, 09:14'. */
  heading: string;
  audioPath: string | null;
  photoPath: string | null;
  durationMs: number;
  lang: string;
  model: string;
  /** The transcript, the typed text or the caption. */
  text: string;
  transcript: TranscriptState;
  /** Audio transcribed so far. */
  doneMs: number;
  /** Why transcription failed. */
  message: string;
}

export interface VoiceNoteStart {
  id: string;
  /** Write ADTS-AAC frames here (AAC-LC, mono), as for a notebook recording. */
  chunkPath: string;
}

export interface TranscriptWord {
  text: string;
  atMs: number;
  /** 0 to 1. */
  conf: number;
  /** Under 0.5: a dotted underline. */
  lowConfidence: boolean;
}

export interface TranscriptCue {
  index: number;
  startMs: number;
  endMs: number;
  /** Speaker key ('S1', ...), null when speakers are not labelled. */
  speaker: string | null;
  speakerName: string | null;
  lang: string | null;
  /** Word times spread evenly, not measured. */
  approximate: boolean;
  /** Starts a paragraph (a pause or a change of speaker). */
  newParagraph: boolean;
  words: TranscriptWord[];
}

export interface TranscriptSpeaker {
  key: string;
  name: string;
}

export interface TranscriptInfo {
  audioPath: string;
  /** 'local' or 'api:<connection>'. */
  engine: string;
  model: string;
  lang: string;
  created: string;
  /** False while it is being made; doneMs tells how far. */
  complete: boolean;
  doneMs: number;
  durationMs: number;
  cues: TranscriptCue[];
  speakers: TranscriptSpeaker[];
  /** Segments left out as likely repetition loops. */
  filtered: number;
}

export interface TranscriptMatch {
  cue: number;
  word: number;
  len: number;
  atMs: number;
}

export type TranscriptFormat = 'markdown' | 'text' | 'webvtt' | 'srt';

export type SpeechJobState =
  'queued' | 'waitingmodel' | 'running' | 'paused' | 'done' | 'nospeech' | 'failed';

export interface SpeechJobOptions {
  /** 'auto' or a Whisper language code. */
  lang: string;
  /** Model id; '' for the default (small-q5_1). */
  model: string;
  translate: boolean;
  /** "Use vocabulary from the note". */
  vocabulary: boolean;
  /** "Identify speakers". */
  speakers: boolean;
  /** 0 for automatic. */
  speakerCount: number;
  /** 0 for automatic. */
  threads: number;
  /** Only label the speakers of the transcript there is. */
  speakersOnly: boolean;
  /** "Transcribe again". */
  again: boolean;
}

export interface SpeechJob {
  id: string;
  audioPath: string;
  state: SpeechJobState;
  doneMs: number;
  durationMs: number;
  message: string;
  user: boolean;
  options: SpeechJobOptions;
}

export interface SpeechJobInput {
  /** The recording to decode. */
  audioFile: string;
  /** Write 16 kHz mono signed 16-bit little-endian PCM here, no header. */
  pcmFile: string;
  fromMs: number;
  sampleRate: number;
}

export type SpeechModelTier = 'veryfast' | 'fast' | 'standard' | 'accurate' | 'veryaccurate' | 'english';

export interface SpeechModel {
  id: string;
  tier: SpeechModelTier;
  file: string;
  /** Approximate download size and memory use. */
  sizeMb: number;
  ramMb: number;
  englishOnly: boolean;
  recommended: boolean;
  /** The device has enough memory for it. */
  fits: boolean;
  /** In the verified model list, so it can be downloaded. */
  available: boolean;
  installed: boolean;
  downloadBytes: number;
  version: string | null;
  newerVersion: string | null;
  lastUsedMs: number;
  /** Unused for 90 days: suggest deleting it. */
  unused: boolean;
  license: string;
}

export type ModelDownloadState = 'downloading' | 'verifying' | 'done' | 'stopped' | 'failed';

export interface ModelDownload {
  id: string;
  bytes: number;
  total: number;
  state: ModelDownloadState;
  message: string;
}

export interface TimeRange {
  fromMs: number;
  toMs: number;
}

/** A speaker model (AUD-10) from the signed model list. */
export interface SpeakerModel {
  id: string;
  available: boolean;
  installed: boolean;
  downloadBytes: number;
  version: string | null;
  newerVersion: string | null;
  license: string;
}

/** The live transcript while recording; tentative text may still change. */
export interface LiveTranscript {
  stable: string;
  tentative: string;
  heardMs: number;
  /** Paused for low battery. */
  paused: boolean;
}

export interface InkLibrary {
  /** The Inbox, made the first time. Returns its path. */
  voiceInbox(): string;
  /** Inbox first, then the most recent. */
  voiceConversations(): VoiceConversation[];
  createVoiceConversation(title: string): VoiceConversation;
  /** Oldest first. */
  voiceMessages(conversation: string): VoiceMessage[];
  /** One recording per device, notebook recording or voice note. */
  startVoiceNote(conversation: string): VoiceNoteStart;
  /** Close the chunk file first. Null for a note under half a second. */
  finishVoiceNote(): VoiceMessage | null;
  cancelVoiceNote(): void;
  voiceNoteRecording(): boolean;
  /** At launch, with repairRecordings. */
  repairVoiceNotes(): VoiceMessage[];
  addVoiceText(conversation: string, text: string): VoiceMessage;
  /** Copies the picture into 'Voice notes/photos/'. */
  addVoicePhoto(conversation: string, sourcePath: string, caption: string): VoiceMessage;
  /** "Edit transcript" (or the text or caption); word times stay. */
  editVoiceMessage(conversation: string, id: string, text: string): VoiceMessage;
  /** Its audio or picture goes to the trash. */
  deleteVoiceMessage(conversation: string, id: string): void;
  /** "Move to note": to the end of notePath, or of a new note named newTitle when null. */
  moveVoiceMessage(conversation: string, id: string, notePath: string | null, newTitle: string): string;

  /** pauseMs: a new paragraph after a longer pause (1000, 2000 or 4000). */
  transcript(audioPath: string, pauseMs: number): TranscriptInfo | null;
  editTranscriptCue(audioPath: string, cue: number, text: string, pauseMs: number): TranscriptInfo;
  /** An empty name goes back to 'Speaker 1'. */
  renameTranscriptSpeaker(audioPath: string, key: string, name: string, pauseMs: number): TranscriptInfo;
  /** An empty key makes a new speaker. */
  assignTranscriptSpeaker(audioPath: string, cue: number, key: string, pauseMs: number): TranscriptInfo;
  searchTranscript(audioPath: string, query: string): TranscriptMatch[];
  exportTranscript(audioPath: string, format: TranscriptFormat, pauseMs: number): string;
  deleteTranscript(audioPath: string): void;

  /** user: started by the user, goes first. */
  queueTranscription(audioPath: string, options: SpeechJobOptions, user: boolean): SpeechJob;
  speechJobs(): SpeechJob[];
  speechJobFor(audioPath: string): SpeechJob | null;
  /** Null while paused or when nothing can run. */
  nextSpeechJob(): SpeechJob | null;
  /** Where to write the decoded audio before runSpeechJob. */
  speechJobInput(id: string): SpeechJobInput;
  /** Rejects when the audio was not decoded; resolves to the job as it ended otherwise. */
  runSpeechJob(id: string): Promise<SpeechJob>;
  /** Heat or low battery: the running job stops after its piece. */
  pauseSpeechJobs(): void;
  resumeSpeechJobs(): void;
  speechJobsPaused(): boolean;
  cancelSpeechJob(id: string): void;

  /** ramMb: the device's memory, 0 when not known. */
  speechModels(ramMb: number): SpeechModel[];
  /** Fetches the signed model list; resolves to its version. */
  refreshSpeechManifest(baseUrl: string | null): Promise<number>;
  setSpeechManifest(json: string, signature: string): number;
  /** Downloads, checks and installs a model, going on from a partial download; resolves to its size. */
  downloadSpeechModel(id: string, ramMb: number, baseUrl: string | null): Promise<number>;
  installSpeechModel(id: string, path: string): void;
  speechModelDownload(id: string): ModelDownload | null;
  /** Pauses a download; the next one goes on from there. */
  stopSpeechModelDownload(id: string): void;
  deleteSpeechModel(id: string): void;
  speechModelsDir(): string;
  /** AUD-10: speaker labels, with a model of kind "speaker" from the model list. */
  speakerModels(): SpeakerModel[];
  /** Progress through speechModelDownload(id). */
  downloadSpeakerModel(id: string, baseUrl: string | null): Promise<number>;
  deleteSpeakerModel(id: string): void;
  speakerLabelsAvailable(): boolean;
  /** AUD-08 step 8: live transcript of the voice note being recorded; returns the model used. */
  startLiveTranscript(lang: string, rate: number): string;
  /** 16-bit little-endian mono PCM at rate Hz. Only buffers. */
  pushLiveAudio(pcm: Uint8Array, rate: number): void;
  /** Runs a pass when one is due (about once a second); the text when it changed. */
  stepLiveTranscript(): Promise<LiveTranscript | null>;
  liveTranscript(): LiveTranscript | null;
  /** Low battery: pauses live passes until cleared. */
  setLiveLowPower(low: boolean): void;
  stopLiveTranscript(): LiveTranscript | null;
}

export interface InkPage {
  /** When the items ids were written in recording rec (a lasso highlights what was said). */
  transcriptRange(ids: string[], rec: string): TimeRange | null;
}

export const speechEngineBuiltIn: () => boolean;
/** The three models suggested for the device, best first. */
export const recommendedSpeechModels: (ramMb: number) => string[];
export const smallerSpeechModel: (id: string, ramMb: number) => string | null;
// --- end M5 speech ---

// --- M5: search in handwriting and transcripts (AUD-14), math (AUD-18) and graphs (AUD-19) ---

/** Where a hit was found: an item's name, typed text, handwriting, a scan, PDF text or speech. */
export type HitSource = 'title' | 'text' | 'handwriting' | 'scan' | 'pdf' | 'transcript';

/**
 * One hit; matches in snippet sit between U+0002 and U+0003. page counts from 0; pageId opens a
 * notebook page; target is a recording id (r_...) or a notebook image (assets/...); atMs is when
 * the first matched word was said; boxes are the matched words on the page in pt (px for an image);
 * likely means found through another reading of a word or inside a longer word.
 */
export interface SourceHit {
  path: string;
  title: string;
  kind: ItemKind;
  source: HitSource;
  snippet: string;
  line: number;
  page?: number;
  pageId?: string;
  target?: string;
  atMs?: number;
  endMs?: number;
  speaker?: string;
  boxes: Rect[];
  likely: boolean;
}

/** pendingPages: notebook pages with ink that are not recognized yet. */
export interface SearchResults {
  hits: SourceHit[];
  pendingPages: number;
}

export interface InkLibrary {
  /** Typed text, names, handwriting, scans, PDF text and transcripts; in:handwriting, in:scan,
   *  in:pdf, in:audio, in:text and in:title pick one source. Best first. */
  searchAll(query: string, limit: number): SearchResults;
  /** "Search this book": the hits in one notebook, PDF or file, in page order. */
  searchIn(path: string, query: string, limit: number): SearchResults;
  /** Call after writing a .text.json, .ocr.json or .vtt; path may be that file. */
  refreshSearchSources(path: string): void;
  searchPendingPages(): number;
}

/** separator: '.', ',' or the Arabic decimal separator. */
export interface MathSettings {
  decimals: number;
  degrees: boolean;
  separator: string;
}

/** code: syntax, unsupported, unknowns, too-many-unknowns, no-unknown, undefined, no-solution,
 *  always-true. detail is English. */
export interface MathFailure {
  code: string;
  detail: string;
}

export interface MathAnswer {
  value: number;
  text: string;
  latex: string;
  error?: MathFailure;
}

export interface MathSolution {
  variable: string;
  values: number[];
  texts: string[];
  exact: boolean;
  error?: MathFailure;
}

export interface MathText {
  text: string;
  error?: MathFailure;
}

export interface MathAbilities {
  evaluate: boolean;
  solve: boolean;
  graph: boolean;
  unknowns: string[];
  error?: MathFailure;
}

/** A recognized word from TextRecognition.finish. */
export interface MathWord {
  text: string;
  alt: string[];
  conf: number;
}

export interface MathCandidate {
  latex: string;
  conf: number;
}

/** candidates: best guess first, then up to two alternatives. */
export interface MathRecognition {
  candidates: MathCandidate[];
  engine: string;
  fromText: boolean;
}

export interface GraphPoint {
  x: number;
  y: number;
}

/** segments: polylines [x0, y0, x1, y1, ...] in graph coordinates, drawn one by one; points: table
 *  points; style: solid, dashed or dotted; error: why the series is empty. */
export interface GraphCurve {
  segments: number[][];
  points: number[];
  color: string;
  style: string;
  error?: string;
  label: string;
}

export interface GraphPlot {
  xmin: number;
  xmax: number;
  ymin: number;
  ymax: number;
  xTicks: number[];
  yTicks: number[];
  curves: GraphCurve[];
}

/** kind: zero, minimum, maximum or intersection. */
export interface GraphFeature {
  kind: string;
  x: number;
  y: number;
  series: number;
  other?: number;
}

export const mathEvaluate: (formula: string, settings: MathSettings) => MathAnswer;
export const mathSolve: (formula: string, settings: MathSettings, from: number, to: number) => MathSolution;
export const mathLatex: (formula: string, settings: MathSettings) => MathText;
export const mathDisplayText: (formula: string, settings: MathSettings) => MathText;
export const mathAbilities: (formula: string, settings: MathSettings) => MathAbilities;
export const mathFormatNumber: (value: number, settings: MathSettings) => string;
/** False for now: handwritten formulas are read through the text recognizer and mathFromWords. */
export const mathEngineAvailable: () => boolean;
export const mathObjectJson: (latex: string, x: number, y: number, fromStrokes: string[]) => string;
export const mathFromWords: (words: MathWord[], engine: string, settings: MathSettings) => MathRecognition;
export const graphPlot: (objectJson: string, widthPx: number, heightPx: number, settings: MathSettings) => GraphPlot;
export const graphFeatures: (objectJson: string, settings: MathSettings) => GraphFeature[];
export const graphTrace: (objectJson: string, series: number, x: number, y: number,
  settings: MathSettings) => GraphPoint | null;
export const graphObjectJson: (exprs: string[], x: number, y: number, settings: MathSettings) => string;
export const graphSeriesPatch: (objectJson: string, exprs: string[], settings: MathSettings) => string;
export const graphParameters: (exprs: string[], settings: MathSettings) => string[];
// --- end M5 search and math ---

// --- M5 AI ---
// Summaries, questions, consent and the AI log (AUD-15 to AUD-17, AUD-20). Prepare a plan, show
// the consent sheet from it when needsConsent, then run it. The API key comes from the Asset Store
// for every call and is never kept by the core. Failures throw an Error whose message is
// '<kind>|<detail>', kind one of 'notAvailable', 'http', 'network', 'blocked', 'noConsent',
// 'noText', 'badResponse', 'invalid', 'library' (for 'http' the detail starts with the status).
export type AiEngineKind = 'local' | 'system' | 'openai-compatible' | 'own-server' | 'off';
export type AiFeature = 'summarize' | 'ask' | 'quiz' | 'transcribe';
export type AiConsentMode = 'request' | 'session' | 'note';
export type AiSummaryFormat = 'short' | 'key-points' | 'detailed' | 'action-items';
export type AiScope = 'note' | 'folder' | 'library';

/** As it syncs, without the key. adapter: '' (OpenAI-compatible), 'anthropic' or a custom name. */
export interface AiEngineConfig {
  engine: AiEngineKind;
  name: string;
  baseUrl: string;
  model: string;
  adapter: string;
}

/** summaryLanguage: 'source', 'nl', 'en' or 'ar'. askChunks 4, 8 or 16. */
export interface AiSettings {
  consent: AiConsentMode;
  temperature: number;
  contextTokens: number;
  summaryFormat: AiSummaryFormat;
  summaryLanguage: string;
  showSourceRefs: boolean;
  askScope: AiScope;
  askChunks: number;
  saveChats: boolean;
  logContent: boolean;
  logDays: number;
  privateLocal: boolean;
}

export interface AiExcludeRules { tags: string[]; folders: string[]; }
export interface AiAdapterInfo { name: string; label: string; custom: boolean; embeddings: boolean; }

/** external: text leaves the device (show the cloud icon). */
export interface AiEngineInfo {
  engine: string;
  name: string;
  baseUrl: string;
  model: string;
  external: boolean;
  contextTokens: number;
}

/** kind: 'line' | 'page' | 'docPage' | 'time' | 'selection'. link opens the spot (Biology#Cells). */
export interface AiAnchor {
  kind: string;
  line: number;
  heading?: string | null;
  pageId?: string | null;
  page: number;
  rect?: Rect | null;
  recording?: string | null;
  atMs: number;
  link: string;
}

/** kind: 'note' | 'handwriting' | 'pdf' | 'ocr' | 'transcript' | 'selection'; n is the cited number. */
export interface AiPassage {
  id: string;
  n: number;
  path: string;
  kind: string;
  anchor: AiAnchor;
  label: string;
  text: string;
  tokens: number;
  included: boolean;
}

/** kind: 'shortText' | 'keywordsOnly' | 'excluded' (count items stay here) | 'inParts' (count parts). */
export interface AiNotice { kind: string; count: number; }
export interface AiExcludedItem { path: string; tag?: string | null; folder?: string | null; }
/** style: 'paragraph' | 'heading' | 'bullet' | 'task'. */
export interface AiPart { text: string; style: string; refs: number[]; }

/** finish: 'done' | 'stopped' | 'interrupted'. */
export interface AiOutcome {
  text: string;
  parts: AiPart[];
  sources: AiPassage[];
  droppedRefs: number;
  notFound: boolean;
  noSource: boolean;
  finish: string;
  tokensIn: number;
  tokensOut: number;
  engine: AiEngineInfo;
}

/** status: '200', '401', 'incomplete', 'stopped'. */
export interface AiLogEntry {
  time: string;
  timeMs: number;
  connection: string;
  url: string;
  feature: string;
  tokensIn?: number | null;
  tokensOut?: number | null;
  audioSeconds?: number | null;
  bytes?: number | null;
  sources: string[];
  status: string;
  model?: string | null;
  content?: string | null;
}

export interface AiIndexReport { updated: number; removed: number; chunks: number; vectors: number; }
/**
 * A local model from the signed model list (AUD-15). kind: 'llm' (answers) or 'embed' (search by
 * meaning); class: 'small' | 'standard' | 'large' for answer models, else ''.
 */
export interface AiLocalModel {
  id: string;
  kind: string;
  class: string;
  version: string;
  /** Download size in bytes. */
  size: number;
  license: string;
  languages: string[];
  minRamMb: number;
  installed: boolean;
  /** In the model list, so it can be downloaded. */
  downloadable: boolean;
  fits: boolean;
  /** The catalog default for this device. */
  recommended: boolean;
  newerVersion?: string | null;
}
/** What loadLocalModels() did; runtime is false when the core has no llama.cpp. */
export interface AiLocalStatus {
  runtime: boolean;
  chat?: string | null;
  embed?: string | null;
  error?: string | null;
}
export interface AiTurn { question: string; outcome: AiOutcome; }

export interface AiPlan {
  engine(): AiEngineInfo;
  readonly needsConsent: boolean;
  passages(): AiPassage[];
  setIncluded(id: string, included: boolean): void;
  excluded(): AiExcludedItem[];
  notices(): AiNotice[];
  /** The text that will be sent. */
  preview(): string;
  tokensToSend(): number;
  sourcePaths(): string[];
  /** decision 'send' or 'cancel'; with needsConsent only 'send' sends anything. */
  run(decision: string, onText: ((text: string) => void) | null): Promise<AiOutcome>;
  stop(): void;
  summaryMarkdown(title: string, links: boolean): string | null;
  insertSummary(notePath: string, title: string): void;
  /** Returns the new note's path. */
  summaryNote(sourcePath: string, title: string): string;
}

export interface AiChat {
  /** scope 'note' | 'folder' | 'library'; path is the note or folder. */
  prepare(question: string, scope: string, path: string, key: string | null): Promise<AiPlan>;
  clear(): void;
  turns(): AiTurn[];
  /** Saves in 'AI chats/'; returns the note's path. */
  save(title: string, notFound: string): string;
}

export interface AiAssistant {
  settings(): AiSettings;
  setSettings(settings: AiSettings): void;
  engineConfig(feature: AiFeature | null): AiEngineConfig;
  hasOwnEngine(feature: AiFeature): boolean;
  setEngineConfig(feature: AiFeature | null, config: AiEngineConfig | null): void;
  /** The Asset Store alias of the connection's key, the same on every device. */
  keyId(config: AiEngineConfig): string;
  adapters(): AiAdapterInfo[];
  setCustomAdapter(json: string): AiAdapterInfo;
  removeCustomAdapter(name: string): void;
  excludeRules(): AiExcludeRules;
  setExcludeRules(rules: AiExcludeRules): void;
  /** The managed setting: false refuses external engines. */
  setExternalAllowed(allowed: boolean): void;
  externalAllowed(): boolean;
  localAvailable(): boolean;
  appBackgrounded(): void;
  testConnection(config: AiEngineConfig, key: string | null): Promise<string>;
  prepareSummary(path: string, pageFrom: number | null, pageTo: number | null,
    format: AiSummaryFormat | null, key: string | null): AiPlan;
  prepareSummaryOfSelection(path: string, text: string, format: AiSummaryFormat | null,
    key: string | null): AiPlan;
  newChat(): AiChat;
  logEntries(): AiLogEntry[];
  clearLog(): void;
  logDownload(url: string, bytes: number, status: number): void;
  updateIndex(): Promise<AiIndexReport>;
  /** Local models (llama.cpp): the list, downloads into app data, and loading them. */
  localModels(ramBytes: number): AiLocalModel[];
  /** Fetches the signed model list (shared with speech models); resolves to its version. */
  refreshModelList(baseUrl: string | null): Promise<number>;
  /** Resolves to the size once checked and installed; call loadLocalModels() after it. */
  downloadLocalModel(id: string, ramBytes: number, baseUrl: string | null): Promise<number>;
  localModelDownload(id: string): ModelDownload | null;
  stopLocalModelDownload(id: string): void;
  deleteLocalModel(id: string): void;
  /** Loads the picked (else default) answer model and an embedding model. */
  loadLocalModels(ramBytes: number): Promise<AiLocalStatus>;
  unloadLocalModels(): void;
}

export interface InkLibrary {
  /** Keep one per open library. */
  aiAssistant(): AiAssistant;
}

export const aiEstimateTokens: (text: string) => number;
/** Whether this core has llama.cpp built in. */
export const aiLocalRuntime: () => boolean;
export const aiDefaultEngine: (ramBytes: number, localAvailable: boolean) => AiEngineKind;
// --- end M5 AI ---

// M8: backups to WebDAV and Nextcloud (SYN-19) and restoring them (SYN-22). The app keeps the
// app password in the Asset Store and passes it to each call; the core never stores it.

export type BackupSchedule = 'off' | 'daily' | 'weekly';

export interface BackupSettings {
  /** The WebDAV folder; empty when no server is set up. */
  url: string;
  user: string;
  schedule: BackupSchedule;
  /** Unix milliseconds; 0 for never. */
  lastBackupMs: number;
  /** Why the last attempt failed; empty after a success. */
  lastError: string;
  /** Backups are encrypted with the password for encrypted notes. */
  encrypt: boolean;
  /** The backup folder's path; empty when backups go to a server. Older cores leave it out. */
  folder?: string;
  /** The folder's name as the app shows it. */
  folderLabel?: string;
  folderDirect?: boolean;
}

export interface BackupEntry {
  /** Inkstead-<library>-<YYYY-MM-DDTHHMM>.zip (UTC), or .zip.age when encrypted. */
  name: string;
  library: string;
  size: number;
  createdMs: number;
  /** Restoring it needs the password for encrypted notes (or the recovery code). */
  encrypted: boolean;
}

// Audio decoding with the system codecs (AVSource, AVDemuxer, AudioCodec): what ArkTS has no
// decoder for. Each call runs on a worker thread and rejects when the system cannot read the file.

/** Writes the audio from fromMs as mono 16-bit little-endian PCM at sampleRate; resolves to the ms written. */
export const decodeAudio: (audioFile: string, fromMs: number, sampleRate: number, pcmFile: string) => Promise<number>;
/** count waveform bar heights from 0.12 to 1; a long file is read at count points only. */
export const audioPeaks: (audioFile: string, count: number) => Promise<number[]>;
/** Any format the system reads to mono 48 kHz AAC-LC in ADTS for importRecording; resolves to the ms. */
export const convertAudioToAac: (input: string, output: string, bitrate: number) => Promise<number>;

/** Checks a WebDAV or Nextcloud address and sign-in; resolves to the WebDAV folder that answered. */
export const webdavCheck: (url: string, user: string, password: string) => Promise<string>;
/** Every backup on the server, newest first. */
export const listWebdavBackups: (url: string, user: string, password: string) => Promise<BackupEntry[]>;
/** Unpacks a backup into the empty folder targetDir as a new library (new id, sync off); resolves to its name. */
export const restoreWebdavBackup: (url: string, user: string, password: string, name: string,
  targetDir: string) => Promise<string>;
/** Checks an encrypted backup's password or recovery code without downloading it; rejects with 'wrong password'. */
export const checkWebdavBackupPassword: (url: string, user: string, password: string, name: string,
  backupPassword: string) => Promise<void>;
/**
 * Restores a backup that may be encrypted; backupPassword is the password for encrypted notes of
 * the library it came from, or its recovery code. Rejects with 'wrong password', or the core's
 * message ("The backup is damaged …") when it was changed or cut off; targetDir is left empty.
 */
export const restoreWebdavBackupWithPassword: (url: string, user: string, password: string,
  name: string, backupPassword: string, targetDir: string) => Promise<string>;

// SYN-19: Nextcloud Login Flow v2, backups to a folder, and joining through WebDAV.

export interface NextcloudLogin {
  /** Open in the browser; the person signs in there and grants access. */
  loginUrl: string;
  pollEndpoint: string;
  pollToken: string;
}

export interface NextcloudCredentials {
  server: string;
  loginName: string;
  /** A new app password just for Inkstead. */
  appPassword: string;
  /** The files folder over WebDAV, for connectWebdav and enableWebdavSync. */
  webdavUrl: string;
}

export interface WebDavAccount {
  url: string;
  user: string;
}

/** Starts Login Flow v2 on the Nextcloud at any address of it. */
export const nextcloudLoginStart: (server: string) => Promise<NextcloudLogin>;
/** Resolves to null while the person is still signing in; poll every few seconds for up to 20 minutes. */
export const nextcloudLoginPoll: (pollEndpoint: string, pollToken: string) => Promise<NextcloudCredentials | null>;
/** Backups in a folder, newest first. */
export const listFolderBackups: (folder: string) => Promise<BackupEntry[]>;
/** Restores a backup from a folder as a new library; an empty backupPassword when it isn't encrypted. */
export const restoreFolderBackup: (folder: string, name: string, backupPassword: string,
  targetDir: string) => Promise<string>;
export const checkFolderBackupPassword: (folder: string, name: string, backupPassword: string) => Promise<void>;
/**
 * For the WorkScheduler extension, which runs in its own process: makes the backup of the library
 * at root when one is due, without opening the library. Resolves to null when none was due.
 */
export const backUpClosedLibrary: (root: string, appDataDir: string, password: string) => Promise<BackupEntry | null>;
/** Joins a library through folder sync over WebDAV or Nextcloud, like startJoinFromCloud. */
export const startJoinFromWebdav: (url: string, user: string, password: string, targetDir: string,
  appDataDir: string, deviceName: string, platform: string) => Promise<JoinPending>;

// --- M8 version history (ORG-12) ---
export type VersionReason = 'first' | 'edited' | 'before-change' | 'restored' | 'external';

export interface NoteVersion {
  id: string;
  timeMs: number;
  deviceId: string;
  /** The device's sync name; empty when it had none. */
  deviceName: string;
  thisDevice: boolean;
  reason: VersionReason;
  name: string | null;
  /** For a restore: the time of the version brought back. */
  restoredFromMs: number | null;
  /** Length of the text in UTF-16 code units. */
  length: number;
}

export type DiffKind = 'same' | 'added' | 'removed';

export interface DiffSpan {
  kind: DiffKind;
  text: string;
}

export interface InkLibrary {
  /** Newest first. */
  noteVersions(path: string): NoteVersion[];
  versionText(path: string, version: string): string;
  /** What changed against the version before it, word by word. */
  versionChanges(path: string, version: string): DiffSpan[];
  /** A normal edit that syncs and can be undone; an open editor reads the text again. */
  restoreVersion(path: string, version: string): void;
  /** Creates a new note next to the original with the text of this version. */
  copyVersion(path: string, version: string): LibraryItem;
  /** Creates a new notebook next to the original with this page set to this version. */
  copyNotebookVersion(path: string, pageId: string, version: string): LibraryItem;
  /** An empty name clears it. Named versions are never pruned. */
  nameVersion(path: string, version: string, name: string): void;
  /** Call when a note is closed. True when a version was saved. */
  checkpointNote(path: string): boolean;
}

/** A version of a notebook page, or (pageId null) of a document's annotations. */
export interface PageVersion {
  pageId: string | null;
  /** Position among the notebook's pages, or the PDF page of a document's ink, from 0. */
  page: number | null;
  version: NoteVersion;
}

export interface InkNotebook {
  /** The versions of every page, newest first. */
  pageVersions(): PageVersion[];
  /** PNG of the page as it was; with changes, added strokes green and removed ones red. */
  pageVersionPng(pageId: string, version: string, scale: number, changes: boolean): Uint8Array;
  /** A normal edit that syncs; an open page gets it from takeRemoteChange. */
  restorePageVersion(pageId: string, version: string): void;
  namePageVersion(pageId: string, version: string, name: string): void;
  /** Call when the notebook is closed. True when a version was saved. */
  checkpointPages(): boolean;
}

export interface InkDocument {
  /** Annotation and ink versions, newest first; closeDocument saves the last ones. */
  versions(): PageVersion[];
  /** The annotations as they were, as Markdown text. */
  annotationsVersionText(version: string): string;
  annotationsVersionChanges(version: string): DiffSpan[];
  /** PNG of an ink page as it was, on its PDF page when the core can draw PDFs. */
  pageVersionPng(pageId: string, version: string, scale: number, changes: boolean): Uint8Array;
  /** pageId null restores the annotations. Read highlights and ink again afterwards. */
  restoreVersion(pageId: string | null, version: string): void;
  nameVersion(pageId: string | null, version: string, name: string): void;
}
// --- end M8 version history ---

// --- M8 real-time collaboration (docs/collaboration.md) ---

export type MemberRole = 'owner' | 'admin' | 'editor' | 'reader';

export interface Member {
  personId: string;
  name: string;
  /** ARGB. */
  color: number;
  role: MemberRole;
  thisPerson: boolean;
  online: boolean;
}

export interface Invite {
  id: string;
  /** The link to send; empty when this device doesn't know it. */
  link: string;
  role: MemberRole;
  expiresMs: number;
  maxUses: number;
  uses: number;
  confirm: boolean;
}

export interface JoinRequest {
  id: string;
  name: string;
  platform: string;
  role: MemberRole;
  /** 6 digits; the person who asks sees the same. */
  confirmCode: string;
  createdMs: number;
}

export interface InviteLink {
  /** Empty for an invite over the local network. */
  serverUrl: string;
  libraryName: string;
  /** A library without a server: joining needs the inviting device on the same network. */
  overLan: boolean;
}

export interface LibraryFolder {
  path: string;
  id: string;
  name: string;
}

/** UTF-16 offsets. */
export interface CursorRange {
  anchor: number;
  head: number;
}

/** Page coordinates. */
export interface PagePoint {
  x: number;
  y: number;
}

/** Page coordinates. */
export interface PageRect {
  x: number;
  y: number;
  width: number;
  height: number;
}

export interface LiveStroke {
  /** ARGB. */
  color: number;
  width: number;
  /** x, y, pressure, x, y, pressure, ... */
  points: number[];
}

export interface Peer {
  personId: string;
  name: string;
  color: number;
  item: string | null;
  page: string | null;
  cursor: CursorRange | null;
  pointer: PagePoint | null;
  tool: string;
  stroke: LiveStroke | null;
  /** The part of the notebook page on their screen. */
  viewport: PageRect | null;
  /** The first visible place in a Markdown note (UTF-16). */
  top: number | null;
  /** The person they follow. */
  following: string | null;
  lastSeenMs: number;
}

/** What the person followed shows. */
export interface FollowTarget {
  personId: string;
  name: string;
  color: number;
  item: string | null;
  page: string | null;
  viewport: PageRect | null;
  top: number | null;
}

/** A run of text by one person, UTF-16 units, start..end. */
export interface AuthorSpan {
  start: number;
  end: number;
  personId: string;
  name: string;
  /** ARGB. */
  color: number;
}

export interface StrokeAuthor {
  strokeId: string;
  personId: string;
  name: string;
  color: number;
}

/** A shared item shown in this library's tree. */
export interface Mount {
  id: string;
  /** The folder it is in ('' for the root). */
  parent: string;
  name: string;
  libraryId: string;
  /** The item inside the shared library ('' for all of it). */
  item: string;
  kind: 'library' | 'folder' | 'note' | 'notebook';
}

export declare class InviteJoin {
  confirmCode(): string;
  libraryName(): string;
  role(): MemberRole;
  /** The library once the other person said yes, or null after timeoutMs. */
  wait(timeoutMs: number): Promise<InkLibrary | null>;
  cancel(): void;
}

export const parseInviteLink: (link: string) => InviteLink | null;
export const librariesIn: (dir: string) => LibraryFolder[];
/** The folder of a mount's library on this device, or null. */
export const resolveMount: (mount: Mount, librariesDir: string) => string | null;
export const startInviteJoin: (link: string, targetDir: string, appDataDir: string, personName: string,
  deviceName: string, platform: string) => Promise<InviteJoin>;

export interface InkLibrary {
  isShared(): boolean;
  displayName(): string;
  setDisplayName(name: string): void;
  members(): Member[];
  myRole(): MemberRole | null;
  refreshMembers(): Promise<void>;
  createInvite(role: MemberRole, confirm: boolean, validHours: number, maxUses: number): Promise<Invite>;
  invites(): Promise<Invite[]>;
  revokeInvite(id: string): Promise<void>;
  joinRequests(): JoinRequest[];
  checkJoinRequests(): Promise<void>;
  answerJoinRequest(id: string, accept: boolean): Promise<void>;
  setMemberRole(personId: string, role: MemberRole): Promise<void>;
  /** Gives everyone else a new library key. */
  removeMember(personId: string): Promise<void>;
  /** A new library from a folder or note in the empty folder targetDir; the item goes to the trash
   * and a mount of the shared copy takes its place. */
  shareItem(path: string, targetDir: string, personName: string): Promise<InkLibrary>;
  presenceView(item: string | null, page: string | null): void;
  presenceCursor(cursor: CursorRange | null): void;
  presencePointer(point: PagePoint | null, tool: string | null): void;
  presenceStrokeBegin(color: number, width: number): void;
  /** Every sample may be passed: x, y, pressure, ... */
  presenceStrokePoints(points: number[]): void;
  presenceStrokeEnd(): void;
  presenceLeave(): void;
  setPresenceVisible(visible: boolean): void;
  peers(): Peer[];
  presenceViewport(viewport: PageRect | null): void;
  presenceScroll(top: number | null): void;
  /** Follows a person who is here now; throws for oneself or someone not here. */
  follow(personId: string): void;
  unfollow(): void;
  following(): string | null;
  /** null when following nobody, or when the person left (which ends following). */
  followTarget(): FollowTarget | null;
  followers(): Peer[];
  textAuthors(path: string): AuthorSpan[];
  strokeAuthors(pageId: string): StrokeAuthor[];
  showAuthors(): boolean;
  setShowAuthors(show: boolean): void;
  mounts(): Mount[];
  mountsIn(folder: string): Mount[];
  /** Shows item of the shared library ('' for all of it) in folder. */
  addMount(folder: string, shared: InkLibrary, item: string, name: string | null): Mount;
  /** Shows a whole shared library, by its id and name (from librariesIn), in folder. */
  addLibraryMount(folder: string, libraryId: string, name: string): Mount;
  moveMount(id: string, folder: string, name: string | null): Mount;
  removeMount(id: string): void;
}
// --- end M8 real-time collaboration ---

// --- M9 tabs, split view and picture-in-picture ---
export interface WorkspaceTab {
  path: string;
  /** The notebook page (or PDF page index) to show, when known. */
  page: string | null;
}

/** This device's open tabs; kept in the private cache, not synced. */
export interface Workspace {
  tabs: WorkspaceTab[];
  /** The tab in front (the first pane of a split view). */
  active: number;
  /** The tab in the second pane of a split view, if split. */
  split: number | null;
  /** The share of the width of the first pane, from 0.2 to 0.8. */
  splitRatio: number;
  /** The tab in the floating picture-in-picture window, if any. */
  pip: number | null;
}

export interface InkLibrary {
  /** As last saved, at the items' current paths; tabs of deleted items are left out. */
  workspace(): Workspace;
  /** Repeated tabs are merged, bad indices reset, the ratio clamped; returns what was saved. */
  setWorkspace(workspace: Workspace): Workspace;
  /** The tabs of one window (a second window); '' is the main window, the same as workspace(). */
  windowWorkspace(window: string): Workspace;
  /** Saves the tabs of one window; a window other than the main one is listed by workspaceWindows(). */
  setWindowWorkspace(window: string, workspace: Workspace): Workspace;
  /** The windows besides the main one with saved tabs, oldest first. */
  workspaceWindows(): string[];
  /** Forgets a window the person closed. Window ids: letters, digits, '-' and '_', at most 64. */
  closeWorkspaceWindow(window: string): void;
}
// --- end M9 tabs ---

// --- M9 local graph of a note ---
export interface GraphOptions {
  /** Links away from the note, 1 to 3. */
  depth: number;
  /** Show links to notes that don't exist yet. */
  showMissing: boolean;
  /** Only items with one of these tags (or below); empty for all. */
  tags: string[];
  /** Only items in one of these folders (or below); empty for all. */
  folders: string[];
  /** Most nodes; 300 when left out. */
  maxNodes?: number;
  /** Show daily notes; true when left out. */
  showDailyNotes?: boolean;
  /** Show notebooks and handwriting pages; true when left out. */
  showHandwritingPages?: boolean;
  /** Show PDFs, EPUBs and other files; true when left out. */
  showPdfsAndFiles?: boolean;
}

export type GraphNodeKind = 'note' | 'notebook' | 'file' | 'missing';

export interface GraphNode {
  /** Item path; for a missing note the link target. */
  path: string;
  title: string;
  kind: GraphNodeKind;
  /** 0 for the note itself. */
  depth: number;
  encrypted: boolean;
  /** Encrypted and locked: its links are not shown. */
  locked: boolean;
  /** A locked notebook whose title is hidden: show "Locked notebook". */
  titleHidden?: boolean;
  /** Edges at this node. */
  links: number;
  /** The note is at (0, 0); about one vp per unit. */
  x: number;
  y: number;
}

export interface GraphEdge {
  from: number;
  to: number;
  /** The two link to each other. */
  both: boolean;
}

export interface LocalGraph {
  /** The note first. */
  nodes: GraphNode[];
  edges: GraphEdge[];
  /** For the filter menu, before filtering. */
  tags: string[];
  /** For the filter menu, before filtering; '' is the root. */
  folders: string[];
  truncated: boolean;
  /** Nodes left out by the node limit. */
  hidden: number;
}

export interface InkLibrary {
  /** The note's links both ways, laid out the same way every time. */
  localGraph(path: string, options: GraphOptions): LocalGraph;
}
// --- end M9 local graph ---

// M9: the app lock (UI-26), stored by the app on this device.
export interface AppLock {
  on: boolean;
  /** 0, 1, 5 or 15. */
  afterMinutes: number;
  quickCapture: boolean;
}
export function appLockKey(): string;
export function appLockAfterChoices(): number[];
export function appLockParse(json: string | null): AppLock;
export function appLockJson(lock: AppLock): string;
export function appLockLocksOnReturn(lock: AppLock, leftAtMs: number | null, nowMs: number): boolean;
export function appLockCapturesWhileLocked(lock: AppLock): boolean;
export function appLockHidesInAppSwitcher(lock: AppLock, lockedNotebookOpen: boolean): boolean;

// --- M7 study ---
// Flashcards written in Markdown (LRN-03), spaced repetition with FSRS (LRN-04), study sessions
// and statistics (LRN-05). Cards are named `c_…`; `c_….r` is the other way round and `c_….g<n>`
// is cloze gap group n. Decks are paths such as 'biology/cell' ('' is every deck). Times are Unix
// ms from the device clock; a missing value is null. Ratings are 1 Again, 2 Hard, 3 Good, 4 Easy.
// Study changes notify the observer with kind 'settings' and path 'study'. Methods throw an Error
// with a readable message.

export interface OcclusionMask {
  id: number;
  /** 'rect' or 'path'. */
  shape: string;
  /** Relative to the picture, 0 to 1. */
  x: number;
  y: number;
  width: number;
  height: number;
  /** For 'path': 'M x y L x y … Z' in relative coordinates. */
  d: string;
  label: string | null;
}

/** A card to review: one side of a card block. */
export interface StudyCard {
  id: string;
  block: string;
  path: string;
  /** First line of the card in its note, from 0. */
  line: number;
  deck: string;
  /** 'inline', 'inline-both', 'multi', 'multi-both', 'cloze' or 'occlusion'. */
  form: string;
  side: number;
  /** Markdown. A cloze front shows '[...]' (or the hint) for its gaps; the back marks them '==…=='. */
  front: string;
  back: string;
  /** Occlusion: the picture's library path. */
  image: string | null;
  masks: OcclusionMask[];
  /** Occlusion: 'hide-all-guess-one' or 'hide-one-guess-one'. */
  mode: string;
  /** Occlusion: the mask asked. */
  asked: number;
  /** Cards made from handwriting: the notebook page they came from. */
  source: string | null;
}

/** A card block in a note, for the editor. */
export interface CardMark {
  id: string;
  line: number;
  endLine: number;
  form: string;
  deck: string;
  /** Cards it gives; 0 without an answer. */
  sides: number;
  /** 'no-answer', 'duplicate' or null. */
  warning: string | null;
}

/** The settings that change what is a card. */
export interface CardSyntax {
  /** Without '#'. */
  deckTag: string;
  inline: string;
  inlineBoth: string;
  multi: string;
  multiBoth: string;
  clozeHighlight: boolean;
  clozeBraces: boolean;
  clozeBold: boolean;
  folderDecks: boolean;
}

export interface DeckCount {
  deck: string;
  name: string;
  depth: number;
  new: number;
  learning: number;
  due: number;
  total: number;
  preset: string;
}

export interface StudyOverview {
  decks: DeckCount[];
  streak: number;
  bestStreak: number;
  studiedToday: number;
  dailyGoal: number;
  nextDueMs: number | null;
}

export interface StudyQueue {
  cards: StudyCard[];
  new: number;
  learning: number;
  due: number;
  nextDueMs: number | null;
}

export interface RatingPreview {
  rating: number;
  dueMs: number;
  /** From now. */
  intervalMs: number;
}

/** Where a card stands. */
export interface OwnOutlineEntry {
  id: string;
  title: string;
  /** 1 to 6. */
  level: number;
  page: number | null;
  href: string | null;
  createdMs: number;
}

export interface ReadingPage {
  /** The PDF page, from 0; null for an inserted page. */
  pdfPage: number | null;
  inkPage: string | null;
}

export interface CardStateInfo {
  /** 'new', 'learning', 'review' or 'relearning'. */
  phase: string;
  step: number;
  stability: number | null;
  difficulty: number | null;
  dueMs: number;
  lastMs: number | null;
  ratings: number;
  lapses: number;
  suspended: boolean;
  /** Marked with the star in review. */
  starred: boolean;
  buriedUntilMs: number | null;
}

export interface StudySummary {
  cards: number;
  ratings: number;
  ms: number;
  rightPercent: number;
  /** Again, Hard, Good, Easy. */
  byRating: number[];
}

export interface StudyStats {
  /** One count a day for a year, the last is today. */
  heatmap: number[];
  heatmapStart: string;
  rightPerDay: number[];
  againPerDay: number[];
  months: string[];
  retention: number[];
  retentionPeriod: number | null;
  targetRetention: number;
  forecast: number[];
  /** Upper edges in days: 1, 3, 7, 14, 30, 90, 180, 365, then more. */
  stability: number[];
  difficulty: number[];
  ratingsPeriod: number;
  ratingsPerDay: number;
  msPerCard: number;
  minutesPerDay: number;
  streak: number;
  bestStreak: number;
  totalCards: number;
  newCards: number;
  learningCards: number;
  youngCards: number;
  matureCards: number;
  suspendedCards: number;
}

/** The FSRS settings of a preset. */
export interface StudyPreset {
  name: string;
  /** 21 parameters, or empty for the defaults. */
  w: number[];
  retention: number;
  decks: string[];
  newPerDay: number;
  reviewsPerDay: number;
  /** Minutes. */
  learningSteps: number[];
  relearningSteps: number[];
  maxInterval: number;
  /** 'reviews-first', 'mixed' or 'new-first'. */
  order: string;
  /** 4 or 2. */
  buttons: number;
  autoTrain: boolean;
  trainedAtMs: number;
  errorBefore: number | null;
  errorAfter: number | null;
}

export interface TrainReport {
  preset: string;
  reviews: number;
  /** Prediction error in percent, before and after. */
  errorBefore: number;
  errorAfter: number;
  applied: boolean;
}

export interface InkLibrary {
  cardMarks(path: string): CardMark[];
  /** True when the note's front matter does not parse, so its deck tag may be missed. */
  cardYamlError(path: string): boolean;
  cardSyntax(): CardSyntax;
  /** True when the Obsidian Spaced Repetition plugin is in the vault, so '<!--SR:…-->' is written. */
  writesSrComments(): boolean;
  studyOverview(nowMs: number): StudyOverview;
  /** The cards to review now in the deck and its subdecks; extraNew adds new cards past the limit. */
  studyQueue(deck: string, extraNew: number, nowMs: number): StudyQueue;
  /** "Practice more": cards most at risk first. They are not rated. */
  studyPractice(deck: string, count: number, nowMs: number): StudyCard[];
  studyPreview(card: string, nowMs: number): RatingPreview[];
  studyCardState(card: string, nowMs: number): CardStateInfo;
  /** ms: time on the card. */
  studyRate(card: string, rating: number, ms: number, nowMs: number): CardStateInfo;
  /** Takes back this device's last rating; returns its card. */
  studyUndo(nowMs: number): string | null;
  studySuspend(card: string, suspend: boolean, nowMs: number): void;
  /** Marks a card with the star (or takes it off); the schedule is not touched. */
  studyStar(card: string, starred: boolean, nowMs: number): void;
  /** Hides the card until the next study day. */
  studyBury(card: string, nowMs: number): void;
  studyReset(card: string, nowMs: number): void;
  /** Spreads the overdue cards over days; returns how many moved. */
  studySpreadBacklog(deck: string, days: number, nowMs: number): number;
  /** This device's ratings in the deck since sinceMs. */
  studySummary(deck: string, sinceMs: number): StudySummary;
  studyStats(deck: string, days: number, nowMs: number): StudyStats;
  studyPresets(): StudyPreset[];
  setStudyPreset(preset: StudyPreset): void;
  removeStudyPreset(name: string): void;
  studyTrainingDue(preset: string, nowMs: number): boolean;
  /** Trains the preset's parameters on the reviews; long, run it while the device charges. */
  studyTrain(preset: string, nowMs: number): TrainReport;
  studyResetParameters(preset: string): void;
}
// --- end M7 study ---

// --- M7 cards from handwriting ---
// Flashcards from a lasso (LRN-06) and occlusion cards (LRN-07). A card from handwriting is
// written to a deck file ('Flashcards/<notebook>.md' by default) with SVG snapshots of the
// strokes in 'Flashcards/_media/' and a link back to them; a PDF or an image under the ink is
// passed as a PNG beside the call. Boxes are [x0, y0, x1, y1] in page points; occlusion masks are
// relative to the picture.

/** Part of a page picked with the lasso. */
export interface InkSelection {
  notebook: string;
  page: string;
  strokes: string[];
  /** [x0, y0, x1, y1], pt. */
  bbox: number[];
}

export interface WrittenStroke {
  style: StrokeStyle;
  points: InkPoint[];
}

/** One side of a new card: kind 'selection' (with selection, and text when it was recognized),
 * 'text' (with text) or 'written' (with strokes). */
export interface InkSide {
  kind: string;
  selection: InkSelection | null;
  text: string | null;
  strokes: WrittenStroke[] | null;
}

export interface NewInkCard {
  question: InkSide;
  answer: InkSide;
  deckFile: string;
  bothWays: boolean;
  includeBackground: boolean;
}

export interface MadeCard {
  deckFile: string;
  block: string;
  line: number;
}

/** Strokes of a page that became a card side. */
export interface PageCardMark {
  deckFile: string;
  block: string;
  /** 'question' or 'answer'. */
  side: string;
  bbox: number[];
}

/** A cue and its notes on a Cornell page. */
export interface CornellBlock {
  question: InkSelection;
  answer: InkSelection;
}

/** A new occlusion card: the picture is the selection, an image in the library (path), or a PNG
 * passed beside the call. mode: 'hide-all-guess-one' or 'hide-one-guess-one'. */
export interface NewOcclusionCard {
  selection: InkSelection | null;
  path: string | null;
  masks: OcclusionMask[];
  mode: string;
  deckFile: string;
  notebook: string | null;
}

export interface InkLibrary {
  makeInkCard(card: NewInkCard, questionPng: Uint8Array | null, answerPng: Uint8Array | null): MadeCard;
  /** 'Flashcards/<notebook title>.md'. */
  defaultDeckFile(notebook: string): string;
  /** Draws a card's pictures again from its strokes ("Update from source"). */
  updateInkCard(deckFile: string, block: string): void;
  pageCardMarks(notebook: string, page: string): PageCardMark[];
  /** cue and summary: the left column's right edge and the summary's top, pt. */
  cornellCards(notebook: string, page: string, cue: number, summary: number): CornellBlock[];
  makeOcclusionCard(card: NewOcclusionCard, png: Uint8Array | null): MadeCard;
  setOcclusionMasks(deckFile: string, block: string, masks: OcclusionMask[], mode: string): void;
  /** Tape strips on the page as masks relative to area ([x0, y0, x1, y1]; empty for the page). */
  pageTapeMasks(notebook: string, page: string, area: number[]): OcclusionMask[];
  /** The page with its tape as one occlusion card; deckFile '' for the notebook's deck. */
  occlusionFromTape(notebook: string, page: string, deckFile: string, png: Uint8Array | null): MadeCard;
}

/** A freehand shape (page points within width by height) as a relative 'M … Z' path. */
export const occlusionFreeformPath: (points: InkPoint[], width: number, height: number) => string;
// --- end M7 cards from handwriting ---

// --- M7 quizzes ---
// Quizzes (LRN-08) from a deck or a quiz file (a note tagged #quiz). The core picks the
// questions and their distractors, checks typed answers, records the results in
// '.inkstead/study/quiz-results.jsonl', and exports a quiz as one HTML file.

export interface QuizQuestion {
  id: string;
  /** 'choice', 'true-false', 'type', 'write' or 'match'. */
  kind: string;
  prompt: string;
  options: string[];
  /** Choice: the right options. True or false: [0] true, [1] false. */
  correct: number[];
  statement: string | null;
  accepted: string[];
  left: string[];
  right: string[];
  /** Match: right[pairOf[i]] belongs to left[i]. */
  pairOf: number[];
  cards: string[];
  imageAnswer: boolean;
}

export interface Quiz {
  /** The quiz file, or 'deck:<deck>'. */
  source: string;
  title: string;
  questions: QuizQuestion[];
  /** Seconds, 0 for none. */
  timeLimit: number;
}

export interface QuizOptions {
  count: number;
  kinds: string[];
  hardOnly: boolean;
  shuffle: boolean;
  timeLimit: number;
  seed: number;
}

export interface QuizAnswer {
  question: string;
  cards: string[];
  right: boolean;
}

export interface QuizResult {
  quiz: string;
  tMs: number;
  score: number;
  of: number;
  wrong: string[];
}

export interface InkLibrary {
  quizFromDeck(deck: string, options: QuizOptions, nowMs: number): Quiz;
  quizFromFile(path: string, options: QuizOptions): Quiz;
  /** Records a finished quiz; with countsAsReview the cards asked are rated Good or Again. */
  quizFinish(quiz: string, answers: QuizAnswer[], countsAsReview: boolean, nowMs: number): QuizResult;
  quizResults(quiz: string): QuizResult[];
  /** One HTML file that works offline; lang 'en', 'nl' or 'ar'. */
  quizHtml(quiz: Quiz, lang: string): string;
}

/** 10 questions of multiple choice, type and mix and match, shuffled. */
export const defaultQuizOptions: () => QuizOptions;
/** 'right', 'almost' (one letter off: "count it?") or 'wrong'. */
export const checkQuizAnswer: (given: string, accepted: string[]) => string;
// --- end M7 quizzes ---

// --- M7 study timer and focus mode ---
// The study timer (LRN-09) is a state machine in the core with its end time in UTC, kept in the
// synced study state, so it runs on with the app closed and shows on every device. Its settings
// are the synced settings 'study.timer.*'; the sessions go to '.inkstead/study/sessions.jsonl'.
// Focus mode (LRN-10) is per device, in '.inkstead/state/focus-<device>.json', so a crash can be
// undone on the next start.

export interface TimerState {
  /** 'focus', 'short-break', 'long-break', 'stopwatch', or ''. */
  phase: string;
  running: boolean;
  paused: boolean;
  endsAtMs: number;
  remainingMs: number;
  elapsedMs: number;
  durationMs: number;
  subject: string;
  block: number;
  longEvery: number;
  /** The phase to start next, when a phase ended without auto-continue. */
  next: string;
  device: string;
}

export interface TimerTick {
  state: TimerState;
  /** The phase that just ended, for the end signal. */
  ended: string | null;
}

export interface TimerSettings {
  focusMin: number;
  shortMin: number;
  longMin: number;
  longEvery: number;
  autoContinue: boolean;
  dailyLine: boolean;
}

export interface StudySession {
  subject: string;
  startMs: number;
  minutes: number;
  /** 'focus' or 'stopwatch'. */
  kind: string;
}

export interface SubjectTime {
  subject: string;
  minutes: number;
  blocks: number;
}

export interface TimerStats {
  minutesPerDay: number[];
  subjects: SubjectTime[];
  minutes: number;
  blocks: number;
}

/** Focus mode on this device, still there after a crash. */
export interface FocusRecord {
  sinceMs: number;
  /** Android's Do Not Disturb filter before focus mode; null on HarmonyOS. */
  dndBefore: number | null;
}

export interface InkLibrary {
  timerSettings(): TimerSettings;
  timer(nowMs: number): TimerState;
  timerStart(phase: string, subject: string, nowMs: number): TimerState;
  timerPause(nowMs: number): TimerState;
  timerResume(nowMs: number): TimerState;
  /** The session it recorded, if any. */
  timerStop(nowMs: number): StudySession | null;
  timerSkip(nowMs: number): TimerState;
  /** Call when a phase should have ended: records it and moves on. */
  timerTick(nowMs: number): TimerTick;
  studySessions(): StudySession[];
  timerStats(days: number, nowMs: number): TimerStats;
  focusBegin(dndBefore: number | null, nowMs: number): void;
  focusEnd(): FocusRecord | null;
  focusStatus(): FocusRecord | null;
}
// --- end M7 study timer and focus mode ---

// M9: crash reporting without tracking (PLT-14). Settings: 'never' | 'ask' | 'always'
// (privacy.crashReports, default 'ask'); endpoint kind: 'inkstead' | 'email' | 'custom'
// (privacy.crashReports.endpoint). Nothing is sent unless send/sendAll is called.

export interface CrashContext {
  appVersion: string;
  /** 'appgallery', 'dev'. */
  channel: string;
  osName: string;
  osVersion: string;
  deviceModel: string;
  memoryMb: number;
}

export interface CrashEndpoint {
  kind: string;
  /** Email address or DSN; empty for the Inkstead server. */
  address: string;
}

export interface CrashLaunch {
  /** No tab restore, no AI or plug-ins, sync paused. */
  safeMode: boolean;
  earlyCrashes: number;
}

export interface CrashReportSummary {
  /** Local only, never sent. */
  id: string;
  createdMs: number;
  kind: string;
  title: string;
  early: boolean;
}

export interface CrashEmail {
  to: string;
  subject: string;
  body: string;
  mailtoUrl: string;
}

export class CrashReports {
  /** Every text is cleaned in the core. previousRun: it happened in the last run. */
  record(kind: string, errorType: string, message: string, frames: string[], createdMs: number,
    previousRun: boolean, early: boolean): string;
  isEarly(atMs: number): boolean;
  /** Newest first. */
  reports(): CrashReportSummary[];
  /** Exactly what would be sent. */
  view(id: string): string;
  delete(id: string): void;
  deleteAll(): void;
  markOffered(): void;
  launchAction(setting: string): 'nothing' | 'ask' | 'send';
  /** The report is deleted once sent. */
  send(id: string, endpoint: CrashEndpoint): Promise<void>;
  sendAll(endpoint: CrashEndpoint): Promise<number>;
  email(id: string, endpoint: CrashEndpoint): CrashEmail;
  launchBegin(nowMs: number): CrashLaunch;
  /** After 10 seconds, or when the app leaves the screen sooner. */
  launchSettled(): void;
}

export function crashSettingKey(): string;
export function crashEndpointKey(): string;
export function crashSettingParse(value?: string | null): 'never' | 'ask' | 'always';
export function crashEndpointParse(value?: string | null): CrashEndpoint;
export function crashEndpointValue(endpoint: CrashEndpoint): string;
export function crashHasBuiltInServer(): boolean;
export function crashEndpointValid(endpoint: CrashEndpoint): boolean;
/** An event name and maybe an error code (UI-17); no other text goes in. */
export function crashLog(event: string, code?: string | null): void;
/** dir: <cache>/crash-reports. */
export function installCrashReporting(dir: string, context: CrashContext, nowMs: number): CrashReports;
/** A deliberate panic in the core. */
export function crashTestPanic(): void;

// --- M12 more shapes (PEN-33) ---
// The shape panel's groups, shapes made point by point, a shape's own handles and reshaping
// (inkstead-ohos/src/shapes.rs). Points are flat lists x0, y0, x1, y1, ... in pt; handles are in the
// shape's own coordinates, before the stroke's transform.

/** id: 'basic' | 'lines' ("Lines and curves") | 'marks'; kinds in panel order. */
export interface ShapePanelGroup {
  id: string;
  kinds: string[];
}

/** thinned: over 500 points were thinned; say so once. */
export interface PointShape {
  fit: ShapeFit;
  thinned: boolean;
}

export interface ShapeHandle {
  id: string;
  x: number;
  y: number;
}

/** valueKind: 'none' | 'percent' (a pie: value and 100 - value) | 'cornerRadius' | 'periods'. */
export interface ShapeHandleDrag {
  fit: ShapeFit;
  valueKind: string;
  value: number;
}

export interface InkPage {
  /** A panel shape fitted to this page: a wave started on coordinate axes is drawn on them. */
  fitShapeToPage(fit: ShapeFit): ShapeFit;
  /** Replaces a shape stroke's shape after a handle drag. One undo step. */
  reshape(id: string, fit: ShapeFit): PageChange;
}

export const shapePanelGroups: () => ShapePanelGroup[];
/** The eight shapes new in M12, which the panel rings. */
export const shapeNewKinds: () => string[];
/** The core's name for a kind; kebab case, 'wave', 'braces' and 'closedPolyline' are accepted. */
export const canonicalShapeKind: (kind: string) => string;
/** Polyline, closed polyline and curve are made point by point. */
export const shapeIsPointKind: (kind: string) => boolean;
/** null for fewer than two different points. */
export const pointShape: (kind: string, points: number[], closed: boolean) => PointShape | null;
/** 'add' | 'close' (on the first point, three or more) | 'finish' (a double tap, or on the last point). */
export const pointShapeTap: (points: number[], x: number, y: number, doubleTap: boolean) => string;
export const shapeHandles: (paramsJson: string) => ShapeHandle[];
/** The handle within radius pt of a point, nearest first. */
export const shapeHandleAt: (paramsJson: string, x: number, y: number, radius: number) => string | null;
/** all: a held finger on a corner gives every corner the radius. */
export const dragShapeHandle: (paramsJson: string, id: string, x: number, y: number, all: boolean) =>
  ShapeHandleDrag | null;
/** An arc from a to b through m. */
export const arcThrough: (ax: number, ay: number, mx: number, my: number, bx: number, by: number) =>
  ShapeFit | null;
// --- end M12 more shapes ---

// --- M12 watercolor brush (PEN-34) ---
// inkstead-ohos/src/watercolor.rs. PenStyle.tool may be 'watercolor' (PenToolM4) and carries the
// brush's wetness (0 dry to 1 wet, medium when missing) and paper texture (on when missing). Draw a
// stroke in the paint's layers: the outline blurred by bleedPt at bleedAlpha, outside the body only;
// the outline filled once at bodyAlpha; a band edgeWidthPt deep inside the outline, blurred by half
// that, at edgeAlpha; the stamps (x, y, radius, alpha each: soft pools); all of it times
// 1 + textureStrength * (t - 0.5) * 2 with t the paper tile's value under the point.

export interface WatercolorPaint {
  /** '#RRGGBBAA', lightened on a dark page. */
  color: string;
  bodyAlpha: number;
  edgeAlpha: number;
  edgeWidthPt: number;
  bleedPt: number;
  bleedAlpha: number;
  /** 0 when the texture is off, and in e-ink mode. */
  textureStrength: number;
  stamps: number[];
}

export interface InkPage {
  /** How to draw watercolor stroke id; null for any other stroke. */
  watercolorPaint(id: string, darkPage: boolean, eInk: boolean): WatercolorPaint | null;
  /** The core's reference render on white paper: RGBA bytes (0 to 255), width × height px, scale px per pt. */
  watercolorReference(id: string, x: number, y: number, width: number, height: number, scale: number,
    darkPage: boolean): number[] | null;
}

/** The paper tile: 64 × 64 values 0 to 255, row by row, repeating from the page's corner. */
export const watercolorTile: () => number[];
/** One tile cell on the paper, in pt. */
export const watercolorTileCellPt: () => number;
/** The wetness steps of the pen's panel: Dry, Medium, Wet. */
export const watercolorWetnessSteps: () => number[];
/** The share of pixels that differ by more than tolerance between two RGBA images (bytes 0 to 255). */
export const watercolorImageDiff: (a: number[], b: number[], tolerance: number) => number;
// --- end M12 watercolor brush ---

// --- M12 circle to lasso (PEN-35) ---
// inkstead-ohos/src/circle.rs. At the moment hold to shape fires: a closed loop drawn with a tool that
// allows it selects what it holds by the lasso's rule (mostly, kinds); null: hold to shape goes on.

export interface InkPage {
  /** points: x0, y0, x1, y1, ... in page pt. */
  circleToLasso(tool: PenToolM4, fillMode: boolean, points: number[], mostly: boolean, kinds: SelectKinds):
    Selection | null;
}

/** How far (pt) a loop may end from where it started and still close. */
export const circleToLassoClosePt: () => number;
/** Not tape; not the highlighter while it fills within lines. */
export const circleToLassoAllowed: (tool: PenToolM4, fillMode: boolean) => boolean;
// --- end M12 circle to lasso ---
