// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { Reminder } from 'libinkstead_ohos.so';
import {
  decodeState, encodeState, HARMONY_REMINDER_LIMIT, planReminders, reminderLook, ReminderState, Scheduled,
  wantedReminders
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
      expect(decodeState(encodeState(s)).hidden).assertTrue();
      // Saved before this existed: published with the text.
      expect(decodeState('{"scheduled":[],"handled":[],"lastCheckMs":5}').hidden).assertFalse();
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
  });
}
