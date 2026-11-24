// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { LiveMathLine, LiveMathPage, StrokeStyle, StrokeView } from 'libinkstead_ohos.so';
import { answerAt, answerBoxes } from '../main/ets/editor/InkTools';
import { TapeState, tapeStrips } from '../main/ets/canvas/ToolsMath';
import { reachable } from '../main/ets/common/A11yRules';

function line(n: number, answer: string, x: number, y: number): LiveMathLine {
  const l: LiveMathLine = {
    line: n, text: '', bbox: [10, y, 100, y + 20], strokes: [`s_${n}`], name: null, nameSpan: null, showsAnswer: true,
    status: 'ok', value: null, answer: answer, answerAt: [x, y], missing: [], loopLines: [], duplicates: [],
    active: true, uses: [], latex: '', filled: '', detail: ''
  };
  return l;
}

function stroke(id: string, x: number, y: number, tool: string): StrokeView {
  // Tape is an M4 tool, outside the M1 type of StrokeStyle.tool.
  const style = JSON.parse(`{"tool":"${tool}","color":"#F2D46BFF","width":8}`) as StrokeStyle;
  return {
    id: id, style: style, bbox: { x: x, y: y, width: 120, height: 8 }, outline: [], opacity: 1, layer: '', z: '',
    fillOutline: []
  };
}

/**
 * The screen reader on a HarmonyOS page: live math answers and tape strips were only drawn, so they couldn't be heard
 * or used. On the iPad and Android each is a button: "Answer 11", and "Tape" that is Covered or Revealed (#491 there).
 */
export default function pageA11yTest() {
  describe('PageA11y', () => {
    it('eachShownAnswerIsAnElementWhereATapReachesIt', 0, () => {
      const p: LiveMathPage = {
        on: true, lines: [line(0, '11', 110, 50), line(1, '', 110, 90), line(2, '10', 110, 130), line(3, '7', 110, 170)],
        variables: [], changed: [], updated: []
      };
      // Line 3's answer was kept as ink: hidden.
      const boxes = answerBoxes(p, ['s_3']);
      expect(boxes.map((b) => b.line.answer).join(',')).assertEqual('11,10');
      for (const b of boxes) {
        expect(answerAt(p, ['s_3'], b.x + b.width / 2, b.y + b.height / 2)?.line).assertEqual(b.line.line);
      }
      const off: LiveMathPage = { on: false, lines: p.lines, variables: [], changed: [], updated: [] };
      expect(answerBoxes(off, []).length).assertEqual(0);
    });

    it('tapeStripsInReadingOrder', 0, () => {
      const strokes = [stroke('b', 300, 200, 'tape'), stroke('pen', 10, 10, 'ballpoint'), stroke('a', 40, 202, 'tape'),
        stroke('c', 40, 400, 'tape')];
      expect(tapeStrips(strokes, false).map((t) => t.id).join(',')).assertEqual('a,b,c');
      // An Arabic notebook reads from the right.
      expect(tapeStrips(strokes, true).map((t) => t.id).join(',')).assertEqual('b,a,c');
      expect(tapeStrips(strokes, false)[0].height).assertEqual(8);
    });

    it('aThinStripOrShortAnswerIsStillReachable', 0, () => {
      const r = reachable({ x: 100, y: 200, width: 120, height: 8 }, 48);
      expect(r.height).assertEqual(48);
      expect(r.y).assertEqual(180);
      expect(r.width).assertEqual(120);
      expect(r.x).assertEqual(100);
      const big = reachable({ x: 0, y: 0, width: 60, height: 60 }, 48);
      expect(big.width).assertEqual(60);
    });

    it('tapeTellsWhenAStripOpensOrCloses', 0, () => {
      const tape = new TapeState();
      let changes = 0;
      tape.onChange = () => {
        changes++;
      };
      tape.toggle('a');
      expect(tape.isOpen('a')).assertTrue();
      tape.setAll(false);
      tape.reset();
      expect(changes).assertEqual(3);
    });
  });
}
