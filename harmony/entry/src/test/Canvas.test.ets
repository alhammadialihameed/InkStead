// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { InkNotebook, InkPage, InkPoint, PageChange, Rect, StrokeView } from 'libinkstead_ohos.so';
import {
  allKinds,
  CanvasNotebook,
  canvasNotebookOf,
  CanvasObject,
  CanvasPage,
  canvasPageOf,
  changeM4,
  emptySelection,
  filterActive,
  LayerInfo,
  noFilter,
  OutlineItem,
  PageSummaryM4,
  penStyle,
  StrokeViewM4
} from '../main/ets/canvas/CanvasApi';
import { checkboxOf, drawOrder, parseJson, patchOf, tableOf, textStyleOf } from '../main/ets/canvas/CanvasObjects';
import { canDelete, canMergeDown, daysLeft, deletedLayers, eyeState, liveLayers } from '../main/ets/canvas/LayerModel';
import { isValidKey, keyBetween } from '../main/ets/canvas/OrderKey';
import { indent, outdent, outlineRows, shift } from '../main/ets/canvas/OutlineModel';
import {
  compose,
  hitHandle,
  rectPolygon,
  rotationAbout,
  rotationAngle,
  scaleForHandle,
  selectionBounds,
  transformRect
} from '../main/ets/canvas/SelectionMath';
import { dragRect, SHAPE_KINDS, shapeIconPath, shapeLabelKey, shapeOutline } from '../main/ets/canvas/ShapeCatalog';
import { CanvasIcons } from '../main/ets/canvas/CanvasIcons';
import { imageExt, imageSize, typedLinkTarget, newTable, normalizeUrl, placeAt } from '../main/ets/canvas/Inserts';
import { fragmentSvg } from '../main/ets/canvas/CanvasBridge';
import { stubAdjust, stubRecognize } from '../main/ets/canvas/StubShapes';
import {
  advanceFrame,
  easternDigits,
  LaserTrail,
  mirrorPoints,
  snapAngleLocal,
  TapeState,
  tapeBandColor,
  ZoomFrame
} from '../main/ets/canvas/ToolsMath';
import { StubLibrary } from '../main/ets/core/StubCore';
import { applyAffine } from '../main/ets/editor/InkGeometry';

function pts(coords: number[]): InkPoint[] {
  const out: InkPoint[] = [];
  for (let i = 0; i + 1 < coords.length; i += 2) {
    out.push({ x: coords[i], y: coords[i + 1], pressure: 0.5, altitude: Math.PI / 2, azimuth: 0, tMs: i * 4 });
  }
  return out;
}

function line(x0: number, y0: number, x1: number, y1: number, n: number): InkPoint[] {
  const c: number[] = [];
  for (let i = 0; i < n; i++) {
    const t = i / (n - 1);
    c.push(x0 + (x1 - x0) * t, y0 + (y1 - y0) * t);
  }
  return pts(c);
}

function circle(cx: number, cy: number, r: number, n: number): InkPoint[] {
  const c: number[] = [];
  for (let i = 0; i <= n; i++) {
    const a = i / n * Math.PI * 2;
    c.push(cx + Math.cos(a) * r, cy + Math.sin(a) * r);
  }
  return pts(c);
}

class Fixture {
  book: InkNotebook;
  canvasBook: CanvasNotebook;
  page: CanvasPage;
  ink: InkPage;
  pageId: string;

  constructor(samples: boolean) {
    const library = samples ? StubLibrary.withSamples() : new StubLibrary();
    const created = library.createNotebook('Canvas');
    this.book = library.openNotebook(created.id);
    this.canvasBook = canvasNotebookOf(this.book) as CanvasNotebook;
    this.pageId = this.book.pages()[0].id;
    this.ink = this.book.openPage(this.pageId);
    this.page = canvasPageOf(this.ink) as CanvasPage;
  }
}

function layer(id: string, order: string, visible: boolean, deletedAtMs: number | null): LayerInfo {
  return { id: id, name: id, order: order, visible: visible, locked: false, opacity: 1, hiddenOnPage: false,
    deletedAtMs: deletedAtMs };
}

function item(id: string, parent: string, order: string): OutlineItem {
  return { id: id, title: id, pageId: 'p', y: 0, parent: parent, order: order, pageDeleted: false };
}

/** A PageChange from a core before M4: no object lists. */
class OldChange {
  added: StrokeView[] = [];
  removed: string[] = ['s-1'];
}

export default function canvasTest() {
  describe('CanvasApi', () => {
    it('findsTheM4MethodsOnTheStub', 0, () => {
      const f = new Fixture(false);
      expect(f.page !== undefined).assertTrue();
      expect(f.canvasBook !== undefined).assertTrue();
      expect(canvasPageOf(undefined) === undefined).assertTrue();
    });

    it('fillsMissingObjectListsOfAnOldCore', 0, () => {
      const c = changeM4(new OldChange() as Object as PageChange);
      expect(c.addedObjects.length).assertEqual(0);
      expect(c.removed[0]).assertEqual('s-1');
    });

    it('marksAnActiveEraserFilter', 0, () => {
      expect(filterActive(noFilter())).assertFalse();
      const f = noFilter();
      f.highlights = true;
      expect(filterActive(f)).assertTrue();
    });
  });

  describe('OrderKey', () => {
    it('makesKeysBetweenOthersLikeTheCore', 0, () => {
      expect(keyBetween('', '')).assertEqual('a0');
      expect(keyBetween('a0', '')).assertEqual('a1');
      expect(keyBetween('a0', 'a1')).assertEqual('a0V');
      expect(keyBetween('', 'a0')).assertEqual('Zz');
      const k = keyBetween('a0V', 'a1');
      expect(k > 'a0V' && k < 'a1').assertTrue();
      expect(isValidKey('a0')).assertTrue();
      expect(isValidKey('a00')).assertFalse();
    });
  });

  describe('CanvasObjects', () => {
    it('readsATextBoxStyleWithLimits', 0, () => {
      const s = textStyleOf(parseJson('{"style":{"size":200,"align":"center","color":"#FF0000FF"}}'));
      expect(s.size).assertEqual(96);
      expect(s.align).assertEqual('center');
      expect(s.font).assertEqual('system');
    });

    it('laysOutATableRightToLeft', 0, () => {
      const t = tableOf(parseJson('{"cols":[{"id":"c1","w":100},{"id":"c2","w":50}],' +
        '"rows":[{"id":"r1","h":20,"header":true},{"id":"r2","h":30}],"cells":{"r2:c2":{"md":"x"}},' +
        '"style":{"dir":"rtl"}}'));
      expect(t.width()).assertEqual(150);
      expect(t.colX(0)).assertEqual(50);
      expect(t.colX(1)).assertEqual(0);
      expect(t.text(1, 1)).assertEqual('x');
      const cell = t.cellAt(10, 25) as number[];
      expect(cell[0]).assertEqual(1);
      expect(cell[1]).assertEqual(1);
    });

    it('readsTheCheckboxShapeM6Expects', 0, () => {
      const c = checkboxOf(parseJson('{"type":"checkbox","checked":true,"label":["s-1"],"task":{"due":"2027-03-15"}}'));
      expect(c.checked).assertTrue();
      expect(c.label[0]).assertEqual('s-1');
      expect(c.due).assertEqual('2027-03-15');
    });

    it('ordersHighlightsInkObjectsAndTapeByLayer', 0, () => {
      const f = new Fixture(false);
      const ink = f.page.commit(penStyle('ballpoint', '#000000FF', 2), line(10, 10, 100, 10, 8),
        { scribble: false }).change.added[0];
      const hl = f.page.commit(penStyle('highlighter', '#FFE14DFF', 16), line(10, 30, 100, 30, 8),
        { scribble: false }).change.added[0];
      const tape = f.page.commit(penStyle('tape', '#F2D46BFF', 22), line(10, 50, 100, 50, 8),
        { scribble: false }).change.added[0];
      const box = f.page.addObject('{"type":"text","x":10,"y":70,"w":100,"h":-1,"md":"hi"}');
      const order = drawOrder([tape, ink, hl], [box], f.canvasBook.layers(f.pageId));
      expect(order[0].stroke?.id).assertEqual(hl.id);
      expect(order[1].stroke?.id).assertEqual(ink.id);
      expect(order[2].object?.id).assertEqual(box.id);
      expect(order[3].stroke?.id).assertEqual(tape.id);
    });

    it('leavesOutHiddenLayers', 0, () => {
      const s: StrokeViewM4[] = [];
      const o: CanvasObject[] = [{ id: 'o1', kind: 'text', layer: 'l2', z: 'a0', x: 0, y: 0, w: 1, h: 1, rot: 0,
        locked: false, json: '{}', path: [] }];
      expect(drawOrder(s, o, [layer('l1', 'a0', true, null), layer('l2', 'a1', false, null)]).length).assertEqual(0);
      expect(drawOrder(s, o, []).length).assertEqual(1);
    });

    it('writesMergePatches', 0, () => {
      expect(patchOf('locked', true)).assertEqual('{"locked":true}');
      expect(patchOf('link', null)).assertEqual('{"link":null}');
    });
  });

  describe('SelectionMath', () => {
    it('snapsRotationEvery15Degrees', 0, () => {
      const r = rotationAngle(0, 0, 10, 0, Math.cos(0.27), Math.sin(0.27), false);
      expect(r[0]).assertEqual(15);
      expect(r[1]).assertEqual(1);
      const free = rotationAngle(0, 0, 10, 0, Math.cos(0.27), Math.sin(0.27), true);
      expect(free[0]).assertClose(15.47, 0.01);
    });

    it('rotatesAboutTheCenter', 0, () => {
      const m = rotationAbout(90, 10, 10);
      const p = applyAffine(m, 20, 10);
      expect(p[0]).assertClose(10, 1e-9);
      expect(p[1]).assertClose(20, 1e-9);
      const back = compose(rotationAbout(-90, 10, 10), m);
      const q = applyAffine(back, 20, 10);
      expect(q[0]).assertClose(20, 1e-9);
    });

    it('keepsProportionsOnCornerHandles', 0, () => {
      const box: Rect = { x: 0, y: 0, width: 100, height: 50 };
      const m = scaleForHandle(box, 'se', 100, 50, 200, 60);
      expect(m.a).assertClose(2, 1e-9);
      expect(m.d).assertClose(2, 1e-9);
      const side = scaleForHandle(box, 'e', 100, 25, 150, 80);
      expect(side.a).assertClose(1.5, 1e-9);
      expect(side.d).assertClose(1, 1e-9);
      const r = transformRect(m, box);
      expect(r.width).assertClose(200, 1e-9);
    });

    it('hitsHandlesBeforeTheBox', 0, () => {
      const box: Rect = { x: 0, y: 0, width: 100, height: 50 };
      expect(hitHandle(box, 20, 50, -20, 6)).assertEqual('rotate');
      expect(hitHandle(box, 20, 99, 49, 6)).assertEqual('se');
      expect(hitHandle(box, 20, 40, 20, 6)).assertEqual('move');
      expect(hitHandle(box, 20, 300, 20, 6)).assertEqual('none');
      expect(rectPolygon(10, 10, 0, 0).length).assertEqual(8);
    });
  });

  describe('LayersAndOutline', () => {
    it('keepsDeletedLayersFor30Days', 0, () => {
      const now = 100 * 86400000;
      const layers = [layer('a', 'a0', true, null), layer('b', 'a1', true, now - 29 * 86400000),
        layer('c', 'a2', true, now - 31 * 86400000)];
      expect(deletedLayers(layers, now).length).assertEqual(1);
      expect(daysLeft(layers[1], now)).assertEqual(1);
      expect(canDelete(layers)).assertFalse();
    });

    it('listsLayersTopFirst', 0, () => {
      const layers = [layer('bottom', 'a0', true, null), layer('top', 'a1', false, null)];
      expect(liveLayers(layers)[0].id).assertEqual('top');
      expect(eyeState(layers[1])).assertEqual('closed');
      expect(canMergeDown(layers, 'top')).assertTrue();
      expect(canMergeDown(layers, 'bottom')).assertFalse();
    });

    it('flattensAndIndentsTheOutline', 0, () => {
      const items = [item('a', '', 'a0'), item('b', '', 'a1'), item('c', 'b', 'a0')];
      const rows = outlineRows(items, 0, new Set<string>());
      expect(rows.length).assertEqual(3);
      expect(rows[2].level).assertEqual(1);
      const collapsed = outlineRows(items, 1, new Set<string>());
      expect(collapsed.length).assertEqual(2);
      const moved = indent(items, 'b') as OutlineItem;
      expect(moved.parent).assertEqual('a');
      const up = outdent(items, 'c') as OutlineItem;
      expect(up.parent).assertEqual('');
      expect(up.order > 'a1').assertTrue();
      const first = shift(items, 'b', -1) as OutlineItem;
      expect(first.order < 'a0').assertTrue();
    });
  });

  describe('Shapes', () => {
    it('hasTwentyFourShapesWithOutlines', 0, () => {
      expect(SHAPE_KINDS.length).assertEqual(24);
      for (const k of SHAPE_KINDS) {
        expect(shapeOutline(k, { x: 0, y: 0, width: 40, height: 30 }).length >= 4).assertTrue();
      }
      expect(shapeLabelKey('roundedRectangle')).assertEqual('shape_rounded_rectangle');
      const r = dragRect(10, 10, 0, 40, true);
      expect(r.width).assertEqual(30);
      expect(r.x).assertEqual(-20);
    });

    it('recognizesLinesAndCirclesInTheStub', 0, () => {
      const style = penStyle('ballpoint', '#000000FF', 2);
      const l = stubRecognize(style, line(0, 0, 100, 3, 20), false);
      expect(l?.kind).assertEqual('line');
      expect(l?.outline[3]).assertClose(0, 1e-6);
      const c = stubRecognize(style, circle(100, 100, 40, 40), false);
      expect(c?.kind).assertEqual('circle');
      expect(stubRecognize(style, circle(100, 100, 4, 20), false) === undefined).assertTrue();
      const adjusted = stubAdjust(l!, 50, 80);
      expect(adjusted.outline[2]).assertEqual(50);
    });

    it('drawsAShapeWithFill', 0, () => {
      const f = new Fixture(false);
      const style = penStyle('ballpoint', '#000000FF', 2);
      style.fill = '#FF000080';
      const fit = stubRecognize(style, circle(100, 100, 40, 40), false)!;
      const change = f.page.addShape(style, fit);
      expect(change.added.length).assertEqual(1);
      expect(change.added[0].fillOutline.length > 10).assertTrue();
      expect(change.added[0].shape !== null && change.added[0].shape !== undefined).assertTrue();
    });
  });

  describe('StubCanvas', () => {
    it('fakesOneLayerATextBoxAndAShape', 0, () => {
      const f = new Fixture(true);
      expect(f.canvasBook.layers(f.pageId).length).assertEqual(1);
      expect(f.page.objects().length).assertEqual(1);
      expect(f.page.objects()[0].kind).assertEqual('text');
      const shapes = (f.book.openPage(f.pageId).strokes() as StrokeViewM4[]).filter((s: StrokeViewM4) =>
        s.shape !== null && s.shape !== undefined);
      expect(shapes.length).assertEqual(1);
    });

    it('selectsRotatesAndUndoesInOneStep', 0, () => {
      const f = new Fixture(false);
      f.page.commit(penStyle('ballpoint', '#000000FF', 2), line(10, 10, 60, 10, 6), { scribble: false });
      const box = f.page.addObject('{"type":"image","x":100,"y":100,"w":40,"h":20,"src":"assets/a.jpg"}');
      const sel = f.page.selectRect({ x: 0, y: 0, width: 200, height: 200 }, true, allKinds());
      expect(sel.strokes.length).assertEqual(1);
      expect(sel.objects[0]).assertEqual(box.id);
      const change = f.page.transformItems(sel, rotationAbout(90, 120, 110));
      expect(change.addedObjects[0].rot).assertEqual(90);
      const inkOnly = allKinds();
      inkOnly.images = false;
      expect(f.page.selectRect({ x: 0, y: 0, width: 200, height: 200 }, true, inkOnly).objects.length).assertEqual(0);
      const undo = changeM4(f.ink.undo());
      expect(undo.addedObjects[0].rot).assertEqual(0);
    });

    it('skipsLockedObjects', 0, () => {
      const f = new Fixture(false);
      const o = f.page.addObject('{"type":"image","x":10,"y":10,"w":40,"h":20}');
      const sel = emptySelection();
      sel.objects.push(o.id);
      f.page.setLocked(sel, true);
      const again = f.page.selectRect({ x: 0, y: 0, width: 100, height: 100 }, true, allKinds());
      expect(again.objects.length).assertEqual(0);
      expect(again.lockedSkipped).assertEqual(1);
      expect(f.page.updateObject(o.id, '{"x":50}').addedObjects.length).assertEqual(0);
    });

    it('erasesOnlyHighlightsWithTheFilter', 0, () => {
      const f = new Fixture(false);
      f.page.commit(penStyle('ballpoint', '#000000FF', 2), line(10, 10, 100, 10, 8), { scribble: false });
      f.page.commit(penStyle('highlighter', '#FFE14DFF', 16), line(10, 12, 100, 12, 8), { scribble: false });
      const filter = noFilter();
      filter.highlights = true;
      expect(f.page.countMatching(filter)).assertEqual(1);
      const change = f.page.eraseStrokesFiltered(line(50, 0, 50, 30, 4), 6, filter);
      expect(change.removed.length).assertEqual(1);
      expect(f.book.openPage(f.pageId).strokes().length).assertEqual(1);
    });

    it('mirrorsStrokesIntoAGroup', 0, () => {
      const f = new Fixture(false);
      const result = f.page.commit(penStyle('ballpoint', '#000000FF', 2), line(100, 100, 150, 120, 6),
        { scribble: false, mirror: { kind: 'vertical', x: 200, y: 0, angleDeg: 0 } });
      expect(result.change.added.length).assertEqual(2);
      const twin = result.change.added[1];
      expect(twin.mirrorOf).assertEqual(result.change.added[0].id);
      expect(twin.bbox.x).assertClose(250, 1e-6);
      expect(f.page.mirrorGroup(result.change.added[0].id).strokes.length).assertEqual(2);
    });

    it('editsTextPerCharacterAndTables', 0, () => {
      const f = new Fixture(false);
      const box = f.page.addObject('{"type":"text","x":10,"y":10,"w":100,"h":-1,"md":"Hello"}');
      f.page.editObjectText(box.id, null, 5, 0, ' world');
      expect(f.page.objectText(box.id, null)).assertEqual('Hello world');
      const t = f.page.addObject('{"type":"table","x":0,"y":0,"cols":[{"id":"c1","w":80},{"id":"c2","w":80}],' +
        '"rows":[{"id":"r1","h":28,"header":true},{"id":"r2","h":28}],"cells":{}}');
      f.page.editObjectText(t.id, 'r1:c1', 0, 0, 'Phase');
      f.page.tableEdit(t.id, 'insertRow', 2, 0);
      expect(f.page.tableMarkdown(t.id).split('\n').length).assertEqual(4);
      expect(f.page.tableMarkdown(t.id).startsWith('| Phase |')).assertTrue();
      expect(f.page.tableTsv(t.id).split('\n')[0]).assertEqual('Phase\t');
    });

    it('connectsObjectsAndCopiesAsMermaid', 0, () => {
      const f = new Fixture(false);
      const a = f.page.addObject('{"type":"text","x":0,"y":0,"w":80,"h":40,"md":"Start"}');
      const b = f.page.addObject('{"type":"text","x":200,"y":0,"w":80,"h":40,"md":"End"}');
      const c = f.page.connect({ objectId: a.id, anchor: 'right', x: 80, y: 20 },
        { objectId: b.id, anchor: 'left', x: 200, y: 20 }, 'straight', 'end');
      expect(c.path[0]).assertEqual(80);
      expect(c.path[2]).assertEqual(200);
      const sel = emptySelection();
      sel.objects.push(c.id);
      const mermaid = f.page.mermaid(sel);
      expect(mermaid).assertContain('flowchart');
      expect(mermaid).assertContain('-->');
      expect(mermaid).assertContain('"Start"');
    });

    it('copiesAndPastesAFragment', 0, () => {
      const f = new Fixture(false);
      f.page.commit(penStyle('ballpoint', '#000000FF', 2), line(10, 10, 60, 10, 6), { scribble: false });
      const sel = f.page.selectRect({ x: 0, y: 0, width: 100, height: 100 }, true, allKinds());
      const frag = f.page.copy(sel);
      expect(frag).assertContain('org.inkstead.inkj');
      const pasted = f.page.paste(frag, 200, 300);
      expect(pasted.added[0].bbox.x).assertClose(200, 1e-6);
      expect(fragmentSvg(frag)).assertContain('<path');
    });

    it('managesLayersAndInsertsSpace', 0, () => {
      const f = new Fixture(false);
      const top = f.canvasBook.addLayer('Answers', null);
      expect(liveLayers(f.canvasBook.layers(f.pageId))[0].id).assertEqual(top.id);
      f.canvasBook.setLayerHiddenOn(top.id, f.pageId, true);
      expect(eyeState(f.canvasBook.layers(f.pageId).find((l: LayerInfo) => l.id === top.id)!)).assertEqual('half');
      f.canvasBook.deleteLayer(top.id);
      expect(liveLayers(f.canvasBook.layers(f.pageId)).length).assertEqual(1);
      f.canvasBook.restoreLayer(top.id);
      expect(liveLayers(f.canvasBook.layers(f.pageId)).length).assertEqual(2);
      f.page.commit(penStyle('ballpoint', '#000000FF', 2), line(10, 800, 60, 800, 6), { scribble: false });
      const changed = f.canvasBook.insertSpace(f.pageId, 700, 100, true);
      expect(changed.length).assertEqual(2);
      expect(f.book.pages().length).assertEqual(2);
    });

    it('locksPagesAndKeepsReadMode', 0, () => {
      const f = new Fixture(false);
      f.canvasBook.setPageLocked(f.pageId, true);
      expect((f.book.pages()[0] as PageSummaryM4).locked).assertTrue();
      f.canvasBook.setOpenInRead(true);
      expect(f.canvasBook.openInRead()).assertTrue();
      const board = f.canvasBook.addWhiteboardPage(1);
      expect(board.kind).assertEqual('whiteboard');
    });

    it('measuresALineInCentimeters', 0, () => {
      const f = new Fixture(false);
      const s = f.page.commit(penStyle('ballpoint', '#000000FF', 2), line(0, 0, 72 / 2.54 * 10, 0, 10),
        { scribble: false }).change.added[0];
      const m = f.page.measure([s.id], 1);
      expect(m?.label).assertEqual('10.0 cm');
    });
  });

  describe('IconsAndInserts', () => {
    it('iconPathsAreWellFormed', 0, () => {
      const paths: string[] = [CanvasIcons.shapes, CanvasIcons.ruler, CanvasIcons.tools, CanvasIcons.tape,
        CanvasIcons.laser, CanvasIcons.connector, CanvasIcons.measure, CanvasIcons.space, CanvasIcons.mirror,
        CanvasIcons.layers, CanvasIcons.lock, CanvasIcons.eye, CanvasIcons.eyeOff, CanvasIcons.outline,
        CanvasIcons.table, CanvasIcons.checkbox, CanvasIcons.sticker, CanvasIcons.frame, CanvasIcons.read,
        CanvasIcons.zoom, CanvasIcons.calligraphy, CanvasIcons.softpaint, CanvasIcons.brush];
      for (const k of SHAPE_KINDS) {
        paths.push(shapeIconPath(k));
      }
      for (const p of paths) {
        expect(p.length).assertLarger(0);
        const bad = p.split(' ').filter((t: string) => !/^[MLCZ]$/.test(t) && Number.isNaN(Number(t)));
        expect(bad.length).assertEqual(0);
        expect(p.indexOf('  ')).assertEqual(-1);
        expect(p.charAt(0)).assertEqual('M');
      }
    });

    it('typedLinks', 0, () => {
      expect(typedLinkTarget('example.org/a')).assertEqual('https://example.org/a');
      expect(typedLinkTarget('https://x.nl')).assertEqual('https://x.nl');
      expect(typedLinkTarget('School/Biology.ink#p-3')).assertEqual('[[School/Biology.ink#p-3]]');
      expect(typedLinkTarget('Cells.md')).assertEqual('[[Cells.md]]');
      expect(typedLinkTarget('Biology')).assertEqual('[[Biology]]');
      expect(typedLinkTarget('[[Biology]]')).assertEqual('[[Biology]]');
    });

    it('insertsAreValidJson', 0, () => {
      const t = parseJson(newTable(3, 4, 10, 20, true));
      const model = tableOf(t);
      expect(model.cols.length).assertEqual(4);
      expect(model.rows.length).assertEqual(3);
      expect(model.rows[0].header).assertTrue();
      expect(model.rtl).assertTrue();
      expect(normalizeUrl('inkstead.org')).assertEqual('https://inkstead.org');
      expect(normalizeUrl('not a url')).assertEqual('');
      expect(normalizeUrl('mailto:a@b.c')).assertEqual('mailto:a@b.c');
      expect(imageExt('IMG_1.HEIC', false)).assertEqual('jpg');
      expect(imageExt('shot.png', true)).assertEqual('png');
      const size = imageSize(4000, 3000, 595);
      expect(size[0]).assertClose(595 * 0.6, 0.01);
      expect(size[1]).assertClose(595 * 0.6 * 0.75, 0.01);
      const at = placeAt({ x: 500, y: 0, width: 400, height: 300 }, 595, 842, 200, 100, false);
      expect(at[0]).assertEqual(395);
    });
  });

  describe('ToolsMath', () => {
    it('snapsRulerAngles', 0, () => {
      expect(snapAngleLocal(44.2)).assertEqual(45);
      expect(snapAngleLocal(37.5)).assertEqual(37.5);
      expect(snapAngleLocal(-0.5)).assertEqual(0);
    });

    it('writesEasternArabicDigits', 0, () => {
      expect(easternDigits('12.5 cm')).assertEqual('١٢٫٥ cm');
    });

    it('fadesTheLaserTrail', 0, () => {
      const t = new LaserTrail();
      t.add(0, 0, 0);
      t.add(1, 1, 1000);
      expect(t.prune(1600)).assertTrue();
      expect(t.points.length).assertEqual(1);
      expect(t.prune(3000)).assertFalse();
    });

    it('opensTapeInMemoryOnly', 0, () => {
      const tape = new TapeState();
      tape.toggle('s1');
      expect(tape.isOpen('s1')).assertTrue();
      tape.setAll(true);
      expect(tape.isOpen('s2')).assertTrue();
      tape.reset();
      expect(tape.isOpen('s1')).assertFalse();
      expect(tapeBandColor('#000000FF')).assertEqual('#4D4D4D');
    });

    it('advancesTheZoomFrameInWritingDirection', 0, () => {
      const f = new ZoomFrame(100, 100, 100, 40);
      expect(advanceFrame(f, 595, false).x).assertEqual(170);
      expect(advanceFrame(f, 595, true).x).assertEqual(30);
      expect(advanceFrame(new ZoomFrame(480, 0, 100, 40), 595, false).x).assertEqual(495);
    });

    it('mirrorsPointsExactly', 0, () => {
      const p = mirrorPoints({ kind: 'both', x: 100, y: 100, angleDeg: 0 }, 120, 130);
      expect(p[0]).assertClose(80, 1e-9);
      expect(p[3]).assertClose(70, 1e-9);
      expect(p[4]).assertClose(80, 1e-9);
      expect(p[5]).assertClose(70, 1e-9);
    });
  });
}

export function strokesOf(views: StrokeView[]): StrokeViewM4[] {
  return views as StrokeViewM4[];
}

export function boundsOfSelection(strokes: StrokeViewM4[], objects: CanvasObject[]): number {
  const b = selectionBounds({ strokes: strokes.map((s: StrokeViewM4) => s.id), objects: [], lockedSkipped: 0 },
    strokes, objects);
  return b === undefined ? 0 : b.width;
}
