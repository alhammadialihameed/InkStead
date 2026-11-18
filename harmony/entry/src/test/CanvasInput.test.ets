// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { Affine, InkNotebook, InkPage, InkPoint, PageSummary, StrokeStyle, StrokeView } from 'libinkstead_ohos.so';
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
import { checkboxOf, parseJson } from '../main/ets/canvas/CanvasObjects';
import { CanvasSession } from '../main/ets/canvas/CanvasSession';
import { ToolSettings } from '../main/ets/canvas/ToolSettings';
import { alongRuler, MM_PT, rulerCorners, SET_SQUARE_PT } from '../main/ets/canvas/ToolsMath';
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
      input.onOpenObject = (o: CanvasObject) => {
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

    it('aFingerTapActsOnObjectsWhateverTheTool', 0, () => {
      // #203: a finger tap edits a text box or table, selects an image; the touch model asks first.
      const host = new TestHost(false);
      const text = host.canvas.addObject(newTextBox(100, 100));
      const image = host.canvas.addObject('{"type":"image","x":300,"y":300,"w":80,"h":60,"src":"assets/a.png"}');
      expect(text === undefined || image === undefined).assertFalse();
      const input = new CanvasInput(host, new ToolSettings());
      input.tool = 'ballpoint';
      let opened = '';
      input.onOpenObject = (o: CanvasObject) => {
        opened = o.id;
      };
      expect(input.hasTapTarget(110, 105)).assertTrue();
      expect(input.hasTapTarget(320, 320)).assertTrue();
      expect(input.hasTapTarget(600, 600)).assertFalse();
      expect(input.fingerTap(110, 105)).assertTrue();
      expect(opened).assertEqual(text?.id ?? '-');
      expect(input.fingerTap(320, 320)).assertTrue();
      expect(input.selection.objects.join(',')).assertEqual(image?.id ?? '-');
      expect(input.fingerTap(600, 600)).assertFalse();
      expect(host.strokes.length).assertEqual(0);
    });

    it('inReadModeAFingerTapNeitherEditsNorSelects', 0, () => {
      const host = new TestHost(false);
      host.canvas.addObject(newTextBox(100, 100));
      host.canvas.readMode = true;
      const input = new CanvasInput(host, new ToolSettings());
      let opened = false;
      input.onOpenObject = (o: CanvasObject) => {
        opened = true;
      };
      input.fingerTap(110, 105);
      expect(opened).assertFalse();
    });
  });
}
