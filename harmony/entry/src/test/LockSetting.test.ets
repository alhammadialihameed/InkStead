// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { AppLock } from 'libinkstead_ohos.so';
import { PlainAppLockRules, turnedOff, weakensAppLock, withAfter, withQuickCapture } from
  '../main/ets/encryption/AppLockModel';
import { LockChange, LockSetting, LockStorage } from '../main/ets/encryption/LockSetting';
import { PromptWait, SettingCheck } from '../main/ets/encryption/PromptWait';

/** What is on the device. It outlives a FakeStorage, as it outlives the app's process. */
class FakeDisk {
  text: string = '';
}

/**
 * As the device's preferences: put changes only memory, and flush saves memory, whoever asks for it. A step in `fails`
 * throws that many times.
 */
class FakeStorage implements LockStorage {
  steps: string[] = [];
  fails: Map<string, number> = new Map();
  /** The next flush waits for release(). */
  hold: boolean = false;
  private disk: FakeDisk;
  private memory: string | undefined = undefined;
  private go: () => void = () => {
  };

  constructor(disk: FakeDisk) {
    this.disk = disk;
  }

  open(): void {
    this.step('open');
    if (this.memory === undefined) {
      this.memory = this.disk.text;
    }
  }

  get(): string {
    this.step('get');
    return this.memory ?? '';
  }

  put(text: string): void {
    this.step('put');
    this.memory = text;
  }

  async flush(): Promise<void> {
    const text = this.memory;
    if (this.hold) {
      this.hold = false;
      await new Promise<void>((resolve: () => void) => {
        this.go = () => resolve();
      });
    }
    this.step('flush');
    this.disk.text = text ?? '';
  }

  release(): void {
    this.go();
  }

  /** Another part of the app (CrashCenter) saves the same preferences. */
  flushByOthers(): void {
    this.disk.text = this.memory ?? this.disk.text;
  }

  private step(name: string): void {
    this.steps.push(name);
    const left = this.fails.get(name) ?? 0;
    if (left > 0) {
      this.fails.set(name, left - 1);
      throw new Error(`no ${name}`);
    }
  }
}

const ON: string = '{"after":1,"on":true,"quickCapture":false}';
const rules = new PlainAppLockRules();

function turnedOn(now: AppLock): AppLock {
  const next: AppLock = { on: true, afterMinutes: now.afterMinutes, quickCapture: now.quickCapture };
  return next;
}

async function yes(): Promise<boolean> {
  return true;
}

async function later(): Promise<void> {
  await new Promise<void>((resolve: () => void) => {
    setTimeout(() => resolve(), 5);
  });
}

/** The screen that asked for a change. */
class FakeScreen {
  name: string = '';
}

/** The change's result, or 'waits' when it still hasn't come a moment later. */
async function soon(change: Promise<LockChange>): Promise<string> {
  const result: Promise<string> = change.then((r: LockChange): string => r);
  const waits: Promise<string> = later().then((): string => 'waits');
  return Promise.race<string>([result, waits]);
}

/** A prompt that the system never answers. */
function silent(): PromptWait {
  return new PromptWait();
}

/** A prompt that the person passes. */
function passed(): PromptWait {
  const wait = new PromptWait();
  wait.result(true);
  return wait;
}

/** A start of the app: a new LockSetting that reads what the device has. */
function start(storage: FakeStorage): LockSetting {
  const setting = new LockSetting(storage, rules);
  setting.read();
  return setting;
}

/** What the next start reads, as its JSON. */
function afterRestart(disk: FakeDisk): string {
  return rules.json(start(new FakeStorage(disk)).value());
}

/** The app lock's setting shows only what was really saved (LS-1). */
export default function lockSettingTest() {
  describe('LockSetting', () => {
    const off = rules.json(rules.parse(null));
    const failing: string[] = ['open', 'put', 'flush'];

    for (const step of failing) {
      it(`turningOnIsNotShownWhenItCannotBeSaved_${step}`, 0, async () => {
        const disk = new FakeDisk();
        const storage = new FakeStorage(disk);
        const setting = start(storage);
        let changes = 0;
        setting.onChange = () => {
          changes++;
        };
        storage.fails.set(step, 1);
        expect(await setting.change(turnedOn, yes)).assertEqual('failed');
        expect(setting.value().on).assertFalse();
        expect(changes).assertEqual(0);
        // A later save by another part of the app doesn't turn it on after all.
        storage.flushByOthers();
        expect(afterRestart(disk)).assertEqual(off);
        // The person can try again.
        expect(await setting.change(turnedOn, yes)).assertEqual('saved');
        expect(setting.value().on).assertTrue();
        expect(changes).assertEqual(1);
        expect(start(new FakeStorage(disk)).value().on).assertTrue();
      });

      it(`theLockStaysOnWhenTurningItOffCannotBeSaved_${step}`, 0, async () => {
        const disk = new FakeDisk();
        disk.text = ON;
        const storage = new FakeStorage(disk);
        const setting = start(storage);
        storage.fails.set(step, 1);
        expect(await setting.change(turnedOff, yes)).assertEqual('failed');
        expect(rules.json(setting.value())).assertEqual(ON);
        storage.flushByOthers();
        expect(afterRestart(disk)).assertEqual(ON);
        expect(await setting.change(turnedOff, yes)).assertEqual('saved');
        expect(setting.value().on).assertFalse();
        expect(start(new FakeStorage(disk)).value().on).assertFalse();
      });
    }

    it('aChangeShowsOnlyOnceItIsFlushed', 0, async () => {
      const disk = new FakeDisk();
      const storage = new FakeStorage(disk);
      const setting = start(storage);
      storage.hold = true;
      const turning = setting.change(turnedOn, yes);
      await later();
      expect(setting.value().on).assertFalse();
      expect(afterRestart(disk)).assertEqual(off);
      storage.release();
      expect(await turning).assertEqual('saved');
      expect(setting.value().on).assertTrue();
      expect(start(new FakeStorage(disk)).value().on).assertTrue();
    });

    it('theLockStaysOnUntilTurningItOffIsFlushed', 0, async () => {
      const disk = new FakeDisk();
      disk.text = ON;
      const storage = new FakeStorage(disk);
      const setting = start(storage);
      storage.hold = true;
      const turning = setting.change(turnedOff, yes);
      await later();
      expect(setting.value().on).assertTrue();
      storage.release();
      expect(await turning).assertEqual('saved');
      expect(setting.value().on).assertFalse();
    });

    it('twoQuickChangesAreBothKeptAndTheOlderDoesNotUndoTheNewer', 0, async () => {
      const disk = new FakeDisk();
      disk.text = ON;
      const storage = new FakeStorage(disk);
      const setting = start(storage);
      // The first one's flush ends late, after the second was asked for.
      storage.hold = true;
      const first = setting.change((now: AppLock) => withQuickCapture(now, true), yes);
      const second = setting.change((now: AppLock) => withAfter(now, 15), yes);
      await later();
      expect(rules.json(setting.value())).assertEqual(ON);
      storage.release();
      expect(await first).assertEqual('saved');
      expect(await second).assertEqual('saved');
      const both = '{"after":15,"on":true,"quickCapture":true}';
      expect(rules.json(setting.value())).assertEqual(both);
      expect(afterRestart(disk)).assertEqual(both);
    });

    it('turningItOffAndOnQuicklyEndsOn', 0, async () => {
      const disk = new FakeDisk();
      disk.text = ON;
      const storage = new FakeStorage(disk);
      const setting = start(storage);
      storage.hold = true;
      const first = setting.change(turnedOff, yes);
      const second = setting.change(turnedOn, yes);
      await later();
      storage.release();
      await Promise.all([first, second]);
      expect(rules.json(setting.value())).assertEqual(ON);
      expect(afterRestart(disk)).assertEqual(ON);
    });

    it('aChangeAfterOneThatFailsStartsFromWhatIsSaved', 0, async () => {
      const disk = new FakeDisk();
      disk.text = ON;
      const storage = new FakeStorage(disk);
      const setting = start(storage);
      storage.fails.set('flush', 1);
      const first = setting.change(turnedOff, yes);
      const second = setting.change((now: AppLock) => withAfter(now, 0), yes);
      expect(await first).assertEqual('failed');
      expect(await second).assertEqual('saved');
      // Still on: the change that failed isn't in the second one.
      const saved = '{"after":0,"on":true,"quickCapture":false}';
      expect(rules.json(setting.value())).assertEqual(saved);
      expect(afterRestart(disk)).assertEqual(saved);
    });

    it('eachChangeIsCheckedAgainstTheSettingBeforeIt', 0, async () => {
      const disk = new FakeDisk();
      disk.text = ON;
      const setting = start(new FakeStorage(disk));
      const asked: string[] = [];
      const allow = async (now: AppLock, next: AppLock): Promise<boolean> => {
        if (weakensAppLock(now, next)) {
          asked.push(`${now.afterMinutes}-${next.afterMinutes}`);
          return false;
        }
        return true;
      };
      // Asked for while the lock is still "after 1 minute": by its turn, 1 minute is weaker than at once.
      const first = setting.change((now: AppLock) => withAfter(now, 0), allow);
      const second = setting.change((now: AppLock) => withAfter(now, 1), allow);
      expect(await first).assertEqual('saved');
      expect(await second).assertEqual('refused');
      expect(asked.join()).assertEqual('0-1');
      expect(setting.value().afterMinutes).assertEqual(0);
      expect(start(new FakeStorage(disk)).value().afterMinutes).assertEqual(0);
    });

    it('aCancelledCheckSavesNothing', 0, async () => {
      const disk = new FakeDisk();
      disk.text = ON;
      const storage = new FakeStorage(disk);
      const setting = start(storage);
      storage.steps = [];
      const result: LockChange = await setting.change(turnedOff, async (): Promise<boolean> => false);
      expect(result).assertEqual('refused');
      expect(storage.steps.length).assertEqual(0);
      expect(rules.json(setting.value())).assertEqual(ON);
      expect(afterRestart(disk)).assertEqual(ON);
    });

    it('aFailedChangeThatCouldNotBeTakenBackIsTakenBackLater', 0, async () => {
      const disk = new FakeDisk();
      disk.text = ON;
      const storage = new FakeStorage(disk);
      const setting = start(storage);
      // Neither the save nor taking it back works.
      storage.fails.set('flush', 2);
      expect(await setting.change(turnedOff, yes)).assertEqual('failed');
      expect(setting.value().on).assertTrue();
      // Worst case: the save that failed is on the device after all.
      disk.text = rules.json(turnedOff(setting.value()));
      await setting.settle();
      expect(afterRestart(disk)).assertEqual(ON);
      storage.steps = [];
      await setting.settle();
      expect(storage.steps.length).assertEqual(0);
    });

    it('aReadErrorCountsAsOffUntilAChangeReadsItAgain', 0, async () => {
      const disk = new FakeDisk();
      disk.text = ON;
      const storage = new FakeStorage(disk);
      storage.fails.set('open', 1);
      const setting = new LockSetting(storage, rules);
      // As on main; this is open before release.
      expect(setting.read()).assertFalse();
      expect(setting.value().on).assertFalse();
      // A change finds that it is on. The app locks, and nothing changes, whatever a check would say.
      let locks = 0;
      setting.onLateOn = () => {
        locks++;
      };
      let asked = 0;
      const allow = async (): Promise<boolean> => {
        asked++;
        return true;
      };
      expect(await setting.change(turnedOff, allow)).assertEqual('refused');
      expect(locks).assertEqual(1);
      expect(asked).assertEqual(0);
      expect(rules.json(setting.value())).assertEqual(ON);
      expect(afterRestart(disk)).assertEqual(ON);
      // After the unlock, changes work as always.
      expect(await setting.change(turnedOff, allow)).assertEqual('saved');
      expect(locks).assertEqual(1);
      expect(asked).assertEqual(1);
      expect(start(new FakeStorage(disk)).value().on).assertFalse();
    });

    it('aLateReadThatIsOffMissingOrDamagedLocksNothing', 0, async () => {
      for (const text of ['', '{oops', '{"after":5,"on":false,"quickCapture":true}']) {
        const disk = new FakeDisk();
        disk.text = text;
        const storage = new FakeStorage(disk);
        storage.fails.set('get', 1);
        const setting = new LockSetting(storage, rules);
        expect(setting.read()).assertFalse();
        let locks = 0;
        setting.onLateOn = () => {
          locks++;
        };
        expect(await setting.change(turnedOn, yes)).assertEqual('saved');
        expect(locks).assertEqual(0);
        expect(start(new FakeStorage(disk)).value().on).assertTrue();
      }
    });

    it('whileItCannotBeReadNothingIsSavedOverIt', 0, async () => {
      const disk = new FakeDisk();
      disk.text = ON;
      const storage = new FakeStorage(disk);
      storage.fails.set('get', 2);
      const setting = new LockSetting(storage, rules);
      expect(setting.read()).assertFalse();
      let locks = 0;
      setting.onLateOn = () => {
        locks++;
      };
      expect(await setting.change((now: AppLock) => withQuickCapture(now, true), yes)).assertEqual('failed');
      expect(locks).assertEqual(0);
      expect(setting.value().on).assertFalse();
      expect(afterRestart(disk)).assertEqual(ON);
    });

    it('aChangeWhosePromptNeverAnswersEndsUnchangedWhenAnotherIsAsked', 0, async () => {
      const disk = new FakeDisk();
      disk.text = ON;
      const setting = start(new FakeStorage(disk));
      let ended = 0;
      const check = new SettingCheck((wait: PromptWait) => {
        ended++;
        wait.cancel();
      });
      const screen = new FakeScreen();
      const first = setting.change(turnedOff, (): Promise<boolean> => check.ask(screen, silent));
      expect(await soon(first)).assertEqual('waits');
      // The person tries again.
      check.changeAsked();
      const second = setting.change(turnedOff, (): Promise<boolean> => check.ask(screen, passed));
      expect(await soon(first)).assertEqual('refused');
      expect(await soon(second)).assertEqual('saved');
      expect(ended).assertEqual(1);
      expect(start(new FakeStorage(disk)).value().on).assertFalse();
    });

    it('aChangeWhosePromptNeverAnswersEndsUnchangedWhenItsScreenGoes', 0, async () => {
      const disk = new FakeDisk();
      disk.text = ON;
      const setting = start(new FakeStorage(disk));
      const check = new SettingCheck((wait: PromptWait) => wait.cancel());
      const screen = new FakeScreen();
      const first = setting.change(turnedOff, (): Promise<boolean> => check.ask(screen, silent));
      // Another screen going away doesn't end it.
      check.gone(new FakeScreen());
      expect(await soon(first)).assertEqual('waits');
      check.gone(screen);
      expect(await soon(first)).assertEqual('refused');
      expect(setting.value().on).assertTrue();
      // The next change gets its turn.
      expect(await soon(setting.change(turnedOn, yes))).assertEqual('saved');
      expect(start(new FakeStorage(disk)).value().on).assertTrue();
    });

    it('aPromptThatWasEndedNeverChangesTheSettingWithALateYes', 0, async () => {
      const disk = new FakeDisk();
      disk.text = ON;
      const setting = start(new FakeStorage(disk));
      const check = new SettingCheck((wait: PromptWait) => wait.cancel());
      const prompt = new PromptWait();
      const first = setting.change(turnedOff, (): Promise<boolean> => check.ask(new FakeScreen(), () => prompt));
      await later();
      check.changeAsked();
      // The system's yes comes after the change was ended.
      prompt.result(true);
      expect(await soon(first)).assertEqual('refused');
      expect(setting.value().on).assertTrue();
      expect(start(new FakeStorage(disk)).value().on).assertTrue();
    });
  });
}
