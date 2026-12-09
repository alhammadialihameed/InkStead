// SPDX-License-Identifier: GPL-3.0-or-later
// Made by tools/design/gen_closed_library.py from the binding's index.d.ts, and checked by it in the
// design rules (--check). Don't edit by hand: run it again.

import {
  AgendaItem,
  AiAssistant,
  AssistantNote,
  AudioStamp,
  AudioUsage,
  AuthorSpan,
  BackupEntry,
  BackupSchedule,
  BackupSettings,
  BaseResult,
  CalendarDay,
  CalloutType,
  CardMark,
  CardStateInfo,
  CardSyntax,
  CatalogFont,
  CloudAuthRequest,
  CloudDevice,
  CloudFolderStatus,
  CloudProvider,
  CoreBytes,
  CornellBlock,
  CursorRange,
  DeviceInfo,
  DiffSpan,
  EncryptionStatus,
  ExportFormat,
  FingerModifiers,
  FocusRecord,
  FollowTarget,
  GraphOptions,
  Handoff,
  ImportOptions,
  ImportReport,
  IndexStatus,
  InkBlockInfo,
  InkBlockRef,
  InkDocument,
  InkLibrary,
  InkNote,
  InkNotebook,
  InkPage,
  Invite,
  JoinRequest,
  KeptFont,
  LanAdapter,
  LanPeer,
  LibraryItem,
  LibraryObserver,
  LinkRef,
  LinkTarget,
  ListenLang,
  LiveTranscript,
  LocalGraph,
  MadeCard,
  MathModelInfo,
  MdBlock,
  Member,
  MemberRole,
  ModelDownload,
  Mount,
  NewInkCard,
  NewOcclusionCard,
  NotebookImport,
  NotebookSummary,
  NoteVersion,
  OcclusionMask,
  OcrInput,
  OcrPageText,
  OcrProgress,
  PageCardMark,
  PagePoint,
  PageRect,
  PairingOffer,
  PairingRequest,
  Peer,
  PendingWebPage,
  PenPreset,
  PlannerSpec,
  Quiz,
  QuizAnswer,
  QuizOptions,
  QuizResult,
  RatingPreview,
  RecognizerInfo,
  RecognizerWord,
  RecordingInfo,
  RecordingStart,
  RecordingStatus,
  Reminder,
  ReminderList,
  ReminderTask,
  RepairedRecording,
  SearchHit,
  SearchResults,
  Selection,
  SelectionTools,
  SlideDeck,
  SortOrder,
  SpeakerModel,
  SpeechJob,
  SpeechJobInput,
  SpeechJobOptions,
  SpeechModel,
  Sticker,
  StickerPack,
  StrokeAuthor,
  StudyCard,
  StudyOverview,
  StudyPreset,
  StudyQueue,
  StudySession,
  StudyStats,
  StudySummary,
  SyncStatus,
  TagCount,
  TaskFields,
  TaskFilter,
  TaskItem,
  TemplateArt,
  TemplateContext,
  TemplateResult,
  TimerSettings,
  TimerState,
  TimerStats,
  TimerTick,
  TrainReport,
  TranscriptFormat,
  TranscriptInfo,
  TranscriptMatch,
  TrashEntry,
  VoiceConversation,
  VoiceMessage,
  VoiceNoteStart,
  WebDavAccount,
  WebNote,
  WebRefresh,
  Workspace
} from 'libinkstead_ohos.so';

/** The error of every call on a library that couldn't be opened. */
export class LibraryNotOpen extends Error {
  constructor() {
    super('The library is not open');
    this.name = 'LibraryNotOpen';
  }
}

/**
 * The library when the real one couldn't be opened (STUB-1). Every call throws LibraryNotOpen, and one that returns
 * a Promise rejects with it: nothing is kept in memory as if it were saved, and no read looks like an empty library
 * to code that removes or replaces on one.
 */
export class ClosedLibrary implements InkLibrary {
  selectionTools(path: string, text: string, kind: string): SelectionTools {
    throw new LibraryNotOpen();
  }

  assistantShowsNotes(): boolean {
    throw new LibraryNotOpen();
  }

  setAssistantShowsNotes(on: boolean): void {
    throw new LibraryNotOpen();
  }

  assistantFindNotes(query: string, limit: number, appLocked: boolean): AssistantNote[] {
    throw new LibraryNotOpen();
  }

  assistantOpenNote(path: string, appLocked: boolean): AssistantNote {
    throw new LibraryNotOpen();
  }

  assistantNewNote(text: string, appLocked: boolean, capturesWhileLocked: boolean): LibraryItem {
    throw new LibraryNotOpen();
  }

  assistantAddToNote(path: string, text: string, appLocked: boolean, capturesWhileLocked: boolean): void {
    throw new LibraryNotOpen();
  }

  assistantAddTask(text: string, due: string | null, appLocked: boolean, capturesWhileLocked: boolean): string {
    throw new LibraryNotOpen();
  }

  systemSearchOn(): boolean {
    throw new LibraryNotOpen();
  }

  setSystemSearchOn(on: boolean): void {
    throw new LibraryNotOpen();
  }

  id(): string {
    throw new LibraryNotOpen();
  }

  name(): string {
    throw new LibraryNotOpen();
  }

  deviceId(): string {
    throw new LibraryNotOpen();
  }

  listNotebooks(): NotebookSummary[] {
    throw new LibraryNotOpen();
  }

  createNotebook(title: string): NotebookSummary {
    throw new LibraryNotOpen();
  }

  seedPerfNotebook(pages: number): NotebookSummary {
    throw new LibraryNotOpen();
  }

  openNotebook(id: string): InkNotebook {
    throw new LibraryNotOpen();
  }

  movePages(from: string, pageIds: string[], to: string): string[] {
    throw new LibraryNotOpen();
  }

  undoMovePages(from: string, pageIds: string[], to: string, copies: string[]): void {
    throw new LibraryNotOpen();
  }

  penPresets(): PenPreset[] {
    throw new LibraryNotOpen();
  }

  setPenPresets(presets: PenPreset[]): void {
    throw new LibraryNotOpen();
  }

  listFolder(path: string, sort: SortOrder): LibraryItem[] {
    throw new LibraryNotOpen();
  }

  item(path: string): LibraryItem {
    throw new LibraryNotOpen();
  }

  setFolderColor(path: string, color: string | null): LibraryItem {
    throw new LibraryNotOpen();
  }

  setFolderSymbol(path: string, symbol: string | null): LibraryItem {
    throw new LibraryNotOpen();
  }

  setPinned(path: string, pinned: boolean): LibraryItem {
    throw new LibraryNotOpen();
  }

  pinnedItems(): LibraryItem[] {
    throw new LibraryNotOpen();
  }

  setNotebookCover(path: string, cover: string | null): LibraryItem {
    throw new LibraryNotOpen();
  }

  setNotebookCoverImage(path: string, bytes: Uint8Array, ext: string): LibraryItem {
    throw new LibraryNotOpen();
  }

  notebookCover(path: string, widthPx: number): Uint8Array | null {
    throw new LibraryNotOpen();
  }

  createFolder(parent: string, name: string): LibraryItem {
    throw new LibraryNotOpen();
  }

  createNote(parent: string, title: string): LibraryItem {
    throw new LibraryNotOpen();
  }

  createNotebookIn(parent: string, title: string): LibraryItem {
    throw new LibraryNotOpen();
  }

  renameItem(path: string, newName: string): LibraryItem {
    throw new LibraryNotOpen();
  }

  titleFromHeading(path: string, untitled: string): LibraryItem | null {
    throw new LibraryNotOpen();
  }

  moveItem(path: string, newParent: string): LibraryItem {
    throw new LibraryNotOpen();
  }

  importFile(sourcePath: string, parent: string): LibraryItem {
    throw new LibraryNotOpen();
  }

  findSameFile(sourcePath: string): LibraryItem[] {
    throw new LibraryNotOpen();
  }

  addSampleNotebook(parent: string, sampleJson: string): LibraryItem {
    throw new LibraryNotOpen();
  }

  trashItem(path: string): TrashEntry {
    throw new LibraryNotOpen();
  }

  listTrash(): TrashEntry[] {
    throw new LibraryNotOpen();
  }

  restoreTrash(id: string): LibraryItem {
    throw new LibraryNotOpen();
  }

  deleteTrash(id: string): void {
    throw new LibraryNotOpen();
  }

  emptyTrash(): void {
    throw new LibraryNotOpen();
  }

  purgeTrash(retentionDays: number): number {
    throw new LibraryNotOpen();
  }

  exportItem(path: string, format: ExportFormat, destDir: string, dpi: number, withHistory: boolean): string[] {
    throw new LibraryNotOpen();
  }

  importArchive(zipPath: string, parent: string): ImportReport {
    throw new LibraryNotOpen();
  }

  importFolder(sourcePath: string, parent: string): ImportReport {
    throw new LibraryNotOpen();
  }

  importAppExport(path: string, parent: string): ImportReport {
    throw new LibraryNotOpen();
  }

  openNote(path: string): InkNote {
    throw new LibraryNotOpen();
  }

  markdownHtml(text: string, notePath: string): string {
    throw new LibraryNotOpen();
  }

  attachIndex(cacheDir: string): IndexStatus {
    throw new LibraryNotOpen();
  }

  reindex(): IndexStatus {
    throw new LibraryNotOpen();
  }

  indexStatus(): IndexStatus {
    throw new LibraryNotOpen();
  }

  search(query: string, limit: number): SearchHit[] {
    throw new LibraryNotOpen();
  }

  quickSwitch(query: string, limit: number): LibraryItem[] {
    throw new LibraryNotOpen();
  }

  markOpened(path: string): void {
    throw new LibraryNotOpen();
  }

  recent(limit: number): LibraryItem[] {
    throw new LibraryNotOpen();
  }

  backlinks(path: string): LinkRef[] {
    throw new LibraryNotOpen();
  }

  unlinkedMentions(path: string): LinkRef[] {
    throw new LibraryNotOpen();
  }

  resolveLink(target: string, fromPath: string): string | null | undefined {
    throw new LibraryNotOpen();
  }

  tags(): TagCount[] {
    throw new LibraryNotOpen();
  }

  itemsWithTag(tag: string): LibraryItem[] {
    throw new LibraryNotOpen();
  }

  setObserver(observer: LibraryObserver | null): void {
    throw new LibraryNotOpen();
  }

  syncStatus(): SyncStatus {
    throw new LibraryNotOpen();
  }

  enableSync(serverUrl: string, deviceName: string, platform: string): SyncStatus {
    throw new LibraryNotOpen();
  }

  disableSync(): void {
    throw new LibraryNotOpen();
  }

  pairingOffer(): PairingOffer {
    throw new LibraryNotOpen();
  }

  pairingRequest(): PairingRequest | null | undefined {
    throw new LibraryNotOpen();
  }

  answerPairing(id: string, accept: boolean): void {
    throw new LibraryNotOpen();
  }

  pairingState(id: string): string {
    throw new LibraryNotOpen();
  }

  devices(): DeviceInfo[] {
    throw new LibraryNotOpen();
  }

  revokeDevice(id: string): void {
    throw new LibraryNotOpen();
  }

  recoveryCode(): string {
    throw new LibraryNotOpen();
  }

  setOnline(online: boolean): void {
    throw new LibraryNotOpen();
  }

  pause(): void {
    throw new LibraryNotOpen();
  }

  resume(): void {
    throw new LibraryNotOpen();
  }

  syncNow(): void {
    throw new LibraryNotOpen();
  }

  setting(key: string): string | null | undefined {
    throw new LibraryNotOpen();
  }

  setSetting(key: string, value: string): void {
    throw new LibraryNotOpen();
  }

  setPosition(path: string, pageId: string | null | undefined): void {
    throw new LibraryNotOpen();
  }

  handoff(): Handoff | null | undefined {
    throw new LibraryNotOpen();
  }

  setLanAdapter(adapter: LanAdapter | null): void {
    throw new LibraryNotOpen();
  }

  lanServiceFound(serviceName: string, host: string, port: number, txt: Record<string, string>): void {
    throw new LibraryNotOpen();
  }

  lanServiceLost(serviceName: string): void {
    throw new LibraryNotOpen();
  }

  setLanEnabled(enabled: boolean): void {
    throw new LibraryNotOpen();
  }

  lanEnabled(): boolean {
    throw new LibraryNotOpen();
  }

  lanPeers(): LanPeer[] {
    throw new LibraryNotOpen();
  }

  cloudAuthStart(provider: CloudProvider, clientId: string, redirectUri: string): CloudAuthRequest {
    throw new LibraryNotOpen();
  }

  cloudAuthFinish(redirectUrl: string, deviceName: string, platform: string): SyncStatus | Promise<SyncStatus> {
    throw new LibraryNotOpen();
  }

  disableCloudSync(provider: CloudProvider): void {
    throw new LibraryNotOpen();
  }

  isCloudFolder(): boolean {
    throw new LibraryNotOpen();
  }

  rescan(): CloudFolderStatus {
    throw new LibraryNotOpen();
  }

  cloudFolderStatus(): CloudFolderStatus {
    throw new LibraryNotOpen();
  }

  setCloudDeviceInfo(name: string, platform: string): void {
    throw new LibraryNotOpen();
  }

  cloudFolderDevices(): CloudDevice[] {
    throw new LibraryNotOpen();
  }

  backupSettings(): BackupSettings {
    throw new LibraryNotOpen();
  }

  connectWebdav(url: string, user: string, password: string): Promise<BackupSettings> {
    return Promise.reject<BackupSettings>(new LibraryNotOpen());
  }

  disconnectWebdav(): void {
    throw new LibraryNotOpen();
  }

  setBackupEncryption(on: boolean): void {
    throw new LibraryNotOpen();
  }

  setBackupSchedule(schedule: BackupSchedule): void {
    throw new LibraryNotOpen();
  }

  backupDue(): boolean {
    throw new LibraryNotOpen();
  }

  backUpNow(password: string): Promise<BackupEntry> {
    return Promise.reject<BackupEntry>(new LibraryNotOpen());
  }

  listBackups(password: string): Promise<BackupEntry[]> {
    return Promise.reject<BackupEntry[]>(new LibraryNotOpen());
  }

  setBackupFolder(folder: string, label: string): BackupSettings {
    throw new LibraryNotOpen();
  }

  enableWebdavSync(url: string, user: string, password: string, deviceName: string, platform: string): Promise<SyncStatus> {
    return Promise.reject<SyncStatus>(new LibraryNotOpen());
  }

  webdavSyncAccount(): WebDavAccount | null {
    throw new LibraryNotOpen();
  }

  webdavNeedsHttps(): boolean {
    throw new LibraryNotOpen();
  }

  syncSecretsMissing(): boolean {
    throw new LibraryNotOpen();
  }

  syncSecretsUnavailable(): boolean {
    throw new LibraryNotOpen();
  }

  encryptionStatus(): EncryptionStatus {
    throw new LibraryNotOpen();
  }

  setUpEncryption(password: string, recoveryCode: boolean): Promise<string | null> {
    return Promise.reject<string | null>(new LibraryNotOpen());
  }

  unlockEncryption(password: string): Promise<void> {
    return Promise.reject<void>(new LibraryNotOpen());
  }

  unlockEncryptionWithKey(key: string): Promise<void> {
    return Promise.reject<void>(new LibraryNotOpen());
  }

  encryptionKey(): string {
    throw new LibraryNotOpen();
  }

  recoverEncryption(code: string, newPassword: string): Promise<void> {
    return Promise.reject<void>(new LibraryNotOpen());
  }

  changeEncryptionPassword(oldPassword: string, newPassword: string): Promise<void> {
    return Promise.reject<void>(new LibraryNotOpen());
  }

  newEncryptionRecoveryCode(): Promise<string> {
    return Promise.reject<string>(new LibraryNotOpen());
  }

  removeEncryptionRecoveryCode(): void {
    throw new LibraryNotOpen();
  }

  setEncryptionAutoLock(minutes: number): void {
    throw new LibraryNotOpen();
  }

  setShowLockedTitles(show: boolean): void {
    throw new LibraryNotOpen();
  }

  lockEncryption(): void {
    throw new LibraryNotOpen();
  }

  lockEncryptionIfIdle(inBackground: boolean): boolean {
    throw new LibraryNotOpen();
  }

  notebookAccess(path: string): 'open' | 'authenticate' | 'unlock' {
    throw new LibraryNotOpen();
  }

  grantNotebook(path: string): void {
    throw new LibraryNotOpen();
  }

  lockNotebook(path: string): Promise<LibraryItem> {
    return Promise.reject<LibraryItem>(new LibraryNotOpen());
  }

  removeNotebookLock(path: string): Promise<LibraryItem> {
    return Promise.reject<LibraryItem>(new LibraryNotOpen());
  }

  lockNotebooks(): void {
    throw new LibraryNotOpen();
  }

  isEncrypted(path: string): boolean {
    throw new LibraryNotOpen();
  }

  encryptItem(path: string): Promise<LibraryItem> {
    return Promise.reject<LibraryItem>(new LibraryNotOpen());
  }

  decryptItem(path: string): Promise<LibraryItem> {
    return Promise.reject<LibraryItem>(new LibraryNotOpen());
  }

  openDocument(path: string): InkDocument {
    throw new LibraryNotOpen();
  }

  importWebPage(url: string, html: string, parent: string): LibraryItem {
    throw new LibraryNotOpen();
  }

  saveWebNote(url: string, parent: string): Promise<WebNote> {
    return Promise.reject<WebNote>(new LibraryNotOpen());
  }

  refreshWebNote(path: string): Promise<string> {
    return Promise.reject<string>(new LibraryNotOpen());
  }

  mergeWebNote(path: string): Promise<WebRefresh> {
    return Promise.reject<WebRefresh>(new LibraryNotOpen());
  }

  queueWebPage(url: string, parent: string): void {
    throw new LibraryNotOpen();
  }

  pendingWebPages(): PendingWebPage[] {
    throw new LibraryNotOpen();
  }

  savePendingWebPages(): Promise<WebNote[]> {
    return Promise.reject<WebNote[]>(new LibraryNotOpen());
  }

  webPictures(): boolean {
    throw new LibraryNotOpen();
  }

  setWebPictures(on: boolean): void {
    throw new LibraryNotOpen();
  }

  importOffice(path: string, parent: string): LibraryItem {
    throw new LibraryNotOpen();
  }

  importNotebook(sourcePath: string, parent: string): NotebookImport {
    throw new LibraryNotOpen();
  }

  importNotebookWith(sourcePath: string, parent: string, options: ImportOptions): NotebookImport {
    throw new LibraryNotOpen();
  }

  importPdfExport(sourcePath: string, parent: string, options: ImportOptions): NotebookImport {
    throw new LibraryNotOpen();
  }

  importAppExportWith(path: string, parent: string, options: ImportOptions): ImportReport {
    throw new LibraryNotOpen();
  }

  importBackup(path: string, parent: string, options: ImportOptions): ImportReport {
    throw new LibraryNotOpen();
  }

  importOnenote(handle: string, ids: string[], parent: string, options: ImportOptions): Promise<ImportReport> {
    return Promise.reject<ImportReport>(new LibraryNotOpen());
  }

  setDocumentMeta(path: string, keys: string[], values: string[]): void {
    throw new LibraryNotOpen();
  }

  documentThumbnail(path: string, maxPx: number): CoreBytes {
    throw new LibraryNotOpen();
  }

  webPageMarkdown(url: string, html: string): string {
    throw new LibraryNotOpen();
  }

  finishOcrPage(input: OcrInput, pixels: CoreBytes, engine: RecognizerInfo, words: RecognizerWord[], langs: string[]): OcrPageText {
    throw new LibraryNotOpen();
  }

  ocrPlan(path: string, pageCount: number, openPage: number, textLayer: number[]): number[] {
    throw new LibraryNotOpen();
  }

  ocrProgress(path: string, pageCount: number, textLayer: number[]): OcrProgress {
    throw new LibraryNotOpen();
  }

  ocrText(path: string, page: number): OcrPageText | null {
    throw new LibraryNotOpen();
  }

  markdownBlocks(text: string): MdBlock[] {
    throw new LibraryNotOpen();
  }

  renderCacheGet(key: string): string | null {
    throw new LibraryNotOpen();
  }

  renderCachePut(key: string, value: string): void {
    throw new LibraryNotOpen();
  }

  renderKey(kind: string, source: string, theme: string): string {
    throw new LibraryNotOpen();
  }

  markdownHtmlThemed(text: string, notePath: string, theme: string): string {
    throw new LibraryNotOpen();
  }

  calloutTypes(): CalloutType[] {
    throw new LibraryNotOpen();
  }

  setCustomCallouts(json: string): void {
    throw new LibraryNotOpen();
  }

  katexMacros(): string {
    throw new LibraryNotOpen();
  }

  setKatexMacros(json: string): void {
    throw new LibraryNotOpen();
  }

  templates(): LibraryItem[] {
    throw new LibraryNotOpen();
  }

  expandTemplate(templatePath: string, ctx: TemplateContext): TemplateResult {
    throw new LibraryNotOpen();
  }

  createNoteFromTemplate(parent: string, title: string, templatePath: string, ctx: TemplateContext): LibraryItem {
    throw new LibraryNotOpen();
  }

  insertTemplate(notePath: string, at: number, templatePath: string, ctx: TemplateContext): TemplateResult {
    throw new LibraryNotOpen();
  }

  setFolderTemplate(folder: string, templatePath: string): void {
    throw new LibraryNotOpen();
  }

  dailyNote(date: string): LibraryItem {
    throw new LibraryNotOpen();
  }

  dailyNoteDates(month: string): string[] {
    throw new LibraryNotOpen();
  }

  adjacentDaily(path: string, step: number): LibraryItem | null {
    throw new LibraryNotOpen();
  }

  baseQuery(source: string, view: string, offset: number, limit: number): BaseResult {
    throw new LibraryNotOpen();
  }

  setNoteProperty(path: string, key: string, value: string): void {
    throw new LibraryNotOpen();
  }

  createNoteInGroup(source: string, view: string, group: string, title: string): LibraryItem {
    throw new LibraryNotOpen();
  }

  newBase(parent: string, name: string, scope: string): LibraryItem {
    throw new LibraryNotOpen();
  }

  quickCapture(kind: string, via: string): LibraryItem {
    throw new LibraryNotOpen();
  }

  inkBlockRefs(notePath: string, text: string): InkBlockRef[] {
    throw new LibraryNotOpen();
  }

  tasks(filter: TaskFilter): TaskItem[] {
    throw new LibraryNotOpen();
  }

  setTaskDone(id: string, done: boolean): TaskItem | null {
    throw new LibraryNotOpen();
  }

  setTaskFields(id: string, fields: TaskFields): void {
    throw new LibraryNotOpen();
  }

  snoozeTask(id: string, untilMs: number): void {
    throw new LibraryNotOpen();
  }

  reminders(fromMs: number, limit: number): Reminder[] {
    throw new LibraryNotOpen();
  }

  remindersChecked(fromMs: number, limit: number): ReminderList {
    throw new LibraryNotOpen();
  }

  reminderTask(libraryId: string, taskId: string): ReminderTask {
    throw new LibraryNotOpen();
  }

  todoAdd(path: string, text: string): void {
    throw new LibraryNotOpen();
  }

  todoComplete(path: string, line: number): void {
    throw new LibraryNotOpen();
  }

  todoArchive(path: string, donePath: string): number {
    throw new LibraryNotOpen();
  }

  calendarDays(path: string, from: string, to: string): CalendarDay[] {
    throw new LibraryNotOpen();
  }

  calendarAdd(path: string, date: string, text: string): void {
    throw new LibraryNotOpen();
  }

  calendarGenerateYear(path: string, year: number): void {
    throw new LibraryNotOpen();
  }

  calendarSortMerge(path: string): void {
    throw new LibraryNotOpen();
  }

  agenda(from: string, to: string): AgendaItem[] {
    throw new LibraryNotOpen();
  }

  newChecklist(parent: string, title: string): LibraryItem {
    throw new LibraryNotOpen();
  }

  checklistToggle(path: string, line: number): void {
    throw new LibraryNotOpen();
  }

  slides(notePath: string, text: string): SlideDeck {
    throw new LibraryNotOpen();
  }

  resolveInkLink(target: string, fromPath: string): LinkTarget {
    throw new LibraryNotOpen();
  }

  pageBacklinks(notebookPath: string, pageId: string): LinkRef[] {
    throw new LibraryNotOpen();
  }

  createWhiteboard(parent: string, title: string): LibraryItem {
    throw new LibraryNotOpen();
  }

  createPlanner(parent: string, spec: PlannerSpec): LibraryItem {
    throw new LibraryNotOpen();
  }

  stickerPacks(): StickerPack[] {
    throw new LibraryNotOpen();
  }

  stickers(packId: string, query: string, lang: string): Sticker[] {
    throw new LibraryNotOpen();
  }

  setPackHidden(packId: string, hidden: boolean): void {
    throw new LibraryNotOpen();
  }

  exportPack(packId: string, dest: string): void {
    throw new LibraryNotOpen();
  }

  importPack(zip: string): StickerPack {
    throw new LibraryNotOpen();
  }

  stickerFromSelection(notebookId: string, pageId: string, sel: Selection, name: string, packId: string): Sticker {
    throw new LibraryNotOpen();
  }

  stickerFromImage(png: Uint8Array, name: string, packId: string): Sticker {
    throw new LibraryNotOpen();
  }

  stickerArt(packId: string, stickerId: string, size: number): TemplateArt {
    throw new LibraryNotOpen();
  }

  createInkBlock(notePath: string, width: number, height: number, background: string): InkBlockInfo {
    throw new LibraryNotOpen();
  }

  openInkBlock(inkjPath: string): InkPage {
    throw new LibraryNotOpen();
  }

  setInkBlockSize(inkjPath: string, width: number, height: number): void {
    throw new LibraryNotOpen();
  }

  startRecording(notebookId: string, title: string, bitrate: number, pageId: string | null): RecordingStart {
    throw new LibraryNotOpen();
  }

  pauseRecording(): RecordingStatus {
    throw new LibraryNotOpen();
  }

  resumeRecording(): RecordingStatus {
    throw new LibraryNotOpen();
  }

  recordingStatus(): RecordingStatus | null {
    throw new LibraryNotOpen();
  }

  markRecording(label: string): number {
    throw new LibraryNotOpen();
  }

  labelRecordingMark(atMs: number, label: string): void {
    throw new LibraryNotOpen();
  }

  recordingPage(pageId: string): number {
    throw new LibraryNotOpen();
  }

  interruptRecording(reason: string): RecordingStatus {
    throw new LibraryNotOpen();
  }

  recordingRouteChange(to: string): number {
    throw new LibraryNotOpen();
  }

  nextRecordingChunk(): string {
    throw new LibraryNotOpen();
  }

  stopRecording(): RecordingInfo {
    throw new LibraryNotOpen();
  }

  cancelRecording(): void {
    throw new LibraryNotOpen();
  }

  repairRecordings(): RepairedRecording[] {
    throw new LibraryNotOpen();
  }

  audioStamp(notebookId: string, durationMs: number): AudioStamp | null {
    throw new LibraryNotOpen();
  }

  startWriteAlong(notebookId: string, rec: string, positionMs: number): void {
    throw new LibraryNotOpen();
  }

  updateWriteAlong(positionMs: number, playing: boolean, rate: number): void {
    throw new LibraryNotOpen();
  }

  stopWriteAlong(): void {
    throw new LibraryNotOpen();
  }

  deleteRecording(notebookId: string, rec: string, removeTimestamps: boolean): TrashEntry {
    throw new LibraryNotOpen();
  }

  importSpokenRecording(notebookId: string, path: string, title: string): RecordingInfo {
    throw new LibraryNotOpen();
  }

  saveSpokenForNote(notePath: string, path: string): string {
    throw new LibraryNotOpen();
  }

  importRecording(notebookId: string, path: string, title: string): RecordingInfo {
    throw new LibraryNotOpen();
  }

  audioUsage(): AudioUsage[] {
    throw new LibraryNotOpen();
  }

  playbackPosition(rec: string): number | null {
    throw new LibraryNotOpen();
  }

  setPlaybackPosition(rec: string, atMs: number): void {
    throw new LibraryNotOpen();
  }

  searchAll(query: string, limit: number): SearchResults {
    throw new LibraryNotOpen();
  }

  searchIn(path: string, query: string, limit: number): SearchResults {
    throw new LibraryNotOpen();
  }

  refreshSearchSources(path: string): void {
    throw new LibraryNotOpen();
  }

  searchPendingPages(): number {
    throw new LibraryNotOpen();
  }

  voiceInbox(): string {
    throw new LibraryNotOpen();
  }

  voiceConversations(): VoiceConversation[] {
    throw new LibraryNotOpen();
  }

  createVoiceConversation(title: string): VoiceConversation {
    throw new LibraryNotOpen();
  }

  voiceMessages(conversation: string): VoiceMessage[] {
    throw new LibraryNotOpen();
  }

  startVoiceNote(conversation: string): VoiceNoteStart {
    throw new LibraryNotOpen();
  }

  finishVoiceNote(): VoiceMessage | null {
    throw new LibraryNotOpen();
  }

  cancelVoiceNote(): void {
    throw new LibraryNotOpen();
  }

  voiceNoteRecording(): boolean {
    throw new LibraryNotOpen();
  }

  repairVoiceNotes(): VoiceMessage[] {
    throw new LibraryNotOpen();
  }

  addVoiceText(conversation: string, text: string): VoiceMessage {
    throw new LibraryNotOpen();
  }

  addVoicePhoto(conversation: string, sourcePath: string, caption: string): VoiceMessage {
    throw new LibraryNotOpen();
  }

  editVoiceMessage(conversation: string, id: string, text: string): VoiceMessage {
    throw new LibraryNotOpen();
  }

  deleteVoiceMessage(conversation: string, id: string): void {
    throw new LibraryNotOpen();
  }

  moveVoiceMessage(conversation: string, id: string, notePath: string | null, newTitle: string): string {
    throw new LibraryNotOpen();
  }

  transcript(audioPath: string, pauseMs: number): TranscriptInfo | null {
    throw new LibraryNotOpen();
  }

  editTranscriptCue(audioPath: string, cue: number, text: string, pauseMs: number): TranscriptInfo {
    throw new LibraryNotOpen();
  }

  renameTranscriptSpeaker(audioPath: string, key: string, name: string, pauseMs: number): TranscriptInfo {
    throw new LibraryNotOpen();
  }

  assignTranscriptSpeaker(audioPath: string, cue: number, key: string, pauseMs: number): TranscriptInfo {
    throw new LibraryNotOpen();
  }

  searchTranscript(audioPath: string, query: string): TranscriptMatch[] {
    throw new LibraryNotOpen();
  }

  exportTranscript(audioPath: string, format: TranscriptFormat, pauseMs: number): string {
    throw new LibraryNotOpen();
  }

  deleteTranscript(audioPath: string): void {
    throw new LibraryNotOpen();
  }

  queueTranscription(audioPath: string, options: SpeechJobOptions, user: boolean): SpeechJob {
    throw new LibraryNotOpen();
  }

  speechJobs(): SpeechJob[] {
    throw new LibraryNotOpen();
  }

  speechJobFor(audioPath: string): SpeechJob | null {
    throw new LibraryNotOpen();
  }

  nextSpeechJob(): SpeechJob | null {
    throw new LibraryNotOpen();
  }

  speechJobInput(id: string): SpeechJobInput {
    throw new LibraryNotOpen();
  }

  runSpeechJob(id: string): Promise<SpeechJob> {
    return Promise.reject<SpeechJob>(new LibraryNotOpen());
  }

  pauseSpeechJobs(): void {
    throw new LibraryNotOpen();
  }

  resumeSpeechJobs(): void {
    throw new LibraryNotOpen();
  }

  speechJobsPaused(): boolean {
    throw new LibraryNotOpen();
  }

  cancelSpeechJob(id: string): void {
    throw new LibraryNotOpen();
  }

  speechModels(ramMb: number): SpeechModel[] {
    throw new LibraryNotOpen();
  }

  refreshSpeechManifest(baseUrl: string | null): Promise<number> {
    return Promise.reject<number>(new LibraryNotOpen());
  }

  setSpeechManifest(json: string, signature: string): number {
    throw new LibraryNotOpen();
  }

  downloadSpeechModel(id: string, ramMb: number, baseUrl: string | null): Promise<number> {
    return Promise.reject<number>(new LibraryNotOpen());
  }

  installSpeechModel(id: string, path: string): void {
    throw new LibraryNotOpen();
  }

  speechModelDownload(id: string): ModelDownload | null {
    throw new LibraryNotOpen();
  }

  stopSpeechModelDownload(id: string): void {
    throw new LibraryNotOpen();
  }

  deleteSpeechModel(id: string): void {
    throw new LibraryNotOpen();
  }

  speechModelsDir(): string {
    throw new LibraryNotOpen();
  }

  speakerModels(): SpeakerModel[] {
    throw new LibraryNotOpen();
  }

  downloadSpeakerModel(id: string, baseUrl: string | null): Promise<number> {
    return Promise.reject<number>(new LibraryNotOpen());
  }

  deleteSpeakerModel(id: string): void {
    throw new LibraryNotOpen();
  }

  speakerLabelsAvailable(): boolean {
    throw new LibraryNotOpen();
  }

  mathModels(): MathModelInfo[] {
    throw new LibraryNotOpen();
  }

  downloadMathModel(id: string, baseUrl: string | null): Promise<number> {
    return Promise.reject<number>(new LibraryNotOpen());
  }

  deleteMathModel(id: string): void {
    throw new LibraryNotOpen();
  }

  mathModelInstalled(): boolean {
    throw new LibraryNotOpen();
  }

  startLiveTranscript(lang: string, rate: number): string {
    throw new LibraryNotOpen();
  }

  pushLiveAudio(pcm: Uint8Array, rate: number): void {
    throw new LibraryNotOpen();
  }

  stepLiveTranscript(): Promise<LiveTranscript | null> {
    return Promise.reject<LiveTranscript | null>(new LibraryNotOpen());
  }

  liveTranscript(): LiveTranscript | null {
    throw new LibraryNotOpen();
  }

  setLiveLowPower(low: boolean): void {
    throw new LibraryNotOpen();
  }

  stopLiveTranscript(): LiveTranscript | null {
    throw new LibraryNotOpen();
  }

  listenSettings(): ListenLang[] {
    throw new LibraryNotOpen();
  }

  setListenSettings(langs: ListenLang[]): void {
    throw new LibraryNotOpen();
  }

  aiAssistant(): AiAssistant {
    throw new LibraryNotOpen();
  }

  noteVersions(path: string): NoteVersion[] {
    throw new LibraryNotOpen();
  }

  versionText(path: string, version: string): string {
    throw new LibraryNotOpen();
  }

  versionChanges(path: string, version: string): DiffSpan[] {
    throw new LibraryNotOpen();
  }

  restoreVersion(path: string, version: string): void {
    throw new LibraryNotOpen();
  }

  nameVersion(path: string, version: string, name: string): void {
    throw new LibraryNotOpen();
  }

  checkpointNote(path: string): boolean {
    throw new LibraryNotOpen();
  }

  isShared(): boolean {
    throw new LibraryNotOpen();
  }

  displayName(): string {
    throw new LibraryNotOpen();
  }

  setDisplayName(name: string): void {
    throw new LibraryNotOpen();
  }

  members(): Member[] {
    throw new LibraryNotOpen();
  }

  myRole(): MemberRole | null {
    throw new LibraryNotOpen();
  }

  refreshMembers(): Promise<void> {
    return Promise.reject<void>(new LibraryNotOpen());
  }

  createInvite(role: MemberRole, confirm: boolean, validHours: number, maxUses: number): Promise<Invite> {
    return Promise.reject<Invite>(new LibraryNotOpen());
  }

  invites(): Promise<Invite[]> {
    return Promise.reject<Invite[]>(new LibraryNotOpen());
  }

  revokeInvite(id: string): Promise<void> {
    return Promise.reject<void>(new LibraryNotOpen());
  }

  joinRequests(): JoinRequest[] {
    throw new LibraryNotOpen();
  }

  checkJoinRequests(): Promise<void> {
    return Promise.reject<void>(new LibraryNotOpen());
  }

  answerJoinRequest(id: string, accept: boolean): Promise<void> {
    return Promise.reject<void>(new LibraryNotOpen());
  }

  setMemberRole(personId: string, role: MemberRole): Promise<void> {
    return Promise.reject<void>(new LibraryNotOpen());
  }

  removeMember(personId: string): Promise<void> {
    return Promise.reject<void>(new LibraryNotOpen());
  }

  shareItem(path: string, targetDir: string, personName: string): Promise<InkLibrary> {
    return Promise.reject<InkLibrary>(new LibraryNotOpen());
  }

  presenceView(item: string | null, page: string | null): void {
    throw new LibraryNotOpen();
  }

  presenceCursor(cursor: CursorRange | null): void {
    throw new LibraryNotOpen();
  }

  presencePointer(point: PagePoint | null, tool: string | null): void {
    throw new LibraryNotOpen();
  }

  presenceStrokeBegin(color: number, width: number): void {
    throw new LibraryNotOpen();
  }

  presenceStrokePoints(points: number[]): void {
    throw new LibraryNotOpen();
  }

  presenceStrokeEnd(): void {
    throw new LibraryNotOpen();
  }

  presenceLeave(): void {
    throw new LibraryNotOpen();
  }

  setPresenceVisible(visible: boolean): void {
    throw new LibraryNotOpen();
  }

  peers(): Peer[] {
    throw new LibraryNotOpen();
  }

  presenceViewport(viewport: PageRect | null): void {
    throw new LibraryNotOpen();
  }

  presenceScroll(top: number | null): void {
    throw new LibraryNotOpen();
  }

  follow(personId: string): void {
    throw new LibraryNotOpen();
  }

  unfollow(): void {
    throw new LibraryNotOpen();
  }

  following(): string | null {
    throw new LibraryNotOpen();
  }

  followTarget(): FollowTarget | null {
    throw new LibraryNotOpen();
  }

  followers(): Peer[] {
    throw new LibraryNotOpen();
  }

  textAuthors(path: string): AuthorSpan[] {
    throw new LibraryNotOpen();
  }

  strokeAuthors(pageId: string): StrokeAuthor[] {
    throw new LibraryNotOpen();
  }

  showAuthors(): boolean {
    throw new LibraryNotOpen();
  }

  setShowAuthors(show: boolean): void {
    throw new LibraryNotOpen();
  }

  mounts(): Mount[] {
    throw new LibraryNotOpen();
  }

  mountsIn(folder: string): Mount[] {
    throw new LibraryNotOpen();
  }

  addMount(folder: string, shared: InkLibrary, item: string, name: string | null): Mount {
    throw new LibraryNotOpen();
  }

  addLibraryMount(folder: string, libraryId: string, name: string): Mount {
    throw new LibraryNotOpen();
  }

  moveMount(id: string, folder: string, name: string | null): Mount {
    throw new LibraryNotOpen();
  }

  removeMount(id: string): void {
    throw new LibraryNotOpen();
  }

  workspace(): Workspace {
    throw new LibraryNotOpen();
  }

  setWorkspace(workspace: Workspace): Workspace {
    throw new LibraryNotOpen();
  }

  windowWorkspace(window: string): Workspace {
    throw new LibraryNotOpen();
  }

  setWindowWorkspace(window: string, workspace: Workspace): Workspace {
    throw new LibraryNotOpen();
  }

  workspaceWindows(): string[] {
    throw new LibraryNotOpen();
  }

  closeWorkspaceWindow(window: string): void {
    throw new LibraryNotOpen();
  }

  localGraph(path: string, options: GraphOptions): LocalGraph {
    throw new LibraryNotOpen();
  }

  fingerModifiers(): FingerModifiers {
    throw new LibraryNotOpen();
  }

  setFingerModifiers(modifiers: FingerModifiers): void {
    throw new LibraryNotOpen();
  }

  fillGapMm(): number {
    throw new LibraryNotOpen();
  }

  setFillGapMm(mm: number): void {
    throw new LibraryNotOpen();
  }

  cardMarks(path: string): CardMark[] {
    throw new LibraryNotOpen();
  }

  cardYamlError(path: string): boolean {
    throw new LibraryNotOpen();
  }

  cardSyntax(): CardSyntax {
    throw new LibraryNotOpen();
  }

  writesSrComments(): boolean {
    throw new LibraryNotOpen();
  }

  studyOverview(nowMs: number): StudyOverview {
    throw new LibraryNotOpen();
  }

  studyQueue(deck: string, extraNew: number, nowMs: number): StudyQueue {
    throw new LibraryNotOpen();
  }

  studyPractice(deck: string, count: number, nowMs: number): StudyCard[] {
    throw new LibraryNotOpen();
  }

  studyPreview(card: string, nowMs: number): RatingPreview[] {
    throw new LibraryNotOpen();
  }

  studyCardState(card: string, nowMs: number): CardStateInfo {
    throw new LibraryNotOpen();
  }

  studyRate(card: string, rating: number, ms: number, nowMs: number): CardStateInfo {
    throw new LibraryNotOpen();
  }

  studyUndo(nowMs: number): string | null {
    throw new LibraryNotOpen();
  }

  studySuspend(card: string, suspend: boolean, nowMs: number): void {
    throw new LibraryNotOpen();
  }

  studyStar(card: string, starred: boolean, nowMs: number): void {
    throw new LibraryNotOpen();
  }

  studyBury(card: string, nowMs: number): void {
    throw new LibraryNotOpen();
  }

  studyReset(card: string, nowMs: number): void {
    throw new LibraryNotOpen();
  }

  studySpreadBacklog(deck: string, days: number, nowMs: number): number {
    throw new LibraryNotOpen();
  }

  studySummary(deck: string, sinceMs: number): StudySummary {
    throw new LibraryNotOpen();
  }

  studyStats(deck: string, days: number, nowMs: number): StudyStats {
    throw new LibraryNotOpen();
  }

  studyPresets(): StudyPreset[] {
    throw new LibraryNotOpen();
  }

  setStudyPreset(preset: StudyPreset): void {
    throw new LibraryNotOpen();
  }

  removeStudyPreset(name: string): void {
    throw new LibraryNotOpen();
  }

  studyTrainingDue(preset: string, nowMs: number): boolean {
    throw new LibraryNotOpen();
  }

  studyTrain(preset: string, nowMs: number): TrainReport {
    throw new LibraryNotOpen();
  }

  studyResetParameters(preset: string): void {
    throw new LibraryNotOpen();
  }

  makeInkCard(card: NewInkCard, questionPng: Uint8Array | null, answerPng: Uint8Array | null): MadeCard {
    throw new LibraryNotOpen();
  }

  removeCard(deckFile: string, block: string): boolean {
    throw new LibraryNotOpen();
  }

  defaultDeckFile(notebook: string): string {
    throw new LibraryNotOpen();
  }

  updateInkCard(deckFile: string, block: string): void {
    throw new LibraryNotOpen();
  }

  pageCardMarks(notebook: string, page: string): PageCardMark[] {
    throw new LibraryNotOpen();
  }

  cornellCards(notebook: string, page: string, cue: number, summary: number): CornellBlock[] {
    throw new LibraryNotOpen();
  }

  makeOcclusionCard(card: NewOcclusionCard, png: Uint8Array | null): MadeCard {
    throw new LibraryNotOpen();
  }

  setOcclusionMasks(deckFile: string, block: string, masks: OcclusionMask[], mode: string): void {
    throw new LibraryNotOpen();
  }

  pageTapeMasks(notebook: string, page: string, area: number[]): OcclusionMask[] {
    throw new LibraryNotOpen();
  }

  occlusionFromTape(notebook: string, page: string, deckFile: string, png: Uint8Array | null): MadeCard {
    throw new LibraryNotOpen();
  }

  quizFromDeck(deck: string, options: QuizOptions, nowMs: number): Quiz {
    throw new LibraryNotOpen();
  }

  quizFromFile(path: string, options: QuizOptions): Quiz {
    throw new LibraryNotOpen();
  }

  quizFinish(quiz: string, answers: QuizAnswer[], countsAsReview: boolean, nowMs: number): QuizResult {
    throw new LibraryNotOpen();
  }

  quizResults(quiz: string): QuizResult[] {
    throw new LibraryNotOpen();
  }

  quizHtml(quiz: Quiz, lang: string): string {
    throw new LibraryNotOpen();
  }

  timerSettings(): TimerSettings {
    throw new LibraryNotOpen();
  }

  timer(nowMs: number): TimerState {
    throw new LibraryNotOpen();
  }

  timerStart(phase: string, subject: string, nowMs: number): TimerState {
    throw new LibraryNotOpen();
  }

  timerPause(nowMs: number): TimerState {
    throw new LibraryNotOpen();
  }

  timerResume(nowMs: number): TimerState {
    throw new LibraryNotOpen();
  }

  timerStop(nowMs: number): StudySession | null {
    throw new LibraryNotOpen();
  }

  timerSkip(nowMs: number): TimerState {
    throw new LibraryNotOpen();
  }

  timerTick(nowMs: number): TimerTick {
    throw new LibraryNotOpen();
  }

  studySessions(): StudySession[] {
    throw new LibraryNotOpen();
  }

  timerStats(days: number, nowMs: number): TimerStats {
    throw new LibraryNotOpen();
  }

  focusBegin(dndBefore: number | null, nowMs: number): void {
    throw new LibraryNotOpen();
  }

  focusEnd(): FocusRecord | null {
    throw new LibraryNotOpen();
  }

  focusStatus(): FocusRecord | null {
    throw new LibraryNotOpen();
  }

  refreshFontManifest(baseUrl?: string | null): Promise<number> {
    return Promise.reject<number>(new LibraryNotOpen());
  }

  setFontManifest(json: ArrayBuffer, signature: string): number {
    throw new LibraryNotOpen();
  }

  fontCatalog(query: string, group: string): CatalogFont[] {
    throw new LibraryNotOpen();
  }

  downloadFont(id: string, baseUrl?: string | null): Promise<number> {
    return Promise.reject<number>(new LibraryNotOpen());
  }

  keptFonts(): KeptFont[] {
    throw new LibraryNotOpen();
  }

  removeUnusedFonts(): number {
    throw new LibraryNotOpen();
  }

  removeFont(id: string): void {
    throw new LibraryNotOpen();
  }

  fontsOverMobileData(): boolean {
    throw new LibraryNotOpen();
  }

  setFontsOverMobileData(on: boolean): void {
    throw new LibraryNotOpen();
  }
}
