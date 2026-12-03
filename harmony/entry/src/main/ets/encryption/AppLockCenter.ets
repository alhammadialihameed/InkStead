// SPDX-License-Identifier: GPL-3.0-or-later

import BuildProfile from 'BuildProfile';
import { common } from '@kit.AbilityKit';
import { systemDateTime } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { userAuth } from '@kit.UserAuthenticationKit';
import { window } from '@kit.ArkUI';
import { AppLock, InkLibrary, LibraryItem } from 'libinkstead_ohos.so';
import { appLibrary, appLockRules, errorText, isLibraryOpen, libraryHasLocks } from '../core/CoreBridge';
import { normItem } from '../core/LibraryApi';
import { inkToast } from '../design/SheetStyle';
import { Motion } from '../design/Tokens';
import {
  accessOf,
  APP_COVERED_KEY,
  APP_LOCK_SETTING_KEY,
  APP_LOCK_STATE_KEY,
  AppLockRules,
  defaultAppLock,
  LOCKED_CAPTURE_KEY,
  NotebookAccess,
  PrivacyReasons,
  startsLocked,
  UNSAVED_QUICK_KEY,
  WINDOW_PRIVACY_KEY,
  weakensAppLock
} from './AppLockModel';
import { CoverLoop } from './CoverLoop';
import { PrivacyCover } from './PrivacyCover';
import { EncryptionCenter } from './EncryptionCenter';
import { LockPreferences } from './LockPreferences';
import { LockChange, LockSetting } from './LockSetting';
import { PromptWait, SettingCheck } from './PromptWait';
import { QuickNote, UnsavedQuickNotes } from './QuickNote';
import { WindowPrivacy } from './PrivateView';
import { LockState, WindowPlace } from './LockState';
import { UNKNOWN_TIME, WindowTimes } from './WindowTimes';

// The app's side of the app lock (UI-26) and locked notebooks (PAG-25) of M9: the setting on this
// device, whether the app is locked, the system's check (User Authentication Kit: face or
// fingerprint, with the lock screen PIN as the way back), the task view's privacy mode, and the
// calls on locked notebooks. Inkstead keeps no secret for the check.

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

/** Stands for a locked notebook that is being opened, in no window yet. */
const OPENING = '*';

/** How often quick notes that could not be saved are saved again, and privacy mode that failed is tried again. */
const SAVE_AGAIN_MS = 5000;

/** A window of the app and what covers it. */
export class CoveredWindow {
  /** '' for the main window, else its window id. */
  id: string;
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

  constructor(id: string, win: window.Window, context: common.UIAbilityContext, layer: CoverLoop,
    lockWindow: CoverLoop, raise: () => Promise<void>) {
    this.id = id;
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
  private static rules: AppLockRules = appLockRules();
  /** The setting as it is saved on this device; undefined before start(). */
  private static saved: LockSetting | undefined = undefined;
  private static locked: boolean = false;
  /** M9: every window of the app (the main one and the extra windows). */
  private static wins: CoveredWindow[] = [];
  private static times: WindowTimes = new WindowTimes();
  /** Windows that are shown but take no input, as in the task view (WindowStage PAUSED). */
  private static paused: Set<string> = new Set();
  /** Windows that have the focus (WindowStage ACTIVE). */
  private static active: Set<string> = new Set();
  /** Locked by a device test (testLock): nothing asks for the face, finger or PIN, which UiTest can't give. */
  private static tested: boolean = false;
  /** A device test lets a quick note over its lock (testLock). */
  private static testedCapture: boolean = false;
  /** A device test's lock comes on at the next check, as when the time away is over right then (testLock). */
  private static testDue: boolean = false;
  /** A device test's setting for the times away, and how far it moved their clock (testLock). */
  private static testTimed: AppLock | undefined = undefined;
  private static testClockMs: number = 0;
  private static privacy: boolean = false;
  /** The system's prompt came up for this lock; after that only the button asks. */
  private static asked: boolean = false;
  private static retry: number = -1;
  private static privacyRetry: number = -1;
  /** The quick note that shows over the lock. */
  private static quick: QuickNote | undefined = undefined;
  private static quickCount: number = 0;
  private static unsaved: UnsavedQuickNotes = new UnsavedQuickNotes(SAVE_AGAIN_MS);
  private static reasons: PrivacyReasons = new PrivacyReasons();
  /** The system's prompt while it is up. */
  private static prompt: userAuth.UserAuthInstance | undefined = undefined;
  private static promptWait: PromptWait | undefined = undefined;
  /** A change of the setting that waits for the system's prompt. */
  private static settingCheck: SettingCheck = new SettingCheck((wait: PromptWait) => AppLockCenter.endWait(wait));
  /** Called when the lock is turned on or off (EntryAbility: the reminders are published again in their new look). */
  static onTurned: (() => void) | undefined = undefined;

  /**
   * When a window is made ('' for the main one), before anything of it shows. The first one reads the setting; with
   * the lock on, the app starts locked, also when a window comes while none is in front. One that comes while another
   * is in front joins it as it is, unless it was open before and has been away too long.
   */
  static start(context: common.UIAbilityContext, id: string = ''): void {
    if (AppLockCenter.context !== undefined && AppLockCenter.times.anyInFront()) {
      AppLockCenter.lockIfDue(id);
      return;
    }
    AppLockCenter.context = context;
    AppLockCenter.rules = appLockRules();
    if (AppLockCenter.saved === undefined) {
      AppLockCenter.saved = new LockSetting(new LockPreferences(context), AppLockCenter.rules);
      AppLockCenter.saved.onChange = (was: AppLock) => AppLockCenter.settingChanged(was);
      AppLockCenter.saved.onLateOn = () => {
        AppLockCenter.tested = false;
        AppLockCenter.setLocked(true);
      };
    }
    // A read error counts as off, as before; that is open before release.
    AppLockCenter.saved.read();
    LockState.onLayer = () => {
      AppLockCenter.wins.forEach((w: CoveredWindow) => {
        w.raise();
      });
    };
    LockState.lockIfDue = (where?: Object) => {
      if (BuildProfile.DEBUG && AppLockCenter.testDue) {
        AppLockCenter.testLock('on');
      }
      const w = where === undefined ? undefined : AppLockCenter.windowOf(where);
      if (w !== undefined) {
        AppLockCenter.lockIfDue(w.id);
      } else if (AppLockCenter.isLockedNow()) {
        AppLockCenter.lock();
      }
    };
    AppLockCenter.unsaved.onChange = () => bump(UNSAVED_QUICK_KEY);
    LockState.inFront = (where: Object) => AppLockCenter.placeOf(where);
    LockState.onDropped = () => inkToast({ message: $r('app.string.toast_failed'), duration: Motion.toastHold });
    AppLockCenter.setLocked(startsLocked(AppLockCenter.locked, AppLockCenter.rules, AppLockCenter.value()));
    AppLockCenter.updatePrivacy();
  }

  /** The one place that locks and unlocks: the lock screens, their windows and what waits all follow it. */
  private static setLocked(locked: boolean): void {
    if (locked && !AppLockCenter.locked) {
      AppLockCenter.asked = false;
    }
    if (!locked && AppLockCenter.locked) {
      AppLockCenter.times.unlocked(AppLockCenter.clock());
    }
    AppLockCenter.locked = locked;
    AppLockCenter.markUsed();
    // A quick note shown while locked goes with each lock and with the unlock, as on iPad.
    AppLockCenter.showQuickNote(undefined);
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

  /**
   * With the lock on, each window is covered from when it is left, also while another one is in use. So a return that
   * locks never shows it first.
   */
  private static covers(w: CoveredWindow): boolean {
    return AppLockCenter.locked || (AppLockCenter.timed().on && !AppLockCenter.times.isInFront(w.id));
  }

  /**
   * A window with a recovery code or a locked notebook that privacy mode doesn't hide is also covered while it isn't
   * active, with the sheets in it, because recent apps could show it. Only with the layer, which is in that window:
   * the lock's own window could take the focus, and then this one would never be active again.
   */
  private static coversLayer(w: CoveredWindow): boolean {
    return AppLockCenter.covers(w) ||
      (AppLockCenter.reasons.inWindow(w.id) && !w.privacy.isOpen() && !AppLockCenter.isActive(w.id));
  }

  /** The setting that the times away count with: the saved one, or a device test's. */
  private static timed(): AppLock {
    const test = BuildProfile.DEBUG && !AppLockCenter.value().on ? AppLockCenter.testTimed : undefined;
    return test ?? AppLockCenter.value();
  }

  /** The time since the device started, in ms, also while it slept. Nobody can set it back. */
  private static clock(): number {
    try {
      const now = systemDateTime.getUptime(systemDateTime.TimeType.STARTUP, false);
      return BuildProfile.DEBUG ? now + AppLockCenter.testClockMs : now;
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'app lock: no time: %{public}s', errorText(e));
      return UNKNOWN_TIME;
    }
  }

  /** Whether a window that went away at `since` is away too long. A time that isn't known counts as too long. */
  private static isDue(since: number): boolean {
    const now = AppLockCenter.clock();
    const left = since === UNKNOWN_TIME || now === UNKNOWN_TIME ? null : since;
    return AppLockCenter.rules.locksOnReturn(AppLockCenter.timed(), left, now);
  }

  /** The lock comes on because a time away is over: for every window. */
  private static lock(): void {
    // A test can only take off a lock that its own setting made.
    AppLockCenter.tested = BuildProfile.DEBUG && AppLockCenter.testTimed !== undefined && !AppLockCenter.value().on;
    AppLockCenter.testedCapture = false;
    AppLockCenter.setLocked(true);
  }

  /** The window of an ability's context. */
  private static windowOf(where: Object): CoveredWindow | undefined {
    const known = AppLockCenter.wins.find((w: CoveredWindow) => w.context === where);
    if (known !== undefined) {
      return known;
    }
    // The context can be another object for the same ability.
    let own = -1;
    try {
      own = (where as common.UIAbilityContext).windowStage.getMainWindowSync().getWindowProperties().id;
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'app lock: no window for this screen: %{public}s', errorText(e));
      return undefined;
    }
    return AppLockCenter.wins.find((w: CoveredWindow) => {
      try {
        return w.win.getWindowProperties().id === own;
      } catch (e) {
        // That one is going away. It doesn't stop the others from being found.
        return false;
      }
    });
  }

  private static placeOf(where: Object): WindowPlace {
    const w = AppLockCenter.windowOf(where);
    if (w === undefined) {
      return WindowPlace.GONE;
    }
    return AppLockCenter.times.isInFront(w.id) && !AppLockCenter.paused.has(w.id) ? WindowPlace.FRONT :
      WindowPlace.BEHIND;
  }

  /** Both covers of each window, or none. One that could not be shown or closed is tried again until it is. */
  private static updateCovers(): void {
    AppStorage.setOrCreate<boolean>(APP_COVERED_KEY,
      AppLockCenter.locked || (AppLockCenter.timed().on && !AppLockCenter.times.anyInFront()));
    AppLockCenter.wins.forEach((w: CoveredWindow) => {
      const both = [w.layer.want(AppLockCenter.coversLayer(w)), w.window.want(AppLockCenter.covers(w))];
      Promise.all(both).then(() => AppLockCenter.checkCovers());
    });
  }

  private static checkCovers(): void {
    const wrong = AppLockCenter.wins.some((w: CoveredWindow) =>
      !w.layer.isDone(AppLockCenter.coversLayer(w)) || !w.window.isDone(AppLockCenter.covers(w)));
    clearTimeout(AppLockCenter.retry);
    if (wrong) {
      hilog.error(0x0000, 'Inkstead', 'app lock: a cover could not be shown or closed');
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
    // Not while one of them is still opening for the first time.
    if (AppLockCenter.locked && w.used && !w.layer.isOpen() && !w.window.isOpen() && w.layer.isFailing() &&
      w.window.isFailing()) {
      w.context.moveAbilityToBackground().catch((e: Error) => {
        hilog.error(0x0000, 'Inkstead', 'app lock: hiding Inkstead failed: %{public}s', errorText(e));
      });
    }
  }

  /** The quick note of a capture while locked (none to close it): the main window's lock window shows it, alone. */
  static showQuickNote(note: QuickNote | undefined): void {
    const before = AppLockCenter.quick;
    AppLockCenter.quick = note;
    if (before !== undefined && before !== note && !before.save()) {
      AppLockCenter.unsaved.keep(before);
    }
    AppLockCenter.quickCount++;
    AppStorage.setOrCreate<number>(LOCKED_CAPTURE_KEY, note === undefined ? 0 : AppLockCenter.quickCount);
  }

  static quickNote(): QuickNote | undefined {
    return AppLockCenter.quick;
  }

  static capturing(): boolean {
    return AppLockCenter.quick !== undefined;
  }

  /** Quick notes whose text couldn't be saved. Show them only while Inkstead is unlocked. */
  static unsavedQuickNotes(): string[] {
    return AppLockCenter.locked ? [] : AppLockCenter.unsaved.texts();
  }

  /** Saves them again now. True when none is left. */
  static saveQuickNotes(): boolean {
    return AppLockCenter.unsaved.save(true);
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

  /** The window's stage is gone. Its time away goes on, so it still counts if a window with this id comes back. */
  static removeWindow(win: window.Window): void {
    const gone = AppLockCenter.wins.find((w: CoveredWindow) => w.win === win);
    AppLockCenter.wins = AppLockCenter.wins.filter((w: CoveredWindow) => w.win !== win);
    if (gone !== undefined && !AppLockCenter.wins.some((w: CoveredWindow) => w.id === gone.id)) {
      AppLockCenter.times.close(gone.id, AppLockCenter.clock());
      AppLockCenter.paused.delete(gone.id);
      AppLockCenter.active.delete(gone.id);
      AppLockCenter.reasons.closed(gone.id);
      AppLockCenter.updatePrivacy();
    }
    // What waited for it can't open any more.
    LockState.wake();
  }

  static value(): AppLock {
    return AppLockCenter.saved?.value() ?? defaultAppLock();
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
    return AppLockCenter.locked ||
      AppLockCenter.times.anyDue((since: number) => AppLockCenter.isDue(since));
  }

  static capturesWhileLocked(): boolean {
    if (BuildProfile.DEBUG && AppLockCenter.tested) {
      return AppLockCenter.testedCapture;
    }
    return AppLockCenter.rules.capturesWhileLocked(AppLockCenter.value());
  }

  /** The saved setting changed. */
  private static settingChanged(was: AppLock): void {
    AppLockCenter.updateCovers();
    AppLockCenter.updatePrivacy();
    bump(APP_LOCK_SETTING_KEY);
    if (AppLockCenter.value().on !== was.on) {
      AppLockCenter.onTurned?.();
    }
  }

  /**
   * Changes the setting with `edit` once that is really saved. A change that weakens the lock (off, later, quick
   * capture while locked) first asks for the device's own unlock. Unless it is 'saved', nothing changed.
   */
  static async change(edit: (now: AppLock) => AppLock, reason: string, owner: Object): Promise<LockChange> {
    const saved = AppLockCenter.saved;
    if (saved === undefined) {
      return 'failed';
    }
    // An older change whose prompt never answered ends as not changed, so this one gets its turn.
    AppLockCenter.settingCheck.changeAsked();
    return saved.change(edit, async (now: AppLock, next: AppLock): Promise<boolean> =>
      !weakensAppLock(now, next) || await AppLockCenter.settingCheck.ask(owner, () => AppLockCenter.startCheck(reason)));
  }

  /** Turns the lock on after one check, so nobody locks themselves out, and once that is really saved. */
  static async turnOn(reason: string, owner: Object): Promise<LockChange> {
    const saved = AppLockCenter.saved;
    if (saved === undefined) {
      return 'failed';
    }
    AppLockCenter.settingCheck.changeAsked();
    return saved.change((now: AppLock): AppLock => {
      const next: AppLock = { on: true, afterMinutes: now.afterMinutes, quickCapture: now.quickCapture };
      return next;
    }, async (): Promise<boolean> => AppLockCenter.available() &&
      await AppLockCenter.settingCheck.ask(owner, () => AppLockCenter.startCheck(reason)));
  }

  /** The screen that asked for a change is gone: if its change still waits for the prompt, it isn't made. */
  static settingScreenGone(owner: Object): void {
    AppLockCenter.settingCheck.gone(owner);
  }

  // Coming and going (EntryAbility with '', and each WindowAbility with its window id)

  static onBackground(id: string = ''): void {
    AppLockCenter.times.leave(id, AppLockCenter.clock());
    bump(WINDOW_PRIVACY_KEY);
    AppLockCenter.saved?.settle();
    AppLockCenter.updateCovers();
  }

  static onForeground(id: string = ''): void {
    // Its time is checked first, and ends only after that. While locked, the lock stays on.
    AppLockCenter.times.enter(id, (since: number) => AppLockCenter.isDue(since), () => AppLockCenter.lock());
    AppLockCenter.paused.delete(id);
    bump(WINDOW_PRIVACY_KEY);
    if (AppLockCenter.locked) {
      // The lock screens ask now, if none could before.
      bump(APP_LOCK_STATE_KEY);
    }
    AppLockCenter.updateCovers();
    AppLockCenter.updatePrivacy();
    LockState.wake();
  }

  /** The window's stage started or stopped taking input (PAUSED, for example in the task view). */
  static onPaused(id: string, paused: boolean): void {
    if (paused) {
      AppLockCenter.paused.add(id);
    } else {
      AppLockCenter.paused.delete(id);
      LockState.wake();
    }
    AppLockCenter.privacyChanged();
  }

  /**
   * Locks every window when this one's time away is over, and changes no time: only its return ends it. Also called by
   * Index before a launch's intent runs, since a new want can arrive before the window is back in front.
   */
  static lockIfDue(id: string): void {
    if (!AppLockCenter.locked && AppLockCenter.times.due(id, (since: number) => AppLockCenter.isDue(since))) {
      AppLockCenter.lock();
    }
  }

  /**
   * The device tests' lock (EntryAbility `applock.test`, debug builds only), without changing the setting: 'on',
   * 'capture' (on, and a quick note may show over it), 'due' (on at the next check), 'timed' (while the setting is off,
   * the times away count as with Lock after 5 minutes) or 'off'. `clockMs` moves the clock of the times away. It can
   * only take off a lock that it made itself, never one that the person's own setting made.
   */
  static testLock(step: string, clockMs: number = AppLockCenter.testClockMs): void {
    if (!BuildProfile.DEBUG) {
      return;
    }
    AppLockCenter.testClockMs = clockMs;
    AppLockCenter.testDue = step === 'due' && !AppLockCenter.locked;
    if (step === 'timed') {
      AppLockCenter.testTimed = { on: true, afterMinutes: 5, quickCapture: false };
      AppLockCenter.updateCovers();
    } else if (step === 'off') {
      AppLockCenter.testTimed = undefined;
      AppLockCenter.testClockMs = 0;
      AppLockCenter.updateCovers();
    }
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
    AppLockCenter.reasons.lockedNotebook(window, open);
    AppLockCenter.updatePrivacy();
  }

  /**
   * A secret (the recovery code) is on screen, or no longer: while one is, the recent-apps snapshot and screenshots
   * show nothing of Inkstead (security check, 27 Nov 2026). PrivateGate decides when it may show. `where` is the
   * context of its window's ability.
   */
  static showingSecret(shown: boolean, where: Object): Promise<void> {
    return AppLockCenter.secretIn(AppLockCenter.windowOf(where)?.id ?? '', shown);
  }

  private static secretIn(window: string, shown: boolean): Promise<void> {
    AppLockCenter.reasons.secret(window, shown);
    AppLockCenter.updateCovers();
    return AppLockCenter.updatePrivacy();
  }

  /** For PrivateGate: whether the window of this context is hidden in the task view and screenshots, and active. */
  static privacyOf(where: Object): WindowPrivacy {
    const now = new WindowPrivacy();
    const w = AppLockCenter.windowOf(where);
    if (w === undefined) {
      // Not known: it counts as not hidden and not active.
      now.settled = true;
      return now;
    }
    now.hidden = w.privacy.isOpen();
    now.settled = w.privacy.hasGivenUp();
    now.active = AppLockCenter.isActive(w.id);
    return now;
  }

  private static isActive(id: string): boolean {
    return AppLockCenter.active.has(id) && AppLockCenter.times.isInFront(id) && !AppLockCenter.paused.has(id);
  }

  /** The window's stage got or lost the focus. */
  static onActive(id: string, active: boolean): void {
    if (active) {
      AppLockCenter.active.add(id);
    } else {
      AppLockCenter.active.delete(id);
    }
    AppLockCenter.privacyChanged();
  }

  /** The private screens first, then the covers: the covers need more time. */
  private static privacyChanged(): void {
    bump(WINDOW_PRIVACY_KEY);
    AppLockCenter.updateCovers();
  }

  /** openHidden is opening one now: it already waited. */
  private static opening: boolean = false;

  private static hidden(): boolean {
    return AppLockCenter.opening || AppLockCenter.wins.every((w: CoveredWindow) => w.privacy.isOpen());
  }

  /** Opens a locked notebook once the task view and screenshots hide Inkstead, or each try to hide it failed. */
  private static async openHidden(open: () => void): Promise<void> {
    await AppLockCenter.secretIn(OPENING, true);
    try {
      // The check can end after the app lock came on.
      await LockState.afterUnlock(() => {
        AppLockCenter.opening = true;
        try {
          open();
        } finally {
          AppLockCenter.opening = false;
        }
      });
    } finally {
      // From here on, the tab that shows the notebook keeps Inkstead hidden.
      AppLockCenter.secretIn(OPENING, false);
    }
  }

  /**
   * The task view and screenshots show nothing of Inkstead while the lock is on, it is locked, a locked notebook is
   * open or a secret shows: while any of them does, so one that ends doesn't show what another still hides. What
   * failed is tried again here, also when Inkstead comes back to the front.
   */
  private static async updatePrivacy(): Promise<void> {
    LockState.setHidesNames(AppLockCenter.value().on);
    AppLockCenter.privacy = AppLockCenter.reasons.hides(AppLockCenter.rules, AppLockCenter.value());
    const hide = AppLockCenter.privacy;
    const wins = AppLockCenter.wins.map((w: CoveredWindow) => w.privacy.want(hide).then(() =>
      AppLockCenter.privacyChanged()));
    await Promise.all(wins);
    if (AppLockCenter.wins.some((w: CoveredWindow) => w.privacy.isOpen() !== AppLockCenter.privacy)) {
      hilog.error(0x0000, 'Inkstead', 'app lock: privacy mode failed');
      clearTimeout(AppLockCenter.privacyRetry);
      AppLockCenter.privacyRetry = setTimeout(() => AppLockCenter.updatePrivacy(), SAVE_AGAIN_MS);
    }
  }

  /** The prompt when a lock screen shows: once per lock, in front, and not over the quick note. */
  static askOnce(reason: string): void {
    if (!AppLockCenter.locked || AppLockCenter.asked || AppLockCenter.capturing() ||
      !AppLockCenter.times.anyInFront()) {
      return;
    }
    AppLockCenter.asked = true;
    AppLockCenter.unlock(reason);
  }

  /**
   * The lock screen's button. Cancelled or failed, it stays locked, and the button asks again. That also ends the wait
   * for a prompt that the system took away without a result, so the person can always try again.
   */
  static async unlock(reason: string): Promise<void> {
    if (!AppLockCenter.locked || AppLockCenter.tested) {
      return;
    }
    AppLockCenter.cancelCheck();
    if (await AppLockCenter.check(reason) && AppLockCenter.locked) {
      AppLockCenter.setLocked(false);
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
    return AppLockCenter.startCheck(title).passed;
  }

  /** The system's prompt, with its wait. */
  private static startCheck(title: string): PromptWait {
    const wait = new PromptWait();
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
        wait.result(ok);
      }));
      AppLockCenter.prompt = instance;
      AppLockCenter.promptWait = wait;
      instance.start();
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'app lock: check failed: %{public}s', errorText(e));
      wait.cancel();
    }
    return wait;
  }

  /** Ends `wait`, and takes its prompt away if it's still the one shown. */
  private static endWait(wait: PromptWait): void {
    if (AppLockCenter.promptWait === wait) {
      AppLockCenter.cancelCheck();
    }
    wait.cancel();
  }

  /** Takes the system's prompt away: a quick capture shows its note over the lock screen instead. */
  static cancelCheck(): void {
    const prompt = AppLockCenter.prompt;
    if (prompt === undefined) {
      return;
    }
    AppLockCenter.prompt = undefined;
    // Its wait ends here, whether the system reports the cancel or not. A result that still comes counts no more.
    AppLockCenter.promptWait?.cancel();
    try {
      prompt.cancel();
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
