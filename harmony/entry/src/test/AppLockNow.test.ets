// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { AppLock } from 'libinkstead_ohos.so';
import { PlainAppLockRules } from '../main/ets/encryption/AppLockModel';
import { WindowTimes } from '../main/ets/encryption/WindowTimes';

function lock(after: number): AppLock {
  const l: AppLock = { on: true, afterMinutes: after, quickCapture: true };
  return l;
}

/**
 * Security review of ORG-20: Celia's "Add to a note" reads the real lock, also in the background
 * (AppLockCenter.isLockedNow; before the app's start, it counts as locked).
 */
export default function appLockNowTest() {
  describe('AppLockNow', () => {
    const rules = new PlainAppLockRules();
    const now = 10 * 60 * 1000;

    it('inTheBackgroundTheLockThatWillShowCountsAlready', 0, () => {
      const due = (leftAt: number, after: number): boolean => {
        const times = new WindowTimes();
        times.leave('', leftAt);
        return times.anyDue((since: number) => rules.locksOnReturn(lock(after), since, now));
      };
      // Unlocked, then left two minutes ago with "lock after 1 minute": locked for Celia already.
      expect(due(now - 2 * 60 * 1000, 1)).assertTrue();
      // Left only half a minute ago: not yet.
      expect(due(now - 30 * 1000, 1)).assertFalse();
      // "Lock after 0": locked as soon as it left.
      expect(due(now - 1000, 0)).assertTrue();
    });

    it('inTheForegroundOnlyTheLockScreenDecides', 0, () => {
      const times = new WindowTimes();
      times.leave('w1', 0);
      times.enter('', () => false, () => {
      });
      // Another window is away too long, but it hasn't come back.
      expect(times.anyDue(() => true)).assertFalse();
    });

    it('aClosedWindowCountsOnlyWhenItComesBack', 0, () => {
      const times = new WindowTimes();
      times.close('w1', 0);
      times.leave('', now - 1000);
      const isDue = (since: number): boolean => rules.locksOnReturn(lock(5), since, now);
      expect(times.anyDue(isDue)).assertFalse();
      expect(times.due('w1', isDue)).assertTrue();
    });
  });
}
