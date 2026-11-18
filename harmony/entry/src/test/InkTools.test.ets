// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { FingerModifierTracker, InkNotebook, InkPoint, LiveMathLine, LiveMathPage, StrokeView } from 'libinkstead_ohos.so';
import { CanvasInput, InkHost } from '../main/ets/canvas/CanvasInput';
import { CanvasSession } from '../main/ets/canvas/CanvasSession';
import { PageChangeM4, StrokeViewM4 } from '../main/ets/canvas/CanvasApi';
import { inchesByDefault, ToolSettings } from '../main/ets/canvas/ToolSettings';
import { shapeDragRect } from '../main/ets/canvas/ShapeCatalog';
import { grainAt, grainGrid, grainSeed, MAX_GRAIN_CELLS } from '../main/ets/canvas/PencilGrain';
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
  straightenFrom,
  straightTail,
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

    it('aFingerLandingMidStrokeSwitchesFromThatSample', 0, () => {
      // Held finger T4: a wavy line, the finger landing at sample 20; what was drawn before stays.
      const wavy: InkPoint[] = [];
      for (let i = 0; i < 40; i++) {
        wavy.push({ x: 100 + i * 3, y: 100 + Math.sin(i * 0.4) * 4, pressure: 0.5, altitude: 1, azimuth: 0.5, tMs: i * 8 });
      }
      const out = straightenFrom(wavy, 20, 0);
      expect(out.length).assertEqual(22);
      expect(out.slice(0, 21).every((p: InkPoint, i: number) => p.x === wavy[i].x && p.y === wavy[i].y)).assertTrue();
      expect(Math.abs(out[21].y - wavy[20].y) < 0.001).assertTrue();
      expect(out[21].tMs).assertEqual(wavy[39].tMs);
      expect(straightenFrom(wavy, 39, 0).length).assertEqual(40);
      expect(straightenFrom(wavy, -1, 0).length).assertEqual(40);
    });

    it('aTwentyDegreeLineSnapsToFifteen', 0, () => {
      // #336: the line the Android emulator test writes (20 degrees, a wobble), the finger held from the start.
      const slope = Math.tan(20 * Math.PI / 180);
      const start: InkPoint = { x: 100, y: 200, pressure: 0.6, altitude: -1, azimuth: NaN, tMs: 0 };
      const last: InkPoint = { x: 600, y: 200 + 500 * slope + 6 * Math.sin(39), pressure: 0.6, altitude: -1, azimuth: NaN, tMs: 240 };
      const tail = straightTail(start, last, 2);
      const end = tail[tail.length - 1];
      const deg = Math.atan2(end.y - start.y, end.x - start.x) * 180 / Math.PI;
      expect(Math.abs(deg - 15) < 0.05).assertTrue();
      expect(tail.length > 200).assertTrue();
    });

    it('theStraightTailFollowsTheCoreRule', 0, () => {
      // The core's straightLineTail: snapped to 15 degree steps, a sample every step pt (at least two),
      // pressure from the last sample unless it has none, times rising to the pen's.
      const start: InkPoint = { x: 0, y: 0, pressure: 0.3, altitude: 1.2, azimuth: 0.5, tMs: 100 };
      const last: InkPoint = { x: 10, y: 0.4, pressure: -1, altitude: 1.0, azimuth: NaN, tMs: 200 };
      const tail = straightTail(start, last, 2);
      expect(tail.length).assertEqual(5);
      expect(tail.every((p: InkPoint) => Math.abs(p.y) < 0.001 && p.pressure === 0.3 && p.azimuth === 0.5)).assertTrue();
      expect(Math.abs(tail[4].x - 10) < 0.01).assertTrue();
      expect(tail.map((p: InkPoint) => p.tMs).join(',')).assertEqual('120,140,160,180,200');
      expect(straightTail(start, last, 0).length).assertEqual(1);
    });

    it('thePencilGrainMatchesTheCoresReferenceValues', 0, () => {
      // core ink::grain: shaders_can_check_themselves_against_these_values
      expect(grainSeed('')).assertEqual(0x811c9dc5);
      const seed = grainSeed('s-test');
      expect(seed).assertEqual(0xf5298b5d);
      const cells = [[0, 0], [0.5, 0], [0, 0.5], [123.4, 567.8]]
        .map((p: number[]) => Math.round(grainAt(seed, p[0], p[1]) * 16777215));
      expect(cells.join(',')).assertEqual('4058969,7832548,12091307,5114111');
      expect(grainAt(seed, 10, 20)).assertEqual(grainAt(seed, 10.49, 20.49));
      expect(grainAt(seed, -0.25, -0.25) === grainAt(seed, 0.25, 0.25)).assertFalse();
    });

    it('thePencilGrainImageHoldsTheCoresCells', 0, () => {
      // Pencil T3 on screen: one byte per 0.5 pt cell, the core's reference cells rounded to bytes.
      const grid = grainGrid('s-test', 0, 0, 0.9, 0.9);
      expect(grid !== undefined).assertTrue();
      if (grid === undefined) {
        return;
      }
      expect(grid.x0).assertEqual(0);
      expect(grid.y0).assertEqual(0);
      expect(grid.w).assertEqual(2);
      expect(grid.h).assertEqual(2);
      // 4058969, 7832548 and 12091307 of 16777215: 62, 119 and 184 of 255.
      expect(grid.alphas[0]).assertEqual(62);
      expect(grid.alphas[1]).assertEqual(119);
      expect(grid.alphas[2]).assertEqual(184);
      // A box past the page's corner starts at a negative cell; a huge box has no image.
      expect(grainGrid('s-test', -0.75, -0.25, 1, 1)?.x0).assertEqual(-2);
      expect(grainGrid('s-test', 0, 0, 2000, 2000)).assertUndefined();
      expect(MAX_GRAIN_CELLS).assertEqual(1000000);
    });

    it('theRulerMeasuresInInchesInTheUs', 0, () => {
      // Ruler T6: inches for en-US, centimetres elsewhere.
      expect(inchesByDefault('US')).assertTrue();
      expect(inchesByDefault('NL')).assertFalse();
      expect(inchesByDefault('CN')).assertFalse();
    });

    it('aHeldFingerKeepsShapeProportionsOrGrowsFromTheCenter', 0, () => {
      // The box itself (PEN-31): square on the longer side towards the pen, or around pen-down.
      const sq = shapeDragRect('rectangle', 100, 400, 70, 340, 'keepProportions');
      expect(sq.x).assertEqual(40);
      expect(sq.y).assertEqual(340);
      expect(sq.width).assertEqual(60);
      expect(sq.height).assertEqual(60);
      const c = shapeDragRect('ellipse', 100, 400, 200, 480, 'fromCenter');
      expect(c.x).assertEqual(0);
      expect(c.y).assertEqual(320);
      expect(c.width).assertEqual(200);
      expect(c.height).assertEqual(160);
      expect(shapeDragRect('arrow', 100, 400, 200, 480, 'keepProportions').height).assertEqual(80);
      expect(modifierFor(defaultFingerModifiers(), 'shapes', false, false)).assertEqual('keepProportions');

      const host = new Host(new StubLibrary());
      const settings = new ToolSettings();
      settings.shapeKind = 'rectangle';
      const input = new CanvasInput(host, settings);
      input.tool = 'shape';
      const span = (): number[] => {
        const o = input.fit?.outline ?? [];
        const xs = o.filter((v: number, i: number) => i % 2 === 0);
        const ys = o.filter((v: number, i: number) => i % 2 === 1);
        return [Math.max(...xs) - Math.min(...xs), Math.max(...ys) - Math.min(...ys), Math.min(...xs), Math.min(...ys)];
      };
      // A finger landing mid-drag: the rectangle becomes a square at once, towards the pen.
      input.down(pt(100, 100, 0), 1000);
      input.move(pt(200, 140, 10), 1010);
      expect(span()[1]).assertClose(40, 0.5);
      expect(input.takesFinger()).assertTrue();
      input.applyBehavior('keepProportions');
      expect(span()[0]).assertClose(100, 0.5);
      expect(span()[1]).assertClose(100, 0.5);
      // The finger moves off: the shape goes back to the pen's box.
      input.dropBehavior();
      expect(span()[1]).assertClose(40, 0.5);
      input.applyBehavior('fromCenter');
      input.move(pt(150, 130, 20), 1020);
      expect(span()[2]).assertClose(50, 0.5);
      expect(span()[3]).assertClose(70, 0.5);
      input.up(1030);
      expect(host.strokes.length).assertEqual(1);

      // Lines run from pen-down to the pen and don't take the finger.
      settings.shapeKind = 'line';
      input.down(pt(100, 300, 0), 2000);
      input.move(pt(200, 320, 10), 2010);
      expect(input.takesFinger()).assertFalse();
      input.up(2020);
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
