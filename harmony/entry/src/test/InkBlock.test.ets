// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { InkPoint } from 'libinkstead_ohos.so';
import { CanvasLibrary, canvasLibraryOf } from '../main/ets/canvas/CanvasApi';
import { CanvasInput } from '../main/ets/canvas/CanvasInput';
import { ToolSettings } from '../main/ets/canvas/ToolSettings';
import { StubLibrary } from '../main/ets/core/StubCore';
import { GROW_STEP_PT, InkBlockModel, MIN_BLOCK_H } from '../main/ets/inkblock/InkBlockModel';

function pt(x: number, y: number, t: number): InkPoint {
  return { x: x, y: y, pressure: 0.5, altitude: Math.PI / 2, azimuth: 0, tMs: t };
}

export default function inkBlockTest() {
  describe('InkBlock', () => {
    it('drawsSavesAndGrows', 0, () => {
      const library = new StubLibrary();
      const lib = canvasLibraryOf(library) as CanvasLibrary;
      const info = lib.createInkBlock('Biology/Cells.md', 600, 200, 'blank');
      expect(info.inkjPath.indexOf('Biology/_ink/Cells-')).assertEqual(0);
      expect(info.embed.indexOf('![[Cells-')).assertEqual(0);
      const block = new InkBlockModel();
      block.saveDelayMs = 60000;
      expect(block.open(library, info.inkjPath)).assertTrue();
      expect(block.width).assertEqual(600);
      expect(block.height).assertEqual(200);
      let saved = 0;
      block.onSaved = () => saved++;
      const input = new CanvasInput(block, new ToolSettings());
      input.down(pt(40, 120, 0), 1000);
      for (let i = 1; i <= 10; i++) {
        input.move(pt(40 + i * 20, 120 + i * 6, i * 10), 1000 + i * 10);
      }
      input.up(1200);
      expect(block.strokes.length).assertEqual(1);
      expect(block.unsaved).assertTrue();
      // The stroke ends near the bottom: the block grows.
      expect(block.growFor(block.inkBottom())).assertTrue();
      expect(block.height).assertEqual(200 + GROW_STEP_PT);
      block.saveNow();
      expect(saved).assertEqual(1);
      expect(block.unsaved).assertFalse();
      // The resize handle never cuts off ink.
      block.resize(10);
      expect(block.height).assertLarger(Math.max(MIN_BLOCK_H, 170));
      block.undo();
      expect(block.strokes.length).assertEqual(0);
      block.close();
    });
  });
}
