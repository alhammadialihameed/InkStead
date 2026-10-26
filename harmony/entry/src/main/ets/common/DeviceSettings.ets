// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { hilog } from '@kit.PerformanceAnalysisKit';

/** PEN-04 "Draw with finger". */
export type FingerDrawing = 'auto' | 'always' | 'never';

/**
 * Settings that stay on this device (app preferences, not the library): finger drawing and
 * whether a pen has been seen. Falls back to defaults in memory when preferences fail.
 */
export class DeviceSettings {
  private static store: preferences.Preferences | undefined = undefined;
  private static fingerMode: FingerDrawing = 'auto';
  private static seenPen: boolean = false;

  static init(context: common.UIAbilityContext): void {
    try {
      const store = preferences.getPreferencesSync(context, { name: 'device' });
      DeviceSettings.store = store;
      const mode = store.getSync('pen.fingerDrawing', 'auto') as string;
      DeviceSettings.fingerMode = mode === 'always' || mode === 'never' ? mode as FingerDrawing : 'auto';
      DeviceSettings.seenPen = store.getSync('pen.seen', false) as boolean;
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'preferences unavailable: %{public}s', JSON.stringify(e));
    }
  }

  static fingerDrawing(): FingerDrawing {
    return DeviceSettings.fingerMode;
  }

  static setFingerDrawing(mode: FingerDrawing): void {
    DeviceSettings.fingerMode = mode;
    DeviceSettings.write('pen.fingerDrawing', mode);
  }

  static penSeen(): boolean {
    return DeviceSettings.seenPen;
  }

  /** Called on the first pen touch. Returns true only that first time, to explain the switch once. */
  static markPenSeen(): boolean {
    if (DeviceSettings.seenPen) {
      return false;
    }
    DeviceSettings.seenPen = true;
    DeviceSettings.write('pen.seen', true);
    return true;
  }

  /** Whether a finger on the canvas draws (true) or scrolls (false). */
  static fingerDraws(): boolean {
    switch (DeviceSettings.fingerMode) {
      case 'always':
        return true;
      case 'never':
        return false;
      default:
        return !DeviceSettings.seenPen;
    }
  }

  private static write(key: string, value: preferences.ValueType): void {
    const store = DeviceSettings.store;
    if (store === undefined) {
      return;
    }
    try {
      store.putSync(key, value);
      store.flush();
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'preferences write failed: %{public}s', JSON.stringify(e));
    }
  }
}
