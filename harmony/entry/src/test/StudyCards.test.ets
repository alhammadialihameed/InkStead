// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { StrokeStyle, StrokeView } from 'libinkstead_ohos.so';
import { StubLibrary } from '../main/ets/core/StubCore';
import {
  ANSWER_SELECT, ANSWER_TYPE, CardsHost, NotebookCards, strokesSvg, writtenInk
} from '../main/ets/study/NotebookCards';
import { Study } from '../main/ets/study/StudyCore';

function stroke(id: string, x: number, y: number, tool: string): StrokeView {
  // Tape is an M4 tool, outside the M1 type of StrokeStyle.tool.
  const style = JSON.parse(`{"tool":"${tool.length > 0 ? tool : 'ballpoint'}","color":"#1F5FBFFF","width":2}`) as StrokeStyle;
  return {
    id: id,
    style: style,
    bbox: { x: x, y: y, width: 40, height: 10 },
    outline: [x, y, x + 40, y, x + 40, y + 10, x, y + 10],
    opacity: 1,
    layer: '',
    z: '',
    fillOutline: []
  };
}

class FakeHost implements CardsHost {
  selected: StrokeView[] = [];
  strokes: StrokeView[] = [];
  page: string = 'p1';

  notebookId(): string {
    return 'n1';
  }

  pageId(): string {
    return this.page;
  }

  selectedStrokes(): StrokeView[] {
    return this.selected;
  }

  pageStrokes(): StrokeView[] {
    return this.strokes;
  }

  clearSelection(): void {
    this.selected = [];
  }
}

export default function studyCardsTest() {
  describe('StudyCards', () => {
    it('makesACardFromALassoAndATypedAnswer', 0, () => {
      const host = new FakeHost();
      const cards = new NotebookCards(new Study(new StubLibrary()), host);
      expect(cards.startFlashcard()).assertFalse();
      host.selected = [stroke('s1', 10, 20, ''), stroke('s2', 60, 40, '')];
      expect(cards.startFlashcard()).assertTrue();
      expect(host.selected.length).assertEqual(0);
      const d = cards.draft;
      expect(d?.question?.selection.bbox.join(',')).assertEqual('10,20,100,50');
      expect(d?.deckFile).assertEqual('Flashcards/n1.md');
      expect(d?.answerMode).assertEqual(ANSWER_TYPE);
      expect(d?.ready(false)).assertFalse();
      if (d !== undefined) {
        d.answerText = 'ATP';
      }
      expect(d?.ready(false)).assertTrue();
      expect(cards.save([])).assertEqual('');
      expect(cards.draft).assertUndefined();
      expect(cards.pageCards()).assertEqual(1);
      expect(cards.markBoxes()[0].width).assertEqual(90);
      host.page = 'p2';
      cards.refreshMarks();
      expect(cards.pageCards()).assertEqual(0);
    });

    it('quickModeMakesACardFromTwoLassos', 0, () => {
      const host = new FakeHost();
      const cards = new NotebookCards(new Study(new StubLibrary()), host);
      host.selected = [stroke('q1', 0, 0, '')];
      cards.startFlashcard();
      cards.setQuick(true);
      expect(cards.draft?.answerMode).assertEqual(ANSWER_SELECT);
      expect(cards.draft?.waitingForAnswer).assertTrue();
      host.selected = [stroke('a1', 0, 50, '')];
      expect(cards.lassoForCard()).assertTrue();
      expect(cards.save([])).assertEqual('');
      // The next draft waits for a question.
      expect(cards.draft?.question).assertUndefined();
      host.selected = [stroke('q2', 0, 100, '')];
      expect(cards.lassoForCard()).assertFalse();
      expect(cards.draft?.question?.selection.strokes.join(',')).assertEqual('q2');
      host.selected = [stroke('a2', 0, 150, '')];
      expect(cards.lassoForCard()).assertTrue();
      cards.save([]);
      expect(cards.end()).assertEqual(2);
      expect(cards.draft).assertUndefined();
      // Tape alone is not a side of a card.
      host.selected = [stroke('t1', 0, 0, 'tape')];
      expect(cards.startFlashcard()).assertFalse();
    });

    it('occlusionCardsFromALasso', 0, () => {
      const host = new FakeHost();
      const cards = new NotebookCards(new Study(new StubLibrary()), host);
      host.selected = [stroke('s1', 10, 10, ''), stroke('t1', 20, 12, 'tape')];
      expect(cards.startOcclusion()).assertTrue();
      const d = cards.occlusion;
      expect(d?.box.x).assertEqual(6);
      expect(d?.box.width).assertEqual(48);
      expect(d?.side.selection.strokes.join(',')).assertEqual('s1');
      // Nothing to hide yet: nothing is saved.
      expect(cards.saveOcclusion()).assertEqual('');
      expect(cards.occlusion === undefined).assertFalse();
      if (d !== undefined) {
        d.shapes = [{ id: 7, shape: 'rect', x: 0.1, y: 0.1, width: 0.3, height: 0.5, d: '', label: 'nucleus' }];
        expect(d.numbered()[0].id).assertEqual(1);
      }
      expect(cards.saveOcclusion()).assertEqual('');
      expect(cards.occlusion).assertUndefined();
      expect(cards.pageCards()).assertEqual(1);
      host.strokes = [stroke('t1', 0, 0, 'tape'), stroke('s1', 0, 0, '')];
      expect(cards.tapeStrips()).assertEqual(1);
      expect(cards.occlusionFromTape().length > 0).assertTrue();
    });

    it('previewsAndWrittenAnswers', 0, () => {
      const svg = strokesSvg([stroke('s1', 10, 20, '')]);
      expect(svg.indexOf('viewBox="4.0 14.0 52.0 22.0"') > 0).assertTrue();
      expect(svg.indexOf('fill="#1F5FBF"') > 0).assertTrue();
      expect(strokesSvg([])).assertEqual('');
      const ink = writtenInk([[1, 2, 3, 4], [5]]);
      expect(ink.length).assertEqual(1);
      expect(ink[0].points.length).assertEqual(2);
      expect(ink[0].points[1].x).assertEqual(3);
    });
  });
}
