// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';

/**
 * Per-device knowledge state in app preferences (not synced): saved task views, table column
 * widths, the last view of each base, the todo.txt and calendar.txt view choice. The brief keeps
 * these out of the library; a missing store just means defaults.
 */
export class DeviceStore {
  private static store: preferences.Preferences | undefined = undefined;

  private static open(context: common.Context): preferences.Preferences | undefined {
    if (DeviceStore.store === undefined) {
      try {
        DeviceStore.store = preferences.getPreferencesSync(context, { name: 'knowledge' });
      } catch (e) {
        DeviceStore.store = undefined;
      }
    }
    return DeviceStore.store;
  }

  static get(context: common.Context, key: string, fallback: string): string {
    const s = DeviceStore.open(context);
    if (s === undefined) {
      return fallback;
    }
    try {
      return s.getSync(key, fallback) as string;
    } catch (e) {
      return fallback;
    }
  }

  static put(context: common.Context, key: string, value: string): void {
    const s = DeviceStore.open(context);
    if (s === undefined) {
      return;
    }
    try {
      s.putSync(key, value);
      s.flush();
    } catch (e) {
      // Only a convenience.
    }
  }
}
