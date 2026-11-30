// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { AppLockCenter, CoveredWindow } from './AppLockCenter';
import { CoverLoop } from './CoverLoop';
import { LockLayer } from './LockLayer';
import { LockWindow } from './LockWindow';

/** Gives a window of the app its covers. Apart from AppLockCenter, which the lock screens in them use. */
export class LockCovers {
  /** Call it once the window's page is loaded: before that, there is nothing to show a layer above. */
  static add(context: common.UIAbilityContext, stage: window.WindowStage, win: window.Window,
    storage: LocalStorage): void {
    const layer = new LockLayer(win);
    const lockWindow = new LockWindow(stage, win, storage);
    const windowLoop = new CoverLoop(lockWindow);
    lockWindow.onLost = () => {
      windowLoop.lost();
    };
    AppLockCenter.addWindow(new CoveredWindow(win, context, new CoverLoop(layer), windowLoop, () => layer.raise()));
  }
}
