// SPDX-License-Identifier: GPL-3.0-or-later

// Wet ink on HarmonyOS (#182): only each event's new points go to the core's wet stroke, and only
// its new piece and the live end are drawn, so an event costs the same however long the stroke is.

import { describe, expect, it } from '@ohos/hypium';
import { InkPoint, StrokeStyle } from 'libinkstead_ohos.so';
import { StubWetStroke } from '../main/ets/core/StubCore';
import { WetDraw, WetLayer } from '../main/ets/canvas/WetLayer';
import { ToolSettings } from '../main/ets/canvas/ToolSettings';

function point(i: number): InkPoint {
  const p: InkPoint = { x: 100 + i * 2, y: 300 + Math.sin(i / 10) * 40, pressure: 0.5, altitude: 1.2, azimuth: 0, tMs: i * 4 };
  return p;
}

const STYLE: StrokeStyle = { tool: 'ballpoint', color: '#202020FF', width: 2 };

/** Feeds a stroke of `count` points, `perEvent` at a time; what each event drew. */
function draw(count: number, perEvent: number): WetDraw[] {
  const wet = new StubWetStroke(STYLE);
  const layer = new WetLayer();
  const out: WetDraw[] = [];
  for (let i = 0; i < count; i += perEvent) {
    const pts: InkPoint[] = [];
    for (let k = i; k < Math.min(count, i + perEvent); k++) {
      pts.push(point(k));
    }
    const u = wet.add(pts, [point(i + perEvent)]);
    out.push(layer.apply(u.restart, u.piece, u.live, '1:0:0:'));
  }
  return out;
}

function average(ds: WetDraw[]): number {
  return ds.reduce((n: number, d: WetDraw) => n + d.drawn(), 0) / ds.length;
}

export default function wetInkTest() {
  describe('WetInk', () => {
    it('theWetStrokePathIsOffUntilAMeasurementShowsAGain', 0, () => {
      // #182: the whole outline stays the default; the core's WetStroke only with `coreWetInk` on.
      expect(new ToolSettings().coreWetInk).assertFalse();
    });

    it('anEventCostsTheSameHoweverLongTheStrokeIs', 0, () => {
      const events = draw(4000, 4);
      const early = average(events.slice(10, 60));
      const late = average(events.slice(events.length - 50));
      // A whole outline every event would hand the canvas some 1000 times as many numbers by now.
      expect(late < early * 1.5).assertTrue();
      const most = events.reduce((n: number, d: WetDraw) => Math.max(n, d.drawn()), 0);
      expect(most < 400).assertTrue();
    });

    it('everyPieceIsDrawnOnceAndTheLiveEndAlone', 0, () => {
      const events = draw(400, 4);
      const pieces = events.reduce((n: number, d: WetDraw) => n + d.pieces.length, 0);
      // 400 points, a piece every 16: about 25 pieces, each handed over once.
      expect(pieces >= 20 && pieces <= 30).assertTrue();
      expect(events.every((d: WetDraw) => d.live.length >= 6)).assertTrue();
      // Only the first event clears the layer.
      expect(events.filter((d: WetDraw) => d.clear).length).assertEqual(1);
    });

    it('aMovedViewDrawsThePiecesAgainAndANewStrokeStartsClean', 0, () => {
      const wet = new StubWetStroke(STYLE);
      const layer = new WetLayer();
      let kept = 0;
      for (let i = 0; i < 100; i += 4) {
        const u = wet.add([point(i), point(i + 1), point(i + 2), point(i + 3)], []);
        const d = layer.apply(u.restart, u.piece, u.live, 'a');
        kept += d.pieces.length;
      }
      expect(layer.pieceCount()).assertEqual(kept);
      const last = wet.add([point(100)], []);
      const moved = layer.apply(last.restart, last.piece, last.live, 'b');
      expect(moved.clear).assertTrue();
      expect(moved.pieces.length).assertEqual(layer.pieceCount());
      // The core restarted: the layer clears and starts over.
      const restarted = layer.apply(true, [], [0, 0, 1, 0, 1, 1], 'b');
      expect(restarted.clear).assertTrue();
      expect(layer.pieceCount()).assertEqual(0);
      layer.reset();
      expect(layer.apply(false, [], [0, 0, 1, 0, 1, 1], 'b').clear).assertTrue();
    });
  });
}
