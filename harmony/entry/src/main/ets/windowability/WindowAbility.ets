// SPDX-License-Identifier: GPL-3.0-or-later

import { AbilityConstant, UIAbility, Want } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { display, window } from '@kit.ArkUI';
import { AppKeys, Breakpoints, windowDensity } from '../common/Breakpoints';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppSettings } from '../common/AppSettings';
import { DeviceSettings } from '../common/DeviceSettings';
import { DisplaySettings } from '../common/DisplaySettings';
import { appLibrary, isLibraryOpen } from '../core/CoreBridge';
import { cleanExports } from '../core/ExchangeFiles';
import { AppLockCenter } from '../encryption/AppLockCenter';
import { LockCovers, watchInput } from '../encryption/LockCovers';
import { WINDOW_PAGE_KEY, WINDOW_PATH_KEY, WindowCenter } from '../workspace/WindowCenter';
import { forgetWindow } from '../workspace/WorkspaceStore';

/** LocalStorage keys of WindowPage. */
export const WINDOW_STORAGE_ID = 'windowId';
export const WINDOW_STORAGE_REQUEST = 'windowRequest';

/**
 * M9: a second (third, ...) Inkstead window on a tablet or a 2-in-1 device: tabs of its own over
 * the shared library. See WindowCenter for why this is a UIAbility instance.
 */
export default class WindowAbility extends UIAbility {
  private storage: LocalStorage = new LocalStorage();
  private windowId: string = '';
  private win: window.Window | undefined = undefined;
  private requests: number = 0;

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    // Started on its own (the system brought the window back without the main one): the
    // settings the main ability reads at start.
    if (!AppStorage.has('inkstead.colorMode')) {
      DisplaySettings.init(this.context);
      AppSettings.init(this.context);
      DeviceSettings.init(this.context);
    }
    cleanExports(this.context);
    this.windowId = WindowCenter.idOf(want);
    if (this.windowId.length === 0) {
      this.windowId = WindowCenter.newId();
    }
    // Also when the system brings this window back without the main one: it starts locked too (UI-26).
    AppLockCenter.start(this.context, this.windowId);
    this.storage.setOrCreate<string>(WINDOW_STORAGE_ID, this.windowId);
    this.take(want);
  }

  /** The same window asked for again, maybe with another item. */
  onNewWant(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    this.take(want);
  }

  /** An item to open: "path|page|n", n so that the same item asked twice still counts. */
  private take(want: Want): void {
    const path = WindowCenter.param(want, WINDOW_PATH_KEY);
    if (path.length === 0) {
      return;
    }
    this.requests++;
    const page = WindowCenter.param(want, WINDOW_PAGE_KEY);
    this.storage.setOrCreate<string>(WINDOW_STORAGE_REQUEST, `${path}|${page}|${this.requests}`);
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    watchInput(windowStage, this.windowId);
    windowStage.getMainWindow().then((win: window.Window) => {
      // HDS sizes: this window's own breakpoint, from its own width (not the main window's).
      this.storeBreakpoint(win.getWindowProperties().windowRect.width, windowDensity(win));
      win.on('windowSizeChange', (size: window.Size) => this.storeBreakpoint(size.width, windowDensity(win)));
    }).catch((err: BusinessError) => {
      hilog.error(0x0000, 'Inkstead', 'getMainWindow failed: %{public}s', JSON.stringify(err));
    });
    windowStage.loadContent('pages/WindowPage', this.storage, (err: BusinessError) => {
      if (err.code) {
        hilog.error(0x0000, 'Inkstead', 'loadContent failed: %{public}s', JSON.stringify(err));
      }
      // The app lock covers this window too (UI-26); until then the lock screen in its page does.
      this.win = windowStage.getMainWindowSync();
      LockCovers.add(this.windowId, this.context, windowStage, this.win, this.storage);
    });
  }

  /** Window sizes arrive in px; breakpoints are in vp. */
  private storeBreakpoint(widthPx: number, density: number): void {
    this.storage.setOrCreate<string>(AppKeys.BREAKPOINT, Breakpoints.fromWidth(widthPx / density));
  }

  /** The time away counts while no Inkstead window is in front, so a return to this one can lock too. */
  onForeground(): void {
    AppLockCenter.onForeground(this.windowId);
  }

  onBackground(): void {
    AppLockCenter.onBackground(this.windowId);
  }

  onWindowStageDestroy(): void {
    if (this.win !== undefined) {
      AppLockCenter.removeWindow(this.win);
      this.win = undefined;
    }
  }

  /**
   * The person closed the window while the app stays open: its tabs are forgotten. When the whole
   * app ends, the main ability goes first and the window comes back at the next start.
   */
  onDestroy(): void {
    if (WindowCenter.mainAlive && isLibraryOpen()) {
      forgetWindow(appLibrary(this.context), this.windowId);
    }
  }
}
