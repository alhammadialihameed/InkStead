// SPDX-License-Identifier: GPL-3.0-or-later

// Gate: holding a page in the page strip opens its menu.

import { afterEach, beforeAll, describe, expect, it } from '@ohos/hypium';
import { Driver } from '@kit.TestKit';
import { closeEditor, find, newNotebook, shows, startApp } from './GateSupport';

export default function pageMenuTest() {
  describe('PageMenu', () => {
    const driver = Driver.create();
    beforeAll(async () => {
      await startApp(driver);
    });
    afterEach(async () => {
      if (await shows(driver, 'pageMenuSheet')) {
        await driver.pressBack();
      }
      await closeEditor(driver);
    });

    it('aLongPressOnAPageOpensItsMenu', 0, async () => {
      await newNotebook(driver);
      if (!await shows(driver, 'stripPage-0')) {
        await (await find(driver, 'togglePages')).click();
      }
      await (await find(driver, 'stripPage-0')).longClick();
      expect((await find(driver, 'pageMenuSheet')) !== undefined).assertTrue();
    });
  });
}
