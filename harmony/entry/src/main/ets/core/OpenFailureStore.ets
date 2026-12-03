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
  /** The writes so far, one after the other: each waits until the one before is on disk. */
  private static written: Promise<void> = Promise.resolve();

  /**
   * Keeps `failed` for the other processes. The write is on disk once the returned promise resolves (it never
   * rejects), and writes land in the order they were made, so an older value never ends up on disk after a newer one.
   */
  static set(context: common.Context, failed: boolean): Promise<void> {
    OpenFailureStore.written = OpenFailureStore.written.then(() => OpenFailureStore.write(context, failed));
    return OpenFailureStore.written;
  }

  private static async write(context: common.Context, failed: boolean): Promise<void> {
    try {
      const s = preferences.getPreferencesSync(context, { name: STORE });
      if (s.getSync(KEY, false) !== failed) {
        s.putSync(KEY, failed);
        await s.flush();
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
