// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { Reminder } from 'libinkstead_ohos.so';
import {
  decodeState, encodeState, HARMONY_REMINDER_LIMIT, planReminders, ReminderLook, reminderLook, ReminderState,
  ReminderStore, ReminderSystem, Scheduled, syncReminders, wantedReminders
} from '../main/ets/tasks/ReminderPlan';

function reminder(id: string, at: number): Reminder {
  const r: Reminder = { id: id, taskId: 't-' + id, title: 'Call the dentist', body: 'School/Plan.md', path: 'School/Plan.md', line: 3, fireAtMs: at };
  return r;
}

function scheduled(id: string, systemId: number, at: number): Scheduled {
  const s = new Scheduled();
  s.stableId = id;
  s.systemId = systemId;
  s.fireAtMs = at;
  s.taskId = 't-' + id;
  return s;
}

/**
 * Reminders while the app lock is on (UI-26, security review; Android and iPad/iPhone in #545): the lock screen
 * shows "Reminder" only, there are no buttons, and a tap opens the task after the unlock.
 */
/** The system's reminder agent, in memory. */
class FakeSystem implements ReminderSystem {
  published: string[] = [];
  cancelled: number[] = [];
  /** The system can't say which reminders it has. */
  unknown: boolean = false;
  private next: number = 1;
  private live: Set<number> = new Set<number>();

  async validIds(): Promise<Set<number> | undefined> {
    return this.unknown ? undefined : new Set<number>(this.live);
  }

  async cancel(systemId: number): Promise<void> {
    this.cancelled.push(systemId);
    this.live.delete(systemId);
  }

  async publish(r: Reminder, look: ReminderLook): Promise<number> {
    const id = this.next++;
    this.published.push(r.id);
    this.live.add(id);
    return id;
  }
}

/** This device's state, in memory. `failSaves`: saving fails that many times. */
class FakeStore implements ReminderStore {
  saved: ReminderState = new ReminderState();
  heldNow: boolean = false;
  failSaves: number = 0;
  /** The stored state can't be read. */
  unreadable: boolean = false;

  state(): ReminderState | undefined {
    return this.unreadable ? undefined : decodeState(encodeState(this.saved));
  }

  save(state: ReminderState): boolean {
    if (this.failSaves > 0) {
      this.failSaves--;
      return false;
    }
    this.saved = decodeState(encodeState(state)) ?? new ReminderState();
    return true;
  }

  held(): boolean {
    return this.heldNow;
  }

  clearHeld(): void {
    this.heldNow = false;
  }
}

export default function reminderPrivacyTest() {
  describe('ReminderPrivacy', () => {
    it('withTheLockOnAReminderShowsNoTaskAndNoButtons', 0, () => {
      const locked = reminderLook(true);
      expect(locked.hidesText).assertTrue();
      expect(locked.buttons).assertFalse();
      const open = reminderLook(false);
      expect(open.hidesText).assertFalse();
      expect(open.buttons).assertTrue();
    });

    it('turningTheLockOnOrOffPublishesEveryReminderAgain', 0, () => {
      const desired = [reminder('a', 1000), reminder('b', 2000)];
      const have = [scheduled('a', 7, 1000), scheduled('b', 8, 2000)];
      // The same look: nothing changes.
      const same = planReminders(desired, have, false);
      expect(same.keep.length).assertEqual(2);
      expect(same.add.length).assertEqual(0);
      // Published with the text and now the lock is on (or the other way round): all of them again.
      const again = planReminders(desired, have, true);
      expect(again.cancel.length).assertEqual(2);
      expect(again.add.length).assertEqual(2);
      expect(again.keep.length).assertEqual(0);
    });

    it('theStateRemembersHowTheRemindersWerePublished', 0, () => {
      const s = new ReminderState();
      expect(s.hidden).assertFalse();
      s.hidden = true;
      expect(decodeState(encodeState(s))?.hidden).assertTrue();
      // Saved before this existed: published with the text.
      expect(decodeState('{"scheduled":[],"handled":[],"lastCheckMs":5}')?.hidden).assertFalse();
    });

    it('focusModeNeverTakesRemindersAway', 0, () => {
      const now = 1000;
      const all = [reminder('a', now + 60000), reminder('b', now + 120000)];
      const kept = [scheduled('a', 1, now + 60000), scheduled('b', 2, now + 120000)];
      // Held or not, the system keeps them: they ring even if the app ends while focus mode is on.
      const diff = planReminders(wantedReminders(all, now, true), kept);
      expect(diff.cancel.length).assertEqual(0);
      expect(diff.keep.length).assertEqual(2);
      expect(wantedReminders(all, now, true).map((r: Reminder) => r.id).join()).assertEqual('a,b');
    });

    it('aDeviceThatAnOlderVersionLeftHeldGetsEveryReminderBackAtOnce', 0, () => {
      const now = 1000;
      const all: Reminder[] = [];
      for (let i = 0; i < HARMONY_REMINDER_LIMIT + 3; i++) {
        all.push(reminder(`r${i}`, now + (i + 1) * 60000));
      }
      // The older version cancelled them all and saved an empty schedule.
      const diff = planReminders(wantedReminders(all, now, true), []);
      expect(diff.add.length).assertEqual(HARMONY_REMINDER_LIMIT);
      expect(diff.cancel.length).assertEqual(0);
    });

    it('aHoldThatAnOlderVersionLeftEndsOnlyOnceEveryReminderIsBackAndSaved', 0, async () => {
      const now = 1000;
      const all = [reminder('a', now + 60000), reminder('b', now + 120000), reminder('c', now + 180000)];
      const system = new FakeSystem();
      const store = new FakeStore();
      // An older version cancelled them all for focus mode, and saved that.
      store.heldNow = true;
      store.failSaves = 1;
      await syncReminders(system, store, all, now, reminderLook(false));
      expect(system.published.join()).assertEqual('a,b,c');
      // The state with them couldn't be saved: the hold stays, so the next sync looks again.
      expect(store.heldNow).assertTrue();
      await syncReminders(system, store, all, now, reminderLook(false));
      expect(store.heldNow).assertFalse();
      expect(store.saved.scheduled.length).assertEqual(3);
      expect(system.cancelled.length).assertEqual(0);
    });

    it('aSyncThatCannotReadTheSystemsRemindersChangesNothing', 0, async () => {
      const now = 1000;
      const all = [reminder('a', now + 60000), reminder('b', now + 120000)];
      const system = new FakeSystem();
      const store = new FakeStore();
      await syncReminders(system, store, all, now, reminderLook(false));
      expect(system.published.join()).assertEqual('a,b');
      const before = encodeState(store.saved);
      system.unknown = true;
      for (let i = 0; i < 3; i++) {
        await syncReminders(system, store, all, now, reminderLook(false));
      }
      // Nothing published twice, nothing cancelled, nothing saved.
      expect(system.published.join()).assertEqual('a,b');
      expect(system.cancelled.length).assertEqual(0);
      expect(encodeState(store.saved)).assertEqual(before);
    });

    it('aStoredStateThatCannotBeReadIsNeverTakenAsEmpty', 0, async () => {
      // Nothing stored is an empty state; a damaged one is unknown.
      expect(decodeState('')?.scheduled.length).assertEqual(0);
      expect(decodeState('{damaged') === undefined).assertTrue();
      expect(decodeState('null') === undefined).assertTrue();
      const now = 1000;
      const all = [reminder('a', now + 60000), reminder('b', now + 120000)];
      const system = new FakeSystem();
      const store = new FakeStore();
      await syncReminders(system, store, all, now, reminderLook(false));
      expect(system.published.join()).assertEqual('a,b');
      const before = encodeState(store.saved);
      store.unreadable = true;
      await syncReminders(system, store, all, now, reminderLook(false));
      // Nothing published again, nothing cancelled, and the ids already published aren't saved over.
      expect(system.published.join()).assertEqual('a,b');
      expect(system.cancelled.length).assertEqual(0);
      expect(encodeState(store.saved)).assertEqual(before);
    });
  });
}
