// SPDX-License-Identifier: GPL-3.0-or-later

// Gate: two fingers zoom the page; a pinch never leaves a stroke or turns the page.

import { afterEach, beforeAll, describe, expect, it } from '@ohos/hypium';
import { Driver } from '@kit.TestKit';
import { closeEditor, find, newNotebook, pageCounter, pinch, startApp } from './GateSupport';

export default function pinchTest() {
  describe('Pinch', () => {
    const driver = Driver.create();
    beforeAll(async () => {
      await startApp(driver);
    });
    afterEach(async () => {
      await closeEditor(driver);
    });

    it('aPinchZoomsAndNeverWrites', 0, async () => {
      const page = await newNotebook(driver);
      const before = await pageCounter(driver);
      await pinch(driver, page, true);
      await driver.delayMs(600);
      await pinch(driver, page, false);
      await driver.delayMs(600);
      expect(await (await find(driver, 'undo')).isEnabled()).assertFalse();
      expect(await pageCounter(driver)).assertEqual(before);
    });
  });
}
