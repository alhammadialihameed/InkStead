// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { CanvasLibrary, CanvasNotebook, canvasNotebookOf } from '../main/ets/canvas/CanvasApi';
import { StubLibrary } from '../main/ets/core/StubCore';
import {
  addMonths, AGENDA_DEFAULT_MS, agendaEvents, dayKey, defaultPlanner, EventChip, eventText, layoutDay, monthsBetween,
  PlannerEvent, plannerPageCount, plannerProblem, todayKey, togglePageKind
} from '../main/ets/planner/PlannerModel';

const HOUR = 3600000;

export default function plannerTest() {
  describe('Planner', () => {
    it('agendaItemsBecomeEvents', 0, () => {
      const events = agendaEvents([
        { date: '2027-03-15', start: '09:30', end: null, title: 'Lab', source: 'task', path: 'a.md', line: 1 },
        { date: '2027-03-15', start: '13:00', end: '14:15', title: 'Exam', source: 'calendar', path: 'c.txt', line: 2 },
        { date: '2027-03-16', start: null, end: null, title: 'Essay due', source: 'task', path: 'b.md', line: 3 },
        { date: 'soon', start: null, end: null, title: 'Bad', source: 'task', path: 'b.md', line: 4 }
      ], '#123456');
      expect(events.length).assertEqual(3);
      expect(events[0].startMs).assertEqual(new Date(2027, 2, 15, 9, 30).getTime());
      expect(events[0].endMs - events[0].startMs).assertEqual(AGENDA_DEFAULT_MS);
      expect(events[1].endMs).assertEqual(new Date(2027, 2, 15, 14, 15).getTime());
      expect(events[2].allDay).assertTrue();
      expect(events[2].endMs - events[2].startMs).assertEqual(24 * HOUR);
      expect(events[2].color).assertEqual('#123456');
    });

    it('specAndPageCount', 0, () => {
      const spec = defaultPlanner(new Date(2027, 2, 15), 'Planner 2027', 'nl');
      expect(spec.from).assertEqual('2027-03');
      expect(spec.to).assertEqual('2028-02');
      expect(monthsBetween(spec.from, spec.to)).assertEqual(12);
      expect(defaultPlanner(new Date(2027, 0, 4), 'P', 'ar').to).assertEqual('2027-12');
      expect(defaultPlanner(new Date(2027, 0, 4), 'P', 'ar').weekStart).assertEqual('saturday');
      expect(addMonths('2027-11', 3)).assertEqual('2028-02');
      expect(monthsBetween('2027-05', '2027-04')).assertEqual(0);
      expect(monthsBetween('2027-5', '2027-06')).assertEqual(0);
      // A calendar year with every kind: 1 year + 12 months + 54 weeks + 365 days.
      spec.from = '2027-01';
      spec.to = '2027-12';
      expect(plannerPageCount(spec)).assertEqual(1 + 12 + 54 + 365);
      togglePageKind(spec, 'week');
      togglePageKind(spec, 'day');
      expect(spec.pages.join(',')).assertEqual('year,month');
      togglePageKind(spec, 'day');
      expect(spec.pages.join(',')).assertEqual('year,month,day');
      expect(plannerProblem(spec)).assertEqual('');
      spec.to = '2029-12';
      expect(plannerProblem(spec)).assertEqual('tooLong');
      spec.to = '2027-12';
      spec.title = ' ';
      expect(plannerProblem(spec)).assertEqual('title');
      expect(todayKey(spec, new Date(2027, 6, 9))).assertEqual('2027-07-09');
      expect(dayKey(new Date(2027, 6, 9))).assertEqual('2027-07-09');
    });

    it('createsAndFindsToday', 0, () => {
      const library = new StubLibrary();
      const lib: CanvasLibrary = library;
      const spec = defaultPlanner(new Date(2027, 0, 1), 'Planner', 'en');
      spec.pages = ['month'];
      const item = lib.createPlanner('', spec);
      const book = canvasNotebookOf(library.openNotebook(item.notebookId as string)) as CanvasNotebook;
      const page = book.plannerPage(todayKey(spec, new Date(2027, 4, 20)));
      expect(page !== undefined && page !== null).assertTrue();
    });

    it('laysOutEvents', 0, () => {
      const day = new Date(2027, 2, 15).getTime();
      const events: PlannerEvent[] = [
        new PlannerEvent('Holiday', day, day + 24 * HOUR, true, '#3366cc'),
        new PlannerEvent('Lecture', day + 9 * HOUR, day + 11 * HOUR, false, '#3366cc'),
        new PlannerEvent('Lab', day + 10 * HOUR, day + 12 * HOUR, false, '#3366cc'),
        new PlannerEvent('Lunch', day + 12 * HOUR, day + 13 * HOUR, false, '#3366cc'),
        new PlannerEvent('Late', day + 23 * HOUR, day + 24 * HOUR, false, '#3366cc')
      ];
      const chips: EventChip[] = layoutDay(events, day, 0, 0, 200, 22 + 120, 8, 20, false);
      expect(chips.length).assertEqual(4);
      expect(chips[0].event.title).assertEqual('Holiday');
      expect(chips[1].w).assertClose(98, 0.01);
      expect(chips[2].x).assertClose(100, 0.01);
      expect(chips[1].y).assertClose(22 + 10, 0.01);
      expect(chips[3].w).assertClose(198, 0.01);
      const rtl = layoutDay(events, day, 0, 0, 200, 142, 8, 20, true);
      expect(rtl[1].x).assertClose(100, 0.01);
      expect(eventText(events[1], (ms: number) => `${new Date(ms).getHours()}:00`)).assertEqual('9:00–11:00 Lecture');
    });
  });
}
