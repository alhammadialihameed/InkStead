// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { fileIo as fs, fileShare, fileUri, picker } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { CloudFolderStatus, InkLibrary } from 'libinkstead_ohos.so';
import { DeviceSettings } from '../common/DeviceSettings';
import {
  appLibrary,
  errorText,
  isLibraryOpen,
  isNativeLibrary,
  libraryFolderUnreachable,
  setLibraryFolderUnreachable,
  switchInkLibrary
} from '../core/CoreBridge';
import {
  LOCATION_VERSION_KEY,
  LocationView,
  pathFromFileUri,
  RESCAN_INTERVAL_MS,
  subfolderPath
} from './LocationModel';

/** The picker gave something that is not a folder; the page says "Pick a folder." */
export const NOT_A_FOLDER: string = 'not a folder';

/** How long the start waits for the folder's permission before the library opens anyway. */
const ACTIVATE_TIMEOUT_MS = 3000;

const FOLDER_SELECTION = 'SystemCapability.FileManagement.UserFileService.FolderSelection';
const FOLDER_AUTHORIZATION = 'SystemCapability.FileManagement.AppFileService.FolderAuthorization';

/** A folder from the DocumentViewPicker: its URI (for the permission) and its path (for the core). */
export class PickedFolder {
  uri: string;
  path: string;

  constructor(uri: string, path: string) {
    this.uri = uri;
    this.path = path;
  }
}

function bump(): void {
  AppStorage.setOrCreate<number>(LOCATION_VERSION_KEY, (AppStorage.get<number>(LOCATION_VERSION_KEY) ?? 0) + 1);
}

function isDirectory(path: string): boolean {
  if (path.length === 0) {
    return false;
  }
  try {
    return fs.statSync(path).isDirectory();
  } catch (e) {
    return false;
  }
}

function readWrite(uri: string): fileShare.PolicyInfo {
  const policy: fileShare.PolicyInfo = {
    uri: uri,
    operationMode: fileShare.OperationMode.READ_MODE | fileShare.OperationMode.WRITE_MODE
  };
  return policy;
}

function canAuthorizeFolders(): boolean {
  try {
    return canIUse(FOLDER_AUTHORIZATION);
  } catch (e) {
    return false;
  }
}

/**
 * Settings › Library location (M8, docs/cloud-folders.md): a library in a folder the person
 * picks with the DocumentViewPicker (a folder Huawei Drive or another provider syncs), opened
 * directly in cloud folder mode. The folder's permission is persisted when the app may
 * (ohos.permission.FILE_ACCESS_PERSIST, granted only through AppGallery Connect) and activated
 * at each start; without it the folder works until the app closes. The folder is read again
 * (rescan) when the app comes to the foreground and every 30 seconds while it is there.
 * Screens watch LOCATION_VERSION_KEY.
 */
export class LibraryLocation {
  private static timer: number = -1;
  private static inForeground: boolean = false;
  /** False when the folder's permission lasts only until the app closes. */
  private static permissionKept: boolean = true;
  private static status: CloudFolderStatus | undefined = undefined;
  /** The stub keeps nothing on disk; this is the folder it stands in for. */
  private static stubPath: string = '';
  static checking: boolean = false;

  /**
   * At start, before the library opens: activates the persisted permission of the picked
   * folder. When the folder cannot be read, the closed screen offers ways to recover. Never rejects.
   */
  static async activateAtStart(): Promise<void> {
    if (!DeviceSettings.libraryInCloudFolder()) {
      return;
    }
    await LibraryLocation.activatePickedFolder();
    const reachable = isDirectory(DeviceSettings.libraryPath());
    // Only before the library opens: once it's open, what's shown comes from that library, not from this check
    // (STUB-2).
    if (!isLibraryOpen()) {
      setLibraryFolderUnreachable(!reachable);
    }
    if (!reachable) {
      hilog.warn(0x0000, 'Inkstead', 'location: the library folder is out of reach');
    }
  }

  /** One activation attempt before startup or Try again. An already readable folder can still open on failure. */
  static async activatePickedFolder(): Promise<void> {
    LibraryLocation.permissionKept = await LibraryLocation.activatePermission(DeviceSettings.libraryUri());
  }

  private static async activatePermission(uri: string): Promise<boolean> {
    if (uri.length === 0 || !canAuthorizeFolders()) {
      return false;
    }
    let timer: number = -1;
    try {
      await Promise.race<void>([
        fileShare.activatePermission([readWrite(uri)]),
        new Promise<void>((_resolve, reject) => {
          timer = setTimeout(() => reject(new Error('timed out')), ACTIVATE_TIMEOUT_MS);
        })
      ]);
      return true;
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'location: activatePermission failed: %{public}s', errorText(e));
      return false;
    } finally {
      clearTimeout(timer);
    }
  }

  /** The folder picker; undefined when the person cancelled. Rejects with NOT_A_FOLDER. */
  static async pick(context: common.UIAbilityContext): Promise<PickedFolder | undefined> {
    const options = new picker.DocumentSelectOptions();
    options.maxSelectNumber = 1;
    options.selectMode = picker.DocumentSelectMode.FOLDER;
    if (!canIUse(FOLDER_SELECTION)) {
      // The system documents folder selection for 2-in-1 devices; try anyway and check the result.
      hilog.info(0x0000, 'Inkstead', 'location: no FolderSelection capability, trying the picker anyway');
    }
    const uris = await new picker.DocumentViewPicker(context).select(options);
    if (uris === undefined || uris === null || uris.length === 0) {
      return undefined;
    }
    const uri = uris[0];
    let path = '';
    try {
      path = new fileUri.FileUri(uri).path;
    } catch (e) {
      path = pathFromFileUri(uri);
    }
    if (!isDirectory(path)) {
      throw new Error(NOT_A_FOLDER);
    }
    return new PickedFolder(uri, path);
  }

  /**
   * Opens the library in the picked folder, or in a new subfolder `newName` of it, and makes it
   * the app's library (it becomes one when it is not one yet). The caller restarts sync.
   */
  static async open(context: common.Context, folder: PickedFolder, newName: string | null): Promise<InkLibrary> {
    const kept = await LibraryLocation.persist(folder.uri);
    const path = newName === null ? folder.path : subfolderPath(folder.path, newName);
    if (newName !== null && !isDirectory(path)) {
      fs.mkdirSync(path, true);
    }
    const lib = switchInkLibrary(context, path, folder.uri, true);
    LibraryLocation.permissionKept = kept;
    LibraryLocation.stubPath = isNativeLibrary() ? '' : path;
    LibraryLocation.status = LibraryLocation.readStatus(lib);
    LibraryLocation.startTimer();
    bump();
    return lib;
  }

  /**
   * "Go back to the folder" (STUB-2): after the closed screen's tablet library for now, opens the picked cloud folder's
   * library again, with its permission activated first. Rejects when the folder still can't be read. The caller
   * restarts sync.
   */
  static async goBackToFolder(context: common.Context): Promise<InkLibrary> {
    const path = DeviceSettings.libraryPath();
    const uri = DeviceSettings.libraryUri();
    if (uri.length > 0 && canAuthorizeFolders()) {
      try {
        await fileShare.activatePermission([readWrite(uri)]);
      } catch (e) {
        hilog.info(0x0000, 'Inkstead', 'location: activatePermission failed: %{public}s', errorText(e));
      }
    }
    if (!isDirectory(path)) {
      throw new Error(NOT_A_FOLDER);
    }
    const lib = switchInkLibrary(context, path, uri, true);
    LibraryLocation.status = LibraryLocation.readStatus(lib);
    LibraryLocation.startTimer();
    bump();
    return lib;
  }

  /** "Use the library on this tablet": nothing is copied or deleted. The caller restarts sync. */
  static useDevice(context: common.Context): InkLibrary {
    const lib = switchInkLibrary(context, '', '', false);
    LibraryLocation.permissionKept = true;
    LibraryLocation.stubPath = '';
    LibraryLocation.status = undefined;
    LibraryLocation.stopTimer();
    bump();
    return lib;
  }

  /** SYN-19: keeps a picked backup folder's permission; false when the app may not. */
  static keep(uri: string): Promise<boolean> {
    return LibraryLocation.persist(uri);
  }

  /** What the page shows. */
  static view(context: common.Context): LocationView {
    if (!isLibraryOpen()) {
      return new LocationView();
    }
    const lib = appLibrary(context);
    if (!isNativeLibrary()) {
      const stubInFolder = LibraryLocation.isCloudFolder(lib);
      return LocationView.of(stubInFolder, LibraryLocation.stubPath, true, LibraryLocation.permissionKept,
        LibraryLocation.status);
    }
    if (!DeviceSettings.libraryInCloudFolder()) {
      return new LocationView();
    }
    const unreachable = libraryFolderUnreachable();
    const status = unreachable ? undefined : (LibraryLocation.status ?? LibraryLocation.readStatus(lib));
    return LocationView.of(true, DeviceSettings.libraryPath(), !unreachable, LibraryLocation.permissionKept, status);
  }

  /** "Check now", the 30-second tick and the return to the app. Synchronous in the core. */
  static rescan(context: common.Context): void {
    if (!isLibraryOpen()) {
      return;
    }
    const lib = appLibrary(context);
    if (!LibraryLocation.isCloudFolder(lib) || typeof lib.rescan !== 'function') {
      return;
    }
    LibraryLocation.checking = true;
    try {
      LibraryLocation.status = lib.rescan();
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'location: rescan failed: %{public}s', errorText(e));
    }
    LibraryLocation.checking = false;
    bump();
  }

  // Lifecycle, from EntryAbility

  static onForeground(context: common.Context): void {
    LibraryLocation.inForeground = true;
    // After the frame is drawn: the core reads the folder on this thread.
    setTimeout(() => LibraryLocation.rescan(context), 0);
    LibraryLocation.context = context;
    LibraryLocation.startTimer();
  }

  static onBackground(): void {
    LibraryLocation.inForeground = false;
    LibraryLocation.stopTimer();
  }

  // Internals

  private static context: common.Context | undefined = undefined;

  /** Persists the folder's permission; false when the app may not (no FILE_ACCESS_PERSIST). */
  private static async persist(uri: string): Promise<boolean> {
    if (!canAuthorizeFolders()) {
      return false;
    }
    try {
      await fileShare.persistPermission([readWrite(uri)]);
      return true;
    } catch (e) {
      hilog.info(0x0000, 'Inkstead', 'location: persistPermission failed: %{public}s', errorText(e));
      return false;
    }
  }

  private static isCloudFolder(lib: InkLibrary): boolean {
    try {
      return typeof lib.isCloudFolder === 'function' && lib.isCloudFolder();
    } catch (e) {
      return false;
    }
  }

  private static readStatus(lib: InkLibrary): CloudFolderStatus | undefined {
    if (!LibraryLocation.isCloudFolder(lib) || typeof lib.cloudFolderStatus !== 'function') {
      return undefined;
    }
    try {
      return lib.cloudFolderStatus();
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'location: cloudFolderStatus failed: %{public}s', errorText(e));
      return undefined;
    }
  }

  private static startTimer(): void {
    const context = LibraryLocation.context;
    if (LibraryLocation.timer >= 0 || !LibraryLocation.inForeground || context === undefined) {
      return;
    }
    LibraryLocation.timer = setInterval(() => LibraryLocation.rescan(context), RESCAN_INTERVAL_MS);
  }

  private static stopTimer(): void {
    if (LibraryLocation.timer >= 0) {
      clearInterval(LibraryLocation.timer);
      LibraryLocation.timer = -1;
    }
  }
}
