// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { Affine, InkNotebook, InkPage, InkPoint, PageSummary, StrokeStyle, StrokeView } from 'libinkstead_ohos.so';
import { PageChangeM4, StrokeViewM4 } from '../main/ets/canvas/CanvasApi';
import { CanvasInput, InkHost } from '../main/ets/canvas/CanvasInput';
import { CanvasSession } from '../main/ets/canvas/CanvasSession';
import { CIRCLE_CLOSE_PT, circleAllowedLocal, circleTipDue, isLoopLocal } from '../main/ets/canvas/CircleLasso';
import { ToolSettings } from '../main/ets/canvas/ToolSettings';
import { StubLibrary } from '../main/ets/core/StubCore';

// Circle to lasso (PEN-35) on HarmonyOS: at the hold, a closed loop around ink selects it by the
// lasso's rule instead of becoming ink, through the canvas input against the in-memory stub.

class CircleHost implements InkHost {
  strokes: StrokeView[] = [];
  canvas: CanvasSession = new CanvasSession();
  page: InkPage;
  book: InkNotebook;
  summary: PageSummary;

  constructor() {
    const library = new StubLibrary();
    this.book = library.openNotebook(library.createNotebook('Circle').id);
    this.summary = this.book.pages()[0];
    this.page = this.book.openPage(this.summary.id);
    this.canvas.attachBook(this.book);
    this.canvas.attachPage(this.page, this.summary);
    this.canvas.onChange = (c: PageChangeM4) => {
      this.strokes = this.page.strokes();
    };
  }

  addStroke(style: StrokeStyle, points: InkPoint[]): StrokeView | undefined {
    return undefined;
  }

  erase(path: InkPoint[], radius: number, partial: boolean): void {
  }

  selectLasso(polygon: number[]): string[] {
    return [];
  }

  transform(ids: string[], m: Affine): string[] {
    return [];
  }

  deleteStrokes(ids: string[]): void {
  }
}

function pt(x: number, y: number, t: number): InkPoint {
  return { x: x, y: y, pressure: 0.5, altitude: Math.PI / 2, azimuth: 0, tMs: t };
}

function circleCoords(cx: number, cy: number, r: number, n: number): number[] {
  const c: number[] = [];
  for (let i = 0; i <= n; i++) {
    const a = i / n * Math.PI * 2;
    c.push(cx + Math.cos(a) * r, cy + Math.sin(a) * r);
  }
  return c;
}

/** Draws a path and lets the pen rest at its end until the hold fires; returns what tick said. */
function drawAndHold(input: CanvasInput, coords: number[], start: number): boolean {
  let t = start;
  input.down(pt(coords[0], coords[1], 0), t);
  for (let i = 2; i + 1 < coords.length; i += 2) {
    t += 10;
    input.move(pt(coords[i], coords[i + 1], t - start), t);
  }
  const held = input.tick(t + 500, true);
  input.up(t + 520);
  return held;
}

function line(input: CanvasInput, x0: number, y0: number, x1: number, y1: number, start: number): void {
  input.down(pt(x0, y0, 0), start);
  for (let i = 1; i <= 8; i++) {
    input.move(pt(x0 + (x1 - x0) * i / 8, y0 + (y1 - y0) * i / 8, i * 10), start + i * 10);
  }
  input.up(start + 100);
}

export default function circleLassoTest() {
  describe('CircleLasso', () => {
    it('onlyAClosedLoopThatTurnsRoundIsALoop', 0, () => {
      expect(isLoopLocal(circleCoords(200, 200, 60, 40))).assertTrue();
      // An arc that stops a quarter short, a loop under 8 mm and a zigzag ending near its start.
      const arc = circleCoords(200, 200, 60, 40).slice(0, 62);
      expect(isLoopLocal(arc)).assertFalse();
      expect(isLoopLocal(circleCoords(200, 200, 6, 40))).assertFalse();
      expect(isLoopLocal([100, 100, 140, 120, 100, 140, 140, 160, 100, 180, 140, 200, 100, 220, 110, 105]))
        .assertFalse();
      expect(CIRCLE_CLOSE_PT).assertClose(22.68, 0.01);
      expect(circleAllowedLocal('watercolor', false) && circleAllowedLocal('highlighter', false)).assertTrue();
      expect(circleAllowedLocal('tape', false) || circleAllowedLocal('highlighter', true)).assertFalse();
    });

    it('aHeldLoopAroundInkSelectsItAndLeavesNoInk', 0, () => {
      const host = new CircleHost();
      const input = new CanvasInput(host, new ToolSettings());
      line(input, 180, 200, 220, 205, 1000);
      expect(host.strokes.length).assertEqual(1);
      const id = host.strokes[0].id;
      let calls = 0;
      input.onCircleSelect = () => {
        calls++;
      };
      expect(drawAndHold(input, circleCoords(200, 200, 60, 40), 2000)).assertTrue();
      expect(input.selection.strokes.join(',')).assertEqual(id);
      expect(input.box === undefined).assertFalse();
      expect(input.circleSelected).assertTrue();
      expect(calls).assertEqual(1);
      // The loop never became ink: nothing new on the page, and undo takes away the line itself.
      expect(host.strokes.length).assertEqual(1);
      host.page.undo();
      expect(host.page.strokes().length).assertEqual(0);
    });

    it('aLoopAroundNothingGoesOnToHoldToShape', 0, () => {
      const host = new CircleHost();
      const input = new CanvasInput(host, new ToolSettings());
      let calls = 0;
      input.onCircleSelect = () => {
        calls++;
      };
      expect(drawAndHold(input, circleCoords(300, 300, 60, 40), 1000)).assertTrue();
      expect(calls).assertEqual(0);
      expect(host.strokes.length).assertEqual(1);
      expect(((host.strokes[0] as StrokeViewM4).shape ?? '').indexOf('ellipse') >= 0).assertTrue();
    });

    it('withTheSettingOffAHeldLoopIsAShape', 0, () => {
      const host = new CircleHost();
      const settings = new ToolSettings();
      settings.circleToSelect = false;
      const input = new CanvasInput(host, settings);
      line(input, 180, 200, 220, 205, 1000);
      drawAndHold(input, circleCoords(200, 200, 60, 40), 2000);
      expect(input.hasSelection()).assertFalse();
      expect(host.strokes.length).assertEqual(2);
      // Tape never circles.
      const tape = new CanvasInput(host, new ToolSettings());
      tape.tool = 'tape';
      drawAndHold(tape, circleCoords(200, 200, 60, 40), 4000);
      expect(tape.hasSelection()).assertFalse();
    });

    it('thePenMovesWhatItCircledAndWritesElsewhere', 0, () => {
      const host = new CircleHost();
      const input = new CanvasInput(host, new ToolSettings());
      line(input, 180, 200, 220, 205, 1000);
      drawAndHold(input, circleCoords(200, 200, 60, 40), 2000);
      const before = host.strokes[0].bbox;
      // A pen-down inside the box drags the selection, as with the lasso.
      line(input, 200, 202, 230, 242, 4000);
      expect(host.strokes.length).assertEqual(1);
      expect(host.strokes[0].bbox.x).assertClose(before.x + 30, 0.5);
      expect(input.hasSelection()).assertTrue();
      // A pen-down elsewhere lets go and writes.
      line(input, 400, 500, 460, 520, 5000);
      expect(input.hasSelection()).assertFalse();
      expect(input.circleSelected).assertFalse();
      expect(host.strokes.length).assertEqual(2);
    });

    // T12: "8 mm across" both ways, as the core: a small round loop or a long flat one is no circle.
    it('aLoopIsEightMillimetresAcrossBothWays', 0, () => {
      const mm = 72 / 25.4;
      const ellipse = (w: number, h: number): number[] => {
        const out: number[] = [];
        for (let k = 0; k <= 80; k++) {
          const a = Math.PI * 2 * k / 80;
          out.push(100 + w / 2 * Math.cos(a), 100 + h / 2 * Math.sin(a));
        }
        return out;
      };
      expect(isLoopLocal(ellipse(9 * mm, 9 * mm))).assertTrue();
      expect(isLoopLocal(ellipse(6 * mm, 6 * mm))).assertFalse();
      expect(isLoopLocal(ellipse(40 * mm, 5 * mm))).assertFalse();
    });

    // T15 with Show tips: the tip shows the first three times, and never with tips off.
    it('theTipFollowsShowTips', 0, () => {
      expect(circleTipDue(true, 0)).assertTrue();
      expect(circleTipDue(true, 2)).assertTrue();
      expect(circleTipDue(true, 3)).assertFalse();
      expect(circleTipDue(false, 0)).assertFalse();
    });
  });
}
