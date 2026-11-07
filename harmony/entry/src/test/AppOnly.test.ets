// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { TipSession, Tips, TipStore } from '../main/ets/common/Onboarding';
import {
  cleanTapTimeout, cleanTextScale, parseReminderTime, reminderParts, seenDay
} from '../main/ets/common/SettingsChoices';
import { ImportApp, ImportProgress, IMPORT_APPS } from '../main/ets/core/ImportFlow';
import { ImportJob, sidebarPercent } from '../main/ets/core/ImportRunner';

class TimedTips implements TipStore {
  on: boolean = true;
  seen: string = '';
  seenAt: string = '';

  readOn(): boolean {
    return this.on;
  }

  writeOn(on: boolean): void {
    this.on = on;
  }

  readSeen(): string {
    return this.seen;
  }

  writeSeen(seen: string): void {
    this.seen = seen;
  }

  readSeenAt(): string {
    return this.seenAt;
  }

  writeSeenAt(seenAt: string): void {
    this.seenAt = seenAt;
  }
}

/** Flows 1, 8 and 11: the logic this round adds, the same rules as Android. */
export default function appOnlyTest() {
  describe('AppOnly', () => {
    it('tapTimeoutAndTextSizeSnapToTheirChoices', 0, () => {
      expect(cleanTapTimeout(undefined)).assertEqual(250);
      expect(cleanTapTimeout(210)).assertEqual(200);
      expect(cleanTapTimeout(400)).assertEqual(350);
      expect(cleanTextScale(undefined)).assertEqual(100);
      expect(cleanTextScale(118)).assertEqual(115);
      expect(cleanTextScale(300)).assertEqual(150);
    });

    it('reminderTimeIsHoursAndMinutesOrOff', 0, () => {
      expect(parseReminderTime('19:00')).assertEqual('19:00');
      expect(parseReminderTime('7:05')).assertEqual('07:05');
      expect(parseReminderTime('off')).assertEqual('');
      expect(parseReminderTime('25:00')).assertEqual('');
      expect(reminderParts('07:05')[0]).assertEqual(7);
      expect(reminderParts('07:05')[1]).assertEqual(5);
    });

    it('aSeenTipSaysTodayYesterdayOrEarlier', 0, () => {
      const now = new Date(2026, 10, 7, 10, 0).getTime();
      expect(seenDay(new Date(2026, 10, 7, 0, 5).getTime(), now)).assertEqual('today');
      expect(seenDay(new Date(2026, 10, 6, 23, 59).getTime(), now)).assertEqual('yesterday');
      expect(seenDay(new Date(2026, 10, 5, 12, 0).getTime(), now)).assertEqual('earlier');
    });

    it('seenTipsAreListedLatestFirst', 0, () => {
      const store = new TimedTips();
      let now = 1000;
      const session = new TipSession();
      const tips = new Tips(store, session, () => now);
      expect(tips.seenList().length).assertEqual(0);
      expect(tips.offer('writeHint')).assertTrue();
      tips.dismiss();
      session.newOpen();
      now = 5000;
      expect(tips.offer('twoFingerUndo')).assertTrue();
      const list = new Tips(store, new TipSession()).seenList();
      expect(list.length).assertEqual(2);
      expect(list[0].id).assertEqual('twoFingerUndo');
      expect(list[0].atMs).assertEqual(5000);
      expect(list[1].id).assertEqual('writeHint');
      // Seen before times were kept: listed last, without a day.
      store.seen = store.seen + ',lassoDrag';
      const later = new Tips(store, new TipSession()).seenList();
      expect(later[later.length - 1].id).assertEqual('lassoDrag');
      expect(later[later.length - 1].atMs).assertEqual(0);
      tips.reset();
      expect(new Tips(store, new TipSession()).seenList().length).assertEqual(0);
    });

    it('theSidebarPercentNeverSaysDoneBeforeTheEnd', 0, () => {
      const app: ImportApp = IMPORT_APPS[0];
      expect(sidebarPercent(null)).assertEqual(-1);
      const job = new ImportJob(app, '', ['a', 'b', 'c']);
      expect(sidebarPercent(job)).assertEqual(0);
      job.progress = new ImportProgress(3, 3);
      expect(sidebarPercent(job)).assertEqual(99);
      job.finished = true;
      expect(sidebarPercent(job)).assertEqual(-1);
      // One import call with no steps inside: no number.
      expect(sidebarPercent(new ImportJob(app, '', ['a']))).assertEqual(-2);
    });
  });
}
