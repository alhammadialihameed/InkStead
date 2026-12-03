// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';

const STORE = 'library-open';
const KEY = 'failed';

/**
 * Whether the app's library couldn't be opened the last time the app tried (STUB-1), kept on this device for the
 * processes that don't open it themselves, such as the background backup: they wait until it opens again.
 */
export class OpenFailureStore {
  static set(context: common.Context, failed: boolean): void {
    try {
      const s = preferences.getPreferencesSync(context, { name: STORE });
      if (s.getSync(KEY, false) !== failed) {
        s.putSync(KEY, failed);
        s.flush();
      }
    } catch (e) {
      // Kept as it was; the app itself shows the state.
    }
  }

  /** True when it failed last time; also when it can't be read, so nothing runs on a library that might be closed. */
  static failed(context: common.Context): boolean {
    try {
      return preferences.getPreferencesSync(context, { name: STORE }).getSync(KEY, false) === true;
    } catch (e) {
      return true;
    }
  }
}
