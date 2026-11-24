// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { Reminder } from 'libinkstead_ohos.so';
import { decodeState, encodeState, planReminders, reminderLook, ReminderState, Scheduled } from '../main/ets/tasks/ReminderPlan';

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
  });
}
