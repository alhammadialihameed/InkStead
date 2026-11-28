// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { GraphPlot, MathWord, RecognizerWord, SourceHit } from 'libinkstead_ohos.so';
import { dark, light } from '../main/ets/design/Tokens';
import {
  HANDWRITING_MARGIN,
  HANDWRITING_MAX_HEIGHT,
  handwritingBounds,
  handwritingInk,
  handwritingSize,
  handwritingTransform
} from '../main/ets/math/MathHandwriting';
import { mathWordsOfLines } from '../main/ets/math/MathWords';
import { GraphFields, GraphParam, graphX, graphY, tickText, viewX, viewY } from '../main/ets/math/MathModel';
import {
  groupHits,
  placeOf,
  searchMarksOn,
  setSearchJump,
  tabById,
  takeSearchJump,
  targetOf
} from '../main/ets/search/SearchModel';

function hit(path: string, source: string, kind: string, page: number): SourceHit {
  const h: SourceHit = {
    path: path,
    title: path,
    kind: kind === 'notebook' ? 'notebook' : (kind === 'note' ? 'note' : 'file'),
    source: source === 'handwriting' ? 'handwriting' : (source === 'transcript' ? 'transcript' :
      (source === 'pdf' ? 'pdf' : (source === 'text' ? 'text' : 'title'))),
    snippet: 'a \u0002word\u0003',
    line: 0,
    page: page >= 0 ? page : undefined,
    pageId: page >= 0 ? `p${page}` : undefined,
    boxes: [],
    likely: false
  };
  return h;
}

export default function searchMathTest() {
  describe('SearchModel', () => {
    it('formulaLinesReachTheCoreAsWords', 0, () => {
      // Ali's iPad beta notes (2026-11-27): "ax b" must reach the core as "ax" "b" so it offers a × b.
      const line = (text: string): RecognizerWord => {
        const w: RecognizerWord = { text: text, alt: [], conf: 0.8 };
        return w;
      };
      const texts = (ws: MathWord[]): string => ws.map((w: MathWord) => w.text).join('|');
      expect(texts(mathWordsOfLines([line('ax b')]))).assertEqual('ax|b');
      expect(texts(mathWordsOfLines([line('3 x 4')]))).assertEqual('3|x|4');
      expect(texts(mathWordsOfLines([line('  y = 2 '), line('')]))).assertEqual('y|=|2');
      expect(mathWordsOfLines([line('a x')])[1].conf).assertEqual(0.8);
    });

    it('countsTabsAndGroups', 0, () => {
      const hits: SourceHit[] = [
        hit('Bio.ink', 'handwriting', 'notebook', 2),
        hit('Bio.ink', 'transcript', 'notebook', -1),
        hit('Book.pdf', 'pdf', 'file', 112),
        hit('Lab.md', 'text', 'note', -1)
      ];
      expect(tabById('all').count(hits)).assertEqual(4);
      expect(tabById('handwriting').count(hits)).assertEqual(1);
      expect(tabById('audio').count(hits)).assertEqual(1);
      expect(tabById('typed').count(hits)).assertEqual(1);
      expect(tabById('scans').count(hits)).assertEqual(0);
      const groups = groupHits(hits);
      expect(groups.length).assertEqual(3);
      expect(groups[0].hits.length).assertEqual(2);
    });

    it('readsPlaces', 0, () => {
      const p = placeOf(hit('Bio.ink', 'handwriting', 'notebook', 2));
      expect(p.kind).assertEqual('handwriting');
      expect(p.num).assertEqual(3);
      const a = hit('Bio.ink', 'transcript', 'notebook', -1);
      a.atMs = 1004000;
      expect(placeOf(a).time).assertEqual('16:44');
    });

    it('opensWhereFound', 0, () => {
      const pdf = targetOf(hit('Book.pdf', 'pdf', 'file', 112));
      expect(pdf.line).assertEqual(112);
      const a = hit('Bio.ink', 'transcript', 'notebook', -1);
      a.target = 'r_1';
      a.atMs = 10000;
      const t = targetOf(a);
      expect(t.jump?.rec).assertEqual('r_1');
      expect(t.jump?.atMs).assertEqual(8000);
      const ink = hit('Bio.ink', 'handwriting', 'notebook', 2);
      ink.boxes = [{ x: 1, y: 2, width: 3, height: 4 }];
      const j = targetOf(ink);
      setSearchJump(j.jump);
      expect(takeSearchJump('Other.ink') === undefined).assertTrue();
      expect(takeSearchJump('Bio.ink')?.pageId).assertEqual('p2');
      expect(searchMarksOn('p2').length).assertEqual(1);
      expect(searchMarksOn('p3').length).assertEqual(0);
    });
  });

  describe('MathHandwriting', () => {
    it('thePreviewKeepsTheHandwritingsProportions', 0, () => {
      // Formula T3 (#171): a 200 by 50 pt formula at most 96 vp high and 300 wide, not stretched.
      const outlines: number[][] = [[100, 100, 300, 100, 300, 150, 100, 150]];
      const b = handwritingBounds(outlines);
      expect(b.join(',')).assertEqual('100,100,200,50');
      const size = handwritingSize(b, 300);
      expect(size[1]).assertLess(HANDWRITING_MAX_HEIGHT + 1);
      expect(size[0]).assertLess(301);
      const inner = (size[0] - 2 * HANDWRITING_MARGIN) / (size[1] - 2 * HANDWRITING_MARGIN);
      expect(Math.abs(inner - 4)).assertLess(0.1);
      // The corners land inside the canvas, centred.
      const t = handwritingTransform(b, size[0], size[1]);
      const left = 100 * t[0] + t[1];
      const right = 300 * t[0] + t[1];
      expect(Math.abs(left - (size[0] - right))).assertLess(0.01);
      expect(left).assertLarger(HANDWRITING_MARGIN - 0.01);
      // Small writing grows at most 1.5 times; nothing to show without strokes.
      expect(handwritingSize(handwritingBounds([[0, 0, 10, 0, 10, 10]]), 300)[0]).assertEqual(23);
      expect(handwritingSize(handwritingBounds([]), 300).length).assertEqual(0);
    });

    it('thePreviewDrawsInTheThemesInk', 0, () => {
      // T3: the theme's text color, dark on a light sheet and light on a dark one; never fixed.
      expect(handwritingInk(light)).assertEqual(light.onSurface);
      expect(handwritingInk(dark)).assertEqual(dark.onSurface);
      expect(handwritingInk(light) === handwritingInk(dark)).assertFalse();
    });
  });

  describe('MathModel', () => {
    it('roundTripsGraphFields', 0, () => {
      const json = '{"type":"graph","view":{"xmin":-5,"xmax":5,"ymin":"auto","ymax":"auto","grid":true},' +
        '"series":[{"expr":"y = a*x^2","color":"#1F6FEB","style":"solid"}],"params":{"a":{"value":2,"min":-5,"max":5}}}';
      const f = GraphFields.of(json);
      expect(f.xmin).assertEqual(-5);
      expect(Number.isFinite(f.ymin)).assertFalse();
      expect(f.series[0].expr).assertEqual('y = a*x^2');
      expect(f.params[0].value).assertEqual(2);
      const again = GraphFields.of(f.json({}));
      expect(again.series[0].expr).assertEqual('y = a*x^2');
      expect(again.params[0].name).assertEqual('a');
      expect(f.withParameters(['b', 'a']).params.map((p: GraphParam) => p.name).join(',')).assertEqual('a,b');
    });

    it('pansZoomsAndMaps', 0, () => {
      const f = new GraphFields();
      const moved = f.panned(0.5, 0, -10, 10);
      expect(moved.xmin).assertEqual(0);
      expect(moved.xmax).assertEqual(20);
      const zoomed = f.zoomed(2, -4, 4);
      expect(zoomed.xmin).assertEqual(-5);
      expect(zoomed.ymax).assertEqual(2);
      const p: GraphPlot = { xmin: -10, xmax: 10, ymin: -5, ymax: 5, xTicks: [], yTicks: [], curves: [] };
      expect(viewX(p, 0, 200)).assertEqual(100);
      expect(viewY(p, 5, 100)).assertEqual(0);
      expect(graphX(p, 150, 200)).assertEqual(5);
      expect(graphY(p, 25, 100)).assertEqual(2.5);
      expect(tickText(0.5, ',')).assertEqual('0,5');
      expect(tickText(-1.25, '.')).assertEqual('−1.25');
    });
  });
}
