// SPDX-License-Identifier: GPL-3.0-or-later

// Gate: live math answers. "2 + 3 =" written on a page gets its answer card. Needs the native core with
// the math model on the device (docs/perf/harmony-device-day.md says how to check).

import { afterEach, beforeAll, describe, expect, it } from '@ohos/hypium';
import { Driver } from '@kit.TestKit';
import { Rect } from '@ohos.UiTest';
import { closeEditor, find, newNotebook, startApp } from './GateSupport';

export default function liveMathTest() {
  describe('LiveMath', () => {
    const driver = Driver.create();
    beforeAll(async () => {
      await startApp(driver);
    });
    afterEach(async () => {
      await closeEditor(driver);
    });

    it('anEquationWrittenOnThePageGetsItsAnswer', 0, async () => {
      const page = await newNotebook(driver);
      const r: Rect = await page.getBounds();
      const x = r.left + 160;
      const y = r.top + 260;
      // 2
      await driver.mouseDrag({ x: x, y: y }, { x: x + 30, y: y }, 400);
      await driver.mouseDrag({ x: x + 30, y: y }, { x: x, y: y + 40 }, 400);
      await driver.mouseDrag({ x: x, y: y + 40 }, { x: x + 34, y: y + 40 }, 400);
      // +
      await driver.mouseDrag({ x: x + 60, y: y + 20 }, { x: x + 90, y: y + 20 }, 400);
      await driver.mouseDrag({ x: x + 75, y: y + 5 }, { x: x + 75, y: y + 35 }, 400);
      // 3
      await driver.mouseDrag({ x: x + 110, y: y }, { x: x + 140, y: y + 10 }, 400);
      await driver.mouseDrag({ x: x + 140, y: y + 10 }, { x: x + 115, y: y + 20 }, 400);
      await driver.mouseDrag({ x: x + 115, y: y + 20 }, { x: x + 140, y: y + 30 }, 400);
      await driver.mouseDrag({ x: x + 140, y: y + 30 }, { x: x + 110, y: y + 40 }, 400);
      // =
      await driver.mouseDrag({ x: x + 165, y: y + 14 }, { x: x + 195, y: y + 14 }, 400);
      await driver.mouseDrag({ x: x + 165, y: y + 28 }, { x: x + 195, y: y + 28 }, 400);
      const card = await find(driver, 'liveMathCard', 15000);
      expect(card !== undefined).assertTrue();
    });
  });
}
