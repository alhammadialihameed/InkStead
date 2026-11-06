// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { StudyCard } from 'libinkstead_ohos.so';
import {
  forecastTotals, heatStart, monthStarts, reviewTotals, SessionTally, STAT_RANGES, statRange
} from '../main/ets/study/StatsMath';
import { pageNumber, parseCardSource } from '../main/ets/study/SourcePanel';

function card(id: string): StudyCard {
  const c: StudyCard = {
    id: id, block: 'b', path: 'n.md', line: 0, deck: 'd', form: 'inline', side: 0, front: 'Q', back: 'A',
    image: null, masks: [], mode: '', asked: 0, source: null
  };
  return c;
}

export default function statsMathTest() {
  describe('StatsMath', () => {
    it('rangesAreSevenAndThirtyDays', 0, () => {
      expect(STAT_RANGES.length).assertEqual(2);
      expect(statRange(7)).assertEqual(7);
      expect(statRange(30)).assertEqual(30);
      expect(statRange(365)).assertEqual(30);
    });

    it('monthLabelsSitInTheWeekTheMonthStarts', 0, () => {
      const start = new Date(2025, 10, 7);
      const months = monthStarts(start, 365);
      expect(months.map((m) => m.day.getMonth() + 1).join(',')).assertEqual('12,2,4,6,8,10');
      expect(months[0].col).assertEqual(3);
      expect(monthStarts(start, 365, 7, 1).length).assertEqual(12);
      expect(monthStarts(start, 0).length).assertEqual(0);
    });

    it('heatStartFallsBackToCountingBack', 0, () => {
      const today = new Date(2026, 10, 6);
      expect(heatStart('2025-11-07', 365, today).getTime()).assertEqual(new Date(2025, 10, 7).getTime());
      expect(heatStart('', 365, today).getTime()).assertEqual(new Date(2025, 10, 7).getTime());
    });

    it('chartTotalsComeFromTheDays', 0, () => {
      const t = reviewTotals([10, 0, 20], [2, 0, 5]);
      expect(t.right).assertEqual(30);
      expect(t.again).assertEqual(7);
      expect(t.most).assertEqual(25);
      const f = forecastTotals([3, 9, 4, 9]);
      expect(f.cards).assertEqual(25);
      expect(f.busiest).assertEqual(1);
      expect(forecastTotals([0, 0]).busiest).assertEqual(-1);
    });

    it('tallyCountsNewCardsAndMisses', 0, () => {
      const t = new SessionTally();
      t.rated(card('c1'), 'new', 3);
      t.rated(card('c2'), 'new', 1);
      t.rated(card('c3'), 'review', 1);
      t.rated(card('c2'), 'learning', 3);
      expect(t.newLearned).assertEqual(2);
      expect(t.missedCards.map((c) => c.id).join(',')).assertEqual('c2,c3');
      t.undo();
      expect(t.newLearned).assertEqual(2);
      t.undo();
      expect(t.missedCards.map((c) => c.id).join(',')).assertEqual('c2');
      t.undo();
      expect(t.newLearned).assertEqual(1);
      expect(t.missedCards.length).assertEqual(0);
      t.undo();
      t.undo();
      expect(t.newLearned).assertEqual(0);
    });

    it('sourceLinksNameTheNotebookAndPage', 0, () => {
      const s = parseCardSource('School/Physics lab.ink#page=p-AB12');
      expect(s?.notebook).assertEqual('School/Physics lab.ink');
      expect(s?.page).assertEqual('p-AB12');
      expect(s?.title()).assertEqual('Physics lab');
      expect(s?.svg()).assertEqual('School/Physics lab.ink/p-AB12.svg');
      expect(parseCardSource('Biology/Cell.md')).assertUndefined();
      expect(parseCardSource(null)).assertUndefined();
      const book = '{"pages":[{"id":"p-2","order":"a1"},{"id":"p-1","order":"a0"},{"id":"p-3","order":"a2"}]}';
      expect(pageNumber(book, 'p-1')).assertEqual(1);
      expect(pageNumber(book, 'p-3')).assertEqual(3);
      expect(pageNumber(book, 'p-9')).assertEqual(0);
      expect(pageNumber('not json', 'p-1')).assertEqual(0);
    });
  });
}
