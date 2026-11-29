// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { strokeStartsAt } from '../main/ets/canvas/PageEdge';
import { Affine, FillStroke, InkNotebook, InkPage, InkPoint, PageSummary, PenTool, StrokeStyle, StrokeView } from 'libinkstead_ohos.so';
import { FILL } from '../main/ets/editor/InkTools';
import { crossPageShift, pageDropDirection } from '../main/ets/canvas/SelectionMath';
import {
  CanvasObject,
  emptySelection,
  noFilter,
  PageChangeM4,
  RulerPose,
  selectionSize,
  StrokeViewM4
} from '../main/ets/canvas/CanvasApi';
import {
  CanvasInput,
  canvasClipboard,
  CanvasToast,
  InkHost,
  newTextBox,
  strokeMatches
} from '../main/ets/canvas/CanvasInput';
import { cellAfterTableOp, checkboxOf, drawOrder, parseJson, tableCellAt, tapeStart } from '../main/ets/canvas/CanvasObjects';
import { newTable } from '../main/ets/canvas/Inserts';
import { CanvasSession } from '../main/ets/canvas/CanvasSession';
import { ToolSettings } from '../main/ets/canvas/ToolSettings';
import { alongRuler, laserColor, MM_PT, rulerCorners, SET_SQUARE_PT, TapeState } from '../main/ets/canvas/ToolsMath';
import { PageVideo } from '../main/ets/canvas/PageVideo';
import { strokeOutline } from '../main/ets/core/CoreBridge';
import { pagePaint } from '../main/ets/editor/DarkPages';
import { isDarkPage, paintOnPaper } from '../main/ets/editor/Paper';
import { dark, light } from '../main/ets/design/Tokens';
import { StubLibrary } from '../main/ets/core/StubCore';

/** An editor stand-in: the stub page, its strokes and the M4 session. */
class TestHost implements InkHost {
  strokes: StrokeView[] = [];
  canvas: CanvasSession = new CanvasSession();
  page: InkPage;
  book: InkNotebook;
  summary: PageSummary;

  constructor(samples: boolean) {
    const library = samples ? StubLibrary.withSamples() : new StubLibrary();
    const created = library.createNotebook('Input');
    this.book = library.openNotebook(created.id);
    this.summary = this.book.pages()[0];
    this.page = this.book.openPage(this.summary.id);
    this.canvas.attachBook(this.book);
    this.canvas.attachPage(this.page, this.summary);
    this.strokes = this.page.strokes();
    this.canvas.onChange = (c: PageChangeM4) => {
      this.strokes = this.page.strokes();
    };
  }

  addStroke(style: StrokeStyle, points: InkPoint[]): StrokeView | undefined {
    const v = this.page.addStroke(style, points);
    this.strokes = this.page.strokes();
    return v;
  }

  erase(path: InkPoint[], radius: number, partial: boolean): void {
    this.page.eraseStrokesAt(path, radius);
    this.strokes = this.page.strokes();
  }

  selectLasso(polygon: number[]): string[] {
    return this.page.selectLasso(polygon);
  }

  deleteStrokes(ids: string[]): void {
    this.canvas.mergeObjects(this.page.delete(ids) as PageChangeM4);
    this.strokes = this.page.strokes();
  }

  transform(ids: string[], m: Affine): string[] {
    return this.page.transform(ids, m).added.map((s: StrokeView) => s.id);
  }
}

/** A fill that paints (the stub's can't, PEN-32 needs the core): what the input handed it. */
class PaintingFill implements FillStroke {
  points: number = 0;

  addPoints(points: InkPoint[]): number[] {
    this.points += points.length;
    return [0, 0, 40, 0, 40, 40, 0, 40];
  }

  outline(): number[] {
    return [0, 0, 40, 0, 40, 40, 0, 40];
  }

  canPaint(): boolean {
    return true;
  }
}

function pt(x: number, y: number, t: number): InkPoint {
  return { x: x, y: y, pressure: 0.5, altitude: Math.PI / 2, azimuth: 0, tMs: t };
}

/** Draws a path with the input: down, moves 10 ms apart, up. Returns the time at the end. */
function draw(input: CanvasInput, coords: number[], start: number): number {
  let t = start;
  input.down(pt(coords[0], coords[1], 0), t);
  for (let i = 2; i + 1 < coords.length; i += 2) {
    t += 10;
    input.move(pt(coords[i], coords[i + 1], t - start), t);
  }
  t += 10;
  input.up(t);
  return t;
}

function lineCoords(x0: number, y0: number, x1: number, y1: number, n: number): number[] {
  const c: number[] = [];
  for (let i = 0; i < n; i++) {
    const k = i / (n - 1);
    c.push(x0 + (x1 - x0) * k, y0 + (y1 - y0) * k);
  }
  return c;
}

function circleCoords(cx: number, cy: number, r: number, n: number): number[] {
  const c: number[] = [];
  for (let i = 0; i <= n; i++) {
    const a = i / n * Math.PI * 2;
    c.push(cx + Math.cos(a) * r, cy + Math.sin(a) * r);
  }
  return c;
}

/** A wobbly stroke along the edge from corner k to k + 1 of the tool, `off` pt outside it, 20% to 80% along. */
function strokeAlongEdge(body: number[], k: number, off: number): InkPoint[] {
  const n = body.length / 2;
  const ax = body[k * 2];
  const ay = body[k * 2 + 1];
  const bx = body[((k + 1) % n) * 2];
  const by = body[((k + 1) % n) * 2 + 1];
  const len = Math.hypot(bx - ax, by - ay);
  const ux = (bx - ax) / len;
  const uy = (by - ay) / len;
  const out: InkPoint[] = [];
  for (let i = 0; i <= 12; i++) {
    const t = len * (0.2 + 0.6 * i / 12);
    const d = off + (i % 2 === 0 ? 1 : -1);
    // The normal on the right of the edge's direction; the side does not matter within 4 mm.
    out.push(pt(ax + ux * t - uy * d, ay + uy * t + ux * d, i * 10));
  }
  return out;
}

/** The largest distance of the points from the line through the edge from corner k to k + 1. */
function offEdge(points: InkPoint[], body: number[], k: number): number {
  const n = body.length / 2;
  const ax = body[k * 2];
  const ay = body[k * 2 + 1];
  const bx = body[((k + 1) % n) * 2];
  const by = body[((k + 1) % n) * 2 + 1];
  const len = Math.hypot(bx - ax, by - ay);
  let most = 0;
  for (const p of points) {
    most = Math.max(most, Math.abs((p.x - ax) * (by - ay) - (p.y - ay) * (bx - ax)) / len);
  }
  return most;
}

function objectsOfKind(host: TestHost, kind: string): CanvasObject[] {
  return host.canvas.objects.filter((o: CanvasObject) => o.kind === kind);
}

export default function canvasInputTest() {
  describe('CanvasInput', () => {
    it('commitsPenStrokes', 0, () => {
      const host = new TestHost(false);
      const input = new CanvasInput(host, new ToolSettings());
      draw(input, lineCoords(100, 100, 200, 160, 12), 1000);
      expect(host.strokes.length).assertEqual(1);
      expect((host.strokes[0] as StrokeViewM4).layer.length).assertLarger(0);
    });

    it('snapsToShapeOnHold', 0, () => {
      const host = new TestHost(false);
      const input = new CanvasInput(host, new ToolSettings());
      const c = circleCoords(300, 300, 60, 40);
      let t = 1000;
      input.down(pt(c[0], c[1], 0), t);
      for (let i = 2; i + 1 < c.length; i += 2) {
        t += 10;
        input.move(pt(c[i], c[i + 1], t - 1000), t);
      }
      // The core's touch model times the hold (#203); the canvas snaps when it says so.
      expect(input.tick(t + 100, false)).assertFalse();
      expect(input.tick(t + 500, true)).assertTrue();
      expect(input.fit === undefined).assertFalse();
      input.up(t + 520);
      expect(host.strokes.length).assertEqual(1);
      const shape = (host.strokes[0] as StrokeViewM4).shape;
      expect(shape !== undefined && shape !== null && shape.indexOf('ellipse') >= 0).assertTrue();
    });

    it('panelShapeDrags', 0, () => {
      const host = new TestHost(false);
      const settings = new ToolSettings();
      settings.shapeKind = 'star';
      const input = new CanvasInput(host, settings);
      input.tool = 'shape';
      draw(input, lineCoords(100, 100, 220, 200, 6), 1000);
      expect(host.strokes.length).assertEqual(1);
      expect(((host.strokes[0] as StrokeViewM4).shape ?? '').indexOf('star') >= 0).assertTrue();
    });

    it('lassoSelectsAndMoves', 0, () => {
      const host = new TestHost(false);
      const input = new CanvasInput(host, new ToolSettings());
      draw(input, lineCoords(100, 100, 160, 100, 8), 1000);
      const before = host.strokes[0].bbox;
      input.tool = 'lasso';
      let selections = 0;
      input.onSelection = () => selections++;
      draw(input, [80, 80, 200, 80, 200, 130, 80, 130, 80, 80], 2000);
      expect(input.selection.strokes.length).assertEqual(1);
      expect(input.box === undefined).assertFalse();
      // Drag from inside the box.
      draw(input, lineCoords(120, 100, 150, 140, 5), 3000);
      expect(host.strokes.length).assertEqual(1);
      expect(host.strokes[0].bbox.x).assertClose(before.x + 30, 0.5);
      expect(host.strokes[0].bbox.y).assertClose(before.y + 40, 0.5);
      expect(input.selection.strokes.length).assertEqual(1);
      expect(selections).assertLarger(1);
    });

    it('rectLassoAndTapSelect', 0, () => {
      const host = new TestHost(true);
      const settings = new ToolSettings();
      settings.lassoRect = true;
      const input = new CanvasInput(host, settings);
      input.tool = 'lasso';
      draw(input, [60, 60, 560, 200], 1000);
      expect(input.selection.objects.length).assertEqual(1);
      expect(input.selection.strokes.length).assertEqual(1);
      input.clearSelection();
      // A tap on the sample shape selects it.
      input.down(pt(380, 120, 0), 2000);
      input.up(2050);
      expect(input.selection.strokes.length + input.selection.objects.length).assertEqual(1);
    });

    it('eraserFilterSkipsHighlights', 0, () => {
      const host = new TestHost(false);
      const settings = new ToolSettings();
      const input = new CanvasInput(host, settings);
      draw(input, lineCoords(100, 100, 200, 100, 10), 1000);
      input.tool = 'highlighter';
      input.color = '#FFE066FF';
      input.width = 12;
      draw(input, lineCoords(100, 140, 200, 140, 10), 2000);
      expect(host.strokes.length).assertEqual(2);
      const f = noFilter();
      f.ink = true;
      settings.eraseFilter = f;
      expect(strokeMatches(host.strokes[1] as StrokeViewM4, f)).assertFalse();
      input.tool = 'eraser';
      input.eraserRadius = 30;
      draw(input, lineCoords(150, 80, 150, 160, 10), 3000);
      expect(host.strokes.length).assertEqual(1);
      expect(host.strokes[0].style.tool as string).assertEqual('highlighter');
    });

    it('textToolMakesAndOpensBoxes', 0, () => {
      const host = new TestHost(false);
      const input = new CanvasInput(host, new ToolSettings());
      input.tool = 'text';
      let opened = '';
      input.onOpenObject = (o: CanvasObject, cell: string) => {
        opened = o.id;
      };
      input.down(pt(100, 300, 0), 1000);
      input.up(1040);
      const boxes = objectsOfKind(host, 'text');
      expect(boxes.length).assertEqual(1);
      expect(opened).assertEqual(boxes[0].id);
      expect(parseJson(newTextBox(1, 2))['type'] as string).assertEqual('text');
      // Tapping the same box opens it again instead of making a new one.
      opened = '';
      input.down(pt(110, 305, 0), 2000);
      input.up(2040);
      expect(objectsOfKind(host, 'text').length).assertEqual(1);
      expect(opened).assertEqual(boxes[0].id);
    });

    it('tapsTickCheckboxes', 0, () => {
      const host = new TestHost(false);
      const o = host.canvas.addObject('{"type":"checkbox","x":50,"y":50,"w":20,"h":20,"checked":false,' +
        '"label":["s-1"],"task":{"due":null}}');
      expect(o === undefined).assertFalse();
      const input = new CanvasInput(host, new ToolSettings());
      input.down(pt(60, 60, 0), 1000);
      input.up(1030);
      const now = objectsOfKind(host, 'checkbox')[0];
      expect(checkboxOf(parseJson(now.json)).checked).assertTrue();
      expect(host.strokes.length).assertEqual(0);
    });

    it('discardTakesTheStrokeBackAndCancelWritesIt', 0, () => {
      // A second finger soon after a finger stroke: the stroke is dropped, ink and all (#9 beta notes).
      const host = new TestHost(false);
      const input = new CanvasInput(host, new ToolSettings());
      input.tool = 'ballpoint';
      input.down(pt(100, 100, 0), 1000);
      input.move(pt(110, 105, 10), 1010);
      input.move(pt(120, 110, 20), 1020);
      input.move(pt(130, 115, 30), 1030);
      input.discard();
      expect(host.strokes.length).assertEqual(0);
      expect(input.mode).assertEqual('none');
      // After the window, cancel keeps what was written (PEN-01).
      input.down(pt(100, 100, 0), 2000);
      input.move(pt(110, 105, 10), 2010);
      input.move(pt(120, 110, 20), 2020);
      input.move(pt(130, 115, 30), 2030);
      input.cancel();
      expect(host.strokes.length).assertEqual(1);
    });

    it('tapeOpensWithATap', 0, () => {
      const host = new TestHost(false);
      const input = new CanvasInput(host, new ToolSettings());
      input.tool = 'tape';
      draw(input, lineCoords(100, 400, 300, 400, 10), 1000);
      expect(host.strokes.length).assertEqual(1);
      // Straight tape keeps only the start and the end.
      expect(host.strokes[0].bbox.height).assertLess(30);
      const id = host.strokes[0].id;
      expect(input.tape.isOpen(id)).assertFalse();
      input.tool = 'ballpoint';
      input.down(pt(200, 400, 0), 2000);
      input.up(2030);
      expect(input.tape.isOpen(id)).assertTrue();
      expect(host.strokes.length).assertEqual(1);
    });

    it('theEraserRemovesTape', 0, () => {
      // Tape T6 (PEN-22): tape is ink to the eraser; the ink under it stays.
      const host = new TestHost(false);
      const input = new CanvasInput(host, new ToolSettings());
      draw(input, lineCoords(100, 500, 300, 500, 10), 1000);
      input.tool = 'tape';
      draw(input, lineCoords(100, 400, 300, 400, 10), 2000);
      expect(host.strokes.length).assertEqual(2);
      input.tool = 'eraser';
      input.eraserRadius = 20;
      draw(input, lineCoords(200, 380, 200, 420, 6), 3000);
      expect(host.strokes.length).assertEqual(1);
      expect(host.strokes[0].style.tool as string).assertEqual('ballpoint');
    });

    it('showAllOpensThreeHundredTapesAtOnceAndATapStillToggles', 0, () => {
      // Tape T3: "Show or hide all tape" is one switch, whatever the number of strips.
      const tape = new TapeState();
      const ids: string[] = [];
      for (let i = 0; i < 300; i++) {
        ids.push(`t-${i}`);
      }
      const start = Date.now();
      tape.setAll(true);
      expect(ids.every((id: string) => tape.isOpen(id))).assertTrue();
      tape.toggle(ids[7]);
      expect(tape.isOpen(ids[7])).assertFalse();
      tape.setAll(false);
      expect(ids.some((id: string) => tape.isOpen(id))).assertFalse();
      expect(Date.now() - start < 100).assertTrue();
    });

    it('aTapOnAVideoPlaysItAndATapOnPaperDoesNot', 0, () => {
      // Videos T2 (PAG-27): a tap on the frame plays or stops it, from where it was; it never plays by
      // itself, and a tap on paper is no tap for it.
      const host = new TestHost(false);
      const json = PageVideo.newJson(72, 140, [320, 180], 'assets/a.mp4', 'assets/a.jpg', 734.2, 'Lecture 4');
      const video = host.canvas.addObject(json);
      expect(video === undefined).assertFalse();
      const input = new CanvasInput(host, new ToolSettings());
      let played = '';
      let from = -2;
      input.onVideo = (o: CanvasObject, fromMs: number) => {
        played = o.id;
        from = fromMs;
      };
      expect(played).assertEqual('');
      expect(input.fingerTap(72 + 160, 140 + 90)).assertTrue();
      expect(played).assertEqual(video?.id ?? '-');
      expect(from).assertEqual(-1);
      played = '';
      expect(input.fingerTap(600, 700)).assertFalse();
      expect(played).assertEqual('');
    });

    it('theBallpointAndFountainAreDrawnAsTheOutline', 0, () => {
      // Pen T3: each pen is drawn from the outline (the core's, or the stub's with the same rules): the
      // fountain widens with pressure, the ballpoint hardly.
      const width = (tool: string, pressure: number): number => {
        const pts: InkPoint[] = [];
        for (let i = 0; i < 12; i++) {
          pts.push({ x: 100 + i * 10, y: 300, pressure: pressure, altitude: Math.PI / 2, azimuth: 0, tMs: i * 8 });
        }
        const style: StrokeStyle = { tool: tool as PenTool, color: '#202020FF', width: 4 };
        const outline = strokeOutline(style, pts);
        let low = Infinity;
        let high = -Infinity;
        for (let i = 1; i < outline.length; i += 2) {
          low = Math.min(low, outline[i]);
          high = Math.max(high, outline[i]);
        }
        return high - low;
      };
      expect(width('fountain', 1) / width('fountain', 0.1) > 1.8).assertTrue();
      expect(width('ballpoint', 1) / width('ballpoint', 0.1) < 1.35).assertTrue();
    });

    it('theHighlighterFillsTwoWays', 0, () => {
      // Highlighter T4 (PEN-32): "Fill within lines" in the panel, or a held finger, makes the
      // stroke a fill: it goes to the core as one fill object, and no highlighter stroke is kept.
      const host = new TestHost(false);
      const input = new CanvasInput(host, new ToolSettings());
      input.tool = 'highlighter';
      let fills: PaintingFill[] = [];
      let kept = 0;
      input.startFillAt = (x: number, y: number) => {
        const f = new PaintingFill();
        fills.push(f);
        return f;
      };
      input.keepFill = (f: FillStroke) => {
        kept++;
      };
      input.fillMode = true;
      draw(input, lineCoords(100, 100, 200, 140, 10), 1000);
      expect(kept).assertEqual(1);
      expect(fills[0].points).assertEqual(10);
      expect(host.strokes.length).assertEqual(0);
      // With the panel switch off, a held finger turns the stroke into a fill partway.
      input.fillMode = false;
      input.down(pt(100, 300, 0), 2000);
      input.move(pt(120, 300, 10), 2010);
      input.applyBehavior(FILL);
      input.move(pt(140, 310, 20), 2020);
      input.up(2030);
      expect(kept).assertEqual(2);
      expect(fills.length).assertEqual(2);
      expect(host.strokes.length).assertEqual(0);
      // Without either, the highlighter draws a stroke.
      draw(input, lineCoords(100, 500, 200, 500, 6), 3000);
      expect(kept).assertEqual(2);
      expect(host.strokes.length).assertEqual(1);
    });

    it('clearingThePageTakesEveryStrokeInOneUndo', 0, () => {
      // Eraser T7: "Erase all" on the page is one step; one undo brings it all back.
      const host = new TestHost(false);
      const input = new CanvasInput(host, new ToolSettings());
      draw(input, lineCoords(100, 100, 200, 100, 6), 1000);
      draw(input, lineCoords(100, 200, 200, 200, 6), 2000);
      draw(input, lineCoords(100, 300, 200, 300, 6), 3000);
      expect(host.page.strokes().length).assertEqual(3);
      host.canvas.eraseAll(noFilter());
      expect(host.page.strokes().length).assertEqual(0);
      host.page.undo();
      expect(host.page.strokes().length).assertEqual(3);
    });

    it('aSelectionDraggedPastThePageEdgeGoesToTheNextPage', 0, () => {
      // Lasso T4 (PEN-13): more than half of the box past the bottom edge moves it to the next page,
      // at the same x and from that page's top; less stays.
      expect(pageDropDirection({ x: 0, y: 800, width: 50, height: 100 }, 842)).assertEqual(1);
      expect(pageDropDirection({ x: 0, y: 700, width: 50, height: 100 }, 842)).assertEqual(0);
      expect(pageDropDirection({ x: 0, y: -80, width: 50, height: 100 }, 842)).assertEqual(-1);
      expect(crossPageShift(1, 842).ty).assertEqual(-842);
      expect(crossPageShift(-1, 842).ty).assertEqual(842);
      const host = new TestHost(false);
      const next = host.book.addPage(1, 'blank');
      const input = new CanvasInput(host, new ToolSettings());
      input.pageH = host.summary.height;
      input.neighborPage = (direction: number) => direction > 0 ? next.id : '';
      draw(input, lineCoords(100, 700, 160, 700, 8), 1000);
      input.tool = 'lasso';
      draw(input, [80, 680, 200, 680, 200, 730, 80, 730, 80, 680], 2000);
      expect(input.selection.strokes.length).assertEqual(1);
      draw(input, lineCoords(120, 700, 120, 900, 8), 3000);
      expect(host.page.strokes().length).assertEqual(0);
      expect(host.book.openPage(next.id).strokes().length).assertEqual(1);
    });

    it('aLaserLoopStaysOpenAndLeavesNothing', 0, () => {
      // Laser T1 and T2 (#170): the trail is line pieces along the pen, never a filled shape.
      const host = new TestHost(false);
      const input = new CanvasInput(host, new ToolSettings());
      input.tool = 'laser';
      const loop = circleCoords(300, 300, 80, 36);
      input.down(pt(loop[0], loop[1], 0), 1000);
      for (let i = 2; i + 1 < loop.length; i += 2) {
        input.move(pt(loop[i], loop[i + 1], i * 5), 1000 + i * 5);
      }
      const pieces = input.laser.segments();
      expect(pieces.length).assertEqual(input.laser.points.length - 1);
      // Every piece is short and on the circle: nothing crosses the inside.
      for (const p of pieces) {
        expect(Math.hypot(p[1].x - p[0].x, p[1].y - p[0].y)).assertLess(20);
        const mx = (p[0].x + p[1].x) / 2 - 300;
        const my = (p[0].y + p[1].y) / 2 - 300;
        expect(Math.hypot(mx, my)).assertLarger(75);
      }
      input.up(1300);
      expect(host.strokes.length).assertEqual(0);
    });

    it('twoLaserTouchesAreNotJoined', 0, () => {
      // #170: lifting the pen ends the line; the next touch starts its own.
      const host = new TestHost(false);
      const input = new CanvasInput(host, new ToolSettings());
      input.tool = 'laser';
      draw(input, lineCoords(100, 100, 200, 100, 5), 1000);
      draw(input, lineCoords(100, 400, 200, 400, 5), 1100);
      const pieces = input.laser.segments();
      expect(pieces.length).assertEqual(input.laser.points.length - 2);
      for (const p of pieces) {
        expect(Math.abs(p[1].y - p[0].y)).assertLess(1);
      }
      expect(host.strokes.length).assertEqual(0);
    });

    it('laserDotModeShowsOnlyTheDot', 0, () => {
      // Laser T3.
      const host = new TestHost(false);
      const settings = new ToolSettings();
      settings.laserTrail = false;
      const input = new CanvasInput(host, settings);
      input.tool = 'laser';
      input.down(pt(100, 100, 0), 1000);
      input.move(pt(160, 120, 10), 1010);
      input.move(pt(220, 140, 20), 1020);
      expect(input.laser.segments().length).assertEqual(0);
      expect(input.laser.points.length).assertEqual(1);
      expect(input.laser.points[0].x).assertEqual(220);
      input.up(1030);
    });

    it('aDarkPageUsesALighterLaserTint', 0, () => {
      // Laser T7: by the page's own color, not the app's theme.
      expect(isDarkPage(pagePaint(light, false, false).page)).assertFalse();
      // The dark theme without Tinted pages keeps white pages: the laser keeps its color.
      expect(isDarkPage(pagePaint(dark, true, false).page)).assertFalse();
      expect(isDarkPage(pagePaint(dark, true, true).page)).assertTrue();
      // Dark paper in the light theme is a dark page.
      expect(isDarkPage(paintOnPaper(pagePaint(light, false, false), '#1E2326FF').page)).assertTrue();
      expect(laserColor('red', false)).assertEqual('#E5252A');
      expect(laserColor('red', true)).assertEqual('#FF7A7A');
      expect(laserColor('blue', true)).assertEqual('#8CC4FF');
    });

    it('tapeAtFindsTheStripOverALiveMathAnswerAndDrawsLast', 0, () => {
      // Ali's iPad beta notes (2026-11-27): tape lies over a live math answer and takes the tap.
      const host = new TestHost(false);
      const input = new CanvasInput(host, new ToolSettings());
      input.tool = 'ballpoint';
      draw(input, lineCoords(100, 300, 300, 300, 10), 500);
      input.tool = 'tape';
      draw(input, lineCoords(100, 200, 300, 200, 10), 1000);
      const tapeId = host.strokes[1].id;
      expect(input.tapeAt(200, 200)).assertEqual(tapeId);
      expect(input.tapeAt(400, 400)).assertEqual('');
      // Looking does not open it.
      expect(input.tape.isOpen(tapeId)).assertFalse();
      const order = drawOrder(host.strokes.map((s: StrokeView) => s as StrokeViewM4), [], []);
      const from = tapeStart(order);
      expect(from).assertEqual(1);
      expect(order[from].stroke?.id).assertEqual(tapeId);
      expect(tapeStart(drawOrder([host.strokes[0] as StrokeViewM4], [], []))).assertEqual(1);
    });

    it('tapeOverATextBoxCoversItAndATapIsForTheTape', 0, () => {
      // #169: tape over typed text covers it; a finger or pen tap opens the tape, not the text box.
      const host = new TestHost(false);
      const box = host.canvas.addObject(newTextBox(100, 390));
      expect(box === undefined).assertFalse();
      const input = new CanvasInput(host, new ToolSettings());
      input.tool = 'tape';
      draw(input, lineCoords(80, 400, 320, 400, 10), 1000);
      expect(host.strokes.length).assertEqual(1);
      const tape = host.strokes[0] as StrokeViewM4;
      // Drawn last, also when its key sorts under the box's (the welcome notebook's 'a7' under 'b0').
      tape.z = 'a7';
      const boxes = host.canvas.objects.map((o: CanvasObject): CanvasObject => {
        const copy: CanvasObject = { id: o.id, kind: o.kind, layer: o.layer, z: 'b0', x: o.x, y: o.y, w: o.w, h: o.h,
          rot: o.rot, locked: o.locked, json: o.json, path: o.path };
        return copy;
      });
      const order = drawOrder([tape], boxes, []);
      expect(order[order.length - 1].stroke?.id).assertEqual(tape.id);
      let opened = '';
      input.onOpenObject = (o: CanvasObject) => {
        opened = o.id;
      };
      input.tool = 'ballpoint';
      expect(input.fingerTap(200, 400)).assertTrue();
      expect(input.tape.isOpen(tape.id)).assertTrue();
      expect(opened).assertEqual('');
      // A second tap, with the pen, covers it again.
      input.down(pt(200, 400, 0), 2000);
      input.up(2030);
      expect(input.tape.isOpen(tape.id)).assertFalse();
      expect(opened).assertEqual('');
      expect(host.strokes.length).assertEqual(1);
    });

    it('readModeAndLockedPagesDoNotWrite', 0, () => {
      const host = new TestHost(false);
      const input = new CanvasInput(host, new ToolSettings());
      host.canvas.readMode = true;
      draw(input, lineCoords(100, 100, 200, 100, 10), 1000);
      expect(host.strokes.length).assertEqual(0);
      host.canvas.readMode = false;
      host.canvas.setPageLocked(true);
      let toast: CanvasToast | '' = '';
      input.onToast = (k: CanvasToast) => {
        toast = k;
      };
      input.down(pt(100, 100, 0), 2000);
      input.up(2030);
      expect(host.strokes.length).assertEqual(0);
      expect(toast).assertEqual('pageLocked');
    });

    it('connectsObjects', 0, () => {
      const host = new TestHost(false);
      host.canvas.addObject('{"type":"frame","x":50,"y":50,"w":100,"h":60,"name":"A"}');
      host.canvas.addObject('{"type":"frame","x":300,"y":50,"w":100,"h":60,"name":"B"}');
      const input = new CanvasInput(host, new ToolSettings());
      input.tool = 'connector';
      draw(input, lineCoords(150, 80, 300, 80, 8), 1000);
      const links = objectsOfKind(host, 'connector');
      expect(links.length).assertEqual(1);
      expect(links[0].json.indexOf('"from"') >= 0).assertTrue();
    });

    it('rulerPreviewAndMirror', 0, () => {
      const host = new TestHost(false);
      const settings = new ToolSettings();
      settings.ruler = { kind: 'ruler', x: 300, y: 300, angleDeg: 0, scale: 1 };
      const input = new CanvasInput(host, settings);
      // Along the ruler's far edge, 4 cm below the measuring edge (#168).
      const edgeY = 300 + 40 * MM_PT;
      input.down(pt(320, edgeY + 3, 0), 1000);
      input.move(pt(380, edgeY + 5, 10), 1010);
      input.move(pt(440, edgeY + 2, 20), 1020);
      const live = input.livePoints();
      expect(live[0].y).assertClose(edgeY, 1e-6);
      expect(live[live.length - 1].x).assertClose(440, 1e-6);
      expect(alongRuler(live, settings.ruler).length).assertLarger(0);
      // Past the end of the ruler, on the line through its edge: drawn as is.
      expect(alongRuler([pt(100, edgeY + 2, 0), pt(160, edgeY + 3, 10), pt(220, edgeY + 2, 20)],
        settings.ruler).length).assertEqual(0);
      expect(input.onRuler(400, 300 + 20 * MM_PT)).assertTrue();
      expect(input.onRuler(400, 300 - 20 * MM_PT)).assertFalse();
      input.up(1030);
      settings.ruler = undefined;
      settings.mirror = { kind: 'vertical', x: 300, y: 0, angleDeg: 0 };
      input.down(pt(100, 100, 0), 2000);
      input.move(pt(120, 110, 10), 2010);
      const copies = input.mirroredPoints();
      expect(copies.length).assertEqual(1);
      expect(copies[0][0].x).assertClose(500, 1e-6);
      input.up(2020);
      expect(host.strokes.length).assertEqual(3);
    });

    it('aStrokeTenMillimetresFromTheRulerKeepsItsPoints', 0, () => {
      // Ruler T2 (#168): away from every edge a stroke is drawn as written.
      const host = new TestHost(false);
      const settings = new ToolSettings();
      settings.ruler = { kind: 'ruler', x: 300, y: 300, angleDeg: 0, scale: 1 };
      const input = new CanvasInput(host, settings);
      const y = 300 - 10 * MM_PT;
      const wobbly = [pt(320, y, 0), pt(360, y - 6, 10), pt(400, y + 5, 20), pt(440, y - 4, 30)];
      expect(alongRuler(wobbly, settings.ruler).length).assertEqual(0);
      input.down(wobbly[0], 1000);
      for (let i = 1; i < wobbly.length; i++) {
        input.move(wobbly[i], 1000 + i * 10);
      }
      input.up(1050);
      expect(host.strokes.length).assertEqual(1);
      expect(host.strokes[0].bbox.height).assertLarger(9);
    });

    it('aStrokeAlongTheRulerAt30DegreesFollows30', 0, () => {
      // Ruler T1 and T3 (#168): turned, the line follows the edge it was drawn along, both long edges.
      const pose: RulerPose = { kind: 'ruler', x: 200, y: 200, angleDeg: 30, scale: 1 };
      const body = rulerCorners(pose);
      for (const k of [0, 2]) {
        const ruled = alongRuler(strokeAlongEdge(body, k, 2 * MM_PT), pose);
        expect(ruled.length).assertLarger(1);
        expect(offEdge(ruled, body, k)).assertLess(0.01);
        const a = Math.atan2(ruled[ruled.length - 1].y - ruled[0].y, ruled[ruled.length - 1].x - ruled[0].x) * 180 /
          Math.PI;
        expect(Math.abs(Math.abs(a) - 30) < 0.01 || Math.abs(Math.abs(a) - 150) < 0.01).assertTrue();
      }
      // The committed stroke is that straight line.
      const host = new TestHost(false);
      const settings = new ToolSettings();
      settings.ruler = pose;
      const input = new CanvasInput(host, settings);
      const stroke = strokeAlongEdge(body, 0, 2 * MM_PT);
      input.down(stroke[0], 1000);
      for (let i = 1; i < stroke.length; i++) {
        input.move(stroke[i], 1000 + i * 10);
      }
      input.up(1200);
      expect(host.strokes.length).assertEqual(1);
    });

    it('everyLongEdgeOfTheSetSquareWorks', 0, () => {
      // Ruler T3: the set square's three edges.
      const pose: RulerPose = { kind: 'setsquare', x: 150, y: 150, angleDeg: 0, scale: 1 };
      const body = rulerCorners(pose);
      expect(body.length).assertEqual(6);
      for (const k of [0, 1, 2]) {
        const ruled = alongRuler(strokeAlongEdge(body, k, 2 * MM_PT), pose);
        expect(ruled.length).assertLarger(1);
        expect(offEdge(ruled, body, k)).assertLess(0.01);
      }
      expect(SET_SQUARE_PT).assertLarger(50 * MM_PT);
    });

    it('insertSpaceMovesItemsDown', 0, () => {
      const host = new TestHost(false);
      const input = new CanvasInput(host, new ToolSettings());
      draw(input, lineCoords(100, 300, 200, 300, 6), 1000);
      let changed: string[] = [];
      host.canvas.onPagesChanged = (ids: string[]) => {
        changed = ids;
      };
      input.tool = 'space';
      draw(input, lineCoords(50, 200, 50, 260, 6), 2000);
      expect(changed.length).assertLarger(0);
      expect(host.page.strokes()[0].bbox.y).assertLarger(330);
    });

    it('lassoBarCommands', 0, () => {
      const host = new TestHost(true);
      const input = new CanvasInput(host, new ToolSettings());
      input.tool = 'lasso';
      input.settings.lassoRect = true;
      draw(input, [60, 60, 560, 200], 1000);
      expect(selectionSize(input.selection)).assertEqual(2);
      input.duplicateSelection();
      expect(host.strokes.length).assertEqual(2);
      expect(host.canvas.objects.length).assertEqual(2);
      expect(selectionSize(input.selection)).assertEqual(2);
      input.setSelectionColor('#C0392BFF');
      const recolored = host.strokes.find((s: StrokeView) => s.id === input.selection.strokes[0]);
      expect(recolored !== undefined && recolored.style.color === '#C0392BFF').assertTrue();
      input.cutSelection();
      expect(host.strokes.length).assertEqual(1);
      expect(host.canvas.objects.length).assertEqual(1);
      expect(canvasClipboard().length).assertLarger(0);
      input.paste(100, 500);
      expect(host.strokes.length).assertEqual(2);
      expect(input.box === undefined ? 0 : input.box.y).assertClose(500, 2);
      input.lockSelection(true);
      expect(host.canvas.objects.filter((o: CanvasObject) => o.locked).length).assertEqual(1);
      input.clearSelection();
      expect(input.hasSelection()).assertFalse();
    });

    it('scribbleErases', 0, () => {
      const host = new TestHost(false);
      const input = new CanvasInput(host, new ToolSettings());
      draw(input, lineCoords(100, 100, 200, 100, 10), 1000);
      let toast = '';
      input.onToast = (k: CanvasToast) => {
        toast = k;
      };
      const zig: number[] = [];
      for (let i = 0; i < 12; i++) {
        zig.push(110 + (i % 2) * 80, 96 + i * 0.6);
      }
      draw(input, zig, 2000);
      expect(toast).assertEqual('scribbled');
      expect(host.strokes.length).assertEqual(0);
      const sel = emptySelection();
      expect(sel.strokes.length).assertEqual(0);
    });

    it('thePenWritesNothingOnTheGreyAroundThePage', 0, () => {
      // An A4 page: below it (a phone) and beside it (a tablet) is grey.
      expect(strokeStartsAt(300, 400, 595, 842, 'ballpoint', false)).assertTrue();
      expect(strokeStartsAt(300, 900, 595, 842, 'ballpoint', false)).assertFalse();
      expect(strokeStartsAt(-20, 400, 595, 842, 'ballpoint', false)).assertFalse();
      expect(strokeStartsAt(620, 400, 595, 842, 'shapes', false)).assertFalse();
      // The edge itself is on the page.
      expect(strokeStartsAt(595, 842, 595, 842, 'highlighter', false)).assertTrue();
      // The lasso, the eraser and the laser act on what is there and may start off the page.
      expect(strokeStartsAt(300, 900, 595, 842, 'lasso', false)).assertTrue();
      expect(strokeStartsAt(300, 900, 595, 842, 'eraser', false)).assertTrue();
      expect(strokeStartsAt(300, 900, 595, 842, 'laser', false)).assertTrue();
      // A whiteboard has no edge.
      expect(strokeStartsAt(5000, -300, 595, 842, 'ballpoint', true)).assertTrue();
    });

    it('aFingerTapActsOnObjectsWhateverTheTool', 0, () => {
      // #203: a finger tap edits a text box or table, selects an image; the touch model asks first.
      const host = new TestHost(false);
      const text = host.canvas.addObject(newTextBox(100, 100));
      const image = host.canvas.addObject('{"type":"image","x":300,"y":300,"w":80,"h":60,"src":"assets/a.png"}');
      expect(text === undefined || image === undefined).assertFalse();
      const input = new CanvasInput(host, new ToolSettings());
      input.tool = 'ballpoint';
      let opened = '';
      input.onOpenObject = (o: CanvasObject, cell: string) => {
        opened = o.id;
      };
      expect(input.hasTapTarget(110, 105)).assertTrue();
      expect(input.hasTapTarget(320, 320)).assertTrue();
      expect(input.hasTapTarget(600, 600)).assertFalse();
      expect(input.fingerTap(110, 105)).assertTrue();
      expect(opened).assertEqual(text?.id ?? '-');
      expect(input.fingerTap(320, 320)).assertTrue();
      expect(input.selection.objects.join(',')).assertEqual(image?.id ?? '-');
      // A tap on empty paper ends the selection, with the pen in hand too (as with the lasso).
      expect(input.fingerTap(600, 600)).assertTrue();
      expect(input.selection.objects.length + input.selection.strokes.length).assertEqual(0);
      // With nothing selected, a tap on paper is nothing.
      expect(input.fingerTap(600, 600)).assertFalse();
      expect(host.strokes.length).assertEqual(0);
    });

    it('aFingerTapOnATableOpensTheCellTapped', 0, () => {
      // #173: a finger alone edits a table: the tap opens the cell under it, which is a real cell.
      const host = new TestHost(false);
      const table = host.canvas.addObject(newTable(3, 3, 100, 200, false));
      expect(table === undefined).assertFalse();
      const input = new CanvasInput(host, new ToolSettings());
      input.tool = 'ballpoint';
      let openedCell = '';
      input.onOpenObject = (o: CanvasObject, cell: string) => {
        openedCell = cell;
      };
      // The cells are 96 by 28 pt: the middle of the second row, second column.
      expect(input.fingerTap(100 + 96 * 1.5, 200 + 28 * 1.5)).assertTrue();
      expect(openedCell).assertEqual('r2:c2');
      // Typing goes into that cell, which the table shows.
      host.canvas.editText(table?.id ?? '-', openedCell, 0, 0, 'Hi');
      const fresh = host.canvas.objectById(table?.id ?? '-');
      expect(fresh === undefined).assertFalse();
      expect(host.canvas.objectText(table?.id ?? '-', 'r2:c2')).assertEqual('Hi');
      // A point on no cell opens the nearest one: above and left of the table, the first one.
      expect(tableCellAt(fresh as CanvasObject, 0, 0)).assertEqual('r1:c1');
      // Ali's iPad beta notes (2026-11-27): a tap on a line or just outside opens the nearest cell.
      const t = fresh as CanvasObject;
      expect(tableCellAt(t, 100 + 96 * 3 + 12, 200 + 10)).assertEqual('r1:c3');
      expect(tableCellAt(t, 100 + 10, 200 + 28 * 3 + 6)).assertEqual('r3:c1');
      expect(tableCellAt(t, 100 + 96 * 3 + 12, 200 + 28 * 3 + 6)).assertEqual('r3:c3');
      // On the cross of two inner lines: the cell before both lines.
      expect(tableCellAt(t, 100 + 96 * 2, 200 + 28 * 2)).assertEqual('r2:c2');
    });

    it('theTableBarKeepsEditingInTheNewRowOrColumn', 0, () => {
      // #173, as on iPad: Row below and Column after go on in the new one; a delete stays in place.
      expect(cellAfterTableOp('insertRow', 1, 1, 4, 3).join(',')).assertEqual('2,1');
      expect(cellAfterTableOp('insertCol', 1, 1, 3, 4).join(',')).assertEqual('1,2');
      expect(cellAfterTableOp('deleteRow', 2, 1, 2, 3).join(',')).assertEqual('1,1');
      expect(cellAfterTableOp('deleteCol', 0, 2, 3, 2).join(',')).assertEqual('0,1');
    });

    it('inReadModeAFingerTapNeitherEditsNorSelects', 0, () => {
      const host = new TestHost(false);
      host.canvas.addObject(newTextBox(100, 100));
      host.canvas.readMode = true;
      const input = new CanvasInput(host, new ToolSettings());
      let opened = false;
      input.onOpenObject = (o: CanvasObject, cell: string) => {
        opened = true;
      };
      input.fingerTap(110, 105);
      expect(opened).assertFalse();
    });
  });
}
