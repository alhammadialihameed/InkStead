// SPDX-License-Identifier: GPL-3.0-or-later

// The touch model on HarmonyOS (#203): the recorded touches of the core's tests
// (core/crates/inkstead-core/src/touch.rs) give the same meanings here.

import { describe, expect, it } from '@ohos/hypium';
import { TouchModel, TouchPhase, TouchPointer, TouchRules } from 'libinkstead_ohos.so';
import { palmSizeOf } from '../main/ets/common/DeviceSettings';
import { asksLongPressAgain, defaultTouchRules, LONG_PRESS_MS, LONG_PRESS_POLL_MS, newPageTouchModel, palmRadiusFor,
  PEN_GUARD_MS, secondFingerCancelsStroke, StubTouchModel } from '../main/ets/canvas/PageTouch';
import { pinchView } from '../main/ets/canvas/Pinch';

/** A recorded touch: who, pointer, phase, x, y, radius, time. */
class Rec {
  id: number;
  pointer: TouchPointer;
  phase: TouchPhase;
  x: number;
  y: number;
  radius: number | null;
  t: number;

  constructor(id: number, pointer: TouchPointer, phase: TouchPhase, x: number, y: number, radius: number | null,
    t: number) {
    this.id = id;
    this.pointer = pointer;
    this.phase = phase;
    this.x = x;
    this.y = y;
    this.radius = radius;
    this.t = t;
  }
}

function pen(id: number, phase: TouchPhase, x: number, y: number, t: number): Rec {
  return new Rec(id, 'pen', phase, x, y, null, t);
}

function finger(id: number, phase: TouchPhase, x: number, y: number, t: number, radius: number = 12): Rec {
  return new Rec(id, 'finger', phase, x, y, radius, t);
}

/** The page in these recordings has one object, a table, at 1000..1200. */
function play(model: TouchModel, recorded: Rec[]): string {
  return recorded.map((r: Rec) => {
    const onObject = r.x >= 1000 && r.x < 1200 && r.y >= 1000 && r.y < 1200;
    return model.touch(r.id, r.pointer, r.phase, r.x, r.y, r.radius, r.t, onObject);
  }).join(' ');
}

function rules(change: (r: TouchRules) => void): TouchRules {
  const r = defaultTouchRules();
  change(r);
  return r;
}

/**
 * #247: a finger creeping up from (x, y) by `pt` every 50 ms from `fromMs` to `toMs`, asking for a
 * long press after each move from 500 ms, as the page does. True when a long press was given;
 * `out` gets the meanings.
 */
function creep(m: TouchModel, x: number, y: number, pt: number, fromMs: number, toMs: number, out: string[]): boolean {
  let pressed = false;
  let t = fromMs;
  let dy = 0;
  while (t + 50 <= toMs) {
    t += 50;
    dy += pt;
    out.push(m.touch(1, 'finger', 'move', x, y - dy, 12, t, false));
    if (t >= LONG_PRESS_MS) {
      pressed = m.longPress(t + 5) || pressed;
    }
  }
  return pressed;
}

export default function pageTouchTest() {
  describe('PageTouch', () => {
    it('aPinchZoomsAroundTheFingersWithinTheLimits', 0, () => {
      // #181: the page point between the fingers stays between them, also at a limit.
      const check = (k: number, expected: number) => {
        const v = pinchView(1.6, 63, 42, 500, 800, 520, 790, k, 0.8, 6.4);
        expect(Math.abs(v.scale - expected) < 1e-6).assertTrue();
        const px = (500 - 63) / 1.6;
        const py = (800 - 42) / 1.6;
        expect(Math.abs(v.ox + px * v.scale - 520) < 0.01).assertTrue();
        expect(Math.abs(v.oy + py * v.scale - 790) < 0.01).assertTrue();
      };
      check(1.5, 2.4);
      check(10, 6.4);
      check(0.1, 0.8);
      // The core's limits on HarmonyOS: 50 % to 400 % of page width, 10 % to 800 % on a whiteboard.
      const m = new StubTouchModel();
      const page = m.zoomLimits(1.6, null);
      expect(Math.abs(page.min - 0.8) < 1e-6 && Math.abs(page.max - 6.4) < 1e-6).assertTrue();
    });

    it('aSlowStartOrASlightHoldScrollsAndIsNeitherALongPressNorHeld', 0, () => {
      // #247: a scroll that starts slowly, or after a slight hold, scrolls.
      let m = new StubTouchModel();
      let meanings: string[] = [];
      play(m, [finger(1, 'down', 1100, 1150, 0)]);
      expect(creep(m, 1100, 1150, 0.75, 0, 900, meanings)).assertFalse();
      expect(meanings.every((s: string) => s === 'scroll')).assertTrue();
      m = new StubTouchModel();
      meanings = [];
      play(m, [finger(1, 'down', 1100, 1150, 0), finger(1, 'move', 1100.5, 1150, 120)]);
      expect(creep(m, 1100, 1150, 0.75, 300, 1100, meanings)).assertFalse();
      expect(meanings.every((s: string) => s === 'scroll')).assertTrue();
      // A finger on its way when the pen lands stays a scroll: no Straight line chip.
      m = new StubTouchModel();
      play(m, [finger(1, 'down', 400, 600, 0)]);
      creep(m, 400, 600, 1.25, 0, 200, []);
      expect(play(m, [pen(2, 'down', 100, 100, 205), finger(1, 'move', 400, 594, 215)])).assertEqual('drawingStroke scroll');
      expect(m.heldFinger().length).assertEqual(0);
    });

    it('aFingerDragWithoutAPenIsAScroll', 0, () => {
      const m = new StubTouchModel();
      expect(play(m, [finger(1, 'down', 300, 500, 0), finger(1, 'move', 300, 480, 16),
        finger(1, 'move', 300, 420, 32), finger(1, 'up', 300, 400, 48)])).assertEqual('scroll scroll scroll scroll');
    });

    it('aStillFingerWhileThePenWritesIsAHeldFinger', 0, () => {
      const m = new StubTouchModel();
      expect(play(m, [pen(1, 'down', 100, 100, 0), pen(1, 'move', 120, 102, 8), finger(2, 'down', 400, 600, 20),
        pen(1, 'move', 200, 110, 40), finger(2, 'move', 403, 602, 50), pen(1, 'up', 260, 112, 80),
        finger(2, 'up', 403, 602, 120)]))
        .assertEqual('drawingStroke drawingStroke heldFinger drawingStroke heldFinger drawingStroke heldFinger');
    });

    it('aFingerJustAfterThePenLiftsIsAPalm', 0, () => {
      const m = new StubTouchModel();
      expect(play(m, [pen(1, 'down', 100, 100, 0), pen(1, 'up', 200, 100, 100), finger(2, 'down', 300, 300, 250),
        finger(2, 'move', 300, 200, 450), finger(2, 'up', 300, 150, 500),
        finger(3, 'down', 300, 300, 100 + PEN_GUARD_MS + 1)]))
        .assertEqual('drawingStroke drawingStroke palm palm palm scroll');
    });

    it('aLargeContactIsAPalmAndThePalmSizeSetsHowLarge', 0, () => {
      const m = new StubTouchModel();
      expect(play(m, [finger(1, 'down', 300, 500, 0, 45), finger(1, 'move', 300, 400, 16, 45),
        finger(2, 'down', 600, 500, 20, 35), finger(1, 'up', 300, 400, 32, 45), finger(2, 'up', 600, 500, 40, 35)]))
        .assertEqual('palm palm scroll palm scroll');
      m.setRules(rules((r: TouchRules) => {
        r.palmRadiusPt = palmRadiusFor('small');
      }));
      expect(play(m, [finger(3, 'down', 600, 500, 100, 35)])).assertEqual('palm');
      expect(palmRadiusFor('medium')).assertEqual(40);
      expect(palmRadiusFor('large')).assertEqual(52);
    });

    it('withFingerDrawingOneFingerDraws', 0, () => {
      const m = new StubTouchModel();
      m.setRules(rules((r: TouchRules) => {
        r.fingerDrawing = true;
      }));
      expect(play(m, [finger(1, 'down', 300, 500, 0), finger(1, 'move', 340, 500, 16), finger(2, 'down', 600, 500, 20),
        finger(2, 'up', 600, 500, 30), finger(1, 'up', 380, 500, 32)]))
        .assertEqual('drawingStroke drawingStroke scroll scroll drawingStroke');
      expect(m.heldFinger().length).assertEqual(0);
    });

    it('aHeldFingerThatMovesOrASecondFingerIsAPalm', 0, () => {
      const m = new StubTouchModel();
      expect(play(m, [pen(1, 'down', 100, 100, 0), finger(2, 'down', 400, 600, 10), finger(3, 'down', 500, 600, 12),
        finger(2, 'move', 406, 606, 20)])).assertEqual('drawingStroke heldFinger palm heldFinger');
      expect(m.heldFinger().join(',')).assertEqual('400,600');
      expect(play(m, [finger(2, 'move', 400, 640, 30), finger(2, 'move', 400, 600, 40)])).assertEqual('palm palm');
      expect(m.heldFinger().length).assertEqual(0);
    });

    it('aHundredStillFingersAllBecomeTheHeldFinger', 0, () => {
      // held-finger.md T6, as core ink::modifier `a_hundred_still_fingers_all_become_modifiers`: with the pen
      // writing, a finger that trembles a few points stays the held finger, one attempt after another, and
      // none of them scrolls.
      const m = new StubTouchModel();
      let started = 0;
      let scrolled = 0;
      for (let k = 0; k < 100; k++) {
        const t = k * 1000;
        const x = 200 + k;
        const y = 300;
        play(m, [pen(1000 + k, 'down', 100, 100, t)]);
        const meanings: string[] = [play(m, [finger(k, 'down', x, y, t + 10, 6 + k % 7)])];
        for (let step = 0; step < 30; step++) {
          const wobble = (step * 7 + k) % 9 - 4;
          meanings.push(play(m, [finger(k, 'move', x + wobble, y - wobble / 2, t + 20 + step * 8, 6 + k % 7)]));
        }
        if (meanings.every((s: string) => s === 'heldFinger')) {
          started++;
        }
        play(m, [pen(1000 + k, 'up', 300, 100, t + 300)]);
        if (play(m, [finger(k, 'up', x, y, t + 310, 6 + k % 7)]) === 'scroll') {
          scrolled++;
        }
      }
      expect(started >= 98).assertTrue();
      expect(scrolled).assertEqual(0);
    });

    it('aFingerOnItsOwnIsNeverAHeldFinger', 0, () => {
      const m = new StubTouchModel();
      expect(play(m, [finger(1, 'down', 400, 600, 0), finger(1, 'move', 401, 600, 500)])).assertEqual('scroll scroll');
      expect(m.heldFinger().length).assertEqual(0);
    });

    it('aStillFingerRestingWhenThePenLandsBecomesTheHeldFinger', 0, () => {
      const m = new StubTouchModel();
      expect(play(m, [finger(1, 'down', 400, 600, 0), finger(1, 'move', 404, 603, 300), pen(2, 'down', 100, 100, 600),
        finger(1, 'move', 405, 603, 610)])).assertEqual('scroll scroll drawingStroke heldFinger');
      // One that already scrolled stays a scroll.
      const n = new StubTouchModel();
      expect(play(n, [finger(1, 'down', 400, 600, 0), finger(1, 'move', 400, 560, 50), finger(1, 'move', 400, 600, 100),
        pen(2, 'down', 100, 100, 200), finger(1, 'move', 400, 600, 210)]))
        .assertEqual('scroll scroll scroll drawingStroke scroll');
    });

    it('scrollingWaitsWhileThePenWritesOrAPalmRests', 0, () => {
      const m = new StubTouchModel();
      expect(m.scrollBlocked(0)).assertFalse();
      play(m, [pen(1, 'down', 100, 100, 0)]);
      expect(m.scrollBlocked(10)).assertTrue();
      play(m, [pen(1, 'up', 100, 100, 100)]);
      expect(m.scrollBlocked(100 + PEN_GUARD_MS - 1)).assertTrue();
      expect(m.scrollBlocked(100 + PEN_GUARD_MS + 1)).assertFalse();
      play(m, [finger(2, 'down', 300, 300, 1000, 50)]);
      expect(m.scrollBlocked(1010)).assertTrue();
      play(m, [finger(2, 'up', 300, 300, 1100, 50), finger(3, 'down', 300, 300, 1200)]);
      expect(m.scrollBlocked(1210)).assertFalse();
    });

    it('aMouseDrawsAndLeavesFingersAlone', 0, () => {
      const m = new StubTouchModel();
      expect(play(m, [new Rec(1, 'mouse', 'down', 100, 100, null, 0), finger(2, 'down', 400, 600, 10),
        new Rec(1, 'mouse', 'up', 200, 100, null, 50), finger(3, 'down', 400, 600, 60)]))
        .assertEqual('drawingStroke scroll drawingStroke scroll');
    });

    it('twoFingersUndoAndThreeRedoButNotWhileThePenWrites', 0, () => {
      const m = new StubTouchModel();
      expect(m.tap(2, 1, 0, 0)).assertEqual('undo');
      expect(m.tap(3, 1, 10, 10)).assertEqual('redo');
      play(m, [pen(1, 'down', 100, 100, 100)]);
      expect(m.tap(2, 1, 150, 150)).assertEqual('nothing');
      play(m, [pen(1, 'up', 200, 100, 400)]);
      expect(m.tap(2, 1, 400 + PEN_GUARD_MS - 1, 400 + PEN_GUARD_MS - 1)).assertEqual('nothing');
      expect(m.tap(2, 1, 400 + PEN_GUARD_MS + 1, 400 + PEN_GUARD_MS + 1)).assertEqual('undo');
      m.setRules(rules((r: TouchRules) => {
        r.undoTap = false;
      }));
      expect(m.tap(2, 1, 5000, 5000)).assertEqual('nothing');
    });

    it('theDoubleTapTakesOneFingerOrTwoWithFingerDrawing', 0, () => {
      const m = new StubTouchModel();
      expect(m.tap(1, 2, 0, 0)).assertEqual('switchZoom');
      expect(m.tap(2, 2, 0, 0)).assertEqual('nothing');
      m.setRules(rules((r: TouchRules) => {
        r.fingerDrawing = true;
      }));
      expect(m.doubleTapFingers()).assertEqual(2);
      expect(m.tap(2, 2, 0, 0)).assertEqual('switchZoom');
      m.setWhiteboard(true);
      expect(m.tap(2, 2, 0, 0)).assertEqual('fitEverything');
    });

    it('aDoubleTapSwitchesBetweenPageWidthAndTheZoomBefore', 0, () => {
      const m = new StubTouchModel();
      expect(m.switchZoom(1, 1)).assertEqual(1);
      expect(m.switchZoom(2.5, 1)).assertEqual(1);
      expect(m.switchZoom(1, 1)).assertEqual(2.5);
      expect(m.switchZoom(1.005, 1)).assertEqual(2.5);
      // Another page size: its page width, not the old zoom.
      expect(m.switchZoom(0.8, 0.8)).assertEqual(0.8);
    });

    it('aTapWithAPalmOrDuringAStrokeIsIgnored', 0, () => {
      const m = new StubTouchModel();
      play(m, [pen(1, 'down', 100, 100, 0), finger(2, 'down', 400, 600, 100), finger(3, 'down', 450, 600, 105),
        pen(1, 'up', 200, 100, 150), finger(2, 'up', 400, 600, 500), finger(3, 'up', 450, 600, 505)]);
      expect(m.tap(2, 1, 100, 505)).assertEqual('nothing');
      play(m, [finger(4, 'down', 400, 600, 2000, 50), finger(5, 'down', 450, 600, 2010),
        finger(4, 'up', 400, 600, 2100, 50), finger(5, 'up', 450, 600, 2110)]);
      expect(m.tap(2, 1, 2000, 2110)).assertEqual('nothing');
      play(m, [finger(7, 'down', 400, 600, 5000), finger(8, 'down', 450, 600, 5010), finger(7, 'up', 400, 600, 5100),
        finger(8, 'up', 450, 600, 5110)]);
      expect(m.tap(2, 1, 5000, 5110)).assertEqual('undo');
    });

    // The page gives the model points on the glass (vp), as iPad (window points) and Android (dp) do.
    // A finger that slides 12 vp over a table (past the 10 pt tap limit) is a scroll at every zoom. Given
    // page points at 4x zoom it moved only 3, and the table took it as a tap (and at 0.5x a resting finger
    // "moved" twice as far).
    it('theMoveLimitIsASizeOnTheGlassAtEveryZoom', 0, () => {
      const slide = (scale: number): string => play(new StubTouchModel(), [finger(1, 'down', 1050, 1050, 0),
        finger(1, 'move', 1050 + 12 / scale, 1050, 40), finger(1, 'up', 1050 + 12 / scale, 1050, 90)]);
      // Glass points: the zoom never enters.
      expect(slide(1)).assertEqual('scroll scroll scroll');
      // Page points at 4x (what the page gave before): the same slide was a tap on the table.
      expect(slide(4)).assertEqual('scroll scroll objectTap');
    });

    it('fingerAndPenTapsOnObjects', 0, () => {
      const m = new StubTouchModel();
      expect(play(m, [finger(1, 'down', 1050, 1050, 0), finger(1, 'move', 1053, 1052, 40),
        finger(1, 'up', 1054, 1052, 90)])).assertEqual('scroll scroll objectTap');
      // A drag on an object still scrolls; a slow press is no tap.
      expect(play(m, [finger(2, 'down', 1050, 1050, 1000), finger(2, 'move', 1050, 1020, 1030),
        finger(2, 'up', 1050, 1049, 1060)])).assertEqual('scroll scroll scroll');
      expect(play(m, [finger(3, 'down', 1050, 1050, 2000), finger(3, 'up', 1050, 1050, 2600)]))
        .assertEqual('scroll scroll');
      // A pen tap is an object tap; a short dash is a stroke.
      expect(play(m, [pen(4, 'down', 1050, 1050, 3000), pen(4, 'up', 1051, 1051, 3060)]))
        .assertEqual('drawingStroke objectTap');
      expect(play(m, [pen(5, 'down', 1050, 1100, 4000), pen(5, 'move', 1058, 1100, 4020),
        pen(5, 'up', 1058, 1100, 4040)])).assertEqual('drawingStroke drawingStroke drawingStroke');
      // Two fingers on an object are a gesture.
      expect(play(m, [finger(6, 'down', 1050, 1050, 5000), finger(7, 'down', 1100, 1050, 5010),
        finger(6, 'up', 1050, 1050, 5080), finger(7, 'up', 1100, 1050, 5090)])).assertEqual('scroll scroll scroll scroll');
    });

    it('inReadModeThePenScrollsAndTapsObjects', 0, () => {
      const m = new StubTouchModel();
      m.setRules(rules((r: TouchRules) => {
        r.readMode = true;
        r.fingerDrawing = true;
      }));
      expect(play(m, [pen(1, 'down', 300, 500, 0), pen(1, 'move', 300, 400, 16), pen(1, 'up', 300, 300, 32),
        pen(2, 'down', 1050, 1050, 100), pen(2, 'up', 1050, 1050, 140), finger(3, 'down', 300, 500, 150)]))
        .assertEqual('scroll scroll scroll scroll objectTap scroll');
      expect(m.scrollBlocked(150)).assertFalse();
    });

    it('zoomStaysBetweenTheLimits', 0, () => {
      const m = new StubTouchModel();
      const notebook = m.zoomLimits(1.2, null);
      expect(notebook.min).assertEqual(0.6);
      expect(notebook.max).assertEqual(4.8);
      expect(m.zoomLimits(1.2, 0.5).min).assertEqual(0.5);
      m.setWhiteboard(true);
      expect(m.zoomLimits(1.2, null).min).assertEqual(0.1);
      expect(m.zoomLimits(1.2, null).max).assertEqual(8);
    });

    // A finger that settles a moment before the press time (3 pt at 450 ms) is not resting yet when the
    // page first asks (520 ms); asked again every 60 ms until 1 s, as Android does, it still is a long press.
    it('aFingerThatSettlesLateStillBecomesALongPressWhenAskedAgain', 0, () => {
      const run = (dy: number, polling: boolean): boolean => {
        const m = new StubTouchModel();
        play(m, [finger(1, 'down', 300, 300, 0), finger(1, 'move', 300, 300 + dy, 450)]);
        let t = LONG_PRESS_MS + 20;
        if (m.longPress(t)) {
          return true;
        }
        while (polling) {
          t += LONG_PRESS_POLL_MS;
          if (!asksLongPressAgain(t)) {
            return false;
          }
          if (m.longPress(t)) {
            return true;
          }
        }
        return false;
      };
      expect(run(3, false)).assertFalse();
      expect(run(3, true)).assertTrue();
      expect(run(40, true)).assertFalse();
      expect(asksLongPressAgain(LONG_PRESS_MS * 2)).assertFalse();
    });

    it('aStillFingerBecomesALongPress', 0, () => {
      const m = new StubTouchModel();
      play(m, [finger(1, 'down', 1050, 1050, 0), finger(1, 'move', 1053, 1051, 200)]);
      expect(m.longPress(LONG_PRESS_MS - 1)).assertFalse();
      expect(m.longPress(LONG_PRESS_MS + 10)).assertTrue();
      expect(m.scrollBlocked(LONG_PRESS_MS + 20)).assertTrue();
      expect(play(m, [finger(1, 'move', 1053, 900, 700), finger(1, 'up', 1053, 900, 720)]))
        .assertEqual('longPress longPress');
      // Not with two fingers, nor while the pen writes, nor in read mode.
      const two = new StubTouchModel();
      play(two, [finger(1, 'down', 300, 300, 0), finger(2, 'down', 400, 300, 10)]);
      expect(two.longPress(800)).assertFalse();
      const withPen = new StubTouchModel();
      play(withPen, [pen(1, 'down', 100, 100, 0), finger(2, 'down', 400, 300, 10)]);
      expect(withPen.longPress(800)).assertFalse();
    });

    it('aDrawingStrokeThatRestsBecomesAShapeAndAScrollNever', 0, () => {
      const m = new StubTouchModel();
      play(m, [pen(1, 'down', 100, 100, 0), pen(1, 'move', 200, 100, 100), pen(1, 'move', 201, 100, 200)]);
      expect(m.shapeHoldIn(300)).assertEqual(300);
      expect(m.shapeHoldIn(700)).assertEqual(0);
      m.setRules(rules((r: TouchRules) => {
        r.holdToShape = 'long';
      }));
      expect(m.shapeHoldIn(700)).assertEqual(400);
      m.setRules(rules((r: TouchRules) => {
        r.holdToShape = 'off';
      }));
      expect(m.shapeHoldIn(700)).assertEqual(-1);
      const scroll = new StubTouchModel();
      play(scroll, [finger(1, 'down', 300, 300, 0), finger(1, 'move', 300, 200, 100)]);
      expect(scroll.shapeHoldIn(2000)).assertEqual(-1);
    });

    it('thePalmSizeReadsTheValuesOfBefore', 0, () => {
      // The key pen.palmSensitivity once held high, normal or low.
      expect(palmSizeOf('high')).assertEqual('small');
      expect(palmSizeOf('normal')).assertEqual('medium');
      expect(palmSizeOf('low')).assertEqual('large');
      expect(palmSizeOf('large')).assertEqual('large');
      expect(palmSizeOf('')).assertEqual('medium');
      expect(palmRadiusFor(palmSizeOf('high'))).assertEqual(34);
    });

    it('aSecondFingerSoonAfterTakesTheFingerStrokeBack', 0, () => {
      // Ali's iPad beta notes (2026-11-27): a two-finger scroll with finger drawing on leaves no mark.
      expect(secondFingerCancelsStroke(true, true, 60)).assertTrue();
      expect(secondFingerCancelsStroke(true, true, 200)).assertTrue();
      expect(secondFingerCancelsStroke(true, true, 400)).assertFalse();
      expect(secondFingerCancelsStroke(false, true, 60)).assertFalse();
      expect(secondFingerCancelsStroke(true, false, 60)).assertFalse();
    });

    it('withoutTheNativeCoreThePageUsesTheStub', 0, () => {
      const m = newPageTouchModel();
      expect(play(m, [finger(1, 'down', 300, 500, 0), finger(1, 'up', 300, 400, 48)])).assertEqual('scroll scroll');
    });

    it('theWritingHandsPalmIsNeverTheHeldFinger', 0, () => {
      // Ali's iPad test (2 Dec): a resting palm became the held finger and Straight line stayed on.
      const m = new StubTouchModel();
      m.setRules(rules((r: TouchRules) => {
        r.writingHand = 'right';
      }));
      expect(play(m, [pen(1, 'down', 400, 400, 0), finger(2, 'down', 520, 470, 50)])).assertEqual('drawingStroke palm');
      expect(m.heldFinger().length).assertEqual(0);
      expect(play(m, [finger(3, 'down', 150, 400, 60)])).assertEqual('heldFinger');
      // A left hand mirrors the side.
      const left = new StubTouchModel();
      left.setRules(rules((r: TouchRules) => {
        r.writingHand = 'left';
      }));
      play(left, [finger(1, 'down', 200, 500, 0), pen(2, 'down', 400, 400, 300)]);
      expect(left.heldFinger().length).assertEqual(0);
    });

    it('aHeldFingerLetsGoAndALostOneCanBeCancelled', 0, () => {
      const m = new StubTouchModel();
      play(m, [finger(1, 'down', 100, 100, 0), pen(2, 'down', 400, 400, 200)]);
      expect(m.heldFinger().length).assertEqual(2);
      expect(m.letGoHeldFinger(300)).assertTrue();
      expect(m.heldFinger().length).assertEqual(0);
      expect(m.letGoHeldFinger(310)).assertFalse();
      expect(m.downIds().length).assertEqual(2);
      play(m, [finger(1, 'cancel', 100, 100, 400)]);
      expect(m.downIds().length).assertEqual(1);
    });

    it('aPenGrazingTheGlassDuringAScrollNeverFreezesIt', 0, () => {
      // #182: the fingers that scroll stay a scroll when the pen touches down next to them.
      const m = new StubTouchModel();
      m.setRules(rules((r: TouchRules) => {
        r.writingHand = 'right';
      }));
      expect(play(m, [finger(1, 'down', 400, 500, 0), finger(1, 'move', 400, 470, 40), finger(1, 'move', 400, 440, 70),
        pen(2, 'down', 380, 400, 80), pen(2, 'up', 381, 400, 100), finger(1, 'move', 400, 410, 110)]))
        .assertEqual('scroll scroll scroll drawingStroke drawingStroke scroll');
      expect(m.scrollBlocked(401)).assertFalse();
    });

    it('withoutAHandThePalmAreaIsOnBothSidesAndTheLittleFingerCounts', 0, () => {
      const m = new StubTouchModel();
      expect(play(m, [pen(1, 'down', 500, 300, 0), finger(2, 'down', 380, 400, 20), finger(3, 'down', 100, 600, 30)]))
        .assertEqual('drawingStroke palm heldFinger');
      const right = new StubTouchModel();
      right.setRules(rules((r: TouchRules) => {
        r.writingHand = 'right';
      }));
      expect(play(right, [pen(1, 'down', 300, 300, 0), finger(2, 'down', 295, 380, 20)])).assertEqual('drawingStroke palm');
    });
  });
}
