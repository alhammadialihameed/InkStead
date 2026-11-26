// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { StubLibrary } from '../main/ets/core/StubCore';
import { cardMarkLine } from '../main/ets/study/CardMarks';
import { ReviewModel, StudyRequest } from '../main/ets/study/ReviewModel';
import { shelfOf, Study, waitingToday } from '../main/ets/study/StudyCore';
import {
  amount, cardPieces, deckTitle, embedTarget, firstLine, heatLevel, inlineRuns, intervalLabel, lastN, minutesFor,
  newDeckText, pathPoints, scaledPath, speakable, StudyColors
} from '../main/ets/study/StudyFormat';
import { solidMix } from '../main/ets/design/ColorMix';
import { DEFAULT_COLOR_MODE, inkColors } from '../main/ets/design/Theme';

const NOW = new Date(2027, 2, 15, 10, 0).getTime();

function study(): Study {
  return new Study(new StubLibrary());
}

export default function studyTest() {
  describe('Study', () => {
    it('cardSidesSplitIntoTextAndPictures', 0, () => {
      expect(embedTarget('![[Flashcards/_media/q1.svg]]')).assertEqual('Flashcards/_media/q1.svg');
      expect(embedTarget('![[cell.png|300]]')).assertEqual('cell.png');
      expect(embedTarget('![a cell](my%20cell.png "Cell")')).assertEqual('my cell.png');
      expect(embedTarget('Just text')).assertUndefined();
      const pieces = cardPieces('What is this?\n![[cell.png]]\nAnd this?');
      expect(pieces.length).assertEqual(3);
      expect(pieces[0].kind).assertEqual('text');
      expect(pieces[1].kind).assertEqual('image');
      expect(pieces[1].value).assertEqual('cell.png');
      expect(firstLine('![[q.svg]]', 'Handwriting')).assertEqual('Handwriting');
      expect(firstLine('The ==cell== [...] here\nsecond', 'H')).assertEqual('The cell … here');
      expect(speakable('**Bold** [...] `x`\n![[q.svg]]')).assertEqual('Bold … x');
    });

    it('inlineMarkdownWithClozeGaps', 0, () => {
      const runs = inlineRuns('The **cell** keeps [...] in, and _its_ ==membrane==.', true);
      const gaps = runs.filter((r) => r.gap).map((r) => r.text);
      expect(gaps.length).assertEqual(2);
      expect(gaps[0]).assertEqual(' … ');
      expect(gaps[1]).assertEqual('membrane');
      expect(runs.find((r) => r.text === 'cell')?.bold).assertTrue();
      expect(runs.find((r) => r.text === 'its')?.italic).assertTrue();
      // snake_case stays as it is, and [...] is text outside cloze cards.
      expect(inlineRuns('snake_case_name', false).map((r) => r.text).join('')).assertEqual('snake_case_name');
      expect(inlineRuns('a [...] b', false).some((r) => r.gap)).assertFalse();
      expect(inlineRuns('`a*b`', false)[0].code).assertTrue();
    });

    it('intervalsAndAmounts', 0, () => {
      expect(intervalLabel(30000).unit).assertEqual('min');
      expect(intervalLabel(30000).value).assertEqual(1);
      expect(intervalLabel(10 * 60000).value).assertEqual(10);
      expect(intervalLabel(5 * 3600000).unit).assertEqual('h');
      expect(intervalLabel(4 * 86400000).unit).assertEqual('d');
      expect(intervalLabel(90 * 86400000).unit).assertEqual('mo');
      expect(intervalLabel(90 * 86400000).value).assertEqual(3);
      expect(intervalLabel(548 * 86400000).unit).assertEqual('y');
      expect(intervalLabel(548 * 86400000).value).assertEqual(1.5);
      expect(amount(0.05)).assertEqual('');
      expect(amount(3.46)).assertEqual('3.5');
      expect(amount(12.4)).assertEqual('12');
      expect(amount(0)).assertEqual('0');
      expect(minutesFor(0, 0)).assertEqual(1);
      expect(minutesFor(20, 9000)).assertEqual(3);
    });

    it('decksColorsAndCharts', 0, () => {
      expect(deckTitle('biology/cell')).assertEqual('biology / cell');
      expect(newDeckText('  Dutch   words ')).assertEqual('#flashcards/Dutch-words\n\nQuestion::Answer\n');
      expect(heatLevel(0, 10)).assertEqual(0);
      expect(heatLevel(1, 10)).assertEqual(1);
      expect(heatLevel(10, 10)).assertEqual(4);
      // A fainter shade is one solid color mixed into the surface (#237: no opacity on tokens).
      expect(solidMix('#3A62C9', '#FFFFFF', 0.5)).assertEqual('#9DB1E4');
      expect(solidMix('#FF3A62C9', '#FFFFFF', 1)).assertEqual('#3A62C9');
      expect(solidMix('#3A62C9', '#FFFFFF', 0)).assertEqual('#FFFFFF');
      expect(solidMix('red', '#FFFFFF', 0.5)).assertEqual('#FFFFFF');
      const colors = StudyColors.of(inkColors(DEFAULT_COLOR_MODE));
      expect(colors.rating(1)).assertEqual(colors.again);
      expect(colors.phase('relearning')).assertEqual(colors.learning);
      expect(colors.phase('new')).assertEqual(inkColors(DEFAULT_COLOR_MODE).accent);
      expect(lastN([1, 2], 4).join(',')).assertEqual('0,0,1,2');
      expect(lastN([1, 2, 3], 2).join(',')).assertEqual('2,3');
      expect(pathPoints('M0.1 0.2 L0.5,0.2 L0.3 0.9 Z').length).assertEqual(3);
      expect(scaledPath('M0.1 0.2 L0.5 0.2 Z', 100, 50)).assertEqual('M10.0 10.0 L50.0 10.0 Z');
      expect(scaledPath('', 10, 10)).assertEqual('');
    });

    it('overviewCountsAndShelf', 0, () => {
      const o = study().overview(NOW);
      expect(o.decks.map((d) => d.deck).join(',')).assertEqual('biology,biology/cell,dutch');
      // The parent deck holds its subdeck's cards; the shelf has the decks without subdecks.
      expect(shelfOf(o).map((d) => d.deck).join(',')).assertEqual('biology/cell,dutch');
      expect(waitingToday(o)).assertEqual(4);
      expect(o.nextDueMs).assertNull();
      expect(study().cardMarks('Biology.md').length).assertEqual(3);
      expect(cardMarkLine('a\n  Q::A  \n', 1)).assertEqual('Q::A');
      expect(cardMarkLine('a', 5)).assertEqual('');
    });

    it('reviewSessionTurnsRatesAndUndoes', 0, () => {
      let now = NOW;
      const m = new ReviewModel(study(), new StudyRequest('biology', 'biology', false), () => now);
      m.start();
      expect(m.total).assertEqual(3);
      expect(m.card?.id).assertEqual('c_1');
      expect(m.ratings().length).assertEqual(4);
      // A rating before the turn only turns the card.
      m.rate(3);
      expect(m.flipped).assertTrue();
      expect(m.done).assertEqual(0);
      now += 8000;
      m.rate(3);
      expect(m.done).assertEqual(1);
      expect(m.flipped).assertFalse();
      expect(m.card?.id).assertEqual('c_2');
      m.undo();
      expect(m.done).assertEqual(0);
      expect(m.card?.id).assertEqual('c_1');
      m.suspendCard();
      expect(m.card?.id).assertEqual('c_2');
      m.flipped = true;
      m.rate(1);
      m.flipped = true;
      m.rate(4);
      expect(m.finished).assertTrue();
      expect(m.card).assertUndefined();
      expect(m.summary.ratings).assertEqual(2);
      expect(m.summary.byRating.join(',')).assertEqual('1,0,0,1');
      expect(m.streak).assertEqual(1);
      expect(m.nextDueMs).assertEqual(now + 86400000);
    });

    it('practiceShowsCardsWithoutRating', 0, () => {
      const s = study();
      const m = new ReviewModel(s, new StudyRequest('', 'Practice', true), () => NOW);
      m.start();
      expect(m.total).assertEqual(4);
      expect(m.twoButtons()).assertTrue();
      expect(m.ratings().join(',')).assertEqual('1,3');
      m.rate(3);
      expect(m.done).assertEqual(1);
      m.undo();
      expect(m.done).assertEqual(1);
      expect(s.summary('', NOW).ratings).assertEqual(0);
    });
  });
}
