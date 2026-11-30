// SPDX-License-Identifier: GPL-3.0-or-later

import BuildProfile from 'BuildProfile';
import { common, Want } from '@kit.AbilityKit';
import { ComponentContent, window } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { errorText } from '../core/CoreBridge';
import { AppLockCenter, CoveredWindow } from './AppLockCenter';
import { CoverLoop } from './CoverLoop';
import { LayerStack } from './LayerStack';
import { LockFaults } from './LockFaults';
import { LockLayer, LockLayerParams } from './LockLayer';
import { LockWindow } from './LockWindow';

/** Gives a window of the app its covers. Apart from AppLockCenter, which the lock screens in them use. */
export class LockCovers {
  /** Call it once the window's page is loaded: before that, there is nothing to show a layer above. */
  static add(id: string, context: common.UIAbilityContext, stage: window.WindowStage, win: window.Window,
    storage: LocalStorage): void {
    const layers = new LayerStack<ComponentContent<LockLayerParams>>(new LockLayer(win));
    const layerLoop = new CoverLoop(layers);
    layers.onLost = () => {
      layerLoop.lost();
    };
    const windows = new LayerStack<window.Window>(new LockWindow(stage, win, storage));
    const windowLoop = new CoverLoop(windows);
    windows.onLost = () => {
      windowLoop.lost();
    };
    AppLockCenter.addWindow(new CoveredWindow(id, win, context, layerLoop, windowLoop, () => layers.raise()));
  }
}

/**
 * Tells AppLockCenter when the window stops and starts taking input and having the focus; call it before anything
 * else of the stage.
 */
export function watchInput(stage: window.WindowStage, id: string): void {
  try {
    stage.on('windowStageEvent', (event: window.WindowStageEventType) => {
      if (event === window.WindowStageEventType.PAUSED || event === window.WindowStageEventType.HIDDEN) {
        AppLockCenter.onPaused(id, true);
      } else if (event === window.WindowStageEventType.RESUMED || event === window.WindowStageEventType.SHOWN) {
        AppLockCenter.onPaused(id, false);
      } else if (event === window.WindowStageEventType.ACTIVE) {
        AppLockCenter.onActive(id, true);
      } else if (event === window.WindowStageEventType.INACTIVE) {
        AppLockCenter.onActive(id, false);
      }
    });
  } catch (e) {
    hilog.error(0x0000, 'Inkstead', 'app lock: the window events failed: %{public}s', errorText(e));
  }
}

/**
 * The device tests lock the app without its setting and without a PIN (`--ps applock.test on|capture|due|timed|off`,
 * with `--pi applock.clock <ms>` for the times away; see AppLockCenter.testLock), and make parts of it fail
 * (`--ps applock.fail layer,window,privacy`, and open, get, put and flush for the setting; see LockFaults). Debug
 * builds only.
 */
export function lockTestWant(want: Want): void {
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
