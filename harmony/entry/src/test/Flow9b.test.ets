// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { TaskItem } from 'libinkstead_ohos.so';
import {
  bandOf,
  chipLabelOf,
  clockOf,
  dueLabelOf,
  laterChoices,
  parseRepeatRule,
  pickerFields,
  priorityChoiceOf,
  priorityLetter,
  quickDaysOf,
  reminderLabelOf,
  repeatChoiceOf,
  repeatFor,
  taskExtrasOf,
  taskTextOf,
  todoLineWith,
  toggleBand,
  topFolderOf,
  viewFilters,
  weekdayDateLabel
} from '../main/ets/tasks/TaskFlow9';
import { TaskView } from '../main/ets/tasks/TaskLine';

function task(text: string, source: string): TaskItem {
  return {
    id: text,
    path: 'School/The pendulum.md',
    source: source,
    line: 19,
    text: text,
    done: false,
    priority: 0,
    tags: [],
    projects: source === 'todotxt' ? ['Arabic'] : [],
    contexts: []
  };
}

export default function flow9bTest() {
  describe('Flow9b', () => {
    // Flow 9 T1 (Ali, 27 Nov 2026): priority as letters: A high (and highest), B medium, C low (and lowest).
    it('showsPriorityAsALetter', 0, () => {
      expect(priorityLetter(1)).assertEqual('A');
      expect(priorityLetter(2)).assertEqual('A');
      expect(priorityLetter(3)).assertEqual('B');
      expect(priorityLetter(4)).assertEqual('C');
      expect(priorityLetter(5)).assertEqual('C');
      expect(priorityLetter(0)).assertEqual('');
    });

    it('writesDatesAsMain', 0, () => {
      expect(weekdayDateLabel('2026-10-23', 'en')).assertEqual('Fri, Oct 23');
      expect(dueLabelOf('2026-10-25', '2026-10-25', 'Today', 'Tomorrow', 'en')).assertEqual('Today');
      expect(dueLabelOf('2026-10-26', '2026-10-25', 'Today', 'Tomorrow', 'en')).assertEqual('Tomorrow');
      expect(dueLabelOf('2026-10-27', '2026-10-25', 'Today', 'Tomorrow', 'en')).assertEqual('Tue, Oct 27');
      expect(clockOf('09:00')).assertEqual('9:00');
      expect(reminderLabelOf('2026-10-25 16:00', '2026-10-25', 'en')).assertEqual('16:00');
      expect(reminderLabelOf('2026-10-30 19:00', '2026-10-31', 'en')).assertEqual('Fri 19:00');
    });

    it('readsTaskTextAsMain', 0, () => {
      expect(taskTextOf(task('Compare the results with [[Lab 3: springs]] #lab', 'markdown')))
        .assertEqual('Compare the results with Lab 3: springs');
      expect(taskTextOf(task('See [[Notes/Other|it]]', 'markdown'))).assertEqual('See it');
      const todo = task('Review Arabic vocabulary +Arabic', 'todotxt');
      expect(taskTextOf(todo)).assertEqual('Review Arabic vocabulary');
      expect(taskExtrasOf(todo).join(' ')).assertEqual('+Arabic');
    });

    it('filterChips', 0, () => {
      const v = new TaskView();
      expect(viewFilters(v)).assertFalse();
      v.priorities = toggleBand(v, 'high');
      expect(v.priorities.join(',')).assertEqual('1,2');
      v.priorities = toggleBand(v, 'none');
      expect(v.priorities.join(',')).assertEqual('0,1,2');
      expect(toggleBand(v, 'high').join(',')).assertEqual('0');
      expect(viewFilters(v)).assertTrue();
      expect(bandOf(5)).assertEqual('low');
      expect(topFolderOf('School/Physics/Lab.md')).assertEqual('School');
      expect(topFolderOf('todo.txt')).assertEqual('');
      expect(chipLabelOf([], 'Tag', (s: string) => s, (n: number) => `${n} tags`)).assertEqual('Tag');
      expect(chipLabelOf(['Notebooks'], 'All sources', (s: string) => `From ${s}`, (n: number) => `${n}`))
        .assertEqual('From Notebooks');
      expect(chipLabelOf(['#lab', '+Arabic'], 'Tag', (s: string) => s, (n: number) => `${n} tags`)).assertEqual('2 tags');
    });

    it('pickerWritesWhatItShows', 0, () => {
      // Sunday Oct 25, weeks from Monday: next week is Nov 2, not tomorrow.
      expect(quickDaysOf('2026-10-25', 1).join(',')).assertEqual('2026-10-25,2026-10-26,2026-10-27,2026-11-02');
      expect(quickDaysOf('2026-10-28', 1)[3]).assertEqual('2026-11-02');
      expect(repeatChoiceOf(false, 'every week')).assertEqual('weekly');
      expect(repeatChoiceOf(true, '1d')).assertEqual('daily');
      expect(repeatChoiceOf(false, 'every monday')).assertEqual('custom');
      expect(repeatFor(false, 'custom', '')).assertEqual('every 2 weeks');
      expect(repeatFor(true, 'custom', '')).assertEqual('2w');
      expect(repeatFor(false, 'custom', 'every monday')).assertEqual('every monday');
      const r = parseRepeatRule(false, 'every 3 months');
      expect(r !== undefined && r.n === 3 && r.unit === 'month').assertTrue();
      const f = pickerFields({ priority: 0 }, '2026-10-27', '09:00', '', 'every week', 4);
      expect(f.due).assertEqual('2026-10-27');
      expect(f.reminder).assertEqual('2026-10-27 09:00');
      expect(f.recurrence).assertEqual('every week');
      expect(f.priority).assertEqual(4);
      expect(pickerFields({ priority: 2 }, '', '', '', '', 2).reminder === null).assertTrue();
      expect(priorityChoiceOf(1)).assertEqual(2);
      expect(priorityChoiceOf(5)).assertEqual(4);
    });

    it('todoLine', 0, () => {
      expect(todoLineWith('(B) 2026-10-20 Review Arabic vocabulary +Arabic due:2026-10-25',
        { due: '2026-10-26', reminder: '2026-10-26 18:00', recurrence: '1w', priority: 3 }))
        .assertEqual('(C) 2026-10-20 Review Arabic vocabulary +Arabic due:2026-10-26 rec:1w rem:2026-10-26T18:00');
    });

    it('laterChoices', 0, () => {
      const now = new Date(2026, 9, 25, 16, 0, 30).getTime();
      const later = laterChoices(now);
      expect(new Date(later[0]).getMinutes()).assertEqual(10);
      expect(new Date(later[1]).getHours()).assertEqual(17);
      expect(new Date(later[2]).getDate()).assertEqual(26);
      expect(new Date(later[2]).getHours()).assertEqual(9);
    });
  });
}
