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

/** DOC-16 "Update the note": the note with only the changed paragraphs updated. */
export interface WebRefresh {
  text: string;
  /** Paragraphs the page rewrote. */
  changed: number;
  /** New paragraphs from the page. */
  added: number;
  /** Note paragraphs no longer on the page that were kept. */
  kept: number;
  /** Unmarked paragraphs the page dropped: removed. */
  removed: number;
  /** Highlights whose words left the page (their old paragraph was kept). */
  unplacedHighlights: number;
  /** "N paragraphs differ": changed + added + removed. */
  paragraphsDiffer: number;
  /** What changed per paragraph, in the note's order ("− old / + new"); at most 100, the counts are complete. */
  changes: ParagraphChange[];
}

/** One paragraph of "The page changed": `old` for changed and removed, `new` for changed and added. */
export interface ParagraphChange {
  kind: 'changed' | 'added' | 'removed';
  old?: string | null;
  new?: string | null;
}

/** DOC-16: what "Save as note" made. */
export interface WebNote {
  path: string;
  title: string;
  /** Only what an anonymous visitor sees was saved (login or paywall). */
  partial: boolean;
  pictures: number;
  missingPictures: number;
}

export interface PendingWebPage {
  url: string;
  parent: string;
}

/** UI-28: what the selection menu offers, and the text to hand to the system. */
export interface SelectionTools {
  lookUp: boolean;
  translate: boolean;
  /** "Replace" on the translation card: the text is the person's own. */
  replace: boolean;
  searchWeb: boolean;
  /** Ask before "Search the web": the note is encrypted. */
  confirmWeb: boolean;
  text: string;
}

/** UI-28: a search address from a template with `%s`. */
export function selectionSearchUrl(template: string, text: string): string;
/** UI-27: the name to use for a font a note names; an old `mono` becomes `monospace`, `caveat` becomes `handwriting`. Menus write those. */
export function fontName(name: string): string;

/** #877: whether a thrown error's message is the plain-http refusal; offer "Edit address" on this, not on the sentence. */
export function isInsecureTransportError(message: string): boolean;
/**
 * ADR 0002: registers this device's keystore (items sealed by a HUKS key, in `keysDir`/secrets) before any library
 * opens; only the first call registers. False where there is no HUKS.
 */
export function useDeviceKeystore(keysDir: string): boolean;

export interface InkLibrary {
  /** UI-28: `kind` 'markdown' | 'text-box' | 'sticky-note' | 'pdf' | 'epub' | 'handwriting'. */
  selectionTools(path: string, text: string, kind: string): SelectionTools;
}

/** ORG-20: a note as the system assistant sees it. */
export interface AssistantNote {
  path: string;
  title: string;
  firstLine: string;
}

export interface InkLibrary {
  /** ORG-20 "Show notes to the system assistant" (synced, on). */
  assistantShowsNotes(): boolean;
  setAssistantShowsNotes(on: boolean): void;
  /** Encrypted notes and locked notebooks are never found or named; nothing while the app is locked. */
  assistantFindNotes(query: string, limit: number, appLocked: boolean): AssistantNote[];
  /** Without its first line while the app is locked. */
  assistantOpenNote(path: string, appLocked: boolean): AssistantNote;
  /** A quick capture in the inbox with `text`; throws while the app is locked unless quick capture while locked is on. */
  assistantNewNote(text: string, appLocked: boolean, capturesWhileLocked: boolean): LibraryItem;
  /** Throws while the app is locked unless quick capture while locked is on. */
  assistantAddToNote(path: string, text: string, appLocked: boolean, capturesWhileLocked: boolean): void;
  /** `due` is YYYY-MM-DD; returns the task file's path. Throws like assistantNewNote while locked. */
  assistantAddTask(text: string, due: string | null, appLocked: boolean, capturesWhileLocked: boolean): string;
  /** ORG-08 "Titles in system search" (per library, synced, on). HarmonyOS has no system index. */
  systemSearchOn(): boolean;
  setSystemSearchOn(on: boolean): void;
}

export interface InkLibrary {
  id(): string;
  name(): string;
  deviceId(): string;
  listNotebooks(): NotebookSummary[];
  createNotebook(title: string): NotebookSummary;
  /** Debug builds and performance runs: the performance notebook of `pages` pages, made once. */
  seedPerfNotebook(pages: number): NotebookSummary;
  openNotebook(id: string): InkNotebook;
  /** Moves pages to the end of another notebook (PAG-08, Move to); returns the copies' ids. */
  movePages(from: string, pageIds: string[], to: string): string[];
  /** Undoes a move: the pages come back in their places and the copies go. */
  undoMovePages(from: string, pageIds: string[], to: string, copies: string[]): void;
  penPresets(): PenPreset[];
  setPenPresets(presets: PenPreset[]): void;

  // M2
  /** Hides .inkstead, dotfiles and .inksteadignore matches. */
  listFolder(path: string, sort: SortOrder): LibraryItem[];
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
  /** 'page', 'builtin:<id>' or null for the default. Throws for an encrypted notebook. */
  setNotebookCover(path: string, cover: string | null): LibraryItem;
  /** PNG, JPEG or WebP, at most 8 MB; ext may be ''. */
  setNotebookCoverImage(path: string, bytes: Uint8Array, ext: string): LibraryItem;
  /** The cover as PNG (or the stored JPEG/WebP); null for the default cover or an encrypted notebook. */
  notebookCover(path: string, widthPx: number): Uint8Array | null;
  /** "New folder (2)" on a clash. */
  createFolder(parent: string, name: string): LibraryItem;
  createNote(parent: string, title: string): LibraryItem;
  createNotebookIn(parent: string, title: string): LibraryItem;
  /** Updates [[links]] and relative links in other notes. */
  renameItem(path: string, newName: string): LibraryItem;
  /** renameItem with flow 3's choice: updateLinks false leaves the links in other notes as they were. */
  renameItemWith(path: string, newName: string, updateLinks: boolean): LibraryItem;
  /** Renames a note still named `untitled` (or `untitled (N)`) after its first heading; null when the name stays. */
  titleFromHeading(path: string, untitled: string): LibraryItem | null;
  /** Refuses moving a folder into itself; updates relative links. */
  moveItem(path: string, newParent: string): LibraryItem;
  /** Copies the file; unique name on a clash. */
  importFile(sourcePath: string, parent: string): LibraryItem;
  /** The notes and files with exactly this file's bytes: first those with its name, then by path. */
  findSameFile?(sourcePath: string): LibraryItem[];
  /** "Add the Welcome notebook again": the bundled `inkstead-sample` JSON becomes a notebook in `parent`, with fresh ids and a free name. */
  addSampleNotebook(parent: string, sampleJson: string): LibraryItem;
  trashItem(path: string): TrashEntry;
  listTrash(): TrashEntry[];
  /** Back to the original folder, or the root when that is gone. */
  restoreTrash(id: string): LibraryItem;
  deleteTrash(id: string): void;
  emptyTrash(): void;
  /** Returns the number of entries deleted. */
  purgeTrash(retentionDays: number): number;
  // M8: export and import
  /** Writes into destDir and returns the files written; dpi 0 means 300. "" exports the whole library. */
  exportItem(path: string, format: ExportFormat, destDir: string, dpi: number, withHistory: boolean): string[];
  /** A folder ("" the whole library) as one .zip.age encrypted with passphrase (SYN-21); an empty one throws. */
  exportEncrypted(path: string, destDir: string, withHistory: boolean, passphrase: string): string[];
  /** A .zip (Inkstead export, zipped vault or folder) into a new folder in parent. */
  importArchive(zipPath: string, parent: string): ImportReport;
  /** A folder (an Obsidian vault) as a copy into a new folder in parent. */
  importFolder(sourcePath: string, parent: string): ImportReport;
  /** An Evernote `.enex` or a OneNote `.one`, `.onepkg` or `.mht` as a new folder of notes; OneNote handwriting becomes notebooks. */
  importAppExport(path: string, parent: string): ImportReport;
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

  // M8: a library in a cloud folder (docs/cloud-folders.md)
  isCloudFolder(): boolean;
  /** Reads other devices' log records, then the folder. Synchronous. */
  rescan(): CloudFolderStatus;
  /** As of the last scan. */
  cloudFolderStatus(): CloudFolderStatus;
  /** Tells the other devices on the cloud folder who this device is (#176). */
  setCloudDeviceInfo(name: string, platform: string): void;
  /** The devices that write to this library, this device first (Settings › Sync and devices). */
  cloudFolderDevices(): CloudDevice[];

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
  /** #877: WebDAV sync stopped on a plain-http address outside the person's own network; offer "Edit address". */
  webdavNeedsHttps?(): boolean;
  /** ADR 0002: set up to sync, but this device's keys are gone from the keystore; offer the recovery code. */
  syncSecretsMissing?(): boolean;
  /** ADR 0002: set up to sync, but the keys cannot be read until the device is unlocked; sync starts at `resume`. */
  syncSecretsUnavailable?(): boolean;

  // M8: per-file encryption (SYN-23). The calls that run scrypt or rewrite the log return
  // Promises. Errors start with `locked:` while locked, or read `wrong password` or `the
  // password is too weak`. The observer gets a 'settings' change with path 'encryption' on every
  // lock, unlock and setting change.
  encryptionStatus(): EncryptionStatus;
  /** Resolves to the recovery code (shown once) when recoveryCode is true, else null. */
  setUpEncryption(password: string, recoveryCode: boolean): Promise<string | null>;
  unlockEncryption(password: string): Promise<void>;
  /** Biometric unlock: the key from encryptionKey(). A key that no longer fits fails with `wrong password`. */
  unlockEncryptionWithKey(key: string): Promise<void>;
  /** Only while unlocked. */
  encryptionKey(): string;
  /** Unlocks with the recovery code and sets a new password. */
  recoverEncryption(code: string, newPassword: string): Promise<void>;
  changeEncryptionPassword(oldPassword: string, newPassword: string): Promise<void>;
  /** Needs the library unlocked; replaces the old code. */
  newEncryptionRecoveryCode(): Promise<string>;
  removeEncryptionRecoveryCode(): void;
  /** 0 (when you leave Inkstead), 1, 5, 15 or 60. */
  setEncryptionAutoLock(minutes: number): void;
  /** M9: show the titles of locked notebooks that may not open now (synced). */
  setShowLockedTitles(show: boolean): void;
  lockEncryption(): void;
  /** Call every 30 seconds in the foreground and with true when the app leaves. True when it locked. */
  lockEncryptionIfIdle(inBackground: boolean): boolean;

  // M9: locked notebooks (PAG-25). See docs/formats/encryption.md, "Locked notebooks".
  /** What has to happen before the item opens: open, authenticate (the system check), unlock (the password). */
  notebookAccess(path: string): 'open' | 'authenticate' | 'unlock';
  /** Lets a locked notebook open until it locks again. Fails with `locked:` while locked. */
  grantNotebook(path: string): void;
  /** Encrypts the notebook if needed and locks it. Needs the library unlocked. */
  lockNotebook(path: string): Promise<LibraryItem>;
  /** Removes the lock and the encryption; the notebook must be granted. */
  removeNotebookLock(path: string): Promise<LibraryItem>;
  /** "Lock now": closes every open locked notebook. */
  lockNotebooks(): void;
  isEncrypted(path: string): boolean;
  /**
   * A Markdown note, a notebook (X.ink, its files get .age) or a folder (with its notes and
   * notebooks); resolves to the item under its new path. Opening an encrypted notebook while
   * locked fails with `locked: …`, like a note.
   */
  encryptItem(path: string): Promise<LibraryItem>;
  decryptItem(path: string): Promise<LibraryItem>;

  // M3: PDF and EPUB
  /** A PDF or EPUB in the library, by its library path. */
  openDocument(path: string): InkDocument;
  /** DOC-12, the core's HTML route: turns the page's HTML into `<title>.pdf` in `parent`. */
  importWebPage(url: string, html: string, parent: string): LibraryItem;
  /**
   * DOC-16 "Save as note": the core fetches the page once as an anonymous visitor and writes its
   * readable part as a Markdown note in `parent`. Rejects with `no-readable-part…` (offer "Save
   * as PDF") or `network:…` (keep the link with `queueWebPage`).
   */
  saveWebNote(url: string, parent: string): Promise<WebNote>;
  /** "Refresh from the web": the note's new text, compared before replacing. */
  refreshWebNote(path: string): Promise<string>;
  /** "Update the note": only the paragraphs the page changed, merged in; the note is not changed here. */
  mergeWebNote?(path: string): Promise<WebRefresh>;
  /** No network: keeps the link to save later (device data). */
  queueWebPage(url: string, parent: string): void;
  pendingWebPages(): PendingWebPage[];
  /**
   * Back online: saves the waiting links as notes and takes them off the list; resolves to the
   * notes made. Links that still fail for the network stay. Optional: older cores lack it.
   */
  savePendingWebPages?(): Promise<WebNote[]>;
  /** "Download pictures" (synced, on by default). */
  webPictures(): boolean;
  setWebPictures(on: boolean): void;
  /**
   * DOC-11: a Word, Excel or PowerPoint file (.docx, .xlsx, .pptx and the 97-2003 .doc, .xls,
   * .ppt) as a text PDF in `parent`, with source-original and conversion-method in its
   * `.pdf.md`. The original is not copied. Throws a message containing `office:` when the
   * file is password protected, not supported, damaged or has no text.
   */
  importOffice(path: string, parent: string): LibraryItem;
  /**
   * M8: imports a Goodnotes (.goodnotes) or Notability (.note) notebook into `parent`: a
   * notebook for the pages on paper, a PDF with its ink for pages written on a PDF.
   */
  importNotebook(sourcePath: string, parent: string): NotebookImport;
  /**
   * ORG-19: `importNotebook` with the import sheet's options; without ink kept the pages come
   * in as a PDF of how they look.
   */
  importNotebookWith(sourcePath: string, parent: string, options: ImportOptions): NotebookImport;
  /**
   * ORG-19: the PDF export of another note app (Noteful, StarNote). The handwriting comes back
   * as ink on the PDF's pages; a PDF without handwriting comes in as it is.
   */
  importPdfExport(sourcePath: string, parent: string, options: ImportOptions): NotebookImport;
  /** ORG-19: `importAppExport` with the import sheet's options. */
  importAppExportWith(path: string, parent: string, options: ImportOptions): ImportReport;
  /** ORG-19: a whole backup of another note app, a folder or an archive, into a new folder. */
  importBackup(path: string, parent: string, options: ImportOptions): ImportReport;
  /**
   * ORG-19: imports notebooks or sections (`ids` may name either) of the signed-in Microsoft
   * account `handle` into a new folder in `parent`, on a worker thread. Read
   * `onenoteProgress(handle)` meanwhile.
   */
  importOnenote(handle: string, ids: string[], parent: string, options: ImportOptions): Promise<ImportReport>;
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
  /** Stores the words found on a page rendered as 8-bit gray pixels in <file>.ocr.json. */
  finishOcrPage(input: OcrInput, pixels: CoreBytes, engine: RecognizerInfo, words: RecognizerWord[],
    langs: string[]): OcrPageText;
  /** Pages still to recognize, open page first; textLayer lists pages with their own text. */
  ocrPlan(path: string, pageCount: number, openPage: number, textLayer: number[]): number[];
  ocrProgress(path: string, pageCount: number, textLayer: number[]): OcrProgress;
  ocrText(path: string, page: number): OcrPageText | null;
}

// M2b part 2. napi string enums are lowercase; the app normalizes them (GoogleDrive arrives as
// 'googledrive', and 'google_drive' or 'GoogleDrive' are read the same way).

/** 'icloud' comes only from Apple devices' libraries; HarmonyOS never offers it. */
export type Transport = 'server' | 'lan' | 'googledrive' | 'dropbox' | 'onedrive' | 'icloud' | 'webdav';

/** 'webdav' is turned on with enableWebdavSync, not by signing in. */
export type CloudProvider = 'googledrive' | 'dropbox' | 'onedrive' | 'webdav';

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
  /** The device whose change arrived last ("Last change from …"), as in `DeviceInfo.id`; null until one arrived. */
  lastChangeDevice?: string | null;
  /** When that change arrived, Unix ms; 0 when never. */
  lastChangeMs?: number | null;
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
  /** Six words for a device without a camera (SYN-06 step 10), in order; empty without a server. */
  words: string[];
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

/**
 * 'tree' (refresh lists), 'document' (content of path changed), 'status', 'settings', 'handoff'; M8:
 * 'presence' (read peers()) and 'members' (read members() and joinRequests()).
 */
export type ChangeKind = 'tree' | 'document' | 'status' | 'settings' | 'handoff' | 'presence' | 'members';

export interface LibraryChange {
  kind: ChangeKind;
  path?: string | null;
}

/** See InkLibrary.setObserver for why there are two parameters. */
export type LibraryObserver = (first: LibraryChange | null | undefined, second?: LibraryChange) => void;

/** A page in the notebook's Deleted pages (PAG-08). */
export interface DeletedPage {
  /** The page; its index is where it comes back when restored now. */
  page: PageSummary;
  deletedMs: number;
  /** Whole days until it is removed for good; 0 when due. */
  daysLeft: number;
}

export interface InkNotebook {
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

export interface InkPage {
  summary(): PageSummary;
  strokes(): StrokeView[];
  addStroke(style: StrokeStyle, points: InkPoint[]): StrokeView;
  eraseStrokesAt(path: InkPoint[], radius: number): PageChange;
  erasePartial(path: InkPoint[], radius: number): PageChange;
  /** Flat polygon x0, y0, x1, y1, ... in pt. Returns the ids of the strokes inside. */
  selectLasso(polygon: number[]): string[];
  transform(ids: string[], m: Affine): PageChange;
  /** Deletes strokes and (M4) objects by id; locked objects stay. One undo step. */
  delete(ids: string[]): PageChange;
  undo(): PageChange;
  redo(): PageChange;
  canUndo(): boolean;
  canRedo(): boolean;
  save(): void;
  /** M2b: strokes added and removed by other devices since the last call. */
  takeRemoteChange(): PageChange;
  /** "To text" on a lasso selection. Nothing is stored. */
  prepareSelection(ids: string[], input: RecognizerInput, settings: RecognizeSettings): TextRecognition;
  /** AUD-18 "Math" with the downloaded math model; null without one (then Core Vision Kit and
   *  mathFromWords). Runs on a worker thread. */
  recognizeMathWithModel(ids: string[], settings: MathSettings): Promise<MathRecognition | null>;
  /** Background recognition for search; null when the stored result is current. */
  prepareForSearch(input: RecognizerInput, settings: RecognizeSettings): TextRecognition | null;
  /** The stored result ("Show recognized text"), or null. */
  recognizedText(ignoreMarks: boolean): RecognizedText | null;
  /** "Correct" under "Read as": `text` for the word written with `strokes`; empty takes it off. Null when the page was never read or no word has those strokes. */
  correctRecognizedWord(strokes: string[], text: string): RecognizedText | null;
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

/** M8: something the notebook import could not take over, or not exactly. */
export interface NotebookIssue {
  /** One of the codes in docs/formats/goodnotes-notability.md. */
  code: string;
  count: number;
  /** Pages from 1; empty for the notebook as a whole. */
  pages: number[];
}

export interface NotebookImport {
  /** `goodnotes` or `notability`. */
  format: string;
  title: string;
  items: LibraryItem[];
  pages: number;
  strokes: number;
  images: number;
  texts: number;
  issues: NotebookIssue[];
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
  /** An encrypted note (path ends in .md.age, name without it), notebook or folder (M8, SYN-23). */
  encrypted?: boolean;
  /** M9: a folder's color, a name from folderColors(). */
  color?: string | null;
  /** M9: a folder's symbol, a name from folderSymbols(). */
  symbol?: string | null;
  /** M9: a notebook's cover: 'page', 'builtin:<id>' or 'image:assets/...'; null for the default. */
  cover?: string | null;
  /** M9: pinned to the top of its folder and the home screen. */
  pinned?: boolean;
  /** M9: a locked notebook (PAG-25), encrypted too; ask notebookAccess before opening it. */
  locked?: boolean;
  /** M9: a closed locked notebook while titles are hidden: show "Locked notebook" instead of name. */
  titleHidden?: boolean;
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
  /** Whole-text replace, each changed part its own edit: one undo step (DOC-16 "Update the note"). */
  setTextInParts?(text: string): void;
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
export const isNotebookFile: (name: string) => boolean;
export const newDeviceId: () => string;
export const openLibrary: (path: string) => InkLibrary;
export const openLibraryAsDevice: (path: string, deviceId: string) => InkLibrary;
/** Outline of an unfinished stroke, the same geometry addStroke will produce. */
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
/** "blank", "lined", "dotted", "grid", and more when the core has them. */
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
/** Spans for source and live styling. */
/** M9: an image embedded in a note; start and end in UTF-16 units around the whole embed. */
export interface ImageEmbed {
  target: string;
  start: number;
  end: number;
}
/** The image embed the caret at offset is on, for dragging the image out of the note. */
export const imageEmbedAt: (text: string, offset: number) => ImageEmbed | null;
/** The MIME type of an image file by its name, or null. */
export const imageMimeType: (name: string) => string | null;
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
export const openLibraryWith: (path: string, appDataDir: string, deviceId: string | null) => InkLibrary;
/**
 * M8. Opens (or creates) a library in a folder a cloud provider syncs, picked with the
 * DocumentViewPicker. Other devices' changes come in with InkLibrary.rescan.
 */
export const openLibraryInCloudFolder: (path: string, appDataDir: string, deviceId: string | null) => InkLibrary;
/** M8. `Notes/Diagram (conflict Tablet 2026-10-31 1405).png`. */
export const conflictCopyName: (path: string, deviceName: string, atMs: number) => string;

/** M8. A library in a cloud folder. */
/** A device that writes to this library's cloud folder (#176). name is empty until it said; lastWriteMs 0 when it never wrote. */
export interface CloudDevice {
  id: string;
  name: string;
  platform: string;
  lastWriteMs: number;
  thisDevice: boolean;
}

export interface CloudFolderStatus {
  /** Items the provider has not brought to this device yet. */
  notLocal: string[];
  /** Items that changed outside and wait to settle. */
  waiting: string[];
}
/** Whether `word` is one of the six-word pairing words, to check a field while it is typed. */
export const isPairingWord: (word: string) => boolean;
/**
 * New device: starts joining with a QR payload, the typed code or the six words (with `serverUrl`);
 * wrong words reject with a message saying so. The device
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

// M8: per-file encryption (SYN-23). See docs/formats/encryption.md.

export interface EncryptionStatus {
  setUp: boolean;
  unlocked: boolean;
  hasRecoveryCode: boolean;
  /** 1, 5, 15 or 60, or 0 for "when you leave Inkstead". */
  autoLockMinutes: number;
  /** Paths of the encrypted notes. */
  encryptedNotes: string[];
  /** Paths of the encrypted folders. */
  encryptedFolders: string[];
  /** Item paths of the encrypted notebooks. */
  encryptedNotebooks?: string[];
  /** M9: item paths of the locked notebooks. */
  lockedNotebooks?: string[];
  /** M9: titles of locked notebooks show while they may not open (synced, off by default). */
  showLockedTitles?: boolean;
}

// M9: the app lock (UI-26). The setting is stored by the app on this device; see
// docs/formats/app-lock.md.

/** afterMinutes: 0, 1, 5 or 15. */
export interface AppLock {
  on: boolean;
  afterMinutes: number;
  quickCapture: boolean;
}

/** The key in the app's preferences, `privacy.appLock`. */
export const appLockKey: () => string;
export const appLockAfterChoices: () => number[];
/** Missing or damaged JSON gives the default (off). */
export const appLockParse: (json: string | null) => AppLock;
export const appLockJson: (lock: AppLock) => string;
/** leftAtMs: when the app left the screen, null when it is starting. */
export const appLockLocksOnReturn: (lock: AppLock, leftAtMs: number | null, nowMs: number) => boolean;
export const appLockCapturesWhileLocked: (lock: AppLock) => boolean;
export const appLockHidesInAppSwitcher: (lock: AppLock, lockedNotebookOpen: boolean) => boolean;

/** How strong a password is, 0 to 4; new passwords need at least 2. */
export const passwordStrength: (password: string) => number;

// M3: PDF and EPUB. Positions are PDF points with the origin at the top left of the visible page
// (CropBox after /Rotate), y down. napi string enums are lowercase like ItemKind; the app
// normalizes them anyway. Page numbers are 0-based in calls and records. The HarmonyOS build has
// no PDFium: pageText, PDF search, renderPage, renderTile, formFields, exportPdf and exportPdfWith
// throw, and PDF Kit's page size goes in with setPageSize before openInkPage.

export type DocKind = 'pdf' | 'epub';
/**
 * What an export does with the extra margins: 'keep' makes the page larger, 'fit' scales the page with its margin into
 * its own size, 'leaveout' drops the margin and the ink only in it.
 */
export type MarginExport = 'keep' | 'fit' | 'leaveout';

/** A PDF document's export, every choice of the export sheet. Empty pages: all of them. */
export interface DocumentExportOptions {
  pages: number[];
  highlights: boolean;
  ink: boolean;
  insertedPages: boolean;
  notesAppendix: boolean;
  margins: MarginExport;
  searchableText: boolean;
  flatten: boolean;
}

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
  /** 'highlight', 'underline', 'strikethrough' or 'note' (flow 4, Mark A1 and A2). Missing from older cores. */
  kind?: string | null;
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

/** A heading of the reader's own outline ("Your outline", flow 4 Nav A1). */
export interface OwnOutlineEntry {
  id: string;
  title: string;
  /** 1 to 6. */
  level: number;
  page: number | null;
  href: string | null;
  createdMs: number;
}

/** A page in reading order: a PDF page, or a page inserted after one ("Insert page after"). */
export interface ReadingPage {
  /** The PDF page, from 0; null for an inserted page. */
  pdfPage: number | null;
  inkPage: string | null;
}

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
  /** exportPdf with every option of the export sheet; throws without PDFium, as exportPdf does. */
  exportPdfWith?(destPath: string, options: DocumentExportOptions): void;
  /** Appends the image and [[File.pdf#page=N]] to the note; returns the note's path. */
  excerpt(page: number, rect: DocRect, png: CoreBytes, notePath: string): string;
  pageLabel(page: number): string;
  bookmarks(): DocBookmark[];
  /** Returns the bookmark's id. */
  addBookmark(page: number | null | undefined, href: string | null | undefined, title: string): string;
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
  deleteInsertedPage(inkPage: string): void;
  /** The ink of an inserted page, to write on like a PDF page's ink. */
  openInsertedPage(inkPage: string): InkPage;
  /** Mark A2: `kind` is 'highlight', 'underline' or 'strikethrough'. */
  setHighlightKind(id: string, kind: string): void;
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

// M8: export and import (SYN-21, SYN-22, ORG-15, ORG-16).
export type ExportFormat = 'pdf' | 'png' | 'markdown' | 'zip';
/** What an item of this kind can be exported as, in menu order. */
export const exportFormats: (kind: ItemKind) => ExportFormat[];
export type ImportSource = 'inkstead' | 'obsidian' | 'folder' | 'evernote' | 'onenote';
export type ImportIssueKind = 'unsafePath' | 'encrypted' | 'unreadable' | 'appSettings' | 'trash' | 'unresolvedLink'
  | 'encryptedText' | 'missingAttachment' | 'unsupported' | 'appLink';
/** `evernote` for `.enex`; `onenote` for `.one`, `.onepkg`, `.mht` and `.mhtml`. */
export const appExportSource: (name: string) => ImportSource | undefined;
/**
 * An encrypted export (.zip.age) opened with its passphrase into the .zip at dest, which the caller deletes after the
 * import: it is not encrypted. It takes 256 MiB of memory for a moment. Always use the same folder for dest. An error
 * writes nothing, and its message starts with its kind: 'wrong-passphrase: ' (or the start of the file was changed;
 * the two can't be told apart), 'damaged: ', 'encrypted-to-key: ', 'too-much-work: ' (the passphrase was not tried),
 * 'unknown-format: ' or 'io: ' (the disk, for example when it is full).
 */
export const decryptExport: (src: string, passphrase: string, dest: string) => void;
/**
 * Removes the unencrypted temporary files a crash left in this folder during decryptExport, and nothing else. For when
 * the app starts. Returns how many.
 */
export const removeDecryptLeftovers: (dir: string) => number;

export interface ImportIssue {
  kind: ImportIssueKind;
  /** The entry in the source, or for a link the item path of the note. */
  path: string;
  /** For a link: its target as written. */
  detail: string;
}

export interface ImportReport {
  source: ImportSource;
  /** Item path of the new folder. */
  folder: string;
  notes: number;
  notebooks: number;
  files: number;
  folders: number;
  /** Links rewritten so they still reach the imported item. */
  relinked: number;
  /** At most 200; issueCount counts them all. */
  issues: ImportIssue[];
  issueCount: number;
  unresolvedLinks: number;
  /** Obsidian community plugins Inkstead does not run. */
  plugins: string[];
}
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

/** A notebook's PDF export (flows 2 and 13). Empty pageIds: every page; empty layerIds: the visible layers. */
export interface PdfExportOptions {
  pageIds: string[];
  layerIds: string[];
  tape: boolean;
  template: boolean;
  bookmarks: boolean;
  /** Web and mail addresses, and links to a page of this export; others have no link in the PDF. */
  links: boolean;
  /** Hidden text behind the handwriting that can be seen in this export. */
  recognizedText: boolean;
}
/** A notebook's image export: one PNG per chosen page; dpi 0 means 300. */
export interface ImageExportOptions {
  pageIds: string[];
  layerIds: string[];
  tape: boolean;
  template: boolean;
  dpi: number;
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
  /** PAG-09: 'vertical' (pages below each other, default) or 'horizontal' (one page at a time). Missing from older cores. */
  pageFlow?: () => string;
  setPageFlow?: (flow: string) => void;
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
  /** Without links or hidden text. Empty pageIds: every page; empty layerIds: the visible layers. */
  exportPdf(dest: string, pageIds: string[], layerIds: string[], tape: boolean): void;
  /** exportPdf with every option of the export sheet (template, bookmarks, links, recognized text). */
  exportPdfWith(dest: string, options: PdfExportOptions): void;
  /** One PNG per chosen page into destDir ("Title 1.png", …); returns the files. */
  exportPngs(destDir: string, options: ImageExportOptions): string[];
  /** The size in bytes of the PDF these options write. */
  estimatePdfSize(options: PdfExportOptions): number;
  /** The size of an image export, from its first page. */
  estimatePngSize(options: ImageExportOptions): number;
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
/** The tool's body in page pt as x, y pairs (#168); the first two points are the measuring edge. */
export const rulerOutline: (pose: RulerPose) => number[];
/** The pose turned to angleDeg around the middle of the tool. */
export const rulerTurned: (pose: RulerPose, angleDeg: number) => RulerPose;
/** The ruled centerline of a stroke (x, y pairs), empty when it is not along an edge. */
export const rulerStroke: (points: number[], pose: RulerPose) => number[];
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
export interface TextRecognition {
  readonly isEmpty: boolean;
  readonly imageWidth: number;
  readonly imageHeight: number;
  image(): CoreBytes | null;
  traces(): RecognizerTrace[];
  /** The result; for background recognition also stored next to the page. */
  finish(engine: RecognizerInfo, words: RecognizerWord[]): RecognizedText;
  /** How many times to ask the engine: 1, unless ink is written over earlier ink (#248). */
  readonly passes: number;
  passImageWidth(n: number): number;
  passImageHeight(n: number): number;
  passImage(n: number): CoreBytes | null;
  passTraces(n: number): RecognizerTrace[];
  /** The result from each pass's words, in pass order; each pass keeps its own lines. */
  finishPasses(engine: RecognizerInfo, words: RecognizerWord[][]): RecognizedText;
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
  /** AUD-26 "Save as recording": the spoken version as a normal recording with `spoken: true`. */
  importSpokenRecording(notebookId: string, path: string, title: string): RecordingInfo;
  /** AUD-26 "Save as recording" for a Markdown note: `<Note> (spoken).m4a`, embedded at its end. */
  saveSpokenForNote(notePath: string, path: string): string;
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
/** True once a math model is installed; otherwise handwritten formulas are read through the text
 *  recognizer and mathFromWords. */
export const mathEngineAvailable: () => boolean;
/** The id of the math model the settings offer (pix2text-mfr-1.5). */
export const defaultMathModel: () => string;

/** The math model (AUD-18) from the signed model list, kind "math". */
export interface MathModelInfo {
  id: string;
  available: boolean;
  installed: boolean;
  downloadBytes: number;
  version: string | null;
  newerVersion: string | null;
  license: string;
}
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

// --- M10 live math (AUD-21) ---
// The page menu's "Live math" switch and the answers of an open page. The core reads the page's
// recognized lines (.text.json, corrections applied); the app draws answers, highlights, the flash
// and the toast. Answers are never strokes; they also go into the page's SVG export.

/** Where to draw a highlight. bbox: [x0, y0, x1, y1] in pt. */
export interface LiveMathSpan {
  bbox: number[];
  strokes: string[];
}

/** status: ok, missing ("?"), loop ("Loop"), undefined ("Undefined") or syntax ("?"). */
export interface LiveMathLine {
  /** Index among the page's recognized lines. */
  line: number;
  text: string;
  bbox: number[];
  strokes: string[];
  /** The variable the line declares. */
  name?: string | null;
  /** Where that name is written, for the accent-tint highlight. */
  nameSpan?: LiveMathSpan | null;
  /** Ends in "=": the answer is written after it. */
  showsAnswer: boolean;
  status: string;
  value?: number | null;
  /** What to write after the "="; empty for a declaration that worked. */
  answer: string;
  /** [x, y] in pt; the line's height is the answer's height. */
  answerAt: number[];
  /** Names the page does not declare ("w isn't on this page"). */
  missing: string[];
  /** Lines that depend on each other, for "Loop". */
  loopLines: number[];
  /** Other lines declaring the same name; mark both, the lowest wins. */
  duplicates: number[];
  /** False for a declaration that a lower one replaces. */
  active: boolean;
  /** For the answer card: names used, LaTeX, the line with values filled in. */
  uses: string[];
  latex: string;
  filled: string;
  /** Why it cannot be read (English), for syntax. */
  detail: string;
}

export interface LiveMathVariable {
  name: string;
  line: number;
  value?: number | null;
}

export interface LiveMathPage {
  on: boolean;
  lines: LiveMathLine[];
  variables: LiveMathVariable[];
  /** Names written anew since the last call ("p changed"). */
  changed: string[];
  /** Lines whose answer changed with them ("3 answers updated"). */
  updated: number[];
}

export interface InkNotebook {
  /** 'off' | 'page' | 'notebook', as the page menu shows it. */
  liveMathMode(pageId: string): string;
  /** 'page' turns it on for this page, 'notebook' for every page without its own value, 'off'
   *  turns off what is on. */
  setLiveMathMode(pageId: string, mode: string): void;
}

export interface InkPage {
  /** After recognition, a correction or a change of the switch. */
  liveMath(settings: MathSettings): LiveMathPage;
}
// --- end M10 live math ---

// --- flow 2 paper ---
// Paper options (flow 2, Templates A1), the notebook settings (paper for new pages, reading
// direction), endless pages and the headings found in the handwriting (flow 2, Pages A4).

/** The paper of a page, or the paper a new page gets. */
export interface PagePaper {
  /** 'blank' | 'lined' | 'dotted' | 'grid' */
  template: string;
  /** 'A4' | 'Letter' | 'A5' | 'endless-v' */
  size: string;
  /** 'portrait' | 'landscape' */
  orientation: string;
  /** '#RRGGBBAA', '' for white; a preset name ('cream') is accepted. */
  color: string;
}

export interface PaperOfPage {
  pageId: string;
  paper: PagePaper;
}

export interface PaperColorPreset {
  /** 'white' | 'cream' | 'gray' | 'dark' */
  name: string;
  color: string;
}

export interface HandwritingHeading {
  pageId: string;
  pageIndex: number;
  /** Top of the line, pt. */
  y: number;
  title: string;
  /** 0 for the largest headings, 1 for the others. */
  level: number;
}

/** The paper colors of the Add page sheet, white first. */
export const paperColors: () => PaperColorPreset[];
/** Dark paper takes light template lines and ink. */
export const paperIsDark: (color: string) => boolean;
/** The template line color ('#RRGGBB') on a paper of `color`. */
export const paperLineColor: (color: string) => string;

export interface InkNotebook {
  pagePaper(pageId: string): PagePaper;
  /** In page order. */
  pagePapers(): PaperOfPage[];
  /** "Use for new pages", if set. */
  pageDefaults(): PagePaper | null;
  setPageDefaults(paper: PagePaper | null): void;
  /** The paper a page added at `at` gets with one tap. */
  newPagePaper(at: number): PagePaper;
  addPageWith(at: number, paper: PagePaper): PageSummary;
  /** "Change paper": template and color. */
  setPagePaper(pageId: string, template: string, color: string): void;
  /** 'ltr' | 'rtl' */
  direction(): string;
  setDirection(direction: string): void;
  /** Fits an endless page to its ink; the new summary when its height changed. */
  fitEndlessPage(pageId: string, trim: boolean): PageSummary | null;
  handwritingHeadings(): HandwritingHeading[];
}
// --- end flow 2 paper ---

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
  /** AUD-18: the on-device math model, kind "math" in the model list. */
  mathModels(): MathModelInfo[];
  /** Progress through speechModelDownload(id); resolves to the size once installed. */
  downloadMathModel(id: string, baseUrl: string | null): Promise<number>;
  deleteMathModel(id: string): void;
  mathModelInstalled(): boolean;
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
  /** AUD-24: the model reads pictures; only the OpenAI-compatible and Anthropic formats send them. */
  pictures?: boolean;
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

/**
 * kind: 'shortText' | 'keywordsOnly' | 'excluded' (count items stay here) | 'inParts' (count parts) |
 * 'textOnly' (the engine reads text only, not the picture of the selection, AUD-24).
 */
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
  /** AUD-25: the moment (ms) the last answer refers to, to play from there. */
  answerTime(): number | null;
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

/** AUD-25: a line of the live transcript. */
export interface AiTranscriptLine {
  startMs: number;
  endMs: number;
  text: string;
}

/** AUD-25: a question asked during a recording, kept in its `.vtt` as `NOTE Questions`. */
export interface AiRecordingQuestion {
  question: string;
  answer: string;
  atMs: number | null;
}

export interface AiChat {
  /**
   * AUD-24 "Ask" on a selection: its recognized text and maths, and its picture (PNG or JPEG),
   * which goes only to an engine that reads pictures; otherwise the plan has a 'textOnly' notice.
   * The answer joins this chat.
   */
  prepareSelection(path: string, text: string, picture: ArrayBuffer | null, question: string, key: string | null): AiPlan;
  /** AUD-25 "Ask" during a recording from the live transcript the core keeps; throws when it is off. */
  prepareLive(notePath: string, recording: string, question: string, key: string | null): AiPlan;
  /** AUD-25 "Ask" during a recording: the transcript so far and the note. */
  prepareRecording(notePath: string, recording: string, lines: AiTranscriptLine[], question: string,
    key: string | null): AiPlan;
  /** scope 'note' | 'folder' | 'library'; path is the note or folder. */
  prepare(question: string, scope: string, path: string, key: string | null): Promise<AiPlan>;
  clear(): void;
  turns(): AiTurn[];
  /** Saves in 'AI chats/'; returns the note's path. */
  save(title: string, notFound: string): string;
}

/**
 * AUD-22: a feature behind the AI switch, in the order Settings lists them. Recognition
 * (handwriting, OCR, transcription, maths) is not behind it.
 */
export type AiSwitch = 'summaries' | 'ask' | 'noteViews' | 'askSelection' | 'askRecording' | 'listen' |
  'generateCards' | 'writingTools';

export interface AiSwitchValue {
  feature: AiSwitch;
  on: boolean;
}

/** What to show or hide. Off means gone. */
export interface AiState {
  enabled: boolean;
  /** A managed setting turned AI off: hide the switch too. */
  managedOff: boolean;
  features: AiSwitchValue[];
  waitingForModel: boolean;
  showCard: boolean;
}

/**
 * AUD-23: a note view. `view` is a built-in name ('overview', 'key-points', 'action-items',
 * 'cornell', 'outline', 'timeline', 'glossary', 'questions', 'mind-map', 'compare', 'pros-cons',
 * 'study-guide') or 'custom'.
 */
export interface AiViewSpec {
  view: string;
  /** The file and tab name. */
  name: string;
  /** Empty for built-in views. */
  instruction: string;
}

export interface AiSavedView {
  name: string;
  path: string;
  view: string;
  made: string;
  from: string;
  engine: string;
  /** "Out of date · Update". */
  outOfDate: boolean;
  /** A notebook's page versions when the view was made, in page order; empty for other notes and older views. */
  pageVersions: AiPageVersion[];
}

export interface AiPageVersion {
  pageId: string;
  version: string;
}

/** "Page 3 changed". `pageNumber` is from 1: where the page is now, or where it was when removed. */
export interface AiViewChange {
  pageId: string;
  pageNumber: number;
  kind: 'added' | 'changed' | 'removed';
}

/** Where "Copy to notes" put a view on a notebook page. */
export interface AiViewCopy {
  pageId: string;
  /** It went on a new page: no room on the page asked for, or none given. */
  newPage: boolean;
  /** What to redraw when the page is open. */
  change: PageChange;
}

/** Flow 14 (S5): a source of a note's views. */
export interface AiNoteSource {
  /** `note`, `pdf`, `page:<page id>`, `recording:<audio path>`, `picture:<picture path>` or `web:<file name>`. */
  id: string;
  kind: 'note' | 'page' | 'pdf' | 'recording' | 'picture' | 'web';
  title: string;
  /** The note, the notebook, the recording's or picture's file, or the web source's file. */
  path: string;
  pageId?: string;
  url?: string;
  addedMs: number;
}

/** One number of a view's legend. */
export interface AiViewSource {
  n: number;
  title: string;
  path: string;
  pageId?: string;
}

/** The numbers one line of a view cites; `line` counts from 0 after the view's properties (the `# Name` heading is line 0). */
export interface AiViewLine {
  line: number;
  refs: number[];
}

export interface AiViewSources {
  legend: AiViewSource[];
  lines: AiViewLine[];
}

export interface AiViewsSettings {
  keepUpToDate: boolean;
  defaults: string[];
}

/** Whether open views should update by themselves now (quiet a minute; long notes while charging). */
export function aiViewsShouldUpdate(keep: boolean, words: number, quietMs: number, charging: boolean): boolean;
/** "Copy to notes": the view, or a part of it, as a callout. */
export function aiViewCallout(viewName: string, text: string): string;
/** The action items of a view, for "Make a task". */
export function aiViewActionItems(viewText: string): string[];

/** LRN-16: a card in the draft list. */
export interface AiCardDraft {
  cloze: boolean;
  /** The question, or the cloze sentence with `{{gap}}`. */
  question: string;
  answer: string;
  /** The link back: `Biology/Cells#Nucleus`. */
  source: string;
  sourceLabel: string;
  /** "Already in deck": unticked. */
  alreadyInDeck: boolean;
  keep: boolean;
}

export interface AiCardDrafts {
  cards: AiCardDraft[];
  /** Cards dropped because their answer is not in the note. */
  dropped: number;
}

export interface AiCardsSettings {
  perThousandWords: number;
  /** 'both' | 'questions' | 'cloze' */
  types: string;
}

/** AUD-26: one piece a voice reads. */
export interface AiUtterance {
  text: string;
  /** 'ar', 'nl', 'en', or empty for the note's language. */
  lang: string;
  /** 0 or 1: the voice in a conversation. */
  speaker: number;
  heading: boolean;
}

export interface AiVoice {
  id: string;
  /** BCP 47. */
  lang: string;
  quality: number;
}

/** AUD-26: voice and speed of one language (device data). */
export interface ListenLang {
  lang: string;
  voice: string;
  speed: number;
}

/** AUD-26: the script of a Markdown text (a view, a summary). */
export function aiListenScriptOf(markdown: string, noteLang: string): AiUtterance[];
/** AUD-26: the voice for a language, or null when none is installed. */
export function aiPickVoice(lang: string, voices: AiVoice[], chosen: string | null, region: string): string | null;
export function aiConversationVoices(lang: string, voices: AiVoice[], region: string): string[];
/** LaTeX read as words ('en', 'nl', 'ar'). */
export function aiLatexWords(latex: string, lang: string): string;

export interface InkLibrary {
  listenSettings(): ListenLang[];
  setListenSettings(langs: ListenLang[]): void;
}

export interface AiAssistant {
  /** AUD-26: what "Listen" reads; not an AI feature. */
  listenScript(path: string): AiUtterance[];
  /** "Listen as a conversation" (switch 'listen'): run, then `conversationScript`. */
  prepareListenConversation(path: string, key: string | null): AiPlan;
  conversationScript(plan: AiPlan, noteLang: string): AiUtterance[];
  /** AUD-25: keeps the recording's questions in its transcript file (`.vtt`). */
  saveRecordingQuestions(transcriptPath: string, questions: AiRecordingQuestion[]): void;
  recordingQuestions(transcriptPath: string): AiRecordingQuestion[];
  /** LRN-16: "Make cards from this note". `run` the plan, then `cardDrafts`; nothing joins a deck before `keepCards`. */
  prepareCards(path: string, key: string | null): AiPlan;
  cardDrafts(plan: AiPlan, deckFile: string | null): AiCardDrafts;
  keepCards(deckFile: string, deckName: string, cards: AiCardDraft[]): number;
  /** True when ticked cards come from an encrypted note or a locked notebook and the deck is not encrypted: keepCards refuses them. */
  cardsLeaveEncryption(deckFile: string, cards: AiCardDraft[]): boolean;
  /** "Keep in this deck anyway", after the person chose it. */
  keepCardsFromPrivate(deckFile: string, deckName: string, cards: AiCardDraft[]): number;
  cardsSettings(): AiCardsSettings;
  setCardsSettings(settings: AiCardsSettings): void;
  /**
   * AUD-23 note views, Markdown files in `<Note>.views/`, made on this device only (local model).
   * The built-in views, then the person's own.
   */
  viewSpecs(): AiViewSpec[];
  saveCustomView(name: string, instruction: string): AiViewSpec;
  removeCustomView(name: string): void;
  /** Step one of a view; `run` the plan, then `saveView`. */
  prepareView(path: string, spec: AiViewSpec): AiPlan;
  /** Writes the plan's last answer into `<Note>.views/<name>.md`; returns its path. */
  saveView(plan: AiPlan): string;
  viewsOf(path: string): AiSavedView[];
  noteVersion(path: string): string;
  /** Flow 14 (S5): the note, or a notebook's pages, or the file, then the web pages added to the views. */
  noteSources(path: string): AiNoteSource[];
  /**
   * "Add a web page" to the note's views: its readable text, kept in `<Note>.views/Sources/`, on a worker thread.
   * Consent: only on the person's own request, when they typed or pasted the address under "Add a web page"
   * and tapped Add (DOC-16 step 1); never on the app's own initiative.
   * Rejects with `no-readable-part` or `network: …`.
   */
  addWebSource(path: string, url: string): Promise<AiNoteSource>;
  /** Takes a web source off the note's views (to the trash); the note's own sources can't be removed. */
  removeSource(path: string, id: string): void;
  /**
   * The legend of a view and the numbers each of its lines cites: numbered 1, 2, 3… in the order the view first
   * cites its sources, with no gaps, as in the view's text. Older views keep the numbers their links have.
   */
  viewSources(viewPath: string): AiViewSources;
  /**
   * "Copy to notes": the view, or `part` of it, as a callout. A Markdown note gets it at the end (one undo step)
   * and this returns null; a notebook gets a text box on `pageId`, or on a new last page when it is null.
   */
  copyViewToNote(viewPath: string, targetPath: string, pageId: string | null, part: string | null): AiViewCopy | null;
  /** "Page 3 changed": notebook pages added, changed or removed since the view was made; empty otherwise. */
  viewChanges(viewPath: string): AiViewChange[];
  /** AUD-23 "Keep views up to date": updates the note's out-of-date views when the core's rule allows. */
  updateStaleViews(path: string, quietMs: number, charging: boolean): Promise<number>;
  viewsSettings(): AiViewsSettings;
  setViewsSettings(settings: AiViewsSettings): void;
  /** The deterministic test model for CI, as the local engine. */
  useTestModel(): void;
  /** AUD-22: the AI features switch, off by default, and one switch per feature (synced). */
  aiState(): AiState;
  /** Off stops what this device is generating. */
  setAiEnabled(on: boolean): void;
  featureOn(feature: AiSwitch): boolean;
  setFeatureSwitch(feature: AiSwitch, on: boolean): void;
  setManagedOff(off: boolean): void;
  closeAiCard(): void;
  /** 'off' until AI features are on, then 'local' when a model fits. */
  defaultEngine(ramBytes: number): AiEngineKind;
  downloadedModelsBytes(): number;
  removeDownloadedModels(): number;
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
  pageVersionPng(pageId: string, version: string, scale: number, changes: boolean): CoreBytes;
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
  pageVersionPng(pageId: string, version: string, scale: number, changes: boolean): CoreBytes;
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

/** A pending join with an invite link (a napi class; the stub implements it too). */
export interface InviteJoin {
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

// --- M9 custom toolbar, eye comfort and e-ink mode ---

/** The tools on a device's toolbar, in order. position: 'top', 'left', 'right' or 'floating'. */
export interface ToolbarLayout {
  tools: string[];
  position: string;
}

/** The tools an app has, starts with, and cannot take off. */
export interface ToolbarOffer {
  available: string[];
  defaults: string[];
  required: string[];
}

/** Synced eye comfort. strength 0..1; minutes after midnight, local time. */
export interface EyeComfort {
  on: boolean;
  strength: number;
  scheduled: boolean;
  fromMinute: number;
  toMinute: number;
}

/** An overlay color, each part 0..1. */
export interface Tint {
  red: number;
  green: number;
  blue: number;
  alpha: number;
}

export const toolbarTools: () => string[];
/** A stored layout; missing or damaged JSON gives the default. */
export const toolbarLayoutParse: (json: string | null, offer: ToolbarOffer) => ToolbarLayout;
export const toolbarLayoutClean: (layout: ToolbarLayout, offer: ToolbarOffer) => ToolbarLayout;
export const toolbarLayoutDefault: (offer: ToolbarOffer) => ToolbarLayout;
export const toolbarLayoutJson: (layout: ToolbarLayout) => string;
export const toolbarLayoutMove: (layout: ToolbarLayout, from: number, to: number) => ToolbarLayout;
export const eyeComfortParse: (json: string | null) => EyeComfort;
export const eyeComfortJson: (comfort: EyeComfort) => string;
export const eyeComfortKey: () => string;
/** The overlay at minute after midnight; alpha 0 when off or outside the schedule. */
export const eyeComfortTint: (comfort: EyeComfort, minute: number) => Tint;
/** Minutes until the schedule starts or ends, or null. */
export const eyeComfortMinutesToChange: (comfort: EyeComfort, minute: number) => number | null;
/** Whether these device names belong to a known e-ink device (such as a MatePad Paper). */
export const looksLikeEink: (manufacturer: string, brand: string, model: string, device: string) => boolean;

// PEN-03: the pressure curve, a setting of this device: 'light', 'default', 'firm' or
// 'custom:x1,y1,x2,y2'. The canvas maps pen pressure through it before storing the stroke.
export const pressureCurveKey: () => string;
export const pressureCurveNormalize: (curve: string | null) => string;
/** 'light', 'default', 'firm' or 'custom'. */
export const pressureCurveName: (curve: string | null) => string;
/** Negative (no pressure) comes back unchanged. */
export const pressureCurveApply: (curve: string | null, pressure: number) => number;
/** n points along the curve as x, y pairs from 0 to 1. */
export const pressureCurveSamples: (curve: string | null, n: number) => number[];

// InkLibrary.eyeComfort() and setEyeComfort() exist too; the app reads the synced setting directly.
// --- end M9 custom toolbar, eye comfort and e-ink mode ---

// --- M10 finger modifiers and fill within lines ---
// PEN-31: one finger held still on the page gives the pen a second behavior per tool.
// PEN-32: the highlighter fills inside the lines; the fill is an object of type 'fill' under the ink
// (CanvasObject kind 'unknown', json.type 'fill', path = its outline).

/** Behaviors: 'fill', 'straightLine', 'otherEraser', 'addToSelection', 'removeFromSelection',
 * 'keepProportions', 'fromCenter', 'nothing'. Synced (gestures.fingerModifier.*). */
export interface FingerModifiers {
  enabled: boolean;
  highlighter: string;
  pen: string;
  eraser: string;
  lasso: string;
  shapes: string;
}

export const fingerModifierDefaults: () => FingerModifiers;
/** The settings rows in order: 'highlighter', 'pen', 'eraser', 'lasso', 'shapes'. */
export const fingerModifierGroups: () => string[];
/** What a group can do with a held finger, the default first and 'nothing' last. */
export const fingerModifierChoices: (group: string) => string[];
/** The group of a toolbar tool id, or null. */
export const fingerModifierGroup: (tool: string) => string | null;
/** The behavior a held finger gives the tool now ('nothing' when off, fingers draw or read mode). */
export const fingerModifierFor: (settings: FingerModifiers, tool: string, fingerDrawing: boolean, readMode: boolean) => string;
/** Whether a finger landing mid-stroke changes the whole stroke ('fill'). */
export const fingerModifierWholeStroke: (behavior: string) => boolean;
/** [x, y]: the end of a straight line snapped to 15 degree steps, length kept. */
export const snapStraightLine: (x0: number, y0: number, x1: number, y1: number) => number[];
/** The straight part of a stroke from sample `start` toward `last`, snapped to 15° steps; a sample every stepPt (0: only the end). */
export const straightLineTail: (start: InkPoint, last: InkPoint, stepPt: number) => InkPoint[];
/** The pencil's grain seed for a stroke id, the same on every device. */
export const pencilGrainSeed: (strokeId: string) => number;
/** How much graphite the paper takes at (x, y) pt for a stroke seeded with seed: 0 to 1. */
export const pencilGrainAt: (seed: number, x: number, y: number) => number;

/** Answers 'modifier' | 'gesture' | 'ignore' | 'released'. Positions and radius in pt. */
export interface FingerModifierTracker {
  fingerDown(id: number, x: number, y: number, radius: number | null, onPage: boolean): string;
  fingerMove(id: number, x: number, y: number): string;
  fingerUp(id: number): string;
  isHeld(): boolean;
  /** [x, y] of the held finger, empty when none. */
  heldAt(): number[];
  reset(): void;
}

export const newFingerModifierTracker: () => FingerModifierTracker;

/** A rendered PDF page under the ink: pixel (i, j) covers x + i * scale (pt); coverage >= 128 is a line. */
export interface FillBorderImage {
  x: number;
  y: number;
  scale: number;
  width: number;
  height: number;
  coverage: number[];
}

/** A fill being drawn. Outlines: rings of x0, y0, ... separated by NaN, NaN; fill nonzero. */
export interface FillStroke {
  addPoints(points: InkPoint[]): number[];
  outline(): number[];
  canPaint(): boolean;
}

export interface InkPage {
  /** view: the visible part of the page (pt); widthMm the brush, gapMm the gap closing (2 by default). */
  beginFill(x: number, y: number, view: Rect, widthMm: number, gapMm: number, pdf: FillBorderImage | null): FillStroke;
  /** Keeps the fill under the ink of the active layer; null when nothing was painted. One undo step. */
  commitFill(fill: FillStroke, color: string, opacity: number): CanvasObject | null;
  /** Fills only; the normal eraser calls already include fills. */
  eraseFills(path: InkPoint[], radius: number, precise: boolean, filter: EraseFilter): PageChange;
}

export interface InkLibrary {
  fingerModifiers(): FingerModifiers;
  setFingerModifiers(modifiers: FingerModifiers): void;
  /** Gap closing for fill, mm: 2 until set, 0 to 5. Synced. */
  fillGapMm(): number;
  setFillGapMm(mm: number): void;
}

/** The outline of a fill object's JSON where it is now. */
export const fillOutline: (json: string) => number[];
// --- end M10 finger modifiers and fill within lines ---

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
  buriedUntilMs: number | null;
  /** Marked with the star in review (flow 6, Review A1); the schedule is not touched. Missing from older cores. */
  starred?: boolean | null;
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
  /** Takes a card that was just made out of its deck file again (Undo on the toast, #185). */
  removeCard(deckFile: string, block: string): boolean;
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

export const crashSettingKey: () => string;
export const crashEndpointKey: () => string;
export const crashSettingParse: (value?: string | null) => 'never' | 'ask' | 'always';
export const crashEndpointParse: (value?: string | null) => CrashEndpoint;
export const crashEndpointValue: (endpoint: CrashEndpoint) => string;
export const crashHasBuiltInServer: () => boolean;
export const crashEndpointValid: (endpoint: CrashEndpoint) => boolean;
/** An event name and maybe an error code (UI-17); no other text goes in. */
export const crashLog: (event: string, code?: string | null) => void;
/** dir: <cache>/crash-reports. */
export const installCrashReporting: (dir: string, context: CrashContext, nowMs: number) => CrashReports;
/** A deliberate panic in the core. */
export const crashTestPanic: () => void;

// ORG-19: import options, PDF exports, backups and OneNote through a Microsoft account.

/** The choices of the import sheet (flow 1, "3. Options"). */
export interface ImportOptions {
  keepFolders: boolean;
  keepInk: boolean;
  recordings: boolean;
}

export interface OneNoteSection {
  id: string;
  name: string;
  /** Section groups it is in, outermost first. */
  groups: string[];
}

export interface OneNoteNotebook {
  id: string;
  name: string;
  sections: OneNoteSection[];
}

export interface OneNoteProgress {
  sectionsDone: number;
  sections: number;
  pagesDone: number;
  pages: number;
  title: string;
}

/** A backup archive name (`.zip`, Noteful's `.nbk`). */
export const isBackupFile: (name: string) => boolean;
export const isPdfFile: (name: string) => boolean;
/** Starts signing in to a Microsoft account; throws when the build has no client id. */
export const onenoteSignInStart: (clientId: string, redirectUri: string) => CloudAuthRequest;
/** True for the redirect of a OneNote sign-in this app started. */
export const isOnenoteSignIn: (redirectUrl: string) => boolean;
/** Finishes the sign-in on a worker thread; resolves to the account's handle. */
export const onenoteSignInFinish: (redirectUrl: string) => Promise<string>;
export const onenoteNotebooks: (handle: string) => Promise<Array<OneNoteNotebook>>;
export const onenoteProgress: (handle: string) => OneNoteProgress;
/** Stops a running import; nothing of it is kept. */
export const onenoteCancel: (handle: string) => void;
/** Forgets the account and its tokens. */
export const onenoteSignOut: (handle: string) => void;

// The touch model (ADR 0001, #203): the app reports every touch on a page and the core says what it is.

export type TouchPointer = 'pen' | 'finger' | 'mouse';
export type TouchPhase = 'down' | 'move' | 'up' | 'cancel';
export type TouchMeaning = 'drawingStroke' | 'scroll' | 'palm' | 'heldFinger' | 'objectTap' | 'longPress';
export type TouchTapAction = 'undo' | 'redo' | 'switchZoom' | 'fitEverything' | 'nothing';

/** The settings the rules read; a change applies at once. holdToShape: 'off', 'short' or 'long'. */
export interface TouchRules {
  fingerDrawing: boolean;
  palmRadiusPt: number;
  undoTap: boolean;
  redoTap: boolean;
  readMode: boolean;
  holdToShape: string;
}

export interface TouchZoomLimits {
  min: number;
  max: number;
}

/** Follows the touches of one page. Positions and radius in vp, time in ms on the app's clock. */
export interface TouchModel {
  setRules(rules: TouchRules): void;
  setWhiteboard(whiteboard: boolean): void;
  /** onObject: an object is under the touch (read on 'down'). */
  touch(id: number, pointer: TouchPointer, phase: TouchPhase, x: number, y: number, radius: number | null,
    tMs: number, onObject: boolean): TouchMeaning;
  tap(fingers: number, taps: number, startMs: number, endMs: number): TouchTapAction;
  /** wholePage: in the horizontal page flow, the zoom at which the whole page fits. */
  zoomLimits(pageWidth: number, wholePage: number | null): TouchZoomLimits;
  switchZoom(current: number, pageWidth: number): number;
  doubleTapFingers(): number;
  wouldDraw(pointer: TouchPointer, radius: number | null, tMs: number): boolean;
  isPalmSized(radius: number): boolean;
  /** [x, y] where the held finger landed; empty when none. */
  heldFinger(): number[];
  /** Ms until the drawing stroke becomes a shape; 0 when it has, below 0 when nothing can. */
  shapeHoldIn(nowMs: number): number;
  longPress(nowMs: number): boolean;
  scrollBlocked(nowMs: number): boolean;
  reset(): void;
  /** Debug builds: saves every gesture to a JSON file in `dir`; undefined stops. */
  recordTo(dir?: string | null): void;
}

export const newTouchModel: () => TouchModel;

/** The contact radius (pt) from which a touch is a palm, for 'small', 'medium' or 'large'. */
export const palmRadiusPt: (size: string) => number;

// Page flow (PAG-09, #203): where a notebook's pages sit, below each other or side by side.

/** A page's place (or, as input, its size): top left and size in pt. */
export interface PageFlowSlot {
  x: number;
  y: number;
  width: number;
  height: number;
}

export interface PageFlowRange {
  start: number;
  end: number;
}

export interface PageFlowRest {
  page: number;
  start: number;
}

/** Along the flow: start and length are y and height below each other, x and width side by side. */
export interface PageFlowLayout {
  slots(): PageFlowSlot[];
  width(): number;
  height(): number;
  pageAt(start: number, length: number): number;
  near(start: number, length: number, margin: number): PageFlowRange;
  rest(page: number, start: number, length: number): number;
  /** speed: views per second along the flow, positive towards larger coordinates. */
  settle(from: number, start: number, projected: number, length: number, speed: number): PageFlowRest;
}

export const pageFlowGap: () => number;
export const newPageFlow: (sizes: PageFlowSlot[], gap: number) => PageFlowLayout;
export const newPageFlowRow: (sizes: PageFlowSlot[], gap: number, rtl: boolean) => PageFlowLayout;

// M12: rotating pages (PAG-28).

export interface PageSummary {
  /** How the page is shown, clockwise: 0, 90, 180 or 270. width and height stay the page's own size. */
  rotation?: number;
}

/** How a turned page is shown: the outline as shown and the transforms to and from the screen. */
export interface PageTurnInfo {
  rotation: number;
  width: number;
  height: number;
  toView: Affine;
  toPage: Affine;
}

export const pageTurn: (rotation: number, width: number, height: number) => PageTurnInfo;

export interface InkNotebook {
  /** Turns pages quarters quarter turns, clockwise when positive; returns them. Turning back undoes it. */
  rotatePages(pageIds: string[], quarters: number): PageSummary[];
}

// M12: sticky notes (PAG-26). Notes reach the app as objects of kind 'unknown' with type 'sticky'.

export interface InkPage {
  /** Ungroup on a sticky note: its text and pictures become loose objects, its ink loose ink. One undo step. */
  ungroupSticky(id: string): PageChange;
}

// M12: videos on the page (PAG-27). Videos reach the app as objects of kind 'unknown' with type 'video'.

/** Where ink written while a video played was in the video. */
export interface VideoTime {
  media: string;
  atMs: number;
}

export interface InkPage {
  /** A video on the page plays from atMs, or none plays (null): ink written meanwhile is tied to its time. */
  setVideoPlaying(media: string | null, atMs: number): void;
  /** The video time of the ink at a page point (pt) within r. */
  videoTimeAt(x: number, y: number, r: number): VideoTime | null;
}

// M12: more fonts (UI-27).

/** A family in the catalog, as "More fonts" lists it. */
export interface CatalogFont {
  id: string;
  name: string;
  group: string;
  license: string;
  scripts: string[];
  size: number;
  kept: boolean;
}

/** One file of a kept family, to register with font.registerFont. */
export interface KeptFontFile {
  style: string;
  path: string;
}

/** A family the library keeps ("Fonts in this library"). */
export interface KeptFont {
  id: string;
  name: string;
  size: number;
  files: KeptFontFile[];
  used: boolean;
  /** How many notes use it ("Used in 3 notes"); a notebook counts once. */
  notes: number;
}


export interface InkLibrary {
  refreshFontManifest?: (baseUrl?: string | null) => Promise<number>;
  setFontManifest?: (json: ArrayBuffer, signature: string) => number;
  fontCatalog?: (query: string, group: string) => CatalogFont[];
  downloadFont?: (id: string, baseUrl?: string | null) => Promise<number>;
  keptFonts?: () => KeptFont[];
  removeUnusedFonts?: () => number;
  /** Removes one kept family ("Remove"); throws for a family a note uses. */
  removeFont?: (id: string) => void;
  /** "Download over mobile data", synced per library; off by default. */
  fontsOverMobileData?: () => boolean;
  setFontsOverMobileData?: (on: boolean) => void;
}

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
