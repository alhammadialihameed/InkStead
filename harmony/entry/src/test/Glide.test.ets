// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { Glide, GlideTracker, glidesAfter } from '../main/ets/canvas/Glide';

/** A finger moving at `vy` vp/s for `ms`, sampled every 8 ms (a 120 Hz screen), starting at `t0`. */
function flick(tracker: GlideTracker, vy: number, t0: number, ms: number): void {
  for (let t = 0; t <= ms; t += 8) {
    tracker.add(200, 600 + vy * t / 1000, t0 + t);
  }
}

/**
 * On HarmonyOS a finger scroll stopped dead where the finger lifted; on the iPad and Android the page glides on and
 * slows down (Android's #192 glide; TouchRulesTest.aFlickGlidesOnAfterTheFingerLifts there).
 */
export default function glideTest() {
  describe('Glide', () => {
    it('aQuickFlickKeepsMovingAndSlowsDown', 0, () => {
      const tracker = new GlideTracker();
      flick(tracker, -1500, 1000, 120);
      const v = tracker.velocity(1120);
      expect(Math.abs(v[0]) < 1).assertTrue();
      expect(Math.abs(v[1] + 1500) < 50).assertTrue();
      const g = Glide.start(v);
      expect(g !== undefined).assertTrue();
      let last = Number.MAX_VALUE;
      let total = 0;
      let frames = 0;
      while (g !== undefined && g.moving && frames < 1000) {
        const d = g.step(16);
        // Up the page, as the finger went, and each frame a little less.
        expect(d[1] < 0).assertTrue();
        expect(Math.abs(d[1]) < last).assertTrue();
        last = Math.abs(d[1]);
        total += d[1];
        frames++;
      }
      // It slows to a stop within a few seconds, about v / ln(1 / 0.135) = 750 vp further.
      expect(frames > 30).assertTrue();
      expect(frames < 200).assertTrue();
      expect(Math.abs(total + 750) < 40).assertTrue();
    });

    it('aFingerThatStoppedBeforeLiftingDoesNotGlide', 0, () => {
      const tracker = new GlideTracker();
      flick(tracker, -1500, 1000, 120);
      // Held still for 150 ms, then lifted.
      tracker.add(200, 420, 1270);
      expect(Glide.start(tracker.velocity(1270)) === undefined).assertTrue();
    });

    it('aSlowDragDoesNotGlide', 0, () => {
      const tracker = new GlideTracker();
      flick(tracker, 30, 1000, 400);
      expect(Glide.start(tracker.velocity(1400)) === undefined).assertTrue();
    });

    it('aNewScrollForgetsTheLastOne', 0, () => {
      const tracker = new GlideTracker();
      flick(tracker, -1500, 1000, 120);
      tracker.reset();
      expect(tracker.velocity(1120)[1]).assertEqual(0);
    });

    it('aPinchDoesNotGlideButATwoFingerScrollWhoseSpanDriftsDoes', 0, () => {
      expect(glidesAfter(true, 1.6, 1.6)).assertTrue();
      expect(glidesAfter(true, 1.6, 1.6 * 1.01)).assertTrue();
      expect(glidesAfter(true, 1.6, 1.6 * 0.97)).assertTrue();
      expect(glidesAfter(true, 1.6, 1.6 * 1.12)).assertFalse();
      expect(glidesAfter(false, 1.6, 1.6)).assertFalse();
    });
  });
}
