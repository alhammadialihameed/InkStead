// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { InkNotebook, InkPage, InkPoint, StrokeStyle, StrokeView } from 'libinkstead_ohos.so';
import { StubLibrary, stubOutline } from '../main/ets/core/StubCore';
import {
  applyAffine,
  canvasColor,
  coreColor,
  pointInPolygon,
  predictTail,
  scaleAbout,
  tiltToAngles
} from '../main/ets/editor/InkGeometry';
import { DEFAULT_PEN_WIDTHS, mmToPt, penIndex, widthOptionsMm, widthStep } from '../main/ets/editor/PenState';
import { templateLabel } from '../main/ets/editor/TemplateRenderer';

const PEN: StrokeStyle = { tool: 'ballpoint', color: '#1A1A1AFF', width: 2 };

function line(x0: number, y0: number, x1: number, y1: number, n: number): InkPoint[] {
  const pts: InkPoint[] = [];
  for (let i = 0; i < n; i++) {
    const t = n === 1 ? 0 : i / (n - 1);
    pts.push({
      x: x0 + (x1 - x0) * t,
      y: y0 + (y1 - y0) * t,
      pressure: 0.5,
      altitude: Math.PI / 2,
      azimuth: 0,
      tMs: i * 4
    });
  }
  return pts;
}

function openStubPage(): InkPage {
  const library = new StubLibrary();
  const created = library.createNotebook('Test');
  const book: InkNotebook = library.openNotebook(created.id);
  return book.openPage(book.pages()[0].id);
}

export default function inkEditorTest() {
  describe('InkGeometry', () => {
    it('testsPointsAgainstAPolygon', 0, () => {
      const square = [0, 0, 10, 0, 10, 10, 0, 10];
      expect(pointInPolygon(5, 5, square)).assertTrue();
      expect(pointInPolygon(15, 5, square)).assertFalse();
    });

    it('convertsCoreColorsForTheCanvas', 0, () => {
      expect(canvasColor('#FF000080', 1)).assertEqual('rgba(255,0,0,0.502)');
      expect(canvasColor('#00FF00FF', 0.5)).assertEqual('rgba(0,255,0,0.500)');
      expect(coreColor('#1a1a1a')).assertEqual('#1A1A1AFF');
    });

    it('turnsTiltIntoAltitudeAndAzimuth', 0, () => {
      const upright = tiltToAngles(0, 0);
      expect(upright[0]).assertClose(Math.PI / 2, 1e-6);
      const leaning = tiltToAngles(45, 0);
      expect(leaning[0]).assertClose(Math.PI / 4, 1e-6);
      expect(leaning[1]).assertClose(0, 1e-6);
    });

    it('capsThePredictedTail', 0, () => {
      const fast = line(0, 0, 200, 0, 3);
      const tail = predictTail(fast);
      expect(tail !== undefined).assertTrue();
      if (tail !== undefined) {
        expect(tail.x - 200).assertClose(8.5, 1e-6);
      }
    });

    it('scalesAroundAnAnchor', 0, () => {
      const p = applyAffine(scaleAbout(2, 10, 10), 20, 10);
      expect(p[0]).assertClose(30, 1e-6);
      expect(p[1]).assertClose(10, 1e-6);
    });
  });

  describe('PenState', () => {
    it('findsThePensThreeWidthSteps', 0, () => {
      // docs/spec/tools/width-steps.md: thin, default, thick per pen, in mm.
      expect(widthOptionsMm('ballpoint').join(' ')).assertEqual('0.3 0.5 1');
      expect(widthOptionsMm('fountain').join(' ')).assertEqual('0.5 0.7 1.4');
      expect(widthOptionsMm('highlighter').join(' ')).assertEqual('3 5 8');
      expect(widthOptionsMm('watercolor').join(' ')).assertEqual('8 14 20');
      expect(widthOptionsMm('tape').join(' ')).assertEqual('5 8 12');
      expect(widthStep('ballpoint', mmToPt(0.5))).assertEqual(1);
      expect(widthStep('highlighter', mmToPt(8))).assertEqual(2);
      // A width from the slider is none of the three.
      expect(widthStep('pencil', mmToPt(2.5))).assertEqual(-1);
      // Each pen starts on its middle step.
      expect(widthStep('fountain', DEFAULT_PEN_WIDTHS[penIndex('fountain')])).assertEqual(1);
    });

    it('namesTemplates', 0, () => {
      expect(templateLabel('dotted')).assertEqual('Dotted');
      expect(templateLabel('music-staves')).assertEqual('Music staves');
    });
  });

  describe('StubCore', () => {
    it('drawsAClosedOutline', 0, () => {
      const outline = stubOutline(PEN, line(0, 0, 100, 0, 10));
      expect(outline.length).assertEqual(40);
      expect(stubOutline(PEN, line(5, 5, 5, 5, 1)).length).assertEqual(24);
    });

    it('undoesAndRedoesStrokes', 0, () => {
      const page = openStubPage();
      const view = page.addStroke(PEN, line(0, 0, 100, 0, 10));
      expect(page.strokes().length).assertEqual(1);
      expect(page.canUndo()).assertTrue();
      const undone = page.undo();
      expect(undone.removed[0]).assertEqual(view.id);
      expect(page.strokes().length).assertEqual(0);
      const redone = page.redo();
      expect(redone.added.length).assertEqual(1);
      expect(page.canRedo()).assertFalse();
    });

    it('erasesWholeStrokes', 0, () => {
      const page = openStubPage();
      page.addStroke(PEN, line(0, 0, 100, 0, 11));
      page.addStroke(PEN, line(0, 50, 100, 50, 11));
      const change = page.eraseStrokesAt(line(50, -5, 50, 5, 2), 4);
      expect(change.removed.length).assertEqual(1);
      expect(page.strokes().length).assertEqual(1);
    });

    it('splitsStrokesWithThePreciseEraser', 0, () => {
      const page = openStubPage();
      page.addStroke(PEN, line(0, 0, 100, 0, 21));
      const change = page.erasePartial(line(50, -5, 50, 5, 2), 4);
      expect(change.removed.length).assertEqual(1);
      expect(change.added.length).assertEqual(2);
      page.undo();
      expect(page.strokes().length).assertEqual(1);
    });

    it('selectsMovesAndDeletesWithTheLasso', 0, () => {
      const page = openStubPage();
      page.addStroke(PEN, line(10, 10, 40, 10, 5));
      page.addStroke(PEN, line(200, 200, 240, 200, 5));
      const ids = page.selectLasso([0, 0, 50, 0, 50, 50, 0, 50]);
      expect(ids.length).assertEqual(1);
      const moved = page.transform(ids, { a: 1, b: 0, c: 0, d: 1, tx: 100, ty: 0 });
      expect(moved.added[0].bbox.x).assertClose(110, 1e-6);
      const deleted = page.delete(moved.added.map((s: StrokeView) => s.id));
      expect(deleted.removed.length).assertEqual(1);
      expect(page.strokes().length).assertEqual(1);
    });

    it('managesPages', 0, () => {
      const library = new StubLibrary();
      const book = library.openNotebook(library.createNotebook('Pages').id);
      const first = book.pages()[0];
      const second = book.addPage(1, 'grid');
      book.duplicatePage(first.id);
      expect(book.pages().length).assertEqual(3);
      book.movePage(2, 0);
      expect(book.pages()[0].id).assertEqual(second.id);
      book.setBookmark(second.id, true);
      expect(book.pages()[0].bookmarked).assertTrue();
      book.deletePage(second.id);
      expect(book.pages().length).assertEqual(2);
    });
  });
}
