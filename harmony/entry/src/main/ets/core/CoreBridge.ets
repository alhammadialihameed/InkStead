// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import BuildProfile from 'BuildProfile';
import { fileIo as fs } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import inkstead, {
  AppLock,
  CloudAuthRequest,
  CloudProvider,
  IndexStatus,
  InkLibrary,
  InkPoint,
  InviteJoin,
  InviteLink,
  ItemKind,
  BackupEntry,
  JoinPending,
  NextcloudCredentials,
  NextcloudLogin,
  LibraryFolder,
  MdSpan,
  NoteProperty,
  StrokeStyle,
  WetStroke
} from 'libinkstead_ohos.so';
import { AppSettings } from '../common/AppSettings';
import { DeviceSettings } from '../common/DeviceSettings';
import { installSampleNotebook } from './SampleNotebook';
import { StubInviteJoin } from './StubCollab';
import { indexDirName } from '../location/LocationModel';
import {
  StubJoinPending, StubLibrary, StubPairingWords, StubWetStroke, stubOutline, stubSelectionSearchUrl
} from './StubCore';
import { ClosedLibrary } from './ClosedLibrary';
import { LibraryPlace, libraryPlace, openInPlace, openOrClosed, placeToSave, SavedPlace } from './LibraryChoice';
import { OpenFailureStore } from './OpenFailureStore';
import { isPairingPayload, looksLikePairingWord, splitWords } from './SyncModel';
import { stubPasswordStrength } from './StubEncryption';
import { AppLockRules, PlainAppLockRules } from '../encryption/AppLockModel';
import { stubMarkdownHtml, stubMarkdownSpans, stubNoteProperties } from './StubMarkdown';
import { PerfTrace } from '../perf/PerfTrace';

/** The core version, and whether it came from the native library. */
export interface CoreVersion {
  value: string;
  isNative: boolean;
}

/** Shown when the native core is not available. */
export const STUB_VERSION: string = '0.0.0';

/** Templates the stub offers; the core reports its own list. */
const STUB_TEMPLATES: string[] = ['blank', 'lined', 'dotted', 'grid'];

/**
 * The one place the app talks to the Rust core (core/crates/inkstead-ohos, loaded from
 * entry/libs/<abi>/libinkstead_ohos.so). When the library is not packaged the import resolves
 * to undefined, and the bridge falls back to the in-memory stub in StubCore.ets instead of failing.
 */
export function isNativeCore(): boolean {
  return inkstead !== undefined && typeof inkstead.coreVersion === 'function';
}

/**
 * UI-27: the name to use for a font a note or text box names; the core turns an older built-in
 * name into today's (`mono` → `monospace`). Without the native core (or on an older one) the name
 * stays as it is.
 */
export function fontNameOf(name: string): string {
  if (isNativeCore() && typeof inkstead.fontName === 'function') {
    return inkstead.fontName(name);
  }
  return name;
}

export function coreVersion(): CoreVersion {
  try {
    if (isNativeCore()) {
      return { value: inkstead.coreVersion(), isNative: true };
    }
  } catch (e) {
    hilog.warn(0x0000, 'Inkstead', 'core: coreVersion failed: %{public}s', JSON.stringify(e));
  }
  return { value: STUB_VERSION, isNative: false };
}

/** True when the packaged library has the M1 notebook API, not only the M0 functions. */
export function hasNativeInk(): boolean {
  return isNativeCore() && typeof inkstead.openLibrary === 'function' &&
    typeof inkstead.strokeOutline === 'function';
}

/** True when the packaged library has the M2 library, Markdown and search API. */
export function hasNativeLibrary(): boolean {
  return hasNativeInk() && typeof inkstead.markdownSpans === 'function' &&
    typeof inkstead.markdownHtml === 'function';
}

/** Days an item stays in the trash (ORG-05). */
export const TRASH_RETENTION_DAYS: number = 30;

let library: InkLibrary | undefined = undefined;
let nativeLibrary: boolean = false;
let rootPath: string = '';
/** Libraries opened before and switched away from (M8), by folder. */
const openLibraries: Map<string, InkLibrary> = new Map();

/** True when the packaged library has the M2b sync API (open with keys, join, recover). */
export function hasNativeSync(): boolean {
  return hasNativeLibrary() && typeof inkstead.openLibraryWith === 'function' &&
    typeof inkstead.startJoin === 'function' && typeof inkstead.recoverLibrary === 'function';
}

/** True when the packaged library can open a library in a cloud folder (M8). */
export function hasNativeCloudFolder(): boolean {
  return hasNativeSync() && typeof inkstead.openLibraryInCloudFolder === 'function';
}

/** True when the packaged library can join a library through a cloud folder (M2b part 2). */
export function hasNativeCloudJoin(): boolean {
  return hasNativeSync() && typeof inkstead.cloudAuthStartForJoin === 'function' &&
    typeof inkstead.startJoinFromCloud === 'function';
}

/** Whether this library object has LAN sync (SYN-09); the stub has it. */
export function libraryHasLan(lib: InkLibrary): boolean {
  return librarySyncs(lib) && typeof lib.setLanAdapter === 'function' && typeof lib.lanPeers === 'function' &&
    typeof lib.lanServiceFound === 'function';
}

/** Whether this library object can sync through your own cloud (SYN-29); the stub can. */
export function libraryHasCloud(lib: InkLibrary): boolean {
  return librarySyncs(lib) && typeof lib.cloudAuthStart === 'function' &&
    typeof lib.cloudAuthFinish === 'function';
}

/** Whether this library object can back up to WebDAV or Nextcloud (M8); the stub can. */
export function libraryHasBackup(lib: InkLibrary): boolean {
  return typeof lib.backupSettings === 'function' && typeof lib.connectWebdav === 'function' &&
    typeof lib.backUpNow === 'function' && typeof lib.listBackups === 'function';
}

/** Whether this library object can encrypt single notes and folders (M8, SYN-23); the stub can. */
export function libraryHasEncryption(lib: InkLibrary): boolean {
  return typeof lib.encryptionStatus === 'function' && typeof lib.setUpEncryption === 'function' &&
    typeof lib.encryptItem === 'function' && typeof lib.lockEncryptionIfIdle === 'function';
}

/** How strong a new password for encrypted notes is, 0 to 4 (zxcvbn in the core). */
export function passwordStrength(password: string): number {
  if (isNativeCore() && typeof inkstead.passwordStrength === 'function') {
    try {
      return Number(inkstead.passwordStrength(password));
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'core: passwordStrength failed: %{public}s', JSON.stringify(e));
    }
  }
  return stubPasswordStrength(password);
}

/** The app lock rules (M9): the core's with a native core that has them, else the plain ones. */
export function appLockRules(): AppLockRules {
  if (isNativeCore() && typeof inkstead.appLockParse === 'function' && typeof inkstead.appLockLocksOnReturn === 'function') {
    return new NativeAppLockRules();
  }
  return new PlainAppLockRules();
}

class NativeAppLockRules implements AppLockRules {
  parse(json: string | null): AppLock {
    return inkstead.appLockParse(json);
  }

  json(lock: AppLock): string {
    return inkstead.appLockJson(lock);
  }

  locksOnReturn(lock: AppLock, leftAtMs: number | null, nowMs: number): boolean {
    return inkstead.appLockLocksOnReturn(lock, leftAtMs, nowMs);
  }

  capturesWhileLocked(lock: AppLock): boolean {
    return inkstead.appLockCapturesWhileLocked(lock);
  }

  hidesInAppSwitcher(lock: AppLock, lockedNotebookOpen: boolean): boolean {
    return inkstead.appLockHidesInAppSwitcher(lock, lockedNotebookOpen);
  }
}

/** Whether this library has locked notebooks (M9): a native core from M9 on, or the stub. */
export function libraryHasLocks(lib: InkLibrary): boolean {
  return typeof lib.notebookAccess === 'function' && typeof lib.lockNotebook === 'function';
}

/** Whether this library object has the sync methods (the stub always has them). */
export function librarySyncs(lib: InkLibrary): boolean {
  return typeof lib.syncStatus === 'function' && typeof lib.setObserver === 'function';
}

/** Where the app keeps the library, its index and the device keys. */
export class LibraryDirs {
  library: string;
  index: string;
  keys: string;
  /** M8: a folder the person picked, opened in cloud folder mode. */
  cloudFolder: boolean;

  constructor(library: string, index: string, keys: string, cloudFolder: boolean = false) {
    this.library = library;
    this.index = index;
    this.keys = keys;
    this.cloudFolder = cloudFolder;
  }
}

/** M8: the picked cloud folder was out of reach at start; the app shows that the library couldn't be opened (STUB-2). */
let folderUnreachable: boolean = false;
/** STUB-1: why the library couldn't be opened; '' while it could, or hasn't been tried. */
let openFailure: string = '';

/** True when the library couldn't be opened: the app shows that, and nothing is saved anywhere until it opens. */
export function libraryOpenFailed(): boolean {
  return openFailure.length > 0;
}

/** Why it couldn't be opened, for the log and the message's details. */
export function libraryOpenFailure(): string {
  return openFailure;
}

/** Try again: forgets the closed library and opens the app's library again. */
export function reopenAppLibrary(context: common.Context): InkLibrary {
  if (library instanceof ClosedLibrary) {
    library = undefined;
  }
  openFailure = '';
  // A cloud folder that was out of reach is tried again: the open itself finds out, and notes it again if it still is.
  folderUnreachable = false;
  return appLibrary(context);
}

/**
 * Whether the picked folder isn't the library that's open (Settings › Library location says so). Once a library is
 * open, this comes from that library, never from a flag set elsewhere (STUB-2).
 */
export function libraryFolderUnreachable(): boolean {
  if (library !== undefined && DeviceSettings.libraryInCloudFolder()) {
    return library instanceof ClosedLibrary || rootPath !== DeviceSettings.libraryPath();
  }
  return folderUnreachable;
}

/** Set before the first open when the folder's permission could not be activated. */
export function setLibraryFolderUnreachable(unreachable: boolean): void {
  folderUnreachable = unreachable;
}

/** The library on this tablet: filesDir/library with its index in filesDir/index. */
export function deviceLibraryDirs(context: common.Context): LibraryDirs {
  return new LibraryDirs(`${context.filesDir}/library`, `${context.filesDir}/index`, `${context.filesDir}/keys`);
}

/**
 * The folders for the app's library: filesDir/library by default, the folder a joined or
 * recovered library went to (DeviceSettings.libraryPath), or a folder the person picked in
 * Settings › Library location (M8, a cloud folder). Each library gets its own index folder.
 * Device keys live in filesDir/keys, which is app-private and outside every library.
 */
export function libraryDirs(context: common.Context): LibraryDirs {
  const chosen = DeviceSettings.libraryPath();
  if (chosen.length === 0) {
    return deviceLibraryDirs(context);
  }
  const keys = `${context.filesDir}/keys`;
  // STUB-2: a cloud folder out of reach is still the library's place; it doesn't open, and the app says so.
  if (libraryPlace(chosen, DeviceSettings.libraryInCloudFolder()) === LibraryPlace.CloudFolder) {
    return new LibraryDirs(chosen, `${context.filesDir}/${indexDirName(chosen)}`, keys, true);
  }
  const leaf = chosen.substring(chosen.lastIndexOf('/') + 1);
  return new LibraryDirs(chosen, `${context.filesDir}/index-${leaf}`, keys);
}

/** A new, empty folder for a library that comes in from another device. */
export function newLibraryDir(context: common.Context): string {
  return `${context.filesDir}/libraries/${Date.now().toString(36)}`;
}

function ensureDir(path: string): void {
  if (!fs.accessSync(path)) {
    fs.mkdirSync(path, true);
  }
}

/** Whether this device's keystore is registered with the core (once per process). */
let keystoreRegistered: boolean = false;

/**
 * The device keys folder, made when missing, with this device's keystore registered first (ADR 0002): the core
 * keeps the sync keys and the cloud accounts sealed by a HUKS key, never in plain files, and moves the ones an
 * earlier version wrote. Every library open, join and restore passes through here before the core sees the folder.
 */
function keysReady(keys: string): void {
  ensureDir(keys);
  if (!keystoreRegistered && isNativeCore() && typeof inkstead.useDeviceKeystore === 'function') {
    try {
      keystoreRegistered = inkstead.useDeviceKeystore(keys);
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'core: useDeviceKeystore failed: %{public}s', JSON.stringify(e));
    }
  }
}

/** The device id for the core, created once per install. '' when the core cannot make one. */
function deviceIdForOpen(): string {
  const known = DeviceSettings.deviceId();
  if (known.length > 0) {
    return known;
  }
  try {
    if (typeof inkstead.newDeviceId === 'function') {
      const id = inkstead.newDeviceId();
      DeviceSettings.setDeviceId(id);
      return id;
    }
  } catch (e) {
    hilog.warn(0x0000, 'Inkstead', 'core: newDeviceId failed: %{public}s', JSON.stringify(e));
  }
  return '';
}

/** Attaches the search index and purges old trash; failures are logged, never thrown. */
function prepare(lib: InkLibrary, indexDir: string): void {
  try {
    ensureDir(indexDir);
    lib.attachIndex(indexDir);
  } catch (e) {
    hilog.error(0x0000, 'Inkstead', 'core: attachIndex failed: %{public}s', JSON.stringify(e));
  }
  try {
    lib.purgeTrash(TRASH_RETENTION_DAYS);
  } catch (e) {
    hilog.warn(0x0000, 'Inkstead', 'core: purgeTrash failed: %{public}s', JSON.stringify(e));
  }
}

/** The library the app has open, or undefined before the app opened one (ORG-20 actions). */
export function openedLibrary(): InkLibrary | undefined {
  // A library that couldn't be opened isn't one (STUB-1).
  return isLibraryOpen() ? library : undefined;
}

/**
 * The library for this app, opened once. The native core keeps it in `dirs.library` (created
 * when missing), its search index in `dirs.index` (app-private, never inside the library) and,
 * with the M2b API, the device keys in `dirs.keys`. If the native library fails to open, the app
 * gets a ClosedLibrary (STUB-1): every call on it throws, so nothing is kept in memory as if it
 * were saved, and the app says that the library couldn't be opened. Only a build without the
 * native core gets the stub, which keeps everything in memory and starts with a few sample notes.
 */
export function openInkLibrary(dirs: LibraryDirs): InkLibrary {
  if (library !== undefined) {
    return library;
  }
  const choice = openOrClosed(hasNativeLibrary(), () => openNative(dirs), (): InkLibrary => {
    const stub = StubLibrary.withSamples();
    stub.inCloudFolder = dirs.cloudFolder;
    return stub;
  });
  library = choice.lib;
  openFailure = choice.failure;
  if (choice.failure.length > 0) {
    // Never the sample, and never another library: nothing is saved anywhere until it opens.
    hilog.error(0x0000, 'Inkstead', 'core: the library could not be opened: %{public}s', choice.failure);
    nativeLibrary = false;
    rootPath = '';
  }
  return library;
}

/** Debug builds only: the next open fails, for the device test of a library that can't be opened. */
let failNextOpen: boolean = false;

export function failLibraryOpenForTest(): void {
  if (BuildProfile.DEBUG) {
    failNextOpen = true;
  }
}

/**
 * Opens the native library in `dirs`; throws when it can't. A cloud folder that's out of reach or can't be opened throws
 * too, so the app shows the closed screen: the library on this tablet never stands in by itself (STUB-2).
 */
function openNative(dirs: LibraryDirs): InkLibrary {
  if (BuildProfile.DEBUG && failNextOpen) {
    failNextOpen = false;
    throw new Error('the library could not be opened (debug test)');
  }
  return openInPlace(dirs.cloudFolder, folderUnreachable, () => openNativeIn(dirs), () => {
    // Settings › Library location offers to pick the folder again.
    folderUnreachable = true;
  });
}

/** Opens the native library in `dirs`; throws when it can't. */
function openNativeIn(dirs: LibraryDirs): InkLibrary {
  try {
    let lib: InkLibrary;
    const deviceId = hasNativeSync() ? deviceIdForOpen() : '';
    if (dirs.cloudFolder && hasNativeCloudFolder()) {
      keysReady(dirs.keys);
      lib = inkstead.openLibraryInCloudFolder(dirs.library, dirs.keys, deviceId.length > 0 ? deviceId : null);
    } else if (deviceId.length > 0) {
      keysReady(dirs.keys);
      lib = inkstead.openLibraryWith(dirs.library, dirs.keys, deviceId);
    } else {
      lib = inkstead.openLibrary(dirs.library);
    }
    library = lib;
    nativeLibrary = true;
    rootPath = dirs.library;
    // Performance runs: the same 50 pages of handwriting on every device.
    if (PerfTrace.seedRequested) {
      PerfTrace.begin('seed performance notebook');
      lib.seedPerfNotebook(50);
      PerfTrace.end('seed performance notebook');
    }
    prepare(lib, dirs.index);
    return lib;
  } catch (e) {
    hilog.error(0x0000, 'Inkstead', 'core: openLibrary failed: %{public}s', JSON.stringify(e));
    throw e as Error;
  }
}


/** The library in the app's files folder (see libraryDirs). */
export function appLibrary(context: common.Context): InkLibrary {
  const dirs = libraryDirs(context);
  // UI-15: a new library on this tablet starts with the sample notebook; a picked folder or a
  // joined library never gets it.
  if (library === undefined && hasNativeLibrary() && DeviceSettings.libraryPath().length === 0) {
    const sample = installSampleNotebook(context, dirs.library, AppSettings.languageTag());
    if (sample.length > 0) {
      DeviceSettings.setSampleFolder(sample);
    }
  }
  const lib = openInkLibrary(dirs);
  // Other processes (backup work) see it too, and wait (STUB-1).
  OpenFailureStore.set(context, libraryOpenFailed());
  return lib;
}

/** True once the app's library has been opened. A library that couldn't be opened doesn't count (STUB-1). */
export function isLibraryOpen(): boolean {
  return library !== undefined && !(library instanceof ClosedLibrary);
}

/**
 * Makes a library that came from a join or recoverLibrary the app's library. The old
 * library's folder stays on disk untouched.
 */
function adopt(context: common.Context, lib: InkLibrary, path: string, native: boolean,
  folderUri: string = '', cloudFolder: boolean = false, keepChoice: boolean = false): InkLibrary {
  const old = library;
  if (old !== undefined && librarySyncs(old)) {
    try {
      old.setObserver(null);
      if (libraryHasLan(old)) {
        old.setLanAdapter(null);
      }
      old.pause();
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'core: closing the old library failed: %{public}s', JSON.stringify(e));
    }
  }
  if (old !== undefined && old !== lib && nativeLibrary && rootPath.length > 0) {
    // Kept open, so switching back to it (M8, shared libraries) does not open the folder twice.
    openLibraries.set(rootPath, old);
  }
  library = lib;
  nativeLibrary = native;
  rootPath = native ? path : '';
  folderUnreachable = false;
  openFailure = '';
  // Other processes (backup work) can go on again too.
  OpenFailureStore.set(context, false);
  const place: SavedPlace | undefined = native ?
    placeToSave(keepChoice, path, defaultLibraryDir(context), isSharedLibraryPath(context, path), folderUri,
      cloudFolder) : undefined;
  if (native && place === undefined) {
    // For now only (STUB-2): the picked folder stays the library's place, with its own index.
    prepare(lib, deviceLibraryDirs(context).index);
  } else if (native && place !== undefined) {
    DeviceSettings.setLibraryPath(place.libraryPath);
    if (place.ownLibrary) {
      // The person's own library, on this tablet or in a cloud folder (M8). A shared library
      // never opens in cloud folder mode and leaves the cloud folder setting alone.
      DeviceSettings.setHomeLibraryPath(path);
      DeviceSettings.setLibraryFolder(place.folderUri, place.cloudFolder);
    }
    // The next start opens this library with openLibraryWith, under the id the core gave it.
    try {
      DeviceSettings.setDeviceId(lib.deviceId());
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'core: deviceId failed: %{public}s', JSON.stringify(e));
    }
    prepare(lib, libraryDirs(context).index);
  }
  return lib;
}

/**
 * STUB-2, the closed screen's "Use the library on this tablet": opens the library on this tablet for now. The picked
 * cloud folder stays the library's place: its choice, its permission and its working copy aren't touched, the next
 * start tries the folder again, and Settings › Library location shows that the folder's library isn't open.
 */
export function openTabletLibraryForNow(context: common.Context): InkLibrary {
  if (!hasNativeSync()) {
    throw new Error('This build of the core cannot open another library.');
  }
  const device = deviceLibraryDirs(context);
  ensureDir(device.library);
  keysReady(device.keys);
  const lib: InkLibrary = inkstead.openLibraryWith(device.library, device.keys, deviceIdForOpen());
  return adopt(context, lib, device.library, true, '', false, true);
}

/**
 * M8, Settings › Library location: makes the library in `path` the app's library. A folder the
 * person picked (`cloudFolder`) opens in cloud folder mode, and `folderUri` is kept so the
 * permission can be activated at the next start; path '' goes back to the library on this
 * tablet. Nothing is copied or deleted; the library that was open stays in its folder. The stub
 * brings a fresh sample library that knows whether it stands in for a folder.
 */
export function switchInkLibrary(context: common.Context, path: string, folderUri: string,
  cloudFolder: boolean): InkLibrary {
  const inFolder = cloudFolder && path.length > 0;
  if (hasNativeSync()) {
    if (inFolder && !hasNativeCloudFolder()) {
      throw new Error('This build of the core cannot open a library in a folder.');
    }
    const device = deviceLibraryDirs(context);
    const dir = path.length > 0 ? path : device.library;
    ensureDir(dir);
    keysReady(device.keys);
    const deviceId = deviceIdForOpen();
    const lib: InkLibrary = inFolder ?
      inkstead.openLibraryInCloudFolder(dir, device.keys, deviceId.length > 0 ? deviceId : null) :
      inkstead.openLibraryWith(dir, device.keys, deviceId);
    const adopted = adopt(context, lib, path, true, folderUri, inFolder);
    rootPath = dir;
    return adopted;
  }
  if (hasNativeLibrary()) {
    throw new Error('This build of the core cannot open a library in a folder.');
  }
  const stub = StubLibrary.withSamples();
  stub.inCloudFolder = inFolder;
  return adopt(context, stub, '', false);
}

/**
 * A join that waits for the person on the other device (SYN-06 step 7): show confirmCode(), then
 * finish() makes the joined library the app's library once the other device added this one.
 */
export class PendingJoin {
  private pending: JoinPending;
  private dir: string;
  private native: boolean;

  constructor(pending: JoinPending, dir: string, native: boolean) {
    this.pending = pending;
    this.dir = dir;
    this.native = native;
  }

  /** Six digits, the same as on the other device. */
  confirmCode(): string {
    return this.pending.confirmCode();
  }

  async finish(context: common.Context): Promise<InkLibrary> {
    const lib: InkLibrary = await this.pending.finish();
    return adopt(context, lib, this.dir, this.native);
  }

  /** finish() then rejects. */
  cancel(): void {
    this.pending.cancel();
  }
}

/**
 * Starts joining a library from another device with a QR payload or a typed code (SYN-06).
 * Resolves once this device's keys are sent; the other device then has to add it. The stub
 * waits a moment and then brings a sample library with sync on.
 */
/** Whether `word` is one of the six pairing words (SYN-06 step 10); the stub takes 3 to 5 letters. */
export function isPairingWord(word: string): boolean {
  if (hasNativeSync() && typeof inkstead.isPairingWord === 'function') {
    return inkstead.isPairingWord(word.trim());
  }
  return looksLikePairingWord(word);
}

/** The core's sentence for words that do not match. */
export const WRONG_WORDS = 'These words do not match. Check them on your other device and try again.';

export async function startInkJoin(context: common.Context, offer: string, serverUrl: string,
  deviceName: string, platform: string): Promise<PendingJoin> {
  if (hasNativeSync()) {
    const dir = newLibraryDir(context);
    ensureDir(dir);
    const keys = libraryDirs(context).keys;
    keysReady(keys);
    const server: string | null = serverUrl.trim().length > 0 ? serverUrl.trim() : null;
    const pending: JoinPending = await inkstead.startJoin(offer.trim(), server, dir, keys, deviceName, platform);
    return new PendingJoin(pending, dir, true);
  }
  const typed = splitWords(offer);
  // The stub's latest offer; its join refuses other words, as the core does.
  const shown = StubPairingWords.latest;
  if (!isPairingPayload(offer) && typed.length === 6 && shown.length > 0 && typed.join(' ') !== shown.join(' ')) {
    throw new Error(WRONG_WORDS);
  }
  const server = serverUrl.trim().length > 0 ? serverUrl.trim() : 'https://sync.example.com';
  return new PendingJoin(new StubJoinPending(server, deviceName, platform), '', false);
}

/** The OAuth state the stub's join sign-in expects back. */
let stubJoinState: string = '';

/**
 * Second device, joining through your own cloud (SYN-29): the sign-in URL. With a core that
 * cannot do this the device can still join with a code; callers check hasNativeCloudJoin or
 * use the stub.
 */
export function cloudAuthForJoin(provider: CloudProvider, clientId: string, redirectUri: string): CloudAuthRequest {
  if (hasNativeCloudJoin()) {
    return inkstead.cloudAuthStartForJoin(provider, clientId, redirectUri);
  }
  if (hasNativeSync()) {
    throw new Error('This build of the core cannot join through a cloud folder.');
  }
  stubJoinState = `${Date.now().toString(36)}`;
  return {
    url: `https://auth.example.com/authorize?state=${stubJoinState}&redirect_uri=${encodeURIComponent(redirectUri)}`,
    state: stubJoinState
  };
}

/**
 * Starts joining the library in the cloud folder after the sign-in (a join request file). Then
 * the same steps as startInkJoin: show confirmCode() while the other device's person compares it,
 * and finish() once they added this device. The stub waits a moment and brings a sample library.
 */
export async function startInkJoinFromCloud(context: common.Context, provider: CloudProvider, clientId: string,
  redirectUrl: string, deviceName: string, platform: string): Promise<PendingJoin> {
  if (hasNativeCloudJoin()) {
    const dir = newLibraryDir(context);
    ensureDir(dir);
    const keys = libraryDirs(context).keys;
    keysReady(keys);
    const pending: JoinPending = await inkstead.startJoinFromCloud(provider, clientId, redirectUrl, dir, keys,
      deviceName, platform);
    return new PendingJoin(pending, dir, true);
  }
  if (stubJoinState.length === 0 || redirectUrl.indexOf(`state=${stubJoinState}`) < 0) {
    throw new Error('sign-in does not match');
  }
  stubJoinState = '';
  return new PendingJoin(new StubJoinPending('', deviceName, platform), '', false);
}

/** True when the packaged core can join through folder sync over WebDAV (SYN-19). */
export function hasNativeWebdavJoin(): boolean {
  return hasNativeSync() && typeof inkstead.startJoinFromWebdav === 'function';
}

/** Whether this library object syncs folders over WebDAV (SYN-19); the stub does. */
export function libraryHasWebdavSync(lib: InkLibrary): boolean {
  return librarySyncs(lib) && typeof lib.enableWebdavSync === 'function' &&
    typeof lib.webdavSyncAccount === 'function';
}

/** Whether this library object backs up to a folder (SYN-19); the stub does. */
export function libraryHasBackupFolder(lib: InkLibrary): boolean {
  return libraryHasBackup(lib) && typeof lib.setBackupFolder === 'function';
}

/**
 * On a new device: starts joining the library that syncs through this WebDAV folder; then the same
 * PendingJoin flow as a cloud join. The stub takes any password but "wrong".
 */
export async function startInkJoinFromWebdav(context: common.Context, url: string, user: string,
  password: string, deviceName: string, platform: string): Promise<PendingJoin> {
  if (hasNativeWebdavJoin()) {
    const dir = newLibraryDir(context);
    ensureDir(dir);
    const keys = libraryDirs(context).keys;
    keysReady(keys);
    const pending: JoinPending = await inkstead.startJoinFromWebdav(url.trim(), user.trim(), password, dir, keys,
      deviceName, platform);
    return new PendingJoin(pending, dir, true);
  }
  if (isNativeLibrary()) {
    throw new Error('This build of the core cannot sync through WebDAV.');
  }
  if (password.length === 0 || password === 'wrong') {
    throw new Error('sync: The server refused the user name or app password.');
  }
  return new PendingJoin(new StubJoinPending('', deviceName, platform), '', false);
}

/** The stub's polls since its last login start. */
let stubPolls: number = 0;

/**
 * Nextcloud Login Flow v2, first step. The stub answers with a pretend login page whose poll
 * succeeds on the second try (see nextcloudPoll), for a server address with a dot in it.
 */
export async function nextcloudLoginStart(server: string): Promise<NextcloudLogin> {
  if (hasNativeLibrary() && typeof inkstead.nextcloudLoginStart === 'function') {
    return await inkstead.nextcloudLoginStart(server.trim());
  }
  if (isNativeLibrary()) {
    throw new Error('This build of the core cannot sign in to Nextcloud.');
  }
  const host = server.trim().replace(/^[a-z]+:\/\//i, '').replace(/\/.*$/, '');
  if (host.indexOf('.') < 0) {
    throw new Error('sync: The server could not be reached (no such host).');
  }
  stubPolls = 0;
  const login: NextcloudLogin = {
    loginUrl: `https://${host}/index.php/login/v2/flow/stub`,
    pollEndpoint: `https://${host}/index.php/login/v2/poll`,
    pollToken: 'stub-token'
  };
  return login;
}


/** Null while the person is still signing in in the browser. */
export async function nextcloudPoll(login: NextcloudLogin): Promise<NextcloudCredentials | null> {
  if (hasNativeLibrary() && typeof inkstead.nextcloudLoginPoll === 'function') {
    return await inkstead.nextcloudLoginPoll(login.pollEndpoint, login.pollToken);
  }
  stubPolls++;
  if (stubPolls < 2) {
    return null;
  }
  const server = login.pollEndpoint.replace(/index\.php\/login\/v2\/poll$/, '');
  const creds: NextcloudCredentials = {
    server: server,
    loginName: 'ali',
    appPassword: 'stub-app-password',
    webdavUrl: `${server}remote.php/dav/files/ali/`
  };
  return creds;
}

/** The backups in a folder, newest first; the stub has the library's own. */
export async function listInkFolderBackups(lib: InkLibrary, folder: string): Promise<BackupEntry[]> {
  if (hasNativeLibrary() && typeof inkstead.listFolderBackups === 'function') {
    return await inkstead.listFolderBackups(folder);
  }
  return await lib.listBackups('');
}

/** Restores a backup from a folder as a new library and makes it the app's library (SYN-22). */
export async function restoreInkFolderBackup(context: common.Context, folder: string, name: string,
  backupPassword: string | null): Promise<InkLibrary> {
  if (hasNativeSync() && typeof inkstead.restoreFolderBackup === 'function') {
    const dir = newLibraryDir(context);
    ensureDir(dir);
    await inkstead.restoreFolderBackup(folder, name, backupPassword ?? '', dir);
    const keys = libraryDirs(context).keys;
    keysReady(keys);
    const lib: InkLibrary = inkstead.openLibraryWith(dir, keys, deviceIdForOpen());
    return adopt(context, lib, dir, true);
  }
  if (hasNativeLibrary()) {
    throw new Error('This build of the core cannot restore backups from a folder.');
  }
  if (name.endsWith('.zip.age')) {
    await stubCheckBackupPassword(backupPassword);
  }
  return adopt(context, StubLibrary.withSamples(), '', false);
}

/** Checks an encrypted folder backup's password or recovery code before the library is switched. */
export async function checkInkFolderBackupPassword(folder: string, name: string,
  backupPassword: string): Promise<void> {
  if (hasNativeLibrary() && typeof inkstead.checkFolderBackupPassword === 'function') {
    await inkstead.checkFolderBackupPassword(folder, name, backupPassword);
    return;
  }
  if (isNativeLibrary()) {
    throw new Error('This build of the core cannot restore encrypted backups from a folder.');
  }
  if (name.endsWith('.zip.age')) {
    await stubCheckBackupPassword(backupPassword);
  }
}

/**
 * For the WorkScheduler extension, which runs in its own process (SYN-19): the core makes the
 * library's backup when one is due without opening the library, so its sync stays with the app.
 * `passwordFor` gives the app password for a library id ('' for a folder). Resolves to the
 * backup's name, or '' when none was due or this build cannot.
 */
export async function backUpClosedInkLibrary(context: common.Context,
  passwordFor: (libraryId: string) => string): Promise<string> {
  if (!hasNativeLibrary() || typeof inkstead.backUpClosedLibrary !== 'function') {
    return '';
  }
  const dirs = libraryDirs(context);
  let id = '';
  try {
    const info = JSON.parse(fs.readTextSync(`${dirs.library}/.inkstead/library.json`)) as Record<string, Object>;
    id = typeof info['id'] === 'string' ? info['id'] as string : '';
  } catch (e) {
    return '';
  }
  if (id.length === 0) {
    return '';
  }
  const made = await inkstead.backUpClosedLibrary(dirs.library, dirs.keys, passwordFor(id));
  return made === null ? '' : made.name;
}

/** Restores a library from the recovery code (SYN-08). */
export async function recoverInkLibrary(context: common.Context, recoveryCode: string, serverUrl: string,
  deviceName: string, platform: string): Promise<InkLibrary> {
  if (hasNativeSync()) {
    const dir = newLibraryDir(context);
    ensureDir(dir);
    const keys = libraryDirs(context).keys;
    keysReady(keys);
    const lib: InkLibrary = await inkstead.recoverLibrary(recoveryCode.trim(), serverUrl.trim(), dir, keys,
      deviceName, platform);
    return adopt(context, lib, dir, true);
  }
  const stub = StubLibrary.withSamples();
  stub.enableSync(serverUrl.trim(), deviceName, platform);
  return adopt(context, stub, '', false);
}

/**
 * Restores a WebDAV or Nextcloud backup into a new folder and makes it the app's library, like
 * a join: the library that was open stays in its folder (SYN-22). The restored library has a
 * new id and sync off. An encrypted backup needs `backupPassword`. The stub brings a sample
 * library instead.
 */
export async function restoreInkBackup(context: common.Context, url: string, user: string, password: string,
  name: string, backupPassword: string | null): Promise<InkLibrary> {
  if (hasNativeSync() && typeof inkstead.restoreWebdavBackup === 'function') {
    const dir = newLibraryDir(context);
    ensureDir(dir);
    if (backupPassword !== null && typeof inkstead.restoreWebdavBackupWithPassword === 'function') {
      await inkstead.restoreWebdavBackupWithPassword(url, user, password, name, backupPassword, dir);
    } else {
      await inkstead.restoreWebdavBackup(url, user, password, name, dir);
    }
    const keys = libraryDirs(context).keys;
    keysReady(keys);
    const lib: InkLibrary = inkstead.openLibraryWith(dir, keys, deviceIdForOpen());
    return adopt(context, lib, dir, true);
  }
  if (hasNativeLibrary()) {
    throw new Error('This build of the core cannot restore backups.');
  }
  if (name.endsWith('.zip.age')) {
    await stubCheckBackupPassword(backupPassword);
  }
  return adopt(context, StubLibrary.withSamples(), '', false);
}

/**
 * Checks an encrypted backup's password or recovery code without downloading it. The stub
 * refuses an empty password and "wrong", as the core's `wrong password`.
 */
export async function checkInkBackupPassword(url: string, user: string, password: string, name: string,
  backupPassword: string): Promise<void> {
  if (hasNativeSync() && typeof inkstead.checkWebdavBackupPassword === 'function') {
    await inkstead.checkWebdavBackupPassword(url, user, password, name, backupPassword);
    return;
  }
  if (isNativeLibrary()) {
    throw new Error('This build of the core cannot restore encrypted backups.');
  }
  if (name.endsWith('.zip.age')) {
    await stubCheckBackupPassword(backupPassword);
  }
}

function stubCheckBackupPassword(backupPassword: string | null): Promise<void> {
  if (backupPassword === null || backupPassword.length === 0 || backupPassword === 'wrong') {
    return Promise.reject(new Error('wrong password'));
  }
  return Promise.resolve();
}

// M8: real-time collaboration (docs/collaboration.md). Libraries other people share with this
// device live in filesDir/shared-libraries/<folder>; the person's own library stays where it was.

/** True when the packaged library has the M8 collaboration API (invites, members, presence). */
export function hasNativeCollab(): boolean {
  return hasNativeSync() && typeof inkstead.startInviteJoin === 'function' &&
    typeof inkstead.librariesIn === 'function' && typeof inkstead.parseInviteLink === 'function';
}

/** Whether this library object can be shared and show who else is here; the stub can. */
export function libraryHasCollab(lib: InkLibrary): boolean {
  return librarySyncs(lib) && typeof lib.members === 'function' && typeof lib.createInvite === 'function' &&
    typeof lib.peers === 'function' && typeof lib.presenceView === 'function' && typeof lib.shareItem === 'function';
}

/** The folder of the libraries shared with this device. */
export function sharedLibrariesDir(context: common.Context): string {
  return `${context.filesDir}/shared-libraries`;
}

export function isSharedLibraryPath(context: common.Context, path: string): boolean {
  return path.startsWith(`${sharedLibrariesDir(context)}/`);
}

/** filesDir/library, where the app's first library lives. */
export function defaultLibraryDir(context: common.Context): string {
  return `${context.filesDir}/library`;
}

/** The folder of "My library": the person's own library, whichever library is open now. */
export function homeLibraryPath(context: common.Context): string {
  const home = DeviceSettings.homeLibraryPath();
  if (home.length > 0) {
    return home;
  }
  const current = DeviceSettings.libraryPath();
  if (current.length > 0 && !isSharedLibraryPath(context, current)) {
    return current;
  }
  return defaultLibraryDir(context);
}

/** A new, empty folder for a library that comes from an invite link or from sharing an item. */
export function newSharedLibraryDir(context: common.Context): string {
  const dir = `${sharedLibrariesDir(context)}/${Date.now().toString(36)}`;
  ensureDir(dir);
  return dir;
}

/** The libraries shared with this device, by name. The stub has none. */
export function sharedLibraries(context: common.Context): LibraryFolder[] {
  if (!hasNativeCollab()) {
    return [];
  }
  const dir = sharedLibrariesDir(context);
  try {
    if (!fs.accessSync(dir)) {
      return [];
    }
    return inkstead.librariesIn(dir);
  } catch (e) {
    hilog.warn(0x0000, 'Inkstead', 'core: librariesIn failed: %{public}s', JSON.stringify(e));
    return [];
  }
}

/** What an invite link names, or null for anything else. */
export function parseInvite(link: string): InviteLink | null {
  const value = link.trim();
  if (hasNativeCollab()) {
    try {
      return inkstead.parseInviteLink(value);
    } catch (e) {
      return null;
    }
  }
  if (!value.startsWith('inkstead://join?')) {
    return null;
  }
  const m = /[?&]n=([^&]*)/.exec(value);
  let name = 'Library';
  try {
    name = m !== null ? decodeURIComponent(m[1].replace(/\+/g, ' ')) : name;
  } catch (e) {
    // A broken name: keep the default.
  }
  return { serverUrl: '', libraryName: name, overLan: /[?&]s=lan(&|$)/.test(value) };
}

/**
 * Makes the library in `path` the app's library, without moving any folder; the one open now
 * stays in its folder. The next start opens `path` again. The stub has only its one library.
 */
export function switchLibrary(context: common.Context, path: string): InkLibrary {
  if (!nativeLibrary || !hasNativeSync()) {
    throw new Error('This build of the core has only one library.');
  }
  const current = library;
  if (current !== undefined && path === rootPath) {
    return current;
  }
  if (!isSharedLibraryPath(context, rootPath) && rootPath.length > 0) {
    DeviceSettings.setHomeLibraryPath(rootPath);
  }
  // "My library" in a cloud folder opens in cloud folder mode again.
  if (!isSharedLibraryPath(context, path) && DeviceSettings.homeInCloudFolder()) {
    const cached = openLibraries.get(path);
    if (cached !== undefined) {
      openLibraries.delete(path);
      return adopt(context, cached, path, true, DeviceSettings.libraryUri(), true);
    }
    return switchInkLibrary(context, path, DeviceSettings.libraryUri(), true);
  }
  let lib = openLibraries.get(path);
  if (lib !== undefined) {
    openLibraries.delete(path);
    try {
      if (librarySyncs(lib)) {
        lib.resume();
      }
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'core: resume failed: %{public}s', JSON.stringify(e));
    }
  } else {
    ensureDir(path);
    const keys = libraryDirs(context).keys;
    keysReady(keys);
    // null keeps the device id the library already has.
    lib = inkstead.openLibraryWith(path, keys, null);
  }
  return adopt(context, lib, path, true);
}

/**
 * Joining someone else's library with an invite link: show confirmCode() while the other person
 * compares it, call wait() until it resolves with the library (which is then the app's library),
 * or cancel().
 */
export class CollabJoin {
  private join: InviteJoin;
  private dir: string;
  private native: boolean;

  constructor(join: InviteJoin, dir: string, native: boolean) {
    this.join = join;
    this.dir = dir;
    this.native = native;
  }

  confirmCode(): string {
    return this.join.confirmCode();
  }

  libraryName(): string {
    return this.join.libraryName();
  }

  /** The library once the other person let this one in, or null after timeoutMs. */
  async wait(context: common.Context, timeoutMs: number): Promise<InkLibrary | null> {
    const lib: InkLibrary | null = await this.join.wait(timeoutMs);
    if (lib === null || lib === undefined) {
      return null;
    }
    return adopt(context, lib, this.dir, this.native);
  }

  cancel(): void {
    this.join.cancel();
  }
}

/** Opens an invite link into a new folder under shared-libraries and asks to join. */
export async function startCollabJoin(context: common.Context, link: string, personName: string,
  deviceName: string, platform: string): Promise<CollabJoin> {
  if (hasNativeCollab()) {
    const dir = newSharedLibraryDir(context);
    const keys = libraryDirs(context).keys;
    keysReady(keys);
    const join: InviteJoin = await inkstead.startInviteJoin(link.trim(), dir, keys, personName, deviceName,
      platform);
    return new CollabJoin(join, dir, true);
  }
  if (isNativeLibrary()) {
    throw new Error('This build of the core cannot join shared libraries.');
  }
  const invite = parseInvite(link);
  if (invite === null) {
    throw new Error('This is not an invite link.');
  }
  return new CollabJoin(new StubInviteJoin(invite.libraryName, () => {
    const stub = StubLibrary.withSamples();
    stub.enableSync('https://sync.example.com', deviceName, platform);
    stub.setDisplayName(personName);
    return stub;
  }), '', false);
}

/**
 * Makes a new library of a folder or note of the open library, shared from here (the item goes
 * to the trash), and makes it the app's library.
 */
export async function shareItemAsLibrary(context: common.Context, lib: InkLibrary, path: string,
  personName: string): Promise<InkLibrary> {
  const native = nativeLibrary;
  const dir = native ? newSharedLibraryDir(context) : '';
  const shared: InkLibrary = await lib.shareItem(path, dir, personName);
  return adopt(context, shared, dir, native);
}

/** Whether the library is the native one (files on disk) or the in-memory stub. */
export function isNativeLibrary(): boolean {
  return nativeLibrary;
}

/** Folder of the open library on disk, '' for the stub. */
export function libraryRootPath(): string {
  return rootPath;
}

/** Brings the index up to date (on open and on return to the app). Never throws. */
export function refreshIndex(lib: InkLibrary): IndexStatus {
  try {
    return lib.reindex();
  } catch (e) {
    hilog.warn(0x0000, 'Inkstead', 'core: reindex failed: %{public}s', JSON.stringify(e));
    return { indexed: 0, total: 0, ready: false };
  }
}

/** Repairs recordings a crash left behind, at launch (AUD-01). Returns how many. */
export function repairRecordings(lib: InkLibrary): number {
  if (typeof lib.repairRecordings === 'function') {
    try {
      return lib.repairRecordings().length;
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'core: repairRecordings failed: %{public}s', JSON.stringify(e));
    }
  }
  return 0;
}

/** 'InlineCode', 'inline_code' and 'inlinecode' all become 'inlinecode'. */
export function normalizeKind(kind: string): string {
  return kind.replace(/[_\-\s]/g, '').toLowerCase();
}

/** Item kind as the app compares it, whatever case the native enum uses. */
export function itemKindOf(kind: string): ItemKind {
  const k = normalizeKind(kind);
  if (k === 'folder' || k === 'notebook' || k === 'note') {
    return k as ItemKind;
  }
  return 'file';
}

/** UI-28: the core's search address for `text` in `template` (`%s`): one line, at most 300 characters, encoded. */
export function selectionSearchUrl(template: string, text: string): string {
  if (isNativeCore() && typeof inkstead.selectionSearchUrl === 'function') {
    try {
      return inkstead.selectionSearchUrl(template, text);
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'core: selectionSearchUrl failed: %{public}s', JSON.stringify(e));
    }
  }
  return stubSelectionSearchUrl(template, text);
}

/** Spans for source and live styling, kinds normalized (see normalizeKind). */
export function markdownSpans(text: string): MdSpan[] {
  if (nativeLibrary) {
    try {
      return inkstead.markdownSpans(text).map((s: MdSpan): MdSpan => {
        return { start: s.start, end: s.end, kind: normalizeKind(s.kind), level: s.level };
      });
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'core: markdownSpans failed: %{public}s', JSON.stringify(e));
    }
  }
  return stubMarkdownSpans(text);
}

/** The reading view body for a note. */
export function markdownHtml(text: string, notePath: string): string {
  if (nativeLibrary) {
    try {
      return inkstead.markdownHtml(text, notePath);
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'core: markdownHtml failed: %{public}s', JSON.stringify(e));
    }
  }
  return stubMarkdownHtml(text);
}

export function noteProperties(text: string): NoteProperty[] {
  if (nativeLibrary) {
    try {
      return inkstead.noteProperties(text);
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'core: noteProperties failed: %{public}s', JSON.stringify(e));
    }
  }
  return stubNoteProperties(text);
}

/** The message of an error thrown by the core or the stub, for logs and toasts. */
/**
 * #877: the core refused a plain http:// address to a server outside the person's own network; offer "Edit address".
 * Decided by the core on the error, never by matching its sentence here. False from a core without the check.
 */
export function isInsecureTransport(e: Object): boolean {
  return isNativeCore() && typeof inkstead.isInsecureTransportError === 'function' &&
    inkstead.isInsecureTransportError(errorText(e));
}

export function errorText(e: Object): string {
  if (e instanceof Error) {
    return e.message;
  }
  return JSON.stringify(e);
}

/** Outline polygon of the stroke so far, for the live (wet) stroke. */
export function strokeOutline(style: StrokeStyle, points: InkPoint[]): number[] {
  if (hasNativeInk()) {
    try {
      return inkstead.strokeOutline(style, points);
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'core: strokeOutline failed: %{public}s', JSON.stringify(e));
    }
  }
  return stubOutline(style, points);
}

/** What one touch event adds to the wet ink (#190, #182); polygons are x0, y0, x1, y1, ... in pt. */
export class WetUpdate {
  restart: boolean = false;
  piece: number[] = [];
  live: number[] = [];
}

/** The stroke the pen is drawing, fed only each event's new points. */
export interface LiveStroke {
  add(points: InkPoint[], predicted: InkPoint[]): WetUpdate;
}

/** The core's wet stroke: each event costs the same however long the stroke is. */
class CoreLiveStroke implements LiveStroke {
  private wet: WetStroke;

  constructor(style: StrokeStyle) {
    this.wet = new WetStroke(style);
  }

  add(points: InkPoint[], predicted: InkPoint[]): WetUpdate {
    const u = this.wet.add(points, predicted);
    const out = new WetUpdate();
    out.restart = u.restart;
    out.piece = u.piece;
    out.live = u.live;
    return out;
  }
}

/** The stub's wet stroke: incremental, as the core's. */
class StubLiveStroke implements LiveStroke {
  private wet: StubWetStroke;

  constructor(style: StrokeStyle) {
    this.wet = new StubWetStroke(style);
  }

  add(points: InkPoint[], predicted: InkPoint[]): WetUpdate {
    const u = this.wet.add(points, predicted);
    const out = new WetUpdate();
    out.restart = u.restart;
    out.piece = u.piece;
    out.live = u.live;
    return out;
  }
}

/** A native core built before the wet stroke: the whole outline every time. */
class WholeOutlineStroke implements LiveStroke {
  private style: StrokeStyle;
  private points: InkPoint[] = [];

  constructor(style: StrokeStyle) {
    this.style = style;
  }

  add(points: InkPoint[], predicted: InkPoint[]): WetUpdate {
    for (const p of points) {
      this.points.push(p);
    }
    const out = new WetUpdate();
    out.live = strokeOutline(this.style, this.points.concat(predicted));
    return out;
  }
}

/** The wet ink of a new stroke (#182): the core's when the packaged library has it, else the stub's. */
export function wetStroke(style: StrokeStyle): LiveStroke {
  if (!hasNativeInk()) {
    return new StubLiveStroke(style);
  }
  if (typeof inkstead.WetStroke === 'function') {
    try {
      return new CoreLiveStroke(style);
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'core: WetStroke failed: %{public}s', JSON.stringify(e));
    }
  }
  return new WholeOutlineStroke(style);
}

export function builtinTemplates(): string[] {
  if (hasNativeInk() && typeof inkstead.builtinTemplates === 'function') {
    try {
      return inkstead.builtinTemplates();
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'core: builtinTemplates failed: %{public}s', JSON.stringify(e));
    }
  }
  return STUB_TEMPLATES;
}
