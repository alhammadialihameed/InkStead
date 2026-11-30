// SPDX-License-Identifier: GPL-3.0-or-later

import { window } from '@kit.ArkUI';
import { deviceInfo } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { errorText } from '../core/CoreBridge';
import { LayerHost } from './LayerStack';
import { LockFaults } from './LockFaults';

/** LocalStorage key of LockPage: whether this window may show the quick note of a capture while locked. */
export const LOCK_SHOWS_CAPTURE: string = 'lockShowsCapture';

/**
 * The app lock's own window over one window of the app (UI-26). ArkUI draws sheets, dialogs and menus above the page,
 * so a lock screen in the page can't cover them, whether they opened before the lock or after it. A sub-window lies
 * over all of that window, and nothing under it has to close: unsaved text stays. LayerStack keeps each one until it
 * has really closed.
 *
 * What only a device can show: docs/release/app-lock-harmony-device.md.
 */
export class LockWindow implements LayerHost<window.Window> {
  private static count: number = 0;
  private stage: window.WindowStage;
  private main: window.Window;
  private storage: LocalStorage;
  private cover: window.Window | undefined = undefined;
  private follows: boolean = false;

  constructor(stage: window.WindowStage, main: window.Window, storage: LocalStorage) {
    this.stage = stage;
    this.main = main;
    this.storage = storage;
    main.on('windowSizeChange', () => {
      this.refit();
    });
    try {
      // On a 2-in-1 a free window also moves.
      main.on('windowRectChange', () => {
        this.refit();
      });
    } catch (e) {
      hilog.info(0x0000, 'Inkstead', 'app lock: no window moves here: %{public}s', errorText(e));
    }
  }

  /** A window that was made counts from then on, also when a later step fails: LayerStack closes it again. */
  async show(gone: () => void, made: (cover: window.Window) => void): Promise<window.Window> {
    LockFaults.check('window');
    LockWindow.count++;
    const cover = await this.stage.createSubWindow(`inkstead-lock-${LockWindow.count}`);
    made(cover);
    // Before it shows, so it can't go away unnoticed.
    cover.on('windowEvent', (event: window.WindowEventType) => {
      if (event === window.WindowEventType.WINDOW_DESTROYED) {
        if (this.cover === cover) {
          this.cover = undefined;
        }
        gone();
      }
    });
    await cover.loadContent('pages/LockPage', this.storage);
    this.follows = false;
    if (deviceInfo.sdkApiVersion >= 17) {
      this.follows = await LockWindow.can('follow', () => cover.setFollowParentWindowLayoutEnabled(true));
    }
    await this.fit(cover);
    await LockWindow.can('full screen', () => cover.setWindowLayoutFullScreen(true));
    // Its quick note doesn't show in the task view or in screenshots either.
    await LockWindow.can('privacy', () => cover.setWindowPrivacyMode(true));
    await cover.showWindow();
    this.cover = cover;
    // The window under it takes no touches or keys, and no other sub-window of the app comes above it.
    await LockWindow.can('modal', () => cover.setSubWindowModal(true));
    if (deviceInfo.sdkApiVersion >= 14) {
      await LockWindow.can('raise', () => cover.raiseToAppTop());
    }
    // The window may have changed size meanwhile.
    this.refit();
    return cover;
  }

  async hide(cover: window.Window): Promise<void> {
    try {
      await cover.destroyWindow();
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'app lock: its window could not close: %{public}s', errorText(e));
      throw new Error(errorText(e));
    }
    if (this.cover === cover) {
      this.cover = undefined;
    }
  }

  private refit(): void {
    const cover = this.cover;
    if (cover !== undefined) {
      this.fit(cover).catch((e: Error) => {
        hilog.warn(0x0000, 'Inkstead', 'app lock: sizing its window failed: %{public}s', errorText(e));
      });
    }
  }

  /** Over all of the app's window. */
  private async fit(cover: window.Window): Promise<void> {
    if (this.follows) {
      return;
    }
    const rect = this.main.getWindowProperties().windowRect;
    await cover.resize(rect.width, rect.height);
    // A sub-window's place is on the screen on a 2-in-1, and in the app's window elsewhere.
    const onScreen = deviceInfo.deviceType === '2in1';
    await cover.moveWindowTo(onScreen ? rect.left : 0, onScreen ? rect.top : 0);
  }

  /** Runs a step that not every device has. */
  private static async can(what: string, step: () => Promise<void>): Promise<boolean> {
    try {
      await step();
      return true;
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'app lock window: %{public}s: %{public}s', what, errorText(e));
      return false;
    }
  }
}
