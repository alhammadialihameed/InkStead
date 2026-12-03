// SPDX-License-Identifier: GPL-3.0-or-later

import { AppKeys, Breakpoints } from '../common/Breakpoints';
import { common } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { errorText } from '../core/CoreBridge';
import { inkToast } from '../design/SheetStyle';
import { ReminderScheduler } from '../tasks/ReminderScheduler';
import { Study } from './StudyCore';

/** True while focus mode is on, for the screens. */
export const FOCUS_KEY: string = 'inkstead.focusMode';

const TAG = 'Inkstead';

/**
 * Turning focus mode off: `end` ends the library's focus record, and `release` lets the reminders go. `release` always
 * runs, also when `end` throws, so reminders are never left held while the screen says focus is off. True when `end`
 * worked. Plain logic.
 */
export function focusOff(end: () => void, release: () => void): boolean {
  let ended = true;
  try {
    end();
  } catch (e) {
    hilog.warn(0x0000, TAG, 'focus end failed: %{public}s', errorText(e));
    ended = false;
  }
  try {
    release();
  } catch (e) {
    hilog.warn(0x0000, TAG, 'reminder release failed: %{public}s', errorText(e));
  }
  return ended;
}

/**
 * Focus mode (LRN-10) on HarmonyOS: the system bars go away, the screen stays on, the editors
 * hide their bars and panels, and task reminders wait until it ends. The core keeps a record per
 * device, so focus mode a crash left behind is ended on the next start. HarmonyOS does not let
 * apps change Do Not Disturb or pin the screen, so those settings are not offered here.
 */
export class FocusMode {
  private static context: common.UIAbilityContext | undefined = undefined;

  static active(): boolean {
    return AppStorage.get<boolean>(FOCUS_KEY) === true;
  }

  /** Flow 6 F3 (Ali, 26 Nov 2026): no Focus on phones; it is offered from 600 vp (or to leave it when it is on). */
  static offered(): boolean {
    return FocusMode.active() || !Breakpoints.isPhone(AppStorage.get<string>(AppKeys.BREAKPOINT) ?? Breakpoints.LG);
  }

  /** Ends a focus mode that a crash or a kill left behind. */
  static attach(context: common.UIAbilityContext): void {
    FocusMode.context = context;
    if (FocusMode.active()) {
      return;
    }
    try {
      const study = Study.of(context);
      if (study.focusStatus() !== null) {
        study.focusEnd();
        ReminderScheduler.release(context);
      }
    } catch (e) {
      hilog.warn(0x0000, TAG, 'focus restore failed: %{public}s', errorText(e));
    }
  }

  static toggle(): void {
    FocusMode.request(!FocusMode.active());
  }

  /**
   * Turns focus mode on or off. 'changed' when it did, 'same' when it already was, 'failed' when it couldn't: then
   * nothing changes, and a toast says so.
   */
  static request(on: boolean): string {
    const ctx = FocusMode.context;
    if (ctx === undefined) {
      return 'failed';
    }
    if (on === FocusMode.active()) {
      return 'same';
    }
    if (!on) {
      // Turning it off always ends it on this device and lets the reminders go, also when the record can't be ended.
      focusOff(() => Study.of(ctx).focusEnd(), () => ReminderScheduler.release(ctx));
      AppStorage.setOrCreate<boolean>(FOCUS_KEY, false);
      FocusMode.applyWindow(ctx, false);
      return 'changed';
    }
    try {
      Study.of(ctx).focusBegin(Date.now());
      ReminderScheduler.hold(ctx);
    } catch (e) {
      hilog.warn(0x0000, TAG, 'focus mode failed: %{public}s', errorText(e));
      inkToast({ message: $r('app.string.focus_failed') });
      return 'failed';
    }
    AppStorage.setOrCreate<boolean>(FOCUS_KEY, on);
    FocusMode.applyWindow(ctx, on);
    return 'changed';
  }

  private static applyWindow(context: common.UIAbilityContext, on: boolean): void {
    window.getLastWindow(context).then((win: window.Window) => {
      win.setWindowKeepScreenOn(on).catch((e: BusinessError) => {
        hilog.warn(0x0000, TAG, 'keep screen on failed: %{public}d', e.code);
      });
      win.setSpecificSystemBarEnabled('status', !on).catch((e: BusinessError) => {
        hilog.warn(0x0000, TAG, 'status bar failed: %{public}d', e.code);
      });
      win.setSpecificSystemBarEnabled('navigationIndicator', !on).catch((e: BusinessError) => {
        hilog.warn(0x0000, TAG, 'navigation bar failed: %{public}d', e.code);
      });
    }).catch((e: BusinessError) => {
      hilog.warn(0x0000, TAG, 'focus window failed: %{public}d', e.code);
    });
  }
}
