// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { CanvasObject } from 'libinkstead_ohos.so';
import { PageVideo } from '../main/ets/canvas/PageVideo';

function obj(json: string): CanvasObject {
  const o: CanvasObject = {
    id: 'o-1', kind: 'unknown', layer: 'l-main', z: 'a0', x: 72, y: 140, w: 320, h: 180, rot: 0, locked: false,
    group: null, link: null, json: json, path: []
  };
  return o;
}

/**
 * Videos on HarmonyOS (docs/spec/tools/videos.md): a frame takes the video's shape (T1) and the screen
 * reader reads its length (T5).
 */
export default function pageVideoTest() {
  describe('PageVideo', () => {
    it('aFrameTakesTheVideosShape', 0, () => {
      expect(PageVideo.frameSize(1920, 1080)[1]).assertEqual(180);
      expect(PageVideo.frameSize(0, 0)[1]).assertEqual(180);
      expect(Math.abs(PageVideo.frameSize(1080, 1920)[1] - 320 * 1920 / 1080) < 0.01).assertTrue();
      const json = PageVideo.newJson(72, 140, [320, 180], 'assets/a.mp4', 'assets/a.jpg', 734.2, 'Lecture 4');
      const v = PageVideo.of(obj(json));
      expect(v?.src).assertEqual('assets/a.mp4');
      expect(v?.poster).assertEqual('assets/a.jpg');
      expect(v?.duration).assertEqual(734.2);
    });

    it('readerReadsTheLength', 0, () => {
      expect(PageVideo.label(7.2)).assertEqual('0:07');
      expect(PageVideo.label(734.2)).assertEqual('12:14');
      expect(PageVideo.label(3723)).assertEqual('1:02:03');
      expect(PageVideo.of(obj('{"type":"sticky"}')) === undefined).assertTrue();
    });
  });
}
