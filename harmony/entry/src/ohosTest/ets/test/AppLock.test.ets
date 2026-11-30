// SPDX-License-Identifier: GPL-3.0-or-later

// Gate: the App lock is in Settings, labelled, and off until the person turns it on. Turning it on asks
// for the device's own unlock (a lock screen PIN set on the device; see harmony-device-day.md), which
// UiTest can't answer, so that half is checked by hand. The lock itself covers the app: the tests lock it with the
// debug-only `applock.test` (GateSupport lockApp) and tap where something was.

import { afterEach, beforeAll, describe, expect, it } from '@ohos/hypium';
import { Driver, ON } from '@kit.TestKit';
import { find, gone, lockApp, SHOWS_WITHIN, shows, startApp } from './GateSupport';

export default function appLockTest() {
  describe('AppLock', () => {
    const driver = Driver.create();
    beforeAll(async () => {
      await startApp(driver);
    });
    afterEach(async () => {
      // Also after a test that failed while it was locked; without such a lock this does nothing.
      await lockApp(driver, false);
    });

    it('theLockCoversTheLibraryAndTakesItsTaps', 0, async () => {
      const at = await (await find(driver, 'newButton')).getBoundsCenter();
      await lockApp(driver, true);
      await driver.click(at.x, at.y);
      await driver.delayMs(800);
      expect(await shows(driver, 'appLockWindow')).assertTrue();
      await lockApp(driver, false);
      // The tap didn't open the menu under the lock; the same tap does now.
      expect(await shows(driver, 'new-notebook')).assertFalse();
      await driver.click(at.x, at.y);
      await find(driver, 'new-notebook');
      await driver.pressBack();
      await gone(driver, 'new-notebook');
    });

    it('theLockCoversAMenuThatWasOpen', 0, async () => {
      await (await find(driver, 'newButton')).click();
      const at = await (await find(driver, 'new-notebook')).getBoundsCenter();
      await lockApp(driver, true);
      await driver.click(at.x, at.y);
      await driver.delayMs(800);
      expect(await shows(driver, 'appLockWindow')).assertTrue();
      await lockApp(driver, false);
      // No notebook was made.
      expect(await shows(driver, 'pageCanvas')).assertFalse();
      if (await shows(driver, 'new-notebook')) {
        await driver.pressBack();
      }
      await gone(driver, 'new-notebook');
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
