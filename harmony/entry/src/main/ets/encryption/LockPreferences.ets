// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { errorText } from '../core/CoreBridge';
import { APP_LOCK_KEY } from './AppLockModel';
import { LockFaults } from './LockFaults';
import { LockStorage } from './LockSetting';

const PREFS = 'inkstead-privacy';

/** The app lock's setting in the device's preferences (docs/formats/app-lock.md); CrashCenter's are there too. */
export class LockPreferences implements LockStorage {
  private context: common.Context;
  private prefs: preferences.Preferences | undefined = undefined;

  constructor(context: common.Context) {
    this.context = context;
  }

  open(): void {
    this.step('open', () => {
      if (this.prefs === undefined) {
        this.prefs = preferences.getPreferencesSync(this.context, { name: PREFS });
      }
    });
  }

  get(): string {
    let text = '';
    this.step('get', () => {
      const stored = this.opened().getSync(APP_LOCK_KEY, '');
      // Another type reads as never set, as before.
      text = typeof stored === 'string' ? stored : '';
    });
    return text;
  }

  put(text: string): void {
    this.step('put', () => this.opened().putSync(APP_LOCK_KEY, text));
  }

  async flush(): Promise<void> {
    try {
      LockFaults.check('flush');
      await this.opened().flush();
    } catch (e) {
      throw this.failed('flush', e as Error);
    }
  }

  private opened(): preferences.Preferences {
    if (this.prefs === undefined) {
      throw new Error('not open');
    }
    return this.prefs;
  }

  private step(name: string, run: () => void): void {
    try {
      LockFaults.check(name);
      run();
    } catch (e) {
      throw this.failed(name, e as Error);
    }
  }

  private failed(name: string, e: Error): Error {
    hilog.error(0x0000, 'Inkstead', 'app lock: %{public}s of the setting failed: %{public}s', name, errorText(e));
    return new Error(`${name}: ${errorText(e)}`);
  }
}
