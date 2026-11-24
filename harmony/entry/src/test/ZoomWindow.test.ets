// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { ZoomFrame, zoomFrameHit, ZoomTransform, ZoomWindow } from '../main/ets/canvas/ZoomWindow';

const MM: number = 72 / 25.4;

// The zoom window of PEN-26, as Android's ZoomWindow: the same frame, steps and lines.
export default function zoomWindowTest() {
  describe('ZoomWindow', () => {
    it('startsAtTheTopMarginOfTheWritingSide', 0, () => {
      // An A4 page (595 x 842 pt), an area of 600 x 220 px at a view scale of 1 and 3x.
      const z = ZoomWindow.start(595, 842, 600, 220, 1, 3, false);
      expect(Math.round(z.frame.width)).assertEqual(200);
      expect(Math.round(z.frame.height)).assertEqual(73);
      expect(Math.round(z.frame.x)).assertEqual(Math.round(15 * MM));
      expect(Math.round(z.frame.y)).assertEqual(Math.round(15 * MM));
      const rtl = ZoomWindow.start(595, 842, 600, 220, 1, 3, true);
      expect(Math.round(rtl.frame.right)).assertEqual(Math.round(595 - 15 * MM));
    });

    it('mapsTheAreaOntoTheFrame', 0, () => {
      const z = new ZoomWindow(new ZoomFrame(100, 200, 200, 50), 595, 842);
      const t: ZoomTransform = z.transform(600, 150);
      expect(t.scale).assertEqual(3);
      // The area's top left is the frame's top left; its far corner the frame's far corner.
      expect(t.toPageX(0)).assertEqual(100);
      expect(t.toPageY(0)).assertEqual(200);
      expect(t.toPageX(600)).assertEqual(300);
      expect(t.toPageY(150)).assertEqual(250);
    });

    it('advancesByHalfAFrameAndWrapsToTheNextLine', 0, () => {
      const z = new ZoomWindow(new ZoomFrame(50, 50, 200, 50), 595, 842, false, 40);
      expect(z.nearEnd(210)).assertTrue();
      expect(z.nearEnd(150)).assertFalse();
      const next = z.advance();
      expect(next.frame.x).assertEqual(150);
      expect(next.frame.y).assertEqual(50);
      // Past the right margin it goes to the start of the next line.
      const wrapped = next.advance().advance().advance();
      expect(wrapped.frame.x).assertEqual(40);
      expect(wrapped.frame.y).assertEqual(100);
    });

    it('runsTheOtherWayInRightToLeftWriting', 0, () => {
      const z = new ZoomWindow(new ZoomFrame(345, 50, 200, 50), 595, 842, true, 40);
      expect(z.nearEnd(360)).assertTrue();
      expect(z.advance().frame.x).assertEqual(245);
      const line = z.newLine();
      expect(line.frame.x).assertEqual(355);
      expect(line.frame.y).assertEqual(100);
    });

    it('stopsOnTheLastLineAndKnowsWhenItCanGoBack', 0, () => {
      const z = new ZoomWindow(new ZoomFrame(40, 790, 200, 50), 595, 842, false, 40);
      const line = z.newLine();
      expect(line.frame.y).assertEqual(792);
      expect(line.onLastLine()).assertTrue();
      const first = new ZoomWindow(new ZoomFrame(40, 40, 200, 50), 595, 842, false, 40);
      expect(first.canGoBack()).assertFalse();
      expect(first.advance().canGoBack()).assertTrue();
      expect(first.advance().back().frame.x).assertEqual(40);
    });

    it('aFingerOnTheFrameMovesItAndOnItsCornerResizesIt', 0, () => {
      const frame: number[] = [100, 100, 200, 50];
      expect(zoomFrameHit(frame, 150, 120, 10)).assertEqual('move');
      expect(zoomFrameHit(frame, 305, 148, 10)).assertEqual('resize');
      expect(zoomFrameHit(frame, 50, 50, 10)).assertEqual('');
      expect(zoomFrameHit([], 150, 120, 10)).assertEqual('');
    });

    it('movesAndResizesWithinThePage', 0, () => {
      const z = new ZoomWindow(new ZoomFrame(40, 40, 200, 50), 595, 842);
      const moved = z.moveTo(500, -10);
      expect(moved.frame.x).assertEqual(395);
      expect(moved.frame.y).assertEqual(0);
      const small = z.resize(10, 4);
      expect(Math.round(small.frame.width)).assertEqual(Math.round(20 * MM));
      expect(Math.round(small.frame.height * 4)).assertEqual(Math.round(20 * MM));
    });
  });
}
