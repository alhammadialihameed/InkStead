// SPDX-License-Identifier: GPL-3.0-or-later

// Gate: the App lock is in Settings, labelled, and off until the person turns it on. Turning it on asks
// for the device's own unlock (a lock screen PIN set on the device; see harmony-device-day.md), which
// UiTest can't answer, so that half is checked by hand.

import { beforeAll, describe, expect, it } from '@ohos/hypium';
import { Driver, ON } from '@kit.TestKit';
import { find, SHOWS_WITHIN, startApp } from './GateSupport';

export default function appLockTest() {
  describe('AppLock', () => {
    const driver = Driver.create();
    beforeAll(async () => {
      await startApp(driver);
    });

    it('theAppLockIsInSettingsAndLabelled', 0, async () => {
      await (await find(driver, 'openSettings')).click();
      const scroller = await find(driver, 'settingsScroll');
      const toggle = await scroller.scrollSearch(ON.id('appLockToggle'));
      expect(toggle !== null && toggle !== undefined).assertTrue();
      expect((await toggle.getDescription()).length > 0).assertTrue();
      await driver.pressBack();
      await driver.waitForComponent(ON.id('newButton'), SHOWS_WITHIN);
    });
  });
}
