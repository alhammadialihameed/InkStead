// SPDX-License-Identifier: GPL-3.0-or-later

import BuildProfile from 'BuildProfile';

/**
 * What the device tests make fail (EntryAbility `applock.fail`, debug builds only): 'layer', 'window' and 'privacy',
 * with commas between them. They can only take a cover away, so the lock itself stays on.
 */
export class LockFaults {
  private static names: string[] = [];

  static set(names: string): void {
    if (BuildProfile.DEBUG) {
      LockFaults.names = names.split(',');
    }
  }

  /** Throws while a device test makes `name` fail. */
  static check(name: string): void {
    if (BuildProfile.DEBUG && LockFaults.names.indexOf(name) >= 0) {
      throw new Error(`a device test makes ${name} fail`);
    }
  }
}
