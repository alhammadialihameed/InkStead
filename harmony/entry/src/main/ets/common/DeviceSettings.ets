// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { waitingPaths } from '../encryption/WaitingLibrary';
import { parseHand, TipSession, Tips, TipStore, WritingHand } from './Onboarding';

/** PEN-04 "Draw with finger". */
export type FingerDrawing = 'auto' | 'always' | 'never';

/** PEN-04 "Palm size": from which contact size a touch is a palm (Medium: 40 pt). */
export type PalmSize = 'small' | 'medium' | 'large';

/** The palm size stored, also from the values before it had its name (high, normal, low). */
export function palmSizeOf(stored: string): PalmSize {
  switch (stored) {
    case 'small':
    case 'high':
      return 'small';
    case 'large':
    case 'low':
      return 'large';
    default:
      return 'medium';
  }
}

/** The tips' settings in this tablet's preferences: ui.tips (default on) and ui.tips.seen. */
class DeviceTipStore implements TipStore {
  readOn(): boolean {
    return DeviceSettings.readString('ui.tips') !== 'false';
  }

  writeOn(on: boolean): void {
    DeviceSettings.write('ui.tips', on ? 'true' : 'false');
  }

  readSeen(): string {
    return DeviceSettings.readString('ui.tips.seen');
  }

  writeSeen(seen: string): void {
    DeviceSettings.write('ui.tips.seen', seen);
  }

  readSeenAt(): string {
    return DeviceSettings.readString('ui.tips.seenAt');
  }

  writeSeenAt(seenAt: string): void {
    DeviceSettings.write('ui.tips.seenAt', seenAt);
  }
}

/**
 * Settings that stay on this device (app preferences, not the library): finger drawing, whether
 * a pen has been seen, and for sync the library folder, this device's id and the last handoff
 * the person dismissed. Falls back to defaults in memory when preferences fail.
 */
export class DeviceSettings {
  private static store: preferences.Preferences | undefined = undefined;
  private static fingerMode: FingerDrawing = 'auto';
  private static palm: PalmSize = 'medium';
  private static seenPen: boolean = false;
  private static libraryDir: string = '';
  private static homeDir: string = '';
  private static waitingDirs: string[] = [];
  private static libraryUriValue: string = '';
  private static libraryInFolder: boolean = false;
  private static device: string = '';
  private static dismissedHandoff: number = 0;
  private static lan: boolean = true;

  /** Any context will do: the WorkScheduler extension (SYN-19) reads the library's place too. */
  static init(context: common.Context): void {
    try {
      const store = preferences.getPreferencesSync(context, { name: 'device' });
      DeviceSettings.store = store;
      const mode = store.getSync('pen.fingerDrawing', 'auto') as string;
      DeviceSettings.fingerMode = mode === 'always' || mode === 'never' ? mode as FingerDrawing : 'auto';
      DeviceSettings.seenPen = store.getSync('pen.seen', false) as boolean;
      // The key keeps the name it had on the iPad and Android: pen.palmSensitivity.
      DeviceSettings.palm = palmSizeOf(store.getSync('pen.palmSensitivity', 'medium') as string);
      DeviceSettings.libraryDir = store.getSync('library.path', '') as string;
      DeviceSettings.homeDir = store.getSync('library.home', '') as string;
      DeviceSettings.waitingDirs = waitingPaths(store.getSync('library.waiting', '') as string);
      DeviceSettings.libraryUriValue = store.getSync('library.uri', '') as string;
      DeviceSettings.libraryInFolder = store.getSync('library.cloudFolder', false) as boolean;
      DeviceSettings.device = store.getSync('sync.deviceId', '') as string;
      DeviceSettings.dismissedHandoff = store.getSync('sync.handoffDismissedAt', 0) as number;
      DeviceSettings.lan = store.getSync('sync.lanEnabled', true) as boolean;
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'preferences unavailable: %{public}s', JSON.stringify(e));
    }
  }

  static fingerDrawing(): FingerDrawing {
    return DeviceSettings.fingerMode;
  }

  static setFingerDrawing(mode: FingerDrawing): void {
    DeviceSettings.fingerMode = mode;
    DeviceSettings.write('pen.fingerDrawing', mode);
  }

  static palmSize(): PalmSize {
    return DeviceSettings.palm;
  }

  static setPalmSize(size: PalmSize): void {
    DeviceSettings.palm = size;
    DeviceSettings.write('pen.palmSensitivity', size);
  }

  static penSeen(): boolean {
    return DeviceSettings.seenPen;
  }

  /** Called on the first pen touch. Returns true only that first time, to explain the switch once. */
  static markPenSeen(): boolean {
    if (DeviceSettings.seenPen) {
      return false;
    }
    DeviceSettings.seenPen = true;
    DeviceSettings.write('pen.seen', true);
    return true;
  }

  /** Whether a finger on the canvas draws (true) or scrolls (false). */
  static fingerDraws(): boolean {
    switch (DeviceSettings.fingerMode) {
      case 'always':
        return true;
      case 'never':
        return false;
      default:
        return !DeviceSettings.seenPen;
    }
  }

  /** The library folder in use, '' for the default (filesDir/library). Joining a library changes it. */
  static libraryPath(): string {
    return DeviceSettings.libraryDir;
  }

  static setLibraryPath(path: string): void {
    DeviceSettings.libraryDir = path;
    DeviceSettings.write('library.path', path);
  }

  /**
   * The folder of this person's own library ("My library", M8), '' until a shared library was
   * opened; libraryPath() then names the shared one.
   */
  static homeLibraryPath(): string {
    return DeviceSettings.homeDir;
  }

  static setHomeLibraryPath(path: string): void {
    DeviceSettings.homeDir = path;
    DeviceSettings.write('library.home', path);
  }

  /** Libraries that were joined or restored while Inkstead was locked: they open after the unlock, the oldest first. */
  static waitingLibraries(): string[] {
    return DeviceSettings.waitingDirs;
  }

  static setWaitingLibraries(paths: string[]): void {
    DeviceSettings.waitingDirs = paths;
    DeviceSettings.write('library.waiting', JSON.stringify(paths));
  }

  /**
   * M8: whether the library is in a folder the person picked (a cloud folder, opened in cloud
   * folder mode), and the picker's URI for it ('' otherwise), to activate the permission again.
   */
  static libraryInCloudFolder(): boolean {
    // A shared library (M8) is never the cloud folder; the cloud folder is the own library.
    return DeviceSettings.libraryInFolder && DeviceSettings.libraryDir.length > 0 &&
      (DeviceSettings.homeDir.length === 0 || DeviceSettings.libraryDir === DeviceSettings.homeDir);
  }

  /** Whether "My library" is in a cloud folder, while a shared library may be open (M8). */
  static homeInCloudFolder(): boolean {
    return DeviceSettings.libraryInFolder;
  }

  static libraryUri(): string {
    return DeviceSettings.libraryInFolder ? DeviceSettings.libraryUriValue : '';
  }

  static setLibraryFolder(uri: string, cloudFolder: boolean): void {
    DeviceSettings.libraryUriValue = cloudFolder ? uri : '';
    DeviceSettings.libraryInFolder = cloudFolder;
    DeviceSettings.write('library.uri', DeviceSettings.libraryUriValue);
    DeviceSettings.write('library.cloudFolder', cloudFolder);
  }

  /** This install's device id for the core, '' until the first native open. */
  static deviceId(): string {
    return DeviceSettings.device;
  }

  static setDeviceId(id: string): void {
    DeviceSettings.device = id;
    DeviceSettings.write('sync.deviceId', id);
  }

  /** Time (atMs) of the last "continue where you left off" bar the person closed. */
  static handoffDismissedAt(): number {
    return DeviceSettings.dismissedHandoff;
  }

  static setHandoffDismissedAt(atMs: number): void {
    DeviceSettings.dismissedHandoff = atMs;
    DeviceSettings.write('sync.handoffDismissedAt', atMs);
  }

  /** LAN sync on this device (SYN-09, default on). The core keeps its own copy; this one is for the switch. */
  static lanEnabled(): boolean {
    return DeviceSettings.lan;
  }

  static setLanEnabled(enabled: boolean): void {
    DeviceSettings.lan = enabled;
    DeviceSettings.write('sync.lanEnabled', enabled);
  }

  /** Flow 7, Options: "Tell me when sync stops" (after a day offline with unsent changes). On by default. */
  static syncStopAlert(): boolean {
    return DeviceSettings.readString('sync.stopAlert') !== 'off';
  }

  static setSyncStopAlert(on: boolean): void {
    DeviceSettings.write('sync.stopAlert', on ? 'on' : 'off');
  }

  /** The last sync time a "sync stopped" notification was posted for, so each stop is told once. */
  static syncStopNotifiedFor(): string {
    return DeviceSettings.readString('sync.stopNotified');
  }

  static setSyncStopNotifiedFor(lastSyncedMs: number): void {
    DeviceSettings.write('sync.stopNotified', `${lastSyncedMs}`);
  }

  /** UI-15: whether the first run (welcome, library, sync) was finished or skipped on this device. */
  static onboardingCompleted(): boolean {
    return DeviceSettings.read('ui.onboarding.completed');
  }

  static setOnboardingCompleted(done: boolean): void {
    DeviceSettings.write('ui.onboarding.completed', done);
  }

  /**
   * Flow 11: the library's "Your library is ready" card, after a first run that made a new library
   * on this tablet; it stays until it is hidden.
   */
  static readyCard(): boolean {
    return DeviceSettings.read('library.readyCard');
  }

  static setReadyCard(on: boolean): void {
    DeviceSettings.write('library.readyCard', on);
    AppStorage.setOrCreate('inkstead.readyCard', on);
  }

  /** The phone tab used last ('notes', 'today', …), or '' before any; the phone opens on it next time. */
  static lastPhoneTab(): string {
    return DeviceSettings.readString('ui.phone.lastTab');
  }

  static setLastPhoneTab(id: string): void {
    DeviceSettings.write('ui.phone.lastTab', id);
  }

  /** The folder of the sample notebook in this tablet's library, or ''. */
  static sampleFolder(): string {
    const store = DeviceSettings.store;
    if (store === undefined) {
      return '';
    }
    try {
      return store.getSync('library.sample', '') as string;
    } catch (e) {
      return '';
    }
  }

  static setSampleFolder(folder: string): void {
    DeviceSettings.write('library.sample', folder);
  }

  /**
   * Flow 11 (UI-06): Settings › Pen and handwriting › Writing hand. '' is not set (right); what
   * opens beside the page moves away from the hand. This tablet only.
   */
  static writingHand(): WritingHand {
    return parseHand(DeviceSettings.readString('pen.writingHand'));
  }

  static setWritingHand(hand: WritingHand): void {
    DeviceSettings.write('pen.writingHand', hand);
    AppStorage.setOrCreate('inkstead.writingHand', hand);
  }

  /** Flow 11: the contextual tips, kept on this tablet ("Show tips", "Reset tips"). */
  static readonly tips: Tips = new Tips(new DeviceTipStore(), TipSession.app);

  /** Flow 11: "Write anywhere on the page." on the first new notebook, until its first stroke. */
  static firstNotebookHint(): boolean {
    return DeviceSettings.readString('ui.hint.firstNotebook') !== 'done';
  }

  static finishFirstNotebookHint(): void {
    DeviceSettings.write('ui.hint.firstNotebook', 'done');
  }

  /** SYN-19: the picked backup folder's URI, for its permission; '' when backups go elsewhere. */
  static backupFolderUri(): string {
    return DeviceSettings.readString('backup.folderUri');
  }

  static setBackupFolderUri(uri: string): void {
    DeviceSettings.write('backup.folderUri', uri);
  }

  /** DOC-16 "Remember my choice" of "Save this web page": 'note' or 'pdf'; '' asks each time. */
  static webSaveChoice(): string {
    return DeviceSettings.readString('web.saveAs');
  }

  static setWebSaveChoice(choice: string): void {
    DeviceSettings.write('web.saveAs', choice);
  }

  /** DOC-16: the links kept while offline that this app saved itself (JSON), for a core without savePendingWebPages. */
  static webPendingDone(): string {
    return DeviceSettings.readString('web.pendingDone');
  }

  static setWebPendingDone(json: string): void {
    DeviceSettings.write('web.pendingDone', json);
  }

  static readString(key: string): string {
    const store = DeviceSettings.store;
    if (store === undefined) {
      return DeviceSettings.memory.get(key) ?? '';
    }
    try {
      const v = store.getSync(key, '');
      return typeof v === 'string' ? v : '';
    } catch (e) {
      return '';
    }
  }

  /** Strings written while preferences are missing (unit tests), so they still read back. */
  private static memory: Map<string, string> = new Map<string, string>();

  /** The one-time "Let others know you are recording" notice (AUD-01), once per install. */
  static micNoticeShown(): boolean {
    return DeviceSettings.read('audio.noticeShown');
  }

  static markMicNoticeShown(): void {
    DeviceSettings.write('audio.noticeShown', true);
  }

  private static read(key: string): boolean {
    const store = DeviceSettings.store;
    if (store === undefined) {
      return false;
    }
    try {
      return store.getSync(key, false) as boolean;
    } catch (e) {
      return false;
    }
  }

  static write(key: string, value: preferences.ValueType): void {
    const store = DeviceSettings.store;
    if (store === undefined) {
      if (typeof value === 'string') {
        DeviceSettings.memory.set(key, value);
      }
      return;
    }
    try {
      store.putSync(key, value);
      store.flush();
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'preferences write failed: %{public}s', JSON.stringify(e));
    }
  }
}
