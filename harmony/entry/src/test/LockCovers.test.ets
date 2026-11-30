// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { ItemKind, LibraryItem } from 'libinkstead_ohos.so';
import { isLockedNoteItem, PairingWait, pairingStep, WindowsInFront } from '../main/ets/encryption/AppLockModel';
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

/** Lets what was woken go on. */
async function later(): Promise<void> {
  await new Promise<void>((resolve: () => void) => {
    setTimeout(() => resolve(), 5);
  });
}

function item(kind: ItemKind): LibraryItem {
  const i: LibraryItem = {
    path: `x.${kind}`,
    name: 'x',
    kind: kind,
    parent: '',
    modifiedMs: 1,
    createdMs: 1,
    size: 0,
    childCount: 0
  };
  return i;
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
      expect(pairingStep(false, true, true, true)).assertEqual('shown');
      // One that waited and ended meanwhile is mentioned.
      expect(pairingStep(false, false, false, true)).assertEqual('ended');
      expect(pairingStep(false, true, false, true)).assertEqual('ended');
      expect(pairingStep(false, false, false, false)).assertEqual('none');
    });

    it('aRequestAcceptedInAddADeviceIsNotSaidToHaveEnded', 0, () => {
      const wait = new PairingWait();
      expect(wait.next(true, true, true)).assertEqual('wait');
      // Unlocked: Add a device shows it. The person accepts it there, so it is no longer pending.
      expect(wait.next(false, true, true)).assertEqual('shown');
      expect(wait.next(false, true, false)).assertEqual('none');
      // Add a device closed.
      expect(wait.next(false, false, false)).assertEqual('none');
    });

    it('aRequestTurnedAwayAfterTheUnlockIsNotSaidToHaveEnded', 0, () => {
      const wait = new PairingWait();
      expect(wait.next(true, false, true)).assertEqual('wait');
      expect(wait.next(false, false, true)).assertEqual('ask');
      expect(wait.next(false, false, false)).assertEqual('none');
    });

    it('aRequestThatEndsWhileLockedIsSaidToHaveEndedOnce', 0, () => {
      const wait = new PairingWait();
      expect(wait.next(true, true, true)).assertEqual('wait');
      expect(wait.next(true, true, false)).assertEqual('none');
      expect(wait.next(false, true, false)).assertEqual('ended');
      expect(wait.next(false, true, false)).assertEqual('none');
    });

    it('anAskedRequestThatTheLockClosedIsAskedAgain', 0, () => {
      const wait = new PairingWait();
      expect(wait.next(false, false, true)).assertEqual('ask');
      expect(wait.next(true, false, true)).assertEqual('wait');
      expect(wait.next(false, false, true)).assertEqual('ask');
    });

    it('whatWaitsForTheUnlockChecksTheLockAgainBeforeItOpens', 0, async () => {
      let opened = 0;
      const open = async (): Promise<number> => {
        opened++;
        return opened;
      };
      LockState.set(false);
      expect(await LockState.whileUnlocked<number>(open)).assertEqual(1);
      LockState.set(true);
      const waiting = LockState.whileUnlocked<number>(open);
      // Unlocked, and locked again before it went on: it keeps waiting.
      LockState.set(false);
      LockState.set(true);
      await later();
      expect(opened).assertEqual(1);
      LockState.set(false);
      expect(await waiting).assertEqual(2);
    });

    it('whatWaitsForTheUnlockSeesALockThatIsDue', 0, async () => {
      let opened = 0;
      LockState.set(false);
      LockState.lockIfDue = () => {
        LockState.lockIfDue = () => {
        };
        LockState.set(true);
      };
      const waiting = LockState.whileUnlocked<void>(async () => {
        opened++;
      });
      await later();
      expect(opened).assertEqual(0);
      LockState.set(false);
      await waiting;
      expect(opened).assertEqual(1);
    });

    it('theLayerGoesAboveWhatOpensWhileLocked', 0, () => {
      let raised = 0;
      LockState.onLayer = () => {
        raised++;
      };
      LockState.set(false);
      LockState.layerOpened();
      expect(raised).assertEqual(0);
      LockState.set(true);
      LockState.layerOpened();
      expect(raised).assertEqual(1);
      LockState.set(false);
      LockState.onLayer = () => {
      };
    });

    it('whatShowsOutsideTheAppFollowsTheLockSetting', 0, () => {
      let told = 0;
      const watch = (): void => {
        told++;
      };
      LockState.setHidesNames(false);
      LockState.watchNames(watch);
      LockState.setHidesNames(true);
      LockState.setHidesNames(true);
      expect(LockState.hidesNames()).assertTrue();
      expect(told).assertEqual(1);
      // Unlocking doesn't show the names: that is up to the setting.
      LockState.set(true);
      LockState.set(false);
      expect(LockState.hidesNames()).assertTrue();
      LockState.unwatchNames(watch);
      LockState.setHidesNames(false);
      expect(told).assertEqual(1);
    });

    it('onlyATypedNoteThatAnyoneCanReadShowsOverTheLock', 0, () => {
      expect(isLockedNoteItem(item('note'))).assertTrue();
      expect(isLockedNoteItem(item('notebook'))).assertFalse();
      expect(isLockedNoteItem(item('folder'))).assertFalse();
      expect(isLockedNoteItem(item('file'))).assertFalse();
      const encrypted = item('note');
      encrypted.encrypted = true;
      expect(isLockedNoteItem(encrypted)).assertFalse();
      const locked = item('note');
      locked.locked = true;
      expect(isLockedNoteItem(locked)).assertFalse();
    });

    it('theTimeAwayCountsWhileNoWindowIsInFront', 0, () => {
      const windows = new WindowsInFront();
      expect(windows.any()).assertFalse();
      expect(windows.enter('')).assertTrue();
      expect(windows.any()).assertTrue();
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

    it('eachFailureIsToldAndOneCoverDoesNotNeedTheOther', 0, async () => {
      // As for one window: its layer and its lock window are each in a loop of their own.
      const layer = new CoverLoop(new FakeCover(), 1);
      const failing = new FakeCover();
      failing.failures = 1000;
      const lockWindow = new CoverLoop(failing, 1);
      let failures = 0;
      let openAtFailure = 0;
      lockWindow.onFailure = () => {
        failures++;
        openAtFailure += layer.isOpen() ? 1 : 0;
      };
      await Promise.all([layer.want(true), lockWindow.want(true)]);
      expect(failures).assertEqual(5);
      expect(openAtFailure).assertEqual(5);
      expect(layer.isOpen()).assertTrue();
      expect(lockWindow.isOpen()).assertFalse();
      // Asked again, it tries again.
      failing.failures = 0;
      await lockWindow.want(true);
      expect(lockWindow.isOpen()).assertTrue();
    });

    it('aCoverTheSystemTookAwayOpensAgainOnlyWhileWanted', 0, async () => {
      const cover = new FakeCover();
      const loop = new CoverLoop(cover, 1);
      await loop.want(true);
      await loop.lost();
      expect(cover.steps.join()).assertEqual('open,open');
      expect(loop.isOpen()).assertTrue();
      await loop.want(false);
      cover.steps = [];
      await loop.lost();
      expect(cover.steps.length).assertEqual(0);
      expect(loop.isOpen()).assertFalse();
    });
  });
}
