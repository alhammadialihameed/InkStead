// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { CanvasObject } from 'libinkstead_ohos.so';
import { STICKY_FOLDED, STICKY_SIDE, StickyNote, stickyShownRect } from '../main/ets/canvas/StickyNote';

function obj(json: string, w: number, h: number): CanvasObject {
  const o: CanvasObject = {
    id: 'o-1', kind: 'unknown', layer: 'l-main', z: 'a0', x: 100, y: 200, w: w, h: h, rot: 0, locked: false,
    group: null, link: null, json: json, path: []
  };
  return o;
}

/**
 * Sticky notes on HarmonyOS (docs/spec/tools/sticky-notes.md): a new note is 60 mm and yellow unless asked
 * (T1), its text and first line (T2, T8), and a folded note shows a 20 mm square (T4).
 */
export default function stickyNoteTest() {
  describe('StickyNote', () => {
    it('insertPutsAYellowNote', 0, () => {
      const json = StickyNote.newJson(10, 20, '', false);
      expect(json.indexOf('"type":"sticky"') >= 0).assertTrue();
      expect(json.indexOf('color')).assertEqual(-1);
      const note = StickyNote.of(obj(json, STICKY_SIDE, STICKY_SIDE));
      expect(note !== undefined).assertTrue();
      expect(note?.color).assertEqual('#FFE9A8FF');
      expect(StickyNote.newJson(0, 0, '#CFE6FFFF', true).indexOf('#CFE6FFFF') >= 0).assertTrue();
    });

    it('typingGrowsTheNote', 0, () => {
      const json = '{"type":"sticky","color":"#FFD3DCFF","folded":false,' +
        '"children":[{"type":"text","md":"Ask Dr. Lewis:\\ndoes air drag change T?"}]}';
      const note = StickyNote.of(obj(json, STICKY_SIDE, 2 * STICKY_SIDE));
      expect(note?.text).assertEqual('Ask Dr. Lewis:\ndoes air drag change T?');
      expect(note?.color).assertEqual('#FFD3DCFF');
    });

    it('aTapOpensAFoldedNote', 0, () => {
      const json = '{"type":"sticky","folded":true,"children":[]}';
      const o = obj(json, STICKY_SIDE, STICKY_SIDE);
      const note = StickyNote.of(o);
      expect(note?.folded).assertTrue();
      const r = stickyShownRect(o, note as StickyNote);
      expect(Math.abs(r[2] - STICKY_FOLDED) < 0.01).assertTrue();
    });

    it('readerReadsTheFirstLine', 0, () => {
      const json = '{"type":"sticky","children":[{"type":"text","md":"## Bring scales\\nand a ruler"}]}';
      expect(StickyNote.of(obj(json, STICKY_SIDE, STICKY_SIDE))?.firstLine()).assertEqual('Bring scales');
      expect(StickyNote.of(obj('{"type":"text","md":"x"}', 10, 10)) === undefined).assertTrue();
    });
  });
}
