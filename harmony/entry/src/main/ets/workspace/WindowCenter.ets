// SPDX-License-Identifier: GPL-3.0-or-later

import { common, Want } from '@kit.AbilityKit';
import { BusinessError, deviceInfo } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { InkLibrary } from 'libinkstead_ohos.so';
import { savedWindows } from './WorkspaceStore';

/** Want parameters of a window: its id, and the item to open first. */
export const WINDOW_ID_KEY = 'inkstead.window';
export const WINDOW_PATH_KEY = 'inkstead.path';
export const WINDOW_PAGE_KEY = 'inkstead.page';
const WINDOW_ABILITY = 'WindowAbility';
const MAIN_ABILITY = 'EntryAbility';

/**
 * More than one Inkstead window on tablets and 2-in-1 devices (M9).
 *
 * Each extra window is an instance of WindowAbility, a UIAbility with the launch type
 * "specified": the AbilityStage (abilitystage/AppStage.ets) keys an instance by its window id, so
 * the same id brings back the same window and a new id makes a new one. A UIAbility instance is
 * what the system shows as a window of its own (split screen on a tablet, a free window on a
 * 2-in-1), with its own place in the task view; a sub-window (WindowStage.createSubWindow) only
 * floats inside the app's own window and goes when it does, so it is no second window. The
 * abilities run in one process and one ArkTS engine, so they share the open library.
 *
 * Each window keeps its own tabs in the core (setWindowWorkspace). The main window is EntryAbility
 * with the core's main workspace; the extra windows come back when the app starts again.
 */
export class WindowCenter {
  /** EntryAbility is alive: a WindowAbility that ends now was closed by the person. */
  static mainAlive: boolean = false;
  private static restored: boolean = false;

  /** Tablets and 2-in-1 devices show more than one window; phones don't. */
  static canOpen(): boolean {
    return deviceInfo.deviceType === 'tablet' || deviceInfo.deviceType === '2in1';
  }

  /** A new window id: letters and digits, as the core takes them. */
  static newId(): string {
    return `w${Date.now().toString(36)}${Math.floor(Math.random() * 1679616).toString(36)}`;
  }

  /** Opens `path` (or nothing, with '') in a window; a new one unless `window` is given. */
  static async open(context: common.UIAbilityContext, path: string, page: string = '',
    window: string = WindowCenter.newId()): Promise<boolean> {
    if (!WindowCenter.canOpen()) {
      return false;
    }
    const want: Want = {
      bundleName: context.abilityInfo.bundleName,
      abilityName: WINDOW_ABILITY,
      parameters: {
        'inkstead.window': window,
        'inkstead.path': path,
        'inkstead.page': page
      }
    };
    try {
      await context.startAbility(want);
      return true;
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'opening a window failed: %{public}d', (e as BusinessError).code);
      return false;
    }
  }

  /** Brings the main window to the front (its library). */
  static showMain(context: common.UIAbilityContext): void {
    const want: Want = { bundleName: context.abilityInfo.bundleName, abilityName: MAIN_ABILITY };
    context.startAbility(want).catch((e: BusinessError) => {
      hilog.warn(0x0000, 'Inkstead', 'showing the main window failed: %{public}d', e.code);
    });
  }

  /** Once per start of the app: opens the windows that were open last time, with their tabs. */
  static restore(context: common.UIAbilityContext, lib: InkLibrary): void {
    if (WindowCenter.restored || !WindowCenter.canOpen()) {
      return;
    }
    WindowCenter.restored = true;
    for (const window of savedWindows(lib)) {
      WindowCenter.open(context, '', '', window);
    }
  }

  /** The window id a want asks for; '' for none. */
  static idOf(want: Want): string {
    const id = want.parameters?.[WINDOW_ID_KEY];
    return typeof id === 'string' ? id : '';
  }

  static param(want: Want, key: string): string {
    const value = want.parameters?.[key];
    return typeof value === 'string' ? value : '';
  }
}
