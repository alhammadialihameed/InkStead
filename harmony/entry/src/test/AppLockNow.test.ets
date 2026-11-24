// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { AppLock } from 'libinkstead_ohos.so';
import { lockedNow, PlainAppLockRules } from '../main/ets/encryption/AppLockModel';

function lock(on: boolean, after: number): AppLock {
  const l: AppLock = { on: on, afterMinutes: after, quickCapture: true };
  return l;
}

/** Security review of ORG-20: Celia's "Add to a note" reads the real lock, also in the background. */
export default function appLockNowTest() {
  describe('AppLockNow', () => {
    const rules = new PlainAppLockRules();
    const now = 10 * 60 * 1000;

    it('inTheBackgroundTheLockThatWillShowCountsAlready', 0, () => {
      // Unlocked, then left two minutes ago with "lock after 1 minute": locked for Celia already.
      expect(lockedNow(rules, lock(true, 1), true, false, now - 2 * 60 * 1000, now)).assertTrue();
      // Left only half a minute ago: not yet.
      expect(lockedNow(rules, lock(true, 1), true, false, now - 30 * 1000, now)).assertFalse();
      // "Lock after 0": locked as soon as it left.
      expect(lockedNow(rules, lock(true, 0), true, false, now - 1000, now)).assertTrue();
    });

    it('aProcessStartedOnlyForAnIntentIsLocked', 0, () => {
      // The app's window never opened in this process: with the lock on, it counts as locked.
      expect(lockedNow(rules, lock(true, 5), false, false, null, now)).assertTrue();
      expect(lockedNow(rules, lock(false, 5), false, false, null, now)).assertFalse();
    });

    it('inTheForegroundTheLockScreenDecides', 0, () => {
      expect(lockedNow(rules, lock(true, 5), true, true, null, now)).assertTrue();
      expect(lockedNow(rules, lock(true, 5), true, false, null, now)).assertFalse();
    });
  });
}
