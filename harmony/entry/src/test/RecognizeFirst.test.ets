// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { StubLibrary } from '../main/ets/core/StubCore';
import { recognizeFirst } from '../main/ets/study/RecognizeFirst';

export default function recognizeFirstTest() {
  describe('RecognizeFirst', () => {
    it('nothingWaitingIsDoneAtOnce', 0, async () => {
      const lib = StubLibrary.withSamples();
      const book = lib.createNotebook('Cards');
      const steps: number[][] = [];
      const read = await recognizeFirst(lib, book.id, (done: number, total: number) => {
        steps.push([done, total]);
      });
      expect(read).assertEqual(0);
      expect(steps[steps.length - 1][1]).assertEqual(0);
    });
  });
}
