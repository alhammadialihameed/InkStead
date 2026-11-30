// SPDX-License-Identifier: GPL-3.0-or-later

import BuildProfile from 'BuildProfile';
import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { userAuth } from '@kit.UserAuthenticationKit';
import { window } from '@kit.ArkUI';
import { AppLock, InkLibrary, LibraryItem } from 'libinkstead_ohos.so';
import { appLibrary, appLockRules, errorText, isLibraryOpen, libraryHasLocks } from '../core/CoreBridge';
import { normItem } from '../core/LibraryApi';
import {
  accessOf,
  APP_COVERED_KEY,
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
import { PrivacyCover } from './PrivacyCover';
import { EncryptionCenter } from './EncryptionCenter';
import { LockState } from './LockState';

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

/** How long after a cover could not be shown or closed it is tried again. */
const RETRY_MS = 1000;

/** A window of the app and what covers it. */
export class CoveredWindow {
  win: window.Window;
  context: common.UIAbilityContext;
  /** The lock screen above everything in the window (LockLayer), and the lock's own window over it (LockWindow). */
  layer: CoverLoop;
  window: CoverLoop;
  privacy: CoverLoop;
  /** Brings the layer above what opened after it. */
  raise: () => Promise<void>;
  /** It was open while Inkstead was unlocked, so something can be open above its page. */
  used: boolean = false;

  constructor(win: window.Window, context: common.UIAbilityContext, layer: CoverLoop, lockWindow: CoverLoop,
    raise: () => Promise<void>) {
    this.win = win;
    this.context = context;
    this.layer = layer;
    this.window = lockWindow;
    this.privacy = new CoverLoop(new PrivacyCover(win));
    this.raise = raise;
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
  /** A device test lets a quick note over its lock (testLock). */
  private static testedCapture: boolean = false;
  /** A device test's lock comes on at the next check, as when the time away is over right then (testLock). */
  private static testDue: boolean = false;
  private static privacy: boolean = false;
  /** The lock is on and Inkstead was left: it is covered already, so a return that locks never shows it first. */
  private static armed: boolean = false;
  /** The setting could not be read, so nobody knows whether the lock is on: locked until it can, or until a check. */
  private static unknown: boolean = false;
  /** The system's prompt came up for this lock; after that only the button asks. */
  private static asked: boolean = false;
  private static retry: number = -1;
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

  /**
   * At start, by the first window: read the setting; with the lock on, the app starts locked. A window that comes
   * while another one is in front joins it as it is.
   */
  static start(context: common.UIAbilityContext): void {
    if (AppLockCenter.context !== undefined && AppLockCenter.inFront.any()) {
      return;
    }
    AppLockCenter.context = context;
    AppLockCenter.rules = appLockRules();
    AppLockCenter.unknown = !AppLockCenter.readSetting();
    LockState.onLayer = () => {
      AppLockCenter.wins.forEach((w: CoveredWindow) => {
        w.raise();
      });
    };
    LockState.lockIfDue = () => {
      if (BuildProfile.DEBUG && AppLockCenter.testDue) {
        AppLockCenter.testLock('on');
      }
      if (AppLockCenter.isLockedNow()) {
        AppLockCenter.lockIfDue();
      }
    };
    AppLockCenter.setLocked(AppLockCenter.unknown ||
      AppLockCenter.rules.locksOnReturn(AppLockCenter.setting, null, Date.now()));
    AppLockCenter.updatePrivacy();
  }

  /** False when it can't be read; then the setting stays as it was. */
  private static readSetting(): boolean {
    const context = AppLockCenter.context;
    if (context === undefined) {
      return false;
    }
    try {
      const prefs = preferences.getPreferencesSync(context, { name: PREFS });
      const stored = prefs.getSync(APP_LOCK_KEY, '') as string;
      AppLockCenter.prefs = prefs;
      AppLockCenter.setting = AppLockCenter.rules.parse(stored.length > 0 ? stored : null);
      return true;
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'app lock: reading the setting failed: %{public}s', errorText(e));
      return false;
    }
  }

  /** The one place that locks and unlocks: the lock screens, their windows and what waits all follow it. */
  private static setLocked(locked: boolean): void {
    if (locked && !AppLockCenter.locked) {
      AppLockCenter.asked = false;
    }
    AppLockCenter.locked = locked;
    AppLockCenter.markUsed();
    // A quick note shown while locked goes with each lock and with the unlock, as on iPad.
    AppLockCenter.showCapture('');
    LockState.set(locked);
    bump(APP_LOCK_STATE_KEY);
    AppLockCenter.updateCovers();
  }

  private static markUsed(): void {
    if (!AppLockCenter.locked) {
      AppLockCenter.wins.forEach((w: CoveredWindow) => {
        w.used = true;
      });
    }
  }

  private static covers(): boolean {
    return AppLockCenter.locked || AppLockCenter.armed;
  }

  /** Both covers of each window, or none. One that could not be shown or closed is tried again until it is. */
  private static updateCovers(): void {
    const covered = AppLockCenter.covers();
    AppStorage.setOrCreate<boolean>(APP_COVERED_KEY, covered);
    AppLockCenter.wins.forEach((w: CoveredWindow) => {
      Promise.all([w.layer.want(covered), w.window.want(covered)]).then(() => AppLockCenter.checkCovers());
    });
  }

  private static checkCovers(): void {
    const covered = AppLockCenter.covers();
    const wrong = AppLockCenter.wins.some((w: CoveredWindow) =>
      w.layer.isOpen() !== covered || w.window.isOpen() !== covered);
    clearTimeout(AppLockCenter.retry);
    if (wrong) {
      hilog.error(0x0000, 'Inkstead', 'app lock: a cover could not be %{public}s', covered ? 'shown' : 'closed');
      AppLockCenter.retry = setTimeout(() => AppLockCenter.updateCovers(), RETRY_MS);
    }
  }

  /**
   * A cover failed. With neither over a window, only the lock screen in its page covers it, and a sheet, dialog or
   * menu could be above that. Nothing open is closed, so no text is lost: the window goes to the background, locked,
   * and the covers are tried again. In a window that only opened after the lock (also after a cold start) nothing can
   * be open yet: there the page's lock screen covers everything, and the person can unlock.
   */
  private static coverFailed(w: CoveredWindow): void {
    if (AppLockCenter.locked && w.used && !w.layer.isOpen() && !w.window.isOpen()) {
      w.context.moveAbilityToBackground().catch((e: Error) => {
        hilog.error(0x0000, 'Inkstead', 'app lock: hiding Inkstead failed: %{public}s', errorText(e));
      });
    }
  }

  /** The quick note of a capture while locked ('' for none): the main window's lock window shows it. */
  static showCapture(path: string): void {
    AppStorage.setOrCreate<string>(LOCKED_CAPTURE_KEY, path);
  }

  static capturing(): boolean {
    return (AppStorage.get<string>(LOCKED_CAPTURE_KEY) ?? '').length > 0;
  }

  /** A window of the app, once its page is loaded (LockCovers.add makes its covers). */
  static addWindow(w: CoveredWindow): void {
    w.layer.onFailure = () => AppLockCenter.coverFailed(w);
    w.window.onFailure = () => AppLockCenter.coverFailed(w);
    AppLockCenter.wins.push(w);
    AppLockCenter.markUsed();
    AppLockCenter.updateCovers();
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
    if (AppLockCenter.context === undefined || (AppLockCenter.unknown && AppLockCenter.leftAtMs !== null)) {
      return true;
    }
    return lockedNow(AppLockCenter.rules, AppLockCenter.setting, true, AppLockCenter.locked,
      AppLockCenter.leftAtMs, Date.now());
  }

  static capturesWhileLocked(): boolean {
    if (BuildProfile.DEBUG && AppLockCenter.tested) {
      return AppLockCenter.testedCapture;
    }
    return !AppLockCenter.unknown && AppLockCenter.rules.capturesWhileLocked(AppLockCenter.setting);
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
    AppLockCenter.unknown = false;
    AppLockCenter.updatePrivacy();
    bump(APP_LOCK_SETTING_KEY);
    if (AppLockCenter.setting.on !== wasOn) {
      AppLockCenter.onTurned?.();
    }
  }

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
      AppLockCenter.armed = AppLockCenter.setting.on || AppLockCenter.unknown;
      AppLockCenter.updateCovers();
    }
  }

  static onForeground(window: string = ''): void {
    if (AppLockCenter.inFront.enter(window)) {
      AppLockCenter.lockIfDue();
      AppLockCenter.armed = false;
    }
    if (AppLockCenter.locked) {
      // The lock screens ask now, if none could before.
      bump(APP_LOCK_STATE_KEY);
    }
    AppLockCenter.updateCovers();
    AppLockCenter.updatePrivacy();
  }

  /**
   * Locks when the time away is over. Also called by Index before a launch's intent runs, since a
   * new want can arrive before the app is back in the foreground.
   */
  static lockIfDue(): void {
    const left = AppLockCenter.leftAtMs;
    AppLockCenter.leftAtMs = null;
    if (AppLockCenter.unknown) {
      AppLockCenter.unknown = !AppLockCenter.readSetting();
    }
    if (left !== null && (AppLockCenter.unknown ||
      AppLockCenter.rules.locksOnReturn(AppLockCenter.setting, left, Date.now()))) {
      AppLockCenter.tested = false;
      AppLockCenter.setLocked(true);
    }
  }

  /**
   * The device tests' lock (EntryAbility `applock.test`, debug builds only), without changing the setting: 'on',
   * 'capture' (on, and a quick note may show over it), 'due' (on at the next check) or 'off'. It can only take off a
   * lock that it made itself, never one the app made.
   */
  static testLock(step: string): void {
    if (!BuildProfile.DEBUG) {
      return;
    }
    AppLockCenter.testDue = step === 'due' && !AppLockCenter.locked;
    if ((step === 'on' || step === 'capture') && !AppLockCenter.locked) {
      AppLockCenter.tested = true;
      AppLockCenter.testedCapture = step === 'capture';
      AppLockCenter.setLocked(true);
    } else if (step === 'off' && AppLockCenter.locked && AppLockCenter.tested) {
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
   * show nothing of Inkstead (security check, 27 Nov 2026). Show the secret once this resolves: then it is hidden
   * or each try failed. It shows then too, because without the code the person could lose their notes.
   */
  static showingSecret(shown: boolean): Promise<void> {
    AppLockCenter.secretsShown = Math.max(0, AppLockCenter.secretsShown + (shown ? 1 : -1));
    return AppLockCenter.updatePrivacy();
  }

  /** openHidden is opening one now: it already waited. */
  private static opening: boolean = false;

  private static hidden(): boolean {
    return AppLockCenter.opening || AppLockCenter.wins.every((w: CoveredWindow) => w.privacy.isOpen());
  }

  /** Opens a locked notebook once the task view and screenshots hide Inkstead, or each try to hide it failed. */
  private static async openHidden(open: () => void): Promise<void> {
    await AppLockCenter.showingSecret(true);
    try {
      // The check can end after the app lock came on.
      await LockState.unlocked();
      AppLockCenter.opening = true;
      open();
    } finally {
      AppLockCenter.opening = false;
      // From here on, the tab that shows the notebook keeps Inkstead hidden.
      AppLockCenter.showingSecret(false);
    }
  }

  /**
   * The task view and screenshots show nothing of Inkstead while the lock is on, it is locked, a locked notebook is
   * open or a secret shows: while any of them does, so one that ends doesn't show what another still hides. What
   * failed is tried again here, also when Inkstead comes back to the front.
   */
  private static async updatePrivacy(): Promise<void> {
    LockState.setHidesNames(AppLockCenter.setting.on || AppLockCenter.unknown);
    AppLockCenter.privacy = AppLockCenter.secretsShown > 0 || AppLockCenter.unknown ||
      AppLockCenter.rules.hidesInAppSwitcher(AppLockCenter.setting, AppLockCenter.lockedNotebookOpen);
    const hide = AppLockCenter.privacy;
    await Promise.all(AppLockCenter.wins.map((w: CoveredWindow) => w.privacy.want(hide)));
    if (AppLockCenter.wins.some((w: CoveredWindow) => w.privacy.isOpen() !== AppLockCenter.privacy)) {
      hilog.error(0x0000, 'Inkstead', 'app lock: privacy mode failed');
    }
  }

  /** The prompt when a lock screen shows: once per lock, in front, and not over the quick note. */
  static askOnce(reason: string): void {
    if (!AppLockCenter.locked || AppLockCenter.asked || AppLockCenter.capturing() || !AppLockCenter.inFront.any()) {
      return;
    }
    AppLockCenter.asked = true;
    AppLockCenter.unlock(reason);
  }

  /** The lock screen's button. Cancelled or failed, it stays locked, and the button asks again. */
  static async unlock(reason: string): Promise<void> {
    if (!AppLockCenter.locked || AppLockCenter.checking || AppLockCenter.tested) {
      return;
    }
    if (AppLockCenter.unknown && AppLockCenter.readSetting()) {
      // Now it's known: without the lock, there is nothing to ask for.
      AppLockCenter.unknown = false;
      if (!AppLockCenter.setting.on) {
        AppLockCenter.setLocked(false);
        AppLockCenter.updatePrivacy();
        return;
      }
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
        if (AppLockCenter.hidden()) {
          return true;
        }
        AppLockCenter.openHidden(open);
        return false;
      case 'unlock':
        EncryptionCenter.ask('unlock', 'encrypt', () => {
          AppLockCenter.grant(item.path);
          AppLockCenter.openHidden(open);
        });
        return false;
      default:
        AppLockCenter.check(reason).then((ok: boolean) => {
          if (ok && AppLockCenter.grant(item.path)) {
            AppLockCenter.openHidden(open);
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
