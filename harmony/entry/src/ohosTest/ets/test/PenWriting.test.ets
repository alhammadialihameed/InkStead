// SPDX-License-Identifier: GPL-3.0-or-later

// Gate: the pen writes. A stroke on a new page lands (Undo comes on), and Undo takes it back.
// The mouse stands in for the pen: UiTest has no pen, and the touch rules treat a mouse as one.

import { afterEach, beforeAll, describe, expect, it } from '@ohos/hypium';
import { Driver } from '@kit.TestKit';
import { closeEditor, find, newNotebook, startApp, writeStroke } from './GateSupport';

export default function penWritingTest() {
  describe('PenWriting', () => {
    const driver = Driver.create();
    beforeAll(async () => {
      await startApp(driver);
    });
    afterEach(async () => {
      await closeEditor(driver);
    });

    it('aStrokeLandsAndUndoTakesItBack', 0, async () => {
      const page = await newNotebook(driver);
      const undo = await find(driver, 'undo');
      expect(await undo.isEnabled()).assertFalse();
      await writeStroke(driver, page);
      await driver.delayMs(500);
      expect(await (await find(driver, 'undo')).isEnabled()).assertTrue();
      await (await find(driver, 'undo')).click();
      await driver.delayMs(300);
      expect(await (await find(driver, 'undo')).isEnabled()).assertFalse();
    });
  });
}
