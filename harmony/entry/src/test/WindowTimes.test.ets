// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { AppLock } from 'libinkstead_ohos.so';
import { PlainAppLockRules } from '../main/ets/encryption/AppLockModel';
import { WindowTimes } from '../main/ets/encryption/WindowTimes';

const MINUTE: number = 60 * 1000;
const rules = new PlainAppLockRules();

/** The app's windows, with its lock and its clock. As AppLockCenter uses WindowTimes. */
class Windows {
  times: WindowTimes = new WindowTimes();
  now: number = 100 * MINUTE;
  locked: boolean = false;
  private lock: AppLock;

  constructor(after: number, on: boolean = true) {
    this.lock = { on: on, afterMinutes: after, quickCapture: true };
  }

  isDue(since: number): boolean {
    return rules.locksOnReturn(this.lock, since, this.now);
  }

  /** The window's system events. */
  front(id: string): void {
    this.times.enter(id, (since: number) => this.isDue(since), () => {
      this.locked = true;
    });
  }

  back(id: string): void {
    this.times.leave(id, this.now);
  }

  /** The person goes from one window to another. */
  go(from: string, to: string): void {
    this.back(from);
    this.front(to);
  }

  wait(minutes: number): void {
    this.now += minutes * MINUTE;
  }

  unlock(): void {
    this.locked = false;
    this.times.unlocked(this.now);
  }
}

/** Each window has its own time away (UI-26). */
export default function windowTimesTest() {
  describe('WindowTimes', () => {
    it('aWindowThatWasAwayTooLongLocksWhileAnotherWasInUse', 0, () => {
      for (const order of [['', 'w1'], ['w1', '']]) {
        const w = new Windows(5);
        w.front(order[0]);
        w.go(order[0], order[1]);
        w.wait(4);
        // Both are in use in between, but only one of them.
        w.back(order[1]);
        w.front(order[1]);
        w.wait(2);
        expect(w.locked).assertFalse();
        w.go(order[1], order[0]);
        expect(w.locked).assertTrue();
      }
    });

    it('aWindowThatWasAwayShortlyDoesNotLock', 0, () => {
      const w = new Windows(5);
      w.front('');
      w.go('', 'w1');
      w.wait(4);
      w.go('w1', '');
      expect(w.locked).assertFalse();
      // Its time ended with its return: it starts again from here.
      w.wait(4);
      w.go('', 'w1');
      w.wait(1);
      w.go('w1', '');
      expect(w.locked).assertFalse();
    });

    it('withImmediatelyEachReturnLocks', 0, () => {
      const w = new Windows(0);
      w.front('');
      // Next to each other: a new window joins.
      w.front('w1');
      expect(w.locked).assertFalse();
      w.back('w1');
      w.front('w1');
      expect(w.locked).assertTrue();
      // After the unlock, the windows in front stay unlocked, with no time of their own.
      w.unlock();
      for (const id of ['', 'w1']) {
        expect(w.times.due(id, (since: number) => w.isDue(since))).assertFalse();
      }
      // One that was still away gets no extra time.
      w.back('w1');
      w.unlock();
      w.front('w1');
      expect(w.locked).assertTrue();
      // Nor does a new one, when the app was left before it came.
      w.unlock();
      w.back('w1');
      w.back('');
      w.front('new');
      expect(w.locked).assertTrue();
    });

    it('onlyTheExtraWindowComesBackAndLocks', 0, () => {
      const w = new Windows(5);
      w.front('');
      w.front('w1');
      w.back('');
      w.back('w1');
      w.wait(6);
      w.front('w1');
      expect(w.locked).assertTrue();
    });

    it('lookingAtATimeDoesNotEndIt', 0, () => {
      const w = new Windows(5);
      w.front('');
      w.back('');
      const isDue = (since: number): boolean => w.isDue(since);
      w.wait(4);
      // A launch's intent before the window is in front, and an action in the background.
      expect(w.times.due('', isDue)).assertFalse();
      expect(w.times.anyDue(isDue)).assertFalse();
      w.wait(2);
      expect(w.times.due('', isDue)).assertTrue();
      expect(w.times.anyDue(isDue)).assertTrue();
      w.front('');
      expect(w.locked).assertTrue();
    });

    it('theLockComesOnBeforeTheTimeEnds', 0, () => {
      const times = new WindowTimes();
      times.leave('', 1);
      let failed = false;
      try {
        times.enter('', () => true, () => {
          // It still counts, and the window isn't in front yet.
          expect(times.since('')).assertEqual(1);
          expect(times.isInFront('')).assertFalse();
          throw new Error('the lock failed');
        });
      } catch (e) {
        failed = true;
      }
      expect(failed).assertTrue();
      expect(times.since('')).assertEqual(1);
    });

    it('anUnlockEndsEveryOldTimeAndAWindowThatIsAwayStartsAgain', 0, () => {
      const w = new Windows(5);
      w.front('');
      w.go('', 'w1');
      w.wait(1);
      w.go('w1', 'w2');
      w.wait(6);
      w.go('w2', '');
      expect(w.locked).assertTrue();
      w.unlock();
      // Away for 7 and 6 minutes before the unlock, and 4 after it.
      w.wait(4);
      w.front('w1');
      expect(w.locked).assertFalse();
      w.wait(2);
      w.front('w2');
      expect(w.locked).assertTrue();
    });

    it('leavingAgainDoesNotStartTheTimeAgain', 0, () => {
      const w = new Windows(5);
      w.front('');
      w.back('');
      w.wait(4);
      w.back('');
      w.wait(2);
      w.front('');
      expect(w.locked).assertTrue();
    });

    it('aClosedOrReusedWindowKeepsItsTime', 0, () => {
      const w = new Windows(5);
      w.front('');
      w.front('w1');
      w.times.close('w1', w.now);
      w.wait(6);
      // While the main window is in use, the same id comes back: at its start, and when it is in front.
      expect(w.times.due('w1', (since: number) => w.isDue(since))).assertTrue();
      w.front('w1');
      expect(w.locked).assertTrue();
      // One that was away already when its stage went doesn't start again either.
      const other = new Windows(5);
      other.front('');
      other.front('w1');
      other.back('w1');
      other.wait(4);
      other.times.close('w1', other.now);
      other.wait(2);
      other.front('w1');
      expect(other.locked).assertTrue();
    });

    it('aNewWindowJoinsOneInUseElseItCountsFromTheLastUse', 0, () => {
      const w = new Windows(5);
      w.front('');
      w.wait(60);
      w.front('new1');
      expect(w.locked).assertFalse();
      w.back('');
      w.times.close('new1', w.now);
      w.wait(4);
      w.front('new2');
      expect(w.locked).assertFalse();
      w.back('new2');
      w.wait(6);
      w.front('new3');
      expect(w.locked).assertTrue();
    });

    it('aClockThatWentBackLocksAndWithTheLockOffNothingDoes', 0, () => {
      const w = new Windows(5);
      w.front('');
      w.back('');
      w.wait(-1);
      w.front('');
      expect(w.locked).assertTrue();
      const off = new Windows(0, false);
      off.front('');
      off.back('');
      off.wait(600);
      off.front('');
      expect(off.locked).assertFalse();
    });
  });
}
