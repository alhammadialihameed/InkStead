// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import {
  Affine,
  InkNotebook,
  InkPage,
  InkPoint,
  PageSummary,
  ShapePanelGroup,
  StrokeStyle,
  StrokeView
} from 'libinkstead_ohos.so';
import { emptySelection, PageChangeM4, StrokeViewM4 } from '../main/ets/canvas/CanvasApi';
import {
  isPointShapeKind,
  pointShape,
  pointShapeTap,
  shapeHandles,
  shapeNewKinds,
  shapePanelGroups
} from '../main/ets/canvas/CanvasBridge';
import { CanvasInput, CanvasToast, InkHost, shapeHandleWins, shapeOffset } from '../main/ets/canvas/CanvasInput';
import { CanvasSession } from '../main/ets/canvas/CanvasSession';
import { isOpenShape, NEW_SHAPE_KINDS, SHAPE_KINDS, shapeIconPath, shapeOutline } from '../main/ets/canvas/ShapeCatalog';
import { canonicalKindLocal, MAX_SHAPE_POINTS, stubPointShape } from '../main/ets/canvas/StubMoreShapes';
import { ToolSettings } from '../main/ets/canvas/ToolSettings';
import { parseJson, jArr, jStr } from '../main/ets/canvas/CanvasObjects';
import { StubLibrary } from '../main/ets/core/StubCore';
import { EditorController } from '../main/ets/editor/EditorController';

// More shapes (PEN-33) on HarmonyOS: the panel's groups, shapes made point by point and a shape's
// own handles, through the canvas input against the in-memory stub (the local tests have no core).

class ShapeHost implements InkHost {
  strokes: StrokeView[] = [];
  canvas: CanvasSession = new CanvasSession();
  page: InkPage;
  book: InkNotebook;
  summary: PageSummary;

  constructor() {
    const library = new StubLibrary();
    const created = library.createNotebook('Shapes');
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
    const out = this.page.transform(ids, m).added.map((s: StrokeView) => s.id);
    this.strokes = this.page.strokes();
    return out;
  }
}

function pt(x: number, y: number, t: number): InkPoint {
  return { x: x, y: y, pressure: 0.5, altitude: Math.PI / 2, azimuth: 0, tMs: t };
}

/** A pen tap at (x, y): down and up 40 ms later. */
function tap(input: CanvasInput, x: number, y: number, at: number): void {
  input.down(pt(x, y, 0), at);
  input.up(at + 40);
}

/** A pen drag from (x0, y0) to (x1, y1) in a few moves. */
function drag(input: CanvasInput, x0: number, y0: number, x1: number, y1: number, at: number): void {
  input.down(pt(x0, y0, 0), at);
  for (let i = 1; i <= 5; i++) {
    input.move(pt(x0 + (x1 - x0) * i / 5, y0 + (y1 - y0) * i / 5, i * 10), at + i * 10);
  }
  input.up(at + 80);
}

function shapeInput(host: ShapeHost, kind: string): CanvasInput {
  const settings = new ToolSettings();
  settings.shapeKind = kind;
  const input = new CanvasInput(host, settings);
  input.tool = 'shape';
  return input;
}

function shapeType(s: StrokeView): string {
  return jStr(parseJson((s as StrokeViewM4).shape ?? ''), 'type', '');
}

function pointCount(s: StrokeView): number {
  return jArr(parseJson((s as StrokeViewM4).shape ?? ''), 'points').length;
}

export default function moreShapesTest() {
  describe('MoreShapes', () => {
    it('thePanelHasTheCoresThreeGroupsWithEveryShape', 0, () => {
      const groups = shapePanelGroups();
      expect(groups.map((g: ShapePanelGroup) => g.id).join(',')).assertEqual('basic,lines,marks');
      expect(groups[1].kinds.join(',')).assertEqual('polyline,polygon,curve,arc,sine,axes');
      expect(groups[2].kinds.join(',')).assertEqual('pie,brace,callout,speechBubble');
      let all: string[] = [];
      groups.forEach((g: ShapePanelGroup) => {
        all = all.concat(g.kinds);
      });
      expect(all.length).assertEqual(32);
      expect(all.slice().sort().join(',')).assertEqual(SHAPE_KINDS.slice().sort().join(','));
      // The eight new ones are in the panel, and ringed.
      expect(shapeNewKinds().join(',')).assertEqual(NEW_SHAPE_KINDS.join(','));
      for (const k of NEW_SHAPE_KINDS) {
        expect(all.indexOf(k) >= 0).assertTrue();
        expect(shapeOutline(k, { x: 0, y: 0, width: 40, height: 30 }).length >= 8).assertTrue();
        expect(shapeIconPath(k).charAt(0)).assertEqual('M');
      }
      // Lines and curves draw open; a closed polyline, a pie and a callout close.
      expect(isOpenShape('polyline') && isOpenShape('curve') && isOpenShape('arc') && isOpenShape('sine') &&
        isOpenShape('brace')).assertTrue();
      expect(isOpenShape('polygon') || isOpenShape('pie') || isOpenShape('callout')).assertFalse();
    });

    it('theAppsSpellingsNameTheCoresShapes', 0, () => {
      expect(canonicalKindLocal('double-arrow')).assertEqual('doubleArrow');
      expect(canonicalKindLocal('closed-polyline')).assertEqual('polygon');
      expect(canonicalKindLocal('closedPolyline')).assertEqual('polygon');
      expect(canonicalKindLocal('wave')).assertEqual('sine');
      expect(canonicalKindLocal('braces')).assertEqual('brace');
      expect(isPointShapeKind('polyline') && isPointShapeKind('closed-polyline') && isPointShapeKind('curve'))
        .assertTrue();
      expect(isPointShapeKind('arc') || isPointShapeKind('rectangle')).assertFalse();
    });

    it('aTapOnTheFirstPointClosesAndOnTheLastFinishes', 0, () => {
      const three = [100, 100, 200, 100, 200, 200];
      expect(pointShapeTap(three, 300, 300, false)).assertEqual('add');
      expect(pointShapeTap(three, 105, 98, false)).assertEqual('close');
      expect(pointShapeTap(three, 198, 204, false)).assertEqual('finish');
      expect(pointShapeTap(three, 300, 300, true)).assertEqual('finish');
      // Two points: the first one doesn't close yet.
      expect(pointShapeTap([100, 100, 200, 100], 100, 100, false)).assertEqual('add');
    });

    it('aPolylineIsMadeTapByTapAndClosesOnItsFirstPoint', 0, () => {
      const host = new ShapeHost();
      const input = shapeInput(host, 'polyline');
      const hints: boolean[] = [];
      input.onPointShape = (on: boolean) => {
        hints.push(on);
      };
      tap(input, 100, 100, 1000);
      tap(input, 220, 110, 2000);
      tap(input, 200, 240, 3000);
      expect(input.shapePoints.length).assertEqual(6);
      expect(input.makingPointShape()).assertTrue();
      // The shape follows each tap before it is made.
      expect(input.pointPreview()?.outline.length ?? 0).assertLarger(4);
      expect(host.strokes.length).assertEqual(0);
      tap(input, 104, 97, 4000);
      expect(host.strokes.length).assertEqual(1);
      expect(shapeType(host.strokes[0])).assertEqual('polygon');
      expect(pointCount(host.strokes[0])).assertEqual(3);
      expect(input.makingPointShape()).assertFalse();
      expect(hints.join(',')).assertEqual('true,false');
    });

    it('aDoubleTapOrATapOnTheLastPointFinishesOpen', 0, () => {
      const host = new ShapeHost();
      const input = shapeInput(host, 'polyline');
      tap(input, 100, 100, 1000);
      tap(input, 220, 110, 2000);
      tap(input, 300, 200, 3000);
      // The second tap of a double tap lands on the point the first one put down.
      tap(input, 302, 201, 3200);
      expect(host.strokes.length).assertEqual(1);
      expect(shapeType(host.strokes[0])).assertEqual('polyline');
      expect(pointCount(host.strokes[0])).assertEqual(3);
      // A curve keeps a handle on every point.
      const curve = shapeInput(host, 'curve');
      tap(curve, 100, 400, 5000);
      tap(curve, 180, 330, 6000);
      tap(curve, 260, 420, 7000);
      tap(curve, 262, 418, 8000);
      expect(host.strokes.length).assertEqual(2);
      expect(shapeType(host.strokes[1])).assertEqual('curve');
      expect(shapeHandles((host.strokes[1] as StrokeViewM4).shape ?? '').length).assertEqual(3);
    });

    it('switchingToolsFinishesItAndOnePointMakesNothing', 0, () => {
      const host = new ShapeHost();
      const input = shapeInput(host, 'polyline');
      tap(input, 100, 100, 1000);
      tap(input, 220, 110, 2000);
      input.syncPointShape('shape');
      expect(host.strokes.length).assertEqual(0);
      input.syncPointShape('ballpoint');
      expect(host.strokes.length).assertEqual(1);
      expect(pointCount(host.strokes[0])).assertEqual(2);
      // Another shape in the panel finishes it too.
      tap(input, 100, 300, 3000);
      tap(input, 200, 300, 4000);
      input.settings.shapeKind = 'rectangle';
      input.syncPointShape('shape');
      expect(host.strokes.length).assertEqual(2);
      // One point makes nothing, and leaves nothing behind.
      input.settings.shapeKind = 'curve';
      tap(input, 400, 400, 5000);
      input.syncPointShape('eraser');
      expect(host.strokes.length).assertEqual(2);
      expect(input.makingPointShape()).assertFalse();
    });

    it('veryManyPointsAreThinnedAndSaidOnce', 0, () => {
      const many: number[] = [];
      for (let i = 0; i < 620; i++) {
        many.push(i * 1.5, 100 + Math.sin(i / 9) * 40);
      }
      const s = stubPointShape('polyline', many, false);
      expect(s?.thinned).assertTrue();
      expect(jArr(parseJson(s?.fit.params ?? ''), 'points').length <= MAX_SHAPE_POINTS + 1).assertTrue();
      expect(pointShape('polyline', [10, 10], false)).assertUndefined();
      expect(pointShape('polyline', [10, 10, 10, 10], false)).assertUndefined();
      const host = new ShapeHost();
      const input = shapeInput(host, 'polyline');
      const toasts: CanvasToast[] = [];
      input.onToast = (key: CanvasToast, arg: string) => {
        toasts.push(key);
      };
      let t = 1000;
      for (let i = 0; i < 620; i++) {
        tap(input, 20 + (i % 20) * 30, 20 + Math.floor(i / 20) * 30, t);
        t += 1000;
      }
      input.syncPointShape('ballpoint');
      expect(host.strokes.length).assertEqual(1);
      expect(toasts.filter((k: CanvasToast) => k === 'pointsThinned').length).assertEqual(1);
      // Once: a second thinned shape says nothing.
      input.tool = 'shape';
      for (let i = 0; i < 620; i++) {
        tap(input, 20 + (i % 20) * 30, 40 + Math.floor(i / 20) * 30, t);
        t += 1000;
      }
      input.syncPointShape('ballpoint');
      expect(host.strokes.length).assertEqual(2);
      expect(toasts.filter((k: CanvasToast) => k === 'pointsThinned').length).assertEqual(1);
    });

    it('aSelectedShapeShowsItsHandlesAndADragReshapesInOneStep', 0, () => {
      const host = new ShapeHost();
      const input = shapeInput(host, 'polyline');
      tap(input, 100, 100, 1000);
      tap(input, 220, 110, 2000);
      tap(input, 300, 200, 3000);
      input.syncPointShape('lasso');
      const id = host.strokes[0].id;
      input.tool = 'lasso';
      const sel = emptySelection();
      sel.strokes = [id];
      input.setSelection(sel);
      const target = input.shapeTarget();
      expect(target === undefined).assertFalse();
      expect(target?.handles.length).assertEqual(3);
      expect(target?.dx ?? 99).assertClose(0, 0.5);
      // Drag the middle point's handle down; the shape stays selected, same stroke, one undo step.
      drag(input, 221, 112, 230, 180, 4000);
      expect(host.strokes.length).assertEqual(1);
      expect(host.strokes[0].id).assertEqual(id);
      expect(input.selection.strokes.join(',')).assertEqual(id);
      const moved = jArr(parseJson((host.strokes[0] as StrokeViewM4).shape ?? ''), 'points')[1] as number[];
      expect(moved[0]).assertClose(229, 1);
      expect(moved[1]).assertClose(178, 1);
      host.page.undo();
      host.strokes = host.page.strokes();
      const back = jArr(parseJson((host.strokes[0] as StrokeViewM4).shape ?? ''), 'points')[1] as number[];
      expect(back[1]).assertClose(110, 0.5);
    });

    // T12: a shape's handle next to the selection box's corner never hides it, nor the other way: the
    // nearest wins, on every platform.
    it('theNearestHandleWinsOverTheBoxCorner', 0, () => {
      expect(shapeHandleWins(undefined, 3)).assertFalse();
      expect(shapeHandleWins(2, undefined)).assertTrue();
      expect(shapeHandleWins(2, 3)).assertTrue();
      expect(shapeHandleWins(4, 3)).assertFalse();
      const host = new ShapeHost();
      const input = shapeInput(host, 'polyline');
      tap(input, 100, 100, 1000);
      tap(input, 220, 110, 2000);
      tap(input, 300, 200, 3000);
      input.syncPointShape('lasso');
      input.tool = 'lasso';
      const sel = emptySelection();
      sel.strokes = [host.strokes[0].id];
      input.setSelection(sel);
      // Zoomed out: the box's reach and the shape's overlap at the first point.
      input.handleReach = 24;
      const box = input.box!;
      expect(Math.hypot(box.x - 100, box.y - 100) > 0.5).assertTrue();
      input.down(pt(100, 100, 0), 5000);
      expect(input.mode).assertEqual('shapeHandle');
      input.up(5040);
      input.setSelection(sel);
      input.down(pt(box.x, box.y, 0), 6000);
      expect(input.mode).assertEqual('drag');
      input.up(6040);
    });

    // T10 across pages: another page finishes the shape in hand on its own page; it never goes away.
    it('anotherPageFinishesTheShapeOnItsOwnPage', 0, () => {
      const library = new StubLibrary();
      const controller = new EditorController(library, '/data/storage/el2/base/cache');
      expect(controller.open(library.createNotebook('Shapes').id)).assertTrue();
      const settings = new ToolSettings();
      settings.shapeKind = 'polyline';
      const input = new CanvasInput(controller, settings);
      input.tool = 'shape';
      const polylines = () => controller.strokes.filter((s: StrokeView) => shapeType(s) === 'polyline').length;
      tap(input, 100, 100, 1000);
      tap(input, 220, 110, 2000);
      tap(input, 300, 200, 3000);
      controller.addPage(1, 'blank');
      expect(controller.pageIndex).assertEqual(1);
      expect(polylines()).assertEqual(0);
      controller.openPageAt(0);
      expect(polylines()).assertEqual(1);
    });

    it('handlesFollowAMovedShapeAndHideOnAScaledOne', 0, () => {
      const host = new ShapeHost();
      const input = shapeInput(host, 'polyline');
      tap(input, 100, 100, 1000);
      tap(input, 220, 110, 2000);
      tap(input, 300, 200, 3000);
      input.syncPointShape('lasso');
      const movedIds = host.transform([host.strokes[0].id], { a: 1, b: 0, c: 0, d: 1, tx: 30, ty: 40 });
      const sel = emptySelection();
      sel.strokes = movedIds;
      input.setSelection(sel);
      const t = input.shapeTarget();
      expect(t?.dx ?? 0).assertClose(30, 1);
      expect(t?.dy ?? 0).assertClose(40, 1);
      const scaled = host.transform(movedIds, { a: 2, b: 0, c: 0, d: 2, tx: 0, ty: 0 });
      const sel2 = emptySelection();
      sel2.strokes = scaled;
      input.setSelection(sel2);
      expect(input.shapeTarget()).assertUndefined();
      // A plain stroke has no handles of its own either.
      expect(shapeOffset([0, 0, 100, 0, 100, 50], { x: 9, y: 19, width: 102, height: 52 }, 2)?.[0] ?? 99)
        .assertClose(10, 0.01);
      expect(shapeOffset([0, 0, 100, 0], { x: 0, y: 0, width: 300, height: 10 }, 2)).assertUndefined();
    });
  });
}
