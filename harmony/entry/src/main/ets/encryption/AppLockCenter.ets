// SPDX-License-Identifier: GPL-3.0-or-later

import BuildProfile from 'BuildProfile';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { preferences } from '@kit.ArkData';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { userAuth } from '@kit.UserAuthenticationKit';
import { window } from '@kit.ArkUI';
import { AppLock, InkLibrary, LibraryItem } from 'libinkstead_ohos.so';
import { appLibrary, appLockRules, errorText, isLibraryOpen, libraryHasLocks } from '../core/CoreBridge';
import { normItem } from '../core/LibraryApi';
import {
  accessOf,
  APP_LOCK_KEY,
  APP_LOCK_SETTING_KEY,
  APP_LOCK_STATE_KEY,
  AppLockRules,
  defaultAppLock,
  LOCKED_CAPTURE_KEY,
  lockedNow,
  NotebookAccess,
  weakensAppLock,
  WindowsInFront
} from './AppLockModel';
import { CoverLoop } from './CoverLoop';
import { EncryptionCenter } from './EncryptionCenter';
import { LockState } from './LockState';
import { LockWindow } from './LockWindow';

// The app's side of the app lock (UI-26) and locked notebooks (PAG-25) of M9: the setting on this
// device, whether the app is locked, the system's check (User Authentication Kit: face or
// fingerprint, with the lock screen PIN as the way back), the task view's privacy mode, and the
// calls on locked notebooks. Inkstead keeps no secret for the check.

const PREFS = 'inkstead-privacy';
const TYPES: userAuth.UserAuthType[] = [userAuth.UserAuthType.PIN, userAuth.UserAuthType.FACE,
  userAuth.UserAuthType.FINGERPRINT];

function bump(key: string): void {
  AppStorage.setOrCreate<number>(key, (AppStorage.get<number>(key) ?? 0) + 1);
}

class CheckCallback implements userAuth.IAuthCallback {
  private done: (ok: boolean) => void;

  constructor(done: (ok: boolean) => void) {
    this.done = done;
  }

  onResult(result: userAuth.UserAuthResult): void {
    this.done(result.result === userAuth.UserAuthResultCode.SUCCESS);
  }
}

/** A window of the app and the app lock's own window over it. */
class CoveredWindow {
  win: window.Window;
  cover: CoverLoop;

  constructor(win: window.Window, cover: CoverLoop) {
    this.win = win;
    this.cover = cover;
  }
}

export class AppLockCenter {
  private static context: common.UIAbilityContext | undefined = undefined;
  private static prefs: preferences.Preferences | undefined = undefined;
  private static rules: AppLockRules = appLockRules();
  private static setting: AppLock = defaultAppLock();
  private static locked: boolean = false;
  private static leftAtMs: number | null = null;
  private static checking: boolean = false;
  /** M9: every window of the app (the main one and the extra windows). */
  private static wins: CoveredWindow[] = [];
  private static inFront: WindowsInFront = new WindowsInFront();
  /** Locked by a device test (testLock): nothing asks for the face, finger or PIN, which UiTest can't give. */
  private static tested: boolean = false;
  private static privacy: boolean = false;
  /** How many secrets (the recovery code) are on screen now: the task view and screenshots hide the app meanwhile. */
  private static secretsShown: number = 0;
  /** Set by Index: a tab shows a locked notebook. */
  private static lockedNotebookOpen: boolean = false;
  /** M9: the windows that show a locked notebook. */
  private static lockedIn: string[] = [];
  /** The system's prompt while it is up. */
  private static prompt: userAuth.UserAuthInstance | undefined = undefined;
  /** Called when the lock is turned on or off (EntryAbility: the reminders are published again in their new look). */
  static onTurned: (() => void) | undefined = undefined;

  /** At start: read the setting; with the lock on, the app starts locked. */
  static start(context: common.UIAbilityContext): void {
    AppLockCenter.context = context;
    AppLockCenter.rules = appLockRules();
    try {
      AppLockCenter.prefs = preferences.getPreferencesSync(context, { name: PREFS });
      const stored = AppLockCenter.prefs.getSync(APP_LOCK_KEY, '') as string;
      AppLockCenter.setting = AppLockCenter.rules.parse(stored.length > 0 ? stored : null);
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'app lock: reading the setting failed: %{public}s', errorText(e));
    }
    LockState.lockIfDue = () => {
      if (AppLockCenter.isLockedNow()) {
        AppLockCenter.lockIfDue();
      }
    };
    AppLockCenter.setLocked(AppLockCenter.rules.locksOnReturn(AppLockCenter.setting, null, Date.now()));
  }

  /** An extra window, which the system can bring back without the main one: the lock counts there too. */
  static startOnce(context: common.UIAbilityContext): void {
    if (AppLockCenter.context === undefined) {
      AppLockCenter.start(context);
    }
  }

  /** The one place that locks and unlocks: the lock screens, their windows and what waits all follow it. */
  private static setLocked(locked: boolean): void {
    AppLockCenter.locked = locked;
    // A quick note shown while locked goes with each lock and with the unlock, as on iPad.
    AppLockCenter.showCapture('');
    LockState.set(locked);
    bump(APP_LOCK_STATE_KEY);
    AppLockCenter.updateCovers();
  }

  /** The lock's window over each window of the app, or none; one that failed is tried again. */
  private static updateCovers(): void {
    AppLockCenter.wins.forEach((w: CoveredWindow) => {
      w.cover.want(AppLockCenter.locked).then(() => {
        if (w.cover.isOpen() !== AppLockCenter.locked) {
          hilog.error(0x0000, 'Inkstead', 'app lock: its window could not be %{public}s',
            AppLockCenter.locked ? 'shown' : 'closed');
        }
      });
    });
  }

  /** The quick note of a capture while locked ('' for none): the main window's lock window shows it. */
  static showCapture(path: string): void {
    AppStorage.setOrCreate<string>(LOCKED_CAPTURE_KEY, path);
  }

  static capturing(): boolean {
    return (AppStorage.get<string>(LOCKED_CAPTURE_KEY) ?? '').length > 0;
  }

  /** A window of the app: the lock's own window and the task view's privacy mode cover each one. */
  static addWindow(stage: window.WindowStage, win: window.Window, storage: LocalStorage): void {
    const covered = new CoveredWindow(win, new CoverLoop(new LockWindow(stage, win, storage)));
    AppLockCenter.wins.push(covered);
    AppLockCenter.updateCovers();
    if (AppLockCenter.privacy) {
      AppLockCenter.applyPrivacy(win, true);
    }
    AppLockCenter.updatePrivacy();
  }

  static removeWindow(win: window.Window): void {
    AppLockCenter.wins = AppLockCenter.wins.filter((w: CoveredWindow) => w.win !== win);
  }

  static value(): AppLock {
    return AppLockCenter.setting;
  }

  static isLocked(): boolean {
    return AppLockCenter.locked;
  }

  /**
   * Whether Inkstead counts as locked now, also from the background (Celia): the lock that shows on
   * return counts already. Before start() has read the setting (EntryAbility.onCreate runs it, in
   * the background too) nothing is known, so it counts as locked.
   */
  static isLockedNow(): boolean {
    if (AppLockCenter.context === undefined) {
      return true;
    }
    return lockedNow(AppLockCenter.rules, AppLockCenter.setting, true, AppLockCenter.locked,
      AppLockCenter.leftAtMs, Date.now());
  }

  static capturesWhileLocked(): boolean {
    return AppLockCenter.rules.capturesWhileLocked(AppLockCenter.setting);
  }

  static save(next: AppLock): void {
    const wasOn = AppLockCenter.setting.on;
    AppLockCenter.setting = AppLockCenter.rules.parse(AppLockCenter.rules.json(next));
    try {
      AppLockCenter.prefs?.putSync(APP_LOCK_KEY, AppLockCenter.rules.json(AppLockCenter.setting));
      AppLockCenter.prefs?.flush();
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'app lock: saving the setting failed: %{public}s', errorText(e));
    }
    AppLockCenter.updatePrivacy();
    bump(APP_LOCK_SETTING_KEY);
    if (AppLockCenter.setting.on !== wasOn) {
      AppLockCenter.onTurned?.();
    }
  }

  /** Turns the lock on after one check, so nobody locks themselves out. */
  /**
   * Saves `next`; a change that weakens the lock (off, later, quick capture while locked) first asks for the device's
   * own unlock. False when that check failed or was cancelled, and nothing changed.
   */
  static async change(next: AppLock, reason: string): Promise<boolean> {
    if (weakensAppLock(AppLockCenter.setting, next) && !(await AppLockCenter.check(reason))) {
      return false;
    }
    AppLockCenter.save(next);
    return true;
  }

  static async turnOn(reason: string): Promise<boolean> {
    if (!AppLockCenter.available() || !(await AppLockCenter.check(reason))) {
      return false;
    }
    const next: AppLock = {
      on: true,
      afterMinutes: AppLockCenter.setting.afterMinutes,
      quickCapture: AppLockCenter.setting.quickCapture
    };
    AppLockCenter.save(next);
    return true;
  }

  // Coming and going (EntryAbility with '', and each WindowAbility with its window id)

  static onBackground(window: string = ''): void {
    if (AppLockCenter.inFront.leave(window)) {
      AppLockCenter.leftAtMs = Date.now();
    }
  }

  static onForeground(window: string = ''): void {
    if (AppLockCenter.inFront.enter(window)) {
      AppLockCenter.lockIfDue();
    }
    AppLockCenter.updateCovers();
  }

  /**
   * Locks when the time away is over. Also called by Index before a launch's intent runs, since a
   * new want can arrive before the app is back in the foreground.
   */
  static lockIfDue(): void {
    const left = AppLockCenter.leftAtMs;
    AppLockCenter.leftAtMs = null;
    if (left !== null && AppLockCenter.rules.locksOnReturn(AppLockCenter.setting, left, Date.now())) {
      AppLockCenter.tested = false;
      AppLockCenter.setLocked(true);
    }
  }

  /**
   * The device tests' lock (EntryAbility `applock.test`, debug builds only): locks at once without changing the
   * setting. It can only take off a lock that it made itself, never one the app made.
   */
  static testLock(on: boolean): void {
    if (!BuildProfile.DEBUG) {
      return;
    }
    if (on && !AppLockCenter.locked) {
      AppLockCenter.tested = true;
      AppLockCenter.setLocked(true);
    } else if (!on && AppLockCenter.locked && AppLockCenter.tested) {
      AppLockCenter.tested = false;
      AppLockCenter.setLocked(false);
    }
  }

  /** A window ('' for the main one) shows a locked notebook in a tab, or no longer does. */
  static setLockedNotebookOpen(open: boolean, window: string = ''): void {
    const was = AppLockCenter.lockedIn.length > 0;
    AppLockCenter.lockedIn = AppLockCenter.lockedIn.filter((w: string) => w !== window);
    if (open) {
      AppLockCenter.lockedIn.push(window);
    }
    const now = AppLockCenter.lockedIn.length > 0;
    if (now !== was) {
      AppLockCenter.lockedNotebookOpen = now;
      AppLockCenter.updatePrivacy();
    }
  }

  /**
   * A secret (the recovery code) is on screen, or no longer: while one is, the recent-apps snapshot and screenshots
   * show nothing of Inkstead (security check, 27 Nov 2026).
   */
  static showingSecret(shown: boolean): void {
    AppLockCenter.secretsShown = Math.max(0, AppLockCenter.secretsShown + (shown ? 1 : -1));
    AppLockCenter.updatePrivacy();
  }

  /** The task view shows nothing of Inkstead while the lock is on or a locked notebook is open. */
  private static updatePrivacy(): void {
    const hide = AppLockCenter.secretsShown > 0 ||
      AppLockCenter.rules.hidesInAppSwitcher(AppLockCenter.setting, AppLockCenter.lockedNotebookOpen);
    if (AppLockCenter.wins.length === 0 || hide === AppLockCenter.privacy) {
      return;
    }
    AppLockCenter.privacy = hide;
    AppLockCenter.wins.forEach((w: CoveredWindow) => AppLockCenter.applyPrivacy(w.win, hide));
  }

  private static applyPrivacy(win: window.Window, hide: boolean): void {
    win.setWindowPrivacyMode(hide).catch((err: BusinessError) => {
      hilog.warn(0x0000, 'Inkstead', 'app lock: privacy mode failed: %{public}d', err.code);
    });
  }

  /** The lock screen's button, and the prompt when it shows. */
  static async unlock(reason: string): Promise<void> {
    if (!AppLockCenter.locked || AppLockCenter.checking || AppLockCenter.tested) {
      return;
    }
    AppLockCenter.checking = true;
    try {
      if (await AppLockCenter.check(reason)) {
        AppLockCenter.setLocked(false);
      }
    } finally {
      AppLockCenter.checking = false;
    }
  }

  // The system's check

  /** A lock screen PIN is set; without one there is nothing to check against. */
  static available(): boolean {
    try {
      userAuth.getAvailableStatus(userAuth.UserAuthType.PIN, userAuth.AuthTrustLevel.ATL1);
      return true;
    } catch (e) {
      return false;
    }
  }

  /** The face, fingerprint or PIN, as the system asks for it; true when the person passed. */
  static check(title: string): Promise<boolean> {
    return new Promise<boolean>((resolve: (ok: boolean) => void) => {
      try {
        const challenge = new Uint8Array(16);
        for (let i = 0; i < challenge.length; i++) {
          challenge[i] = Math.floor(Math.random() * 256);
        }
        const param: userAuth.AuthParam = {
          challenge: challenge,
          authType: TYPES,
          authTrustLevel: userAuth.AuthTrustLevel.ATL1
        };
        const widget: userAuth.WidgetParam = { title: title };
        const instance = userAuth.getUserAuthInstance(param, widget);
        instance.on('result', new CheckCallback((ok: boolean) => {
          try {
            instance.off('result');
          } catch (e) {
            // Already off.
          }
          if (AppLockCenter.prompt === instance) {
            AppLockCenter.prompt = undefined;
          }
          resolve(ok);
        }));
        AppLockCenter.prompt = instance;
        instance.start();
      } catch (e) {
        hilog.warn(0x0000, 'Inkstead', 'app lock: check failed: %{public}s', errorText(e));
        resolve(false);
      }
    });
  }

  /** Takes the system's prompt away: a quick capture shows its note over the lock screen instead. */
  static cancelCheck(): void {
    const prompt = AppLockCenter.prompt;
    AppLockCenter.prompt = undefined;
    try {
      prompt?.cancel();
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'app lock: cancelling the check failed: %{public}s', errorText(e));
    }
  }

  // Locked notebooks

  /** The library when it has locked notebooks (a native core from M9 on, or the stub). */
  static lib(): InkLibrary | undefined {
    const context = AppLockCenter.context;
    if (context === undefined || !isLibraryOpen()) {
      return undefined;
    }
    const lib = appLibrary(context);
    return libraryHasLocks(lib) ? lib : undefined;
  }

  static access(path: string): NotebookAccess {
    const lib = AppLockCenter.lib();
    if (lib === undefined) {
      return 'open';
    }
    try {
      return accessOf(lib.notebookAccess(path));
    } catch (e) {
      return 'open';
    }
  }

  /** Item paths of the locked notebooks. */
  static lockedPaths(): string[] {
    const lib = AppLockCenter.lib();
    if (lib === undefined) {
      return [];
    }
    try {
      return lib.encryptionStatus().lockedNotebooks ?? [];
    } catch (e) {
      return [];
    }
  }

  /**
   * Before opening `item`: true when it opens now. A locked notebook asks for the face, finger or
   * PIN (then opens through `open`), or for the password while the library is locked.
   */
  static openLocked(item: LibraryItem, reason: string, open: () => void): boolean {
    if (item.locked !== true) {
      return true;
    }
    switch (AppLockCenter.access(item.path)) {
      case 'open':
        return true;
      case 'unlock':
        EncryptionCenter.ask('unlock', 'encrypt', () => {
          AppLockCenter.grant(item.path);
          open();
        });
        return false;
      default:
        AppLockCenter.check(reason).then((ok: boolean) => {
          if (ok && AppLockCenter.grant(item.path)) {
            open();
          }
        });
        return false;
    }
  }

  static grant(path: string): boolean {
    try {
      AppLockCenter.lib()?.grantNotebook(path);
      return true;
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'app lock: grant failed: %{public}s', errorText(e));
      return false;
    }
  }

  static async lockNotebook(path: string): Promise<LibraryItem> {
    const lib = AppLockCenter.lib();
    if (lib === undefined) {
      throw new Error('This build of the core has no locked notebooks.');
    }
    try {
      return normItem(await lib.lockNotebook(path));
    } finally {
      EncryptionCenter.onChange();
    }
  }

  static async removeLock(path: string): Promise<LibraryItem> {
    const lib = AppLockCenter.lib();
    if (lib === undefined) {
      throw new Error('This build of the core has no locked notebooks.');
    }
    try {
      return normItem(await lib.removeNotebookLock(path));
    } finally {
      EncryptionCenter.onChange();
    }
  }

  /** "Lock now" in a locked notebook. */
  static lockNow(): void {
    AppLockCenter.lib()?.lockNotebooks();
    EncryptionCenter.onChange();
  }
}
