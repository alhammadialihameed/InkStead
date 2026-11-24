// SPDX-License-Identifier: GPL-3.0-or-later

// Gate: the tape pill takes the tape out and puts it back, and says which (flow 6). Tablet only: a narrow
// screen keeps the tape in the tool menu, so run-harmony.sh leaves this class out on a phone.

import { afterEach, beforeAll, describe, expect, it } from '@ohos/hypium';
import { Driver } from '@kit.TestKit';
import { appString, closeEditor, find, newNotebook, startApp } from './GateSupport';

export default function tapeTest() {
  describe('Tape', () => {
    const driver = Driver.create();
    beforeAll(async () => {
      await startApp(driver);
    });
    afterEach(async () => {
      await closeEditor(driver);
    });

    it('theTapePillTakesTheTapeOutAndBack', 0, async () => {
      await newNotebook(driver);
      expect(await (await find(driver, 'tapePill')).getDescription()).assertEqual(await appString('r2_tape_pill_off'));
      await (await find(driver, 'tapePill')).click();
      await driver.delayMs(400);
      expect(await (await find(driver, 'tapePill')).getDescription()).assertEqual(await appString('r2_tape_pill_on'));
      await (await find(driver, 'tapePill')).click();
      await driver.delayMs(400);
      expect(await (await find(driver, 'tapePill')).getDescription()).assertEqual(await appString('r2_tape_pill_off'));
    });
  });
}
