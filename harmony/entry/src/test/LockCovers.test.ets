// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { AppLock, ItemKind, LibraryItem } from 'libinkstead_ohos.so';
import {
  isLockedNoteItem,
  PairingWait,
  pairingStep,
  PlainAppLockRules,
  PrivacyReasons,
  startsLocked
} from '../main/ets/encryption/AppLockModel';
import { Cover, CoverLoop } from '../main/ets/encryption/CoverLoop';
import { LockState, WindowPlace } from '../main/ets/encryption/LockState';
import { answerWhileUnlocked, PairingAnswers } from '../main/ets/encryption/PairingAnswer';
import { PromptWait } from '../main/ets/encryption/PromptWait';
import { WaitingLibrary, waitingPaths, WaitingStore } from '../main/ets/encryption/WaitingLibrary';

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

  isClear(): boolean {
    return true;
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

/** The core's side of a waiting device: each answer it got. */
class FakeAnswers implements PairingAnswers {
  answers: boolean[] = [];

  answerPairing(accept: boolean): void {
    this.answers.push(accept);
  }
}

/** The device's settings. They outlive a WaitingLibrary, as they outlive the app's process. */
class FakeStore implements WaitingStore {
  saved: string = '';

  get(): string[] {
    return waitingPaths(this.saved);
  }

  set(paths: string[]): void {
    this.saved = JSON.stringify(paths);
  }
}

/** Lets what was woken go on. */
async function later(): Promise<void> {
  await new Promise<void>((resolve: () => void) => {
    setTimeout(() => resolve(), 5);
  });
}

/** The contexts of two windows' abilities. */
const MAIN: Object = new FakeStore();
const EXTRA: Object = new FakeStore();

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
      LockState.inFront = () => WindowPlace.FRONT;
      expect(await LockState.whileUnlocked<number>(MAIN, open)).assertEqual(1);
      LockState.set(true);
      const waiting = LockState.whileUnlocked<number>(MAIN, open);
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
      LockState.inFront = () => WindowPlace.FRONT;
      const waiting = LockState.whileUnlocked<void>(MAIN, async () => {
        opened++;
      });
      await later();
      expect(opened).assertEqual(0);
      LockState.set(false);
      await waiting;
      expect(opened).assertEqual(1);
    });

    it('theLockIsCheckedInTheSameStepAsItOpens', 0, async () => {
      // It locks again in each of the steps right after the unlock.
      for (let steps = 0; steps < 8; steps++) {
        let openedWhileLocked = 0;
        let opened = 0;
        LockState.set(true);
        const opening = LockState.afterUnlock(() => {
          opened++;
          openedWhileLocked += LockState.isLocked() ? 1 : 0;
        });
        await later();
        LockState.set(false);
        for (let i = 0; i < steps; i++) {
          await Promise.resolve();
        }
        LockState.set(true);
        await later();
        LockState.set(false);
        await opening;
        expect(opened).assertEqual(1);
        expect(openedWhileLocked).assertEqual(0);
      }
    });

    it('whatBelongsToAWindowOpensOnlyWhileThatWindowIsInFrontAndUnlocked', 0, async () => {
      const places: Map<Object, WindowPlace> = new Map();
      places.set(MAIN, WindowPlace.BEHIND);
      places.set(EXTRA, WindowPlace.FRONT);
      LockState.inFront = (where: Object) => places.get(where) ?? WindowPlace.GONE;
      const opened: string[] = [];
      LockState.set(false);
      // Unlocked, but in the background; another window in front doesn't take it over.
      const waiting = LockState.whileUnlocked<void>(MAIN, async () => {
        opened.push('main');
      });
      await later();
      expect(opened.length).assertEqual(0);
      await LockState.whileUnlocked<void>(EXTRA, async () => {
        opened.push('extra');
      });
      expect(opened.join()).assertEqual('extra');
      // It comes to the front, and locks then: it keeps waiting.
      places.set(MAIN, WindowPlace.FRONT);
      LockState.set(true);
      LockState.wake();
      await later();
      expect(opened.join()).assertEqual('extra');
      // Unlocked, but gone to the background again.
      places.set(MAIN, WindowPlace.BEHIND);
      LockState.set(false);
      await later();
      expect(opened.join()).assertEqual('extra');
      places.set(MAIN, WindowPlace.FRONT);
      LockState.wake();
      await waiting;
      expect(opened.join()).assertEqual('extra,main');
    });

    it('whatWaitedForAWindowThatIsGoneIsDroppedWithAMessage', 0, async () => {
      let place = WindowPlace.BEHIND;
      let told = 0;
      let opened = 0;
      LockState.inFront = () => place;
      LockState.onDropped = () => {
        told++;
      };
      LockState.set(false);
      const waiting = LockState.whileUnlocked<void>(EXTRA, async () => {
        opened++;
      });
      await later();
      expect(told).assertEqual(0);
      place = WindowPlace.GONE;
      LockState.wake();
      let failed = false;
      try {
        await waiting;
      } catch (e) {
        // So the copy that was made for it is removed.
        failed = true;
      }
      expect(failed).assertTrue();
      expect(told).assertEqual(1);
      expect(opened).assertEqual(0);
      LockState.onDropped = () => {
      };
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

    it('aDeviceIsOnlyAddedOrTurnedAwayWhileUnlocked', 0, () => {
      const core = new FakeAnswers();
      LockState.set(false);
      // The lock comes between the tap and the answer, for both buttons.
      const lockNow = (): void => {
        LockState.lockIfDue = () => {
        };
        LockState.set(true);
      };
      LockState.lockIfDue = lockNow;
      expect(answerWhileUnlocked(() => core, true, MAIN)).assertFalse();
      expect(answerWhileUnlocked(() => core, false, MAIN)).assertFalse();
      expect(core.answers.length).assertEqual(0);
      // The unlock answers nothing. A new tap does.
      LockState.set(false);
      expect(core.answers.length).assertEqual(0);
      expect(answerWhileUnlocked(() => core, false, MAIN)).assertTrue();
      expect(answerWhileUnlocked(() => core, true, MAIN)).assertTrue();
      expect(core.answers.join()).assertEqual('false,true');
      // The time away that counts is the one of the window with the buttons.
      LockState.lockIfDue = (where?: Object) => {
        if (where === EXTRA) {
          LockState.set(true);
        }
      };
      expect(answerWhileUnlocked(() => core, true, MAIN)).assertTrue();
      expect(answerWhileUnlocked(() => core, true, EXTRA)).assertFalse();
      expect(core.answers.length).assertEqual(3);
      LockState.lockIfDue = () => {
      };
      LockState.set(false);
    });

    it('aLibraryThatIsJoinedWhileLockedOpensAfterTheUnlock', 0, async () => {
      const store = new FakeStore();
      const waiting = new WaitingLibrary(store);
      let open = 'mine';
      LockState.set(true);
      const joining = waiting.adopt<string>('/joined', () => {
        open = 'joined';
        return open;
      });
      await later();
      expect(open).assertEqual('mine');
      expect(store.get().join()).assertEqual('/joined');
      // The same process opens it once, by itself.
      let again = 0;
      expect(waiting.openAfterStart(() => {
        again++;
        return true;
      })).assertFalse();
      expect(again).assertEqual(0);
      LockState.set(false);
      expect(await joining).assertEqual('joined');
      expect(open).assertEqual('joined');
      expect(store.get().join()).assertEqual('');
    });

    it('aLibraryThatWaitedWhenTheAppEndedOpensAfterTheNextUnlock', 0, async () => {
      const store = new FakeStore();
      LockState.set(true);
      let adopted = 0;
      const ended = new WaitingLibrary(store).adopt<void>('/joined', () => {
        adopted++;
      });
      await later();
      expect(adopted).assertEqual(0);
      // The next process. One that can't open it yet keeps it.
      const next = new WaitingLibrary(store);
      expect(next.openAfterStart(() => false)).assertFalse();
      expect(store.get().join()).assertEqual('/joined');
      let opened = '';
      expect(next.openAfterStart((path: string) => {
        opened = path;
        return true;
      })).assertTrue();
      expect(opened).assertEqual('/joined');
      expect(store.get().join()).assertEqual('');
      expect(next.openAfterStart(() => true)).assertFalse();
      LockState.set(false);
      await ended;
    });

    it('whenTwoLibrariesWaitTheLastOneEndsUpOpen', 0, async () => {
      const store = new FakeStore();
      const waiting = new WaitingLibrary(store);
      const opened: string[] = [];
      LockState.set(true);
      const first = waiting.adopt<void>('/restored', () => {
        opened.push('restored');
      });
      const second = waiting.adopt<void>('/joined', () => {
        opened.push('joined');
      });
      await later();
      expect(opened.length).assertEqual(0);
      expect(store.get().join()).assertEqual('/restored,/joined');
      LockState.set(false);
      await Promise.all([first, second]);
      expect(opened.join()).assertEqual('restored,joined');
      expect(store.get().join()).assertEqual('');
    });

    it('whenTwoWaitedAsTheAppEndedBothOpenInTheirOrder', 0, async () => {
      // A restore, which becomes the person's own library, and then a shared library.
      const store = new FakeStore();
      const ended = new WaitingLibrary(store);
      LockState.set(true);
      const both = [ended.adopt<void>('/restored', () => {
      }), ended.adopt<void>('/shared', () => {
      })];
      await later();
      const next = new WaitingLibrary(store);
      const opened: string[] = [];
      let canOpen = false;
      const open = (path: string): boolean => {
        if (path === '/restored' && !canOpen) {
          return false;
        }
        opened.push(path);
        return true;
      };
      // One that can't open yet doesn't stop the other, and isn't forgotten.
      expect(next.openAfterStart(open)).assertTrue();
      expect(opened.join()).assertEqual('/shared');
      expect(store.get().join()).assertEqual('/restored');
      canOpen = true;
      expect(next.openAfterStart(open)).assertTrue();
      expect(opened.join()).assertEqual('/shared,/restored');
      expect(store.get().length).assertEqual(0);
      store.set(['/restored', '/shared']);
      opened.length = 0;
      expect(new WaitingLibrary(store).openAfterStart(open)).assertTrue();
      expect(opened.join()).assertEqual('/restored,/shared');
      expect(waitingPaths('{oops').length).assertEqual(0);
      expect(waitingPaths('{"a":1}').length).assertEqual(0);
      LockState.set(false);
      await Promise.all(both);
    });

    it('aLibraryThatCannotOpenKeepsWaitingForTheNextStart', 0, async () => {
      const store = new FakeStore();
      const waiting = new WaitingLibrary(store);
      LockState.set(false);
      let failed = false;
      try {
        await waiting.adopt<void>('/joined', () => {
          throw new Error('not now');
        });
      } catch (e) {
        failed = true;
      }
      expect(failed).assertTrue();
      expect(store.get().join()).assertEqual('/joined');
    });

    it('aStartNeverTakesOffALockThatIsOn', 0, () => {
      const rules = new PlainAppLockRules();
      const off: AppLock = { on: false, afterMinutes: 15, quickCapture: true };
      const on: AppLock = { on: true, afterMinutes: 15, quickCapture: true };
      expect(startsLocked(false, rules, off)).assertFalse();
      expect(startsLocked(false, rules, on)).assertTrue();
      expect(startsLocked(true, rules, on)).assertTrue();
      expect(startsLocked(true, rules, off)).assertTrue();
    });

    it('aCancelledPromptEndsAndItsLateResultUnlocksNothing', 0, async () => {
      // The system never says that it was cancelled, and then says that the person passed.
      const cancelled = new PromptWait();
      cancelled.cancel();
      cancelled.result(true);
      expect(await cancelled.passed).assertFalse();
      // The next one is on its own: the old one's result isn't its result.
      const next = new PromptWait();
      let ended = false;
      const passed = next.passed.then((ok: boolean) => {
        ended = true;
        return ok;
      });
      cancelled.result(true);
      await later();
      expect(ended).assertFalse();
      next.result(true);
      next.cancel();
      expect(await passed).assertTrue();
      const failed = new PromptWait();
      failed.result(false);
      failed.result(true);
      expect(await failed.passed).assertFalse();
    });

    it('whatEndsDoesNotShowWhatAnotherReasonStillHides', 0, () => {
      const rules = new PlainAppLockRules();
      const off: AppLock = { on: false, afterMinutes: 0, quickCapture: true };
      const on: AppLock = { on: true, afterMinutes: 0, quickCapture: true };
      const reasons = new PrivacyReasons();
      expect(reasons.hides(rules, off)).assertFalse();
      expect(reasons.hides(rules, on)).assertTrue();
      // The recovery code over a locked notebook in two windows.
      reasons.lockedNotebook('', true);
      reasons.lockedNotebook('w1', true);
      reasons.secret('', true);
      reasons.secret('', true);
      reasons.secret('', false);
      reasons.lockedNotebook('', false);
      expect(reasons.hides(rules, off)).assertTrue();
      reasons.secret('', false);
      expect(reasons.hides(rules, off)).assertTrue();
      reasons.lockedNotebook('w1', false);
      expect(reasons.hides(rules, off)).assertFalse();
      // One that ends twice doesn't take the next one's place.
      reasons.secret('', false);
      reasons.secret('', true);
      expect(reasons.hides(rules, off)).assertTrue();
    });

    it('hidingThatFailsIsTriedAgainAndStaysOnWhileItIsWanted', 0, async () => {
      // As PrivacyCover in CoveredWindow: every try fails, and Inkstead comes back to the front.
      const mode = new FakeCover();
      const privacy = new CoverLoop(mode, 1);
      mode.failures = 5;
      await privacy.want(true);
      expect(privacy.isOpen()).assertFalse();
      expect(mode.steps.length).assertEqual(5);
      await privacy.want(true);
      expect(privacy.isOpen()).assertTrue();
      // A screen that goes while another still needs it.
      await Promise.all([privacy.want(false), privacy.want(true)]);
      expect(privacy.isOpen()).assertTrue();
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

    it('aCoverThatGoesAwayWhileItOpensIsNotOpen', 0, async () => {
      const cover = new FakeCover();
      const loop = new CoverLoop(cover, 1);
      cover.hold = true;
      const opening = loop.want(true);
      await later();
      loop.lost();
      expect(loop.isOpen()).assertFalse();
      cover.finish();
      await opening;
      expect(cover.steps.join()).assertEqual('open,open');
      expect(loop.isOpen()).assertTrue();
    });

    it('aWishRightAsTheLastOneEndsIsNotMissed', 0, async () => {
      const cover = new FakeCover();
      const loop = new CoverLoop(cover, 1);
      // In the steps right after the cover opened, each time one later.
      for (let steps = 0; steps < 8; steps++) {
        const opening = loop.want(true);
        while (!loop.isOpen()) {
          await Promise.resolve();
        }
        for (let i = 0; i < steps; i++) {
          await Promise.resolve();
        }
        const closing = loop.want(false);
        await opening;
        await closing;
        await later();
        expect(loop.isOpen()).assertFalse();
      }
    });

    it('aCoverThatIsStillOpeningIsNotFailing', 0, async () => {
      const cover = new FakeCover();
      const loop = new CoverLoop(cover, 1);
      cover.failures = 5;
      await loop.want(true);
      expect(loop.isFailing()).assertTrue();
      // A new lock: what failed for the old one doesn't count.
      await loop.want(false);
      cover.hold = true;
      const opening = loop.want(true);
      await later();
      expect(loop.isFailing()).assertFalse();
      cover.finish();
      await opening;
      expect(loop.isOpen()).assertTrue();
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
