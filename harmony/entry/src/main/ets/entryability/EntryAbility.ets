// SPDX-License-Identifier: GPL-3.0-or-later

import BuildProfile from 'BuildProfile';
import { StudyReminder } from '../study/StudyReminder';
import { TipSession } from '../common/Onboarding';
import { AbilityConstant, Configuration, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { display, window } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppSettings, LanguageChoice } from '../common/AppSettings';
import { AppKeys, Breakpoints, windowDensity } from '../common/Breakpoints';
import { FoldState } from '../common/Folds';
import { DeviceSettings } from '../common/DeviceSettings';
import { CloudAuth } from '../core/CloudAuth';
import { cleanExports } from '../core/ExchangeFiles';
import { isOneNoteRedirect } from '../core/ImportOptions';
import { SyncCenter } from '../core/SyncCenter';
import { AppLockCenter } from '../encryption/AppLockCenter';
import { LockCovers, watchInput } from '../encryption/LockCovers';
import { LockFaults } from '../encryption/LockFaults';
import { LOCK_SHOWS_CAPTURE } from '../encryption/LockWindow';
import { EncryptionCenter } from '../encryption/EncryptionCenter';
import { IntentRouter } from '../capture/IntentRouter';
import { InkBlockSetup } from '../inkblock/InkBlockSetup';
import { DisplaySettings } from '../common/DisplaySettings';
import { LibraryLocation } from '../location/LibraryLocation';
import { ReminderScheduler } from '../tasks/ReminderScheduler';
import { WindowCenter } from '../workspace/WindowCenter';
import { CrashCenter } from '../crash/CrashCenter';
import { receiveSharedWebPage } from '../document/SharedWebPage';
import { InkMotion } from '../design/Motion';
import { HandwritingQueue } from '../search/HandwritingQueue';
import { PerfTrace } from '../perf/PerfTrace';
import { CanvasPrefs } from '../canvas/CanvasPrefs';
import { ScanSamples } from '../scan/ScanSamples';

const DOMAIN = 0x0000;
const TAG = 'Inkstead';

export default class EntryAbility extends UIAbility {
  /** The main window's own storage: its breakpoint (each window has its own; WindowAbility too). */
  private storage: LocalStorage = new LocalStorage();
  private win: window.Window | undefined = undefined;

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    // M9: crash reports and safe mode first, before the library opens (PLT-14).
    CrashCenter.start(this.context);
    cleanExports(this.context);
    // Performance runs (docs/perf/measuring.md): `aa start ... --pb demo.perf true`.
    PerfTrace.seedRequested = want.parameters?.['demo.perf'] === true;
    if (want.parameters?.['touch.record'] === true) {
      PerfTrace.recordTo = `${this.context.filesDir}/Touch recordings`;
    }
    // #182: the core's wet-ink path on or off for a measurement (`--pb coreWetInk true|false`); it has no
    // control in the app. Kept, like the setting it stands for, until set again.
    const coreWetInk = want.parameters?.['coreWetInk'];
    if (typeof coreWetInk === 'boolean') {
      CanvasPrefs.load(this.context);
      CanvasPrefs.set('coreWetInk', coreWetInk);
    }
    // M9: the extra windows know the main one is open (WindowAbility.onDestroy).
    WindowCenter.mainAlive = true;
    AppStorage.setOrCreate<number>(AppKeys.SYSTEM_COLOR_MODE,
      this.context.config.colorMode ?? ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT);
    // M9: before the theme, which e-ink mode overrides.
    DisplaySettings.init(this.context);
    AppSettings.init(this.context);
    this.testLanguage(want);
    this.storeColorMode(this.context.config.colorMode);
    DeviceSettings.init(this.context);
    this.route(want.uri);
    // M6: quick capture, shortcuts, inkstead:// links and reminder actions.
    IntentRouter.handle(want);
    // DOC-16: a web link shared from another app waits for the library's "Save this web page".
    receiveSharedWebPage(want);
    // M4: handwriting blocks in Markdown notes (MD-18).
    InkBlockSetup.register(this.context);
    // M9: with the app lock on, Inkstead starts locked (UI-26).
    AppLockCenter.start(this.context);
    // A test of a start while locked.
    this.testLock(want);
    // Reminders show no task text while the app lock is on: turning it on or off publishes them again.
    AppLockCenter.onTurned = () => {
      ReminderScheduler.sync(this.context);
    };
  }

  onDestroy(): void {
    WindowCenter.mainAlive = false;
  }

  /** The browser comes back with the OAuth redirect (SYN-29) while the app is running. */
  onNewWant(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    this.testLanguage(want);
    this.testLock(want);
    this.testScan(want);
    this.route(want.uri);
    IntentRouter.handle(want);
    receiveSharedWebPage(want);
  }

  /**
   * The device tests walk each flow in English and in Arabic (`--pb ui.language ar`, ohosTest GateSupport.ets): the
   * same as choosing it in Settings › Language, and kept until set again. Debug builds only: this ability is exported,
   * and the choice is saved and synced, so in a release build another app could change it.
   */
  private testLanguage(want: Want): void {
    if (!BuildProfile.DEBUG) {
      return;
    }
    const lang = want.parameters?.['ui.language'];
    if (lang !== 'system' && lang !== 'en' && lang !== 'nl' && lang !== 'ar') {
      return;
    }
    const choice: LanguageChoice = lang === 'ar' ? 'ar' : lang === 'nl' ? 'nl' : lang === 'en' ? 'en' : 'system';
    if (AppSettings.language() !== choice) {
      AppSettings.setLanguage(choice);
    }
  }

  /**
   * The device tests lock the app without its setting and without a PIN (`--ps applock.test on|capture|due|timed|off`;
   * see AppLockCenter.testLock) and make parts of it fail (`--ps applock.fail layer,window,privacy`; see LockFaults).
   * Debug builds only.
   */
  private testLock(want: Want): void {
    if (!BuildProfile.DEBUG) {
      return;
    }
    const fail = want.parameters?.['applock.fail'];
    if (typeof fail === 'string') {
      LockFaults.set(fail);
    }
    const lock = want.parameters?.['applock.test'];
    const clock = want.parameters?.['applock.clock'];
    if (lock === 'on' || lock === 'capture' || lock === 'due' || lock === 'timed' || lock === 'off') {
      AppLockCenter.testLock(lock, typeof clock === 'number' ? clock : undefined);
    }
  }

  /**
   * Flow 10's device test scans pictures from a folder instead of the camera (`--pb scan.samples <folder>`, debug
   * builds only): the scan view opens on them, as New › Scan would.
   */
  private testScan(want: Want): void {
    const folder = want.parameters?.['scan.samples'];
    if (typeof folder !== 'string' || folder.length === 0 || !ScanSamples.on) {
      return;
    }
    ScanSamples.set(folder);
    AppStorage.setOrCreate<string>('inkstead.scanFolder', '');
    AppStorage.setOrCreate<number>('inkstead.scanRequest', Date.now());
  }

  /** A OneNote sign-in goes to the import sheet (ORG-19), the others to sync (SYN-29). */
  private route(uri: string | undefined): void {
    if (isOneNoteRedirect(uri)) {
      AppStorage.setOrCreate<string>('inkstead.onenoteRedirect', uri ?? '');
      return;
    }
    CloudAuth.handleUri(this.context, uri);
  }

  /** The editors watch this key and save; then sync pauses. */
  onBackground(): void {
    AppStorage.setOrCreate<number>(AppKeys.BACKGROUND_AT, Date.now());
    // M9: the launch went well; it no longer counts towards safe mode (PLT-14).
    CrashCenter.onBackground();
    SyncCenter.onBackground();
    LibraryLocation.onBackground();
    // After the editors saved: "When you leave Inkstead" locks encrypted notes now (SYN-23).
    EncryptionCenter.onBackground();
    // M9: the app lock counts the time away (UI-26).
    AppLockCenter.onBackground();
    // Flow 5: handwriting is not read for search in the background.
    HandwritingQueue.shared().setBackground(true);
  }

  /**
   * Sync resumes (and rescans the folder), and the library watches this key and brings the index
   * up to date (files may have changed).
   */
  onForeground(): void {
    // Flow 11: each time the app comes to the front, one more contextual tip may show.
    TipSession.app.newOpen();
    // "Animation scale off" may have changed while the app was away (design/motion.md).
    InkMotion.readSystemScale(this.context);
    SyncCenter.onForeground();
    EncryptionCenter.onForeground();
    AppLockCenter.onForeground();
    // M8: a library in a cloud folder reads what the provider brought, now and every 30 s.
    LibraryLocation.onForeground(this.context);
    AppStorage.setOrCreate<number>(AppKeys.FOREGROUND_AT, Date.now());
    HandwritingQueue.shared().setBackground(false);
    // M6: tasks may have changed on another device; keep the next 25 reminders in step.
    ReminderScheduler.sync(this.context);
    // Flow 8: the daily study reminder, also when another device changed its time.
    StudyReminder.apply(this.context);
  }

  onConfigurationUpdate(config: Configuration): void {
    this.storeColorMode(config.colorMode);
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    watchInput(windowStage, '');
    windowStage.getMainWindow().then((win: window.Window) => {
      this.storeBreakpoint(win.getWindowProperties().windowRect.width, windowDensity(win));
      this.storeFolds(win);
      win.on('windowSizeChange', (size: window.Size) => {
        this.storeBreakpoint(size.width, windowDensity(win));
        this.storeFolds(win);
      });
      // A foldable opened, half folded or closed: the creases change without the window's size.
      if (display.isFoldable()) {
        display.on('foldStatusChange', () => this.storeFolds(win));
        display.on('foldDisplayModeChange', () => this.storeFolds(win));
      }
    }).catch((err: BusinessError) => {
      hilog.error(DOMAIN, TAG, 'getMainWindow failed: %{public}s', JSON.stringify(err));
    });

    // M8: a library in a picked folder needs its permission before Index opens the library.
    LibraryLocation.activateAtStart().finally(() => {
      windowStage.loadContent('pages/Index', this.storage, (err: BusinessError) => {
        if (err.code) {
          hilog.error(DOMAIN, TAG, 'loadContent failed: %{public}s', JSON.stringify(err));
        }
        // M9: the app lock covers the window, and the task view hides it while the lock is on (UI-26); until then
        // the lock screen in its page does. Only this window shows the quick note of a capture while locked.
        this.storage.setOrCreate<boolean>(LOCK_SHOWS_CAPTURE, true);
        this.win = windowStage.getMainWindowSync();
        LockCovers.add('', this.context, windowStage, this.win, this.storage);
      });
    });
  }

  onWindowStageDestroy(): void {
    if (this.win !== undefined) {
      AppLockCenter.removeWindow(this.win);
      this.win = undefined;
    }
  }

  /** The system mode, unless Settings forces Light or Dark (then the forced one). */
  private storeColorMode(mode: ConfigurationConstant.ColorMode | undefined): void {
    const system = mode ?? ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;
    if (AppSettings.theme() === 'system') {
      AppStorage.setOrCreate<number>(AppKeys.SYSTEM_COLOR_MODE, system);
    }
    AppStorage.setOrCreate<number>(AppKeys.COLOR_MODE, AppSettings.effectiveColorMode(system));
  }

  /**
   * The creases that split the window (docs/design-system/folds.md): on a half-folded screen, the crease region
   * in window vp; none on a flat, open or closed screen.
   */
  private storeFolds(win: window.Window): void {
    let state = new FoldState();
    try {
      if (display.isFoldable() && display.getFoldStatus() === display.FoldStatus.FOLD_STATUS_HALF_FOLDED) {
        const rect = win.getWindowProperties().windowRect;
        state = FoldState.fromCreases(display.getCurrentFoldCreaseRegion().creaseRects, rect.left, rect.top, rect.width,
          display.getDefaultDisplaySync().densityPixels);
      } else {
        state.windowWidth = win.getWindowProperties().windowRect.width / display.getDefaultDisplaySync().densityPixels;
      }
    } catch (e) {
      hilog.warn(DOMAIN, TAG, 'folds: %{public}s', JSON.stringify(e));
    }
    AppStorage.setOrCreate<string>(AppKeys.FOLDS, JSON.stringify(state));
  }

  /** Window sizes arrive in px; breakpoints are in vp. */
  private storeBreakpoint(widthPx: number, density: number): void {
    const bp = Breakpoints.fromWidth(widthPx / density);
    // The app-wide key stays for code outside the UI (it follows the main window); the screens read
    // their own window's (HDS sizes: a second window or a split screen has its own size).
    AppStorage.setOrCreate<string>(AppKeys.BREAKPOINT, bp);
    this.storage.setOrCreate<string>(AppKeys.BREAKPOINT, bp);
  }
}
