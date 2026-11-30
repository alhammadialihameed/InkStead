// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { pairingStep, WindowsInFront } from '../main/ets/encryption/AppLockModel';
import { Cover, CoverLoop } from '../main/ets/encryption/CoverLoop';
import { LockState } from '../main/ets/encryption/LockState';

/** A cover whose steps end when the test says so, or fail the next `failures` times. */
class FakeCover implements Cover {
  steps: string[] = [];
  failures: number = 0;
  hold: boolean = false;
  private release: () => void = () => {
  };

  open(): Promise<void> {
    return this.step('open');
  }

  close(): Promise<void> {
    return this.step('close');
  }

  finish(): void {
    this.hold = false;
    this.release();
  }

  private async step(name: string): Promise<void> {
    this.steps.push(name);
    if (this.hold) {
      await new Promise<void>((resolve: () => void) => {
        this.release = () => resolve();
      });
    }
    if (this.failures > 0) {
      this.failures--;
      throw new Error('not now');
    }
  }
}

/** The app lock covers everything, and nothing is answered or shown while it is on (UI-26). */
export default function lockCoversTest() {
  describe('LockCovers', () => {
    it('anAnswerIsOnlyGivenWhileUnlockedCheckedAtTheTap', 0, () => {
      let answers = 0;
      const tap = (): boolean => LockState.guard(() => {
        answers++;
      });
      // The request showed while unlocked; the lock came before the tap.
      LockState.set(false);
      LockState.set(true);
      expect(tap()).assertFalse();
      expect(answers).assertEqual(0);
      // It wasn't answered by the lock or the unlock, only by a new tap.
      LockState.set(false);
      expect(answers).assertEqual(0);
      expect(tap()).assertTrue();
      expect(answers).assertEqual(1);
    });

    it('aLockThatIsDueCountsAtTheTap', 0, () => {
      let answers = 0;
      LockState.set(false);
      // The time away is over, but the app hadn't locked yet.
      LockState.lockIfDue = () => LockState.set(true);
      expect(LockState.guard(() => {
        answers++;
      })).assertFalse();
      expect(answers).assertEqual(0);
      LockState.lockIfDue = () => {
      };
      LockState.set(false);
    });

    it('whatWaitsShowsOnceAfterTheUnlock', 0, () => {
      const shown: string[] = [];
      LockState.set(false);
      LockState.whenUnlocked('toast', () => {
        shown.push('now');
      });
      LockState.set(true);
      LockState.whenUnlocked('toast', () => {
        shown.push('older toast');
      });
      LockState.whenUnlocked('crash', () => {
        throw new Error('fails');
      });
      LockState.whenUnlocked('toast', () => {
        shown.push('newest toast');
      });
      // Locking again while locked keeps them waiting.
      LockState.set(true);
      expect(shown.join()).assertEqual('now');
      LockState.set(false);
      expect(shown.join()).assertEqual('now,newest toast');
      LockState.set(false);
      expect(shown.join()).assertEqual('now,newest toast');
    });

    it('aRequestToAddADeviceWaitsForTheUnlock', 0, () => {
      // Locked: never asked, whoever else would answer it.
      expect(pairingStep(true, false, true, false)).assertEqual('wait');
      expect(pairingStep(true, true, true, false)).assertEqual('wait');
      expect(pairingStep(true, false, false, true)).assertEqual('none');
      // Unlocked: asked, also one that waited, unless Add a device shows it.
      expect(pairingStep(false, false, true, false)).assertEqual('ask');
      expect(pairingStep(false, false, true, true)).assertEqual('ask');
      expect(pairingStep(false, true, true, true)).assertEqual('none');
      // One that waited and ended meanwhile is mentioned.
      expect(pairingStep(false, false, false, true)).assertEqual('ended');
      expect(pairingStep(false, true, false, true)).assertEqual('ended');
      expect(pairingStep(false, false, false, false)).assertEqual('none');
    });

    it('theTimeAwayCountsWhileNoWindowIsInFront', 0, () => {
      const windows = new WindowsInFront();
      expect(windows.enter('')).assertTrue();
      // An extra window comes in front, and the main one goes behind it: still in Inkstead.
      expect(windows.enter('w1')).assertFalse();
      expect(windows.leave('')).assertFalse();
      // Leaving the extra window leaves Inkstead, and a return to either window comes back.
      expect(windows.leave('w1')).assertTrue();
      expect(windows.leave('w1')).assertFalse();
      expect(windows.enter('w1')).assertTrue();
      expect(windows.enter('w1')).assertFalse();
      expect(windows.leave('w1')).assertTrue();
    });

    it('theCoverFollowsTheLastWish', 0, async () => {
      const cover = new FakeCover();
      const loop = new CoverLoop(cover, 1);
      await loop.want(false);
      expect(cover.steps.length).assertEqual(0);
      await loop.want(true);
      expect(loop.isOpen()).assertTrue();
      await loop.want(true);
      expect(cover.steps.join()).assertEqual('open');
      // Unlocked while it is still opening: it opens first, then closes.
      await loop.want(false);
      cover.steps = [];
      cover.hold = true;
      loop.want(true);
      const last = loop.want(false);
      cover.finish();
      await last;
      expect(cover.steps.join()).assertEqual('open,close');
      expect(loop.isOpen()).assertFalse();
      // Unlocked and locked again while it is still opening: it stays open.
      cover.steps = [];
      cover.hold = true;
      loop.want(true);
      loop.want(false);
      const locked = loop.want(true);
      cover.finish();
      await locked;
      expect(cover.steps.join()).assertEqual('open');
      expect(loop.isOpen()).assertTrue();
    });

    it('aCoverThatFailsIsTriedAgain', 0, async () => {
      const cover = new FakeCover();
      const loop = new CoverLoop(cover, 1);
      cover.failures = 2;
      await loop.want(true);
      expect(loop.isOpen()).assertTrue();
      expect(cover.steps.length).assertEqual(3);
      // After too many failures it stops, and the next return to the app tries again.
      cover.failures = 5;
      await loop.want(false);
      expect(loop.isOpen()).assertTrue();
      await loop.want(false);
      expect(loop.isOpen()).assertFalse();
    });
  });
}
