// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { FingerModifierTracker, InkNotebook, InkPoint, LiveMathLine, LiveMathPage, StrokeView } from 'libinkstead_ohos.so';
import { CanvasInput, InkHost } from '../main/ets/canvas/CanvasInput';
import { CanvasSession } from '../main/ets/canvas/CanvasSession';
import { PageChangeM4, StrokeViewM4 } from '../main/ets/canvas/CanvasApi';
import { ToolSettings } from '../main/ets/canvas/ToolSettings';
import { StubLibrary } from '../main/ets/core/StubCore';
import {
  ADD_TO_SELECTION,
  answerAt,
  answerStrokes,
  defaultFingerModifiers,
  fingerChoices,
  joinNames,
  modifierFor,
  newModifierTracker,
  NOTHING,
  snapStraight,
  STRAIGHT_LINE,
  withFingerValue
} from '../main/ets/editor/InkTools';

class Host implements InkHost {
  strokes: StrokeView[] = [];
  canvas: CanvasSession = new CanvasSession();

  constructor(library: StubLibrary) {
    const book = library.openNotebook(library.createNotebook('Tools').id);
    const summary = book.pages()[0];
    const page = book.openPage(summary.id);
    this.canvas.attachBook(book);
    this.canvas.attachPage(page, summary);
    this.canvas.onChange = (c: PageChangeM4) => {
      this.strokes = page.strokes();
    };
  }

  addStroke(): StrokeView | undefined {
    return undefined;
  }

  erase(): void {
  }

  selectLasso(): string[] {
    return [];
  }

  deleteStrokes(): void {
  }

  transform(): string[] {
    return [];
  }
}

function pt(x: number, y: number, t: number): InkPoint {
  return { x: x, y: y, pressure: 0.5, altitude: Math.PI / 2, azimuth: 0, tMs: t };
}

function line(n: number, answer: string, x: number, y: number): LiveMathLine {
  const l: LiveMathLine = {
    line: n, text: '', bbox: [10, y, 100, y + 20], strokes: [`s_${n}`], name: null, nameSpan: null, showsAnswer: true,
    status: 'ok', value: null, answer: answer, answerAt: [x, y], missing: [], loopLines: [], duplicates: [],
    active: true, uses: [], latex: '', filled: '', detail: ''
  };
  return l;
}

export default function inkToolsTest() {
  describe('InkTools', () => {
    it('trackerFollowsTheCoreRules', 0, () => {
      const t: FingerModifierTracker = newModifierTracker();
      expect(t.fingerDown(1, 0, 0, 40, true)).assertEqual('ignore');
      expect(t.fingerDown(2, 0, 0, 5, false)).assertEqual('gesture');
      expect(t.fingerDown(3, 100, 100, null, true)).assertEqual('modifier');
      expect(t.heldAt()[0]).assertEqual(100);
      expect(t.fingerMove(3, 105, 104)).assertEqual('modifier');
      expect(t.fingerMove(3, 120, 100)).assertEqual('gesture');
      expect(t.isHeld()).assertFalse();
      expect(t.fingerDown(4, 0, 0, null, true)).assertEqual('modifier');
      expect(t.fingerUp(4)).assertEqual('released');
    });

    it('settingsAndStraightLines', 0, () => {
      const s = defaultFingerModifiers();
      expect(fingerChoices('lasso')[fingerChoices('lasso').length - 1]).assertEqual(NOTHING);
      expect(modifierFor(s, 'ballpoint', false, false)).assertEqual(STRAIGHT_LINE);
      expect(modifierFor(s, 'ballpoint', true, false)).assertEqual(NOTHING);
      expect(modifierFor(s, 'lasso', false, true)).assertEqual(NOTHING);
      expect(withFingerValue(s, 'lasso', 'removeFromSelection').lasso).assertEqual('removeFromSelection');
      const e = snapStraight(0, 0, 100, 3);
      expect(Math.abs(e[1]) < 0.01).assertTrue();
    });

    it('aHeldFingerStraightensTheStroke', 0, () => {
      const host = new Host(new StubLibrary());
      const input = new CanvasInput(host, new ToolSettings());
      input.down(pt(100, 100, 0), 1000);
      input.move(pt(150, 120, 10), 1010);
      input.applyBehavior(STRAIGHT_LINE);
      input.move(pt(250, 123, 20), 1020);
      const live = input.livePoints();
      expect(Math.abs(live[live.length - 1].y - 120) < 0.5).assertTrue();
      input.up(1030);
      expect(host.strokes.length).assertEqual(1);
      expect((host.strokes[0] as StrokeViewM4).id.length).assertLarger(0);
    });

    it('theLassoAddsToTheSelection', 0, () => {
      const host = new Host(new StubLibrary());
      const input = new CanvasInput(host, new ToolSettings());
      input.down(pt(10, 10, 0), 1000);
      input.move(pt(60, 10, 10), 1010);
      input.up(1020);
      input.down(pt(10, 200, 0), 2000);
      input.move(pt(60, 200, 10), 2010);
      input.up(2020);
      const ids = host.strokes.map((s: StrokeView) => s.id);
      expect(ids.length).assertEqual(2);
      input.tool = 'lasso';
      const loop = (y: number, t: number, add: boolean) => {
        input.down(pt(0, y - 20, 0), t);
        input.move(pt(80, y - 20, 10), t + 10);
        if (add) {
          input.applyBehavior(ADD_TO_SELECTION);
        }
        input.move(pt(80, y + 20, 20), t + 20);
        input.move(pt(0, y + 20, 30), t + 30);
        input.move(pt(0, y - 20, 40), t + 40);
        input.up(t + 50);
      };
      loop(10, 3000, false);
      expect(input.selection.strokes.length).assertEqual(1);
      loop(200, 4000, true);
      expect(input.selection.strokes.length).assertEqual(2);
    });

    it('liveMathSwitchAndAnswers', 0, () => {
      const library = new StubLibrary();
      const book: InkNotebook = library.openNotebook(library.createNotebook('Math').id);
      const first = book.pages()[0].id;
      expect(book.liveMathMode(first)).assertEqual('off');
      book.setLiveMathMode(first, 'notebook');
      expect(book.liveMathMode(first)).assertEqual('notebook');
      book.setLiveMathMode(first, 'off');
      expect(book.liveMathMode(first)).assertEqual('off');
      book.setLiveMathMode(first, 'page');
      expect(book.liveMathMode(first)).assertEqual('page');
      const p: LiveMathPage = { on: true, lines: [line(0, '8', 110, 50)], variables: [], changed: [], updated: [] };
      expect(answerAt(p, [], 115, 60)?.line).assertEqual(0);
      expect(answerAt(p, ['s_0'], 115, 60) === undefined).assertTrue();
      expect(joinNames(['a', 'b', 'c'], 'and')).assertEqual('a, b and c');
      // "12.5" kept as ink: 1, 2, the point and 5.
      expect(answerStrokes('12.5', 100, 50, 20).length).assertEqual(4);
    });
  });
}
