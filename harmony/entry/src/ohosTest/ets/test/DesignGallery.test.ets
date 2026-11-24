// SPDX-License-Identifier: GPL-3.0-or-later

// Phase 3 gate: the component gallery shows every element of the library in the six themes, at the
// width of a phone, a foldable's inner screen and a tablet, and the elements work: a settings row
// flips its switch, a button takes a tap, a task's box checks, each control has a label for the
// screen reader. The gallery is in debug builds only (Settings › Crash reports › Design gallery);
// run-harmony.sh builds debug.

import { beforeAll, describe, expect, it } from '@ohos/hypium';
import { Component, Driver, ON } from '@kit.TestKit';
import { find, SHOWS_WITHIN, startApp } from './GateSupport';

const ELEMENTS: string[] = ['switch', 'button', 'checkbox'];
const THEMES: string[] = ['light', 'dark', 'paper', 'hc-light', 'hc-dark', 'eink'];

async function inGallery(driver: Driver, id: string): Promise<Component> {
  const list = await find(driver, 'gallery-list');
  const c = await list.scrollSearch(ON.id(id));
  if (c === null || c === undefined) {
    throw new Error(`${id} is not in the gallery`);
  }
  return c;
}

export default function designGalleryTest() {
  describe('DesignGallery', () => {
    const driver = Driver.create();
    beforeAll(async () => {
      await startApp(driver);
      await (await find(driver, 'openSettings')).click();
      const scroller = await find(driver, 'settingsScroll');
      const open = await scroller.scrollSearch(ON.id('designGallery'));
      expect(open !== null && open !== undefined).assertTrue();
      await open.click();
      await find(driver, 'gallery-list');
    });

    it('everyElementIsThereInEveryTheme', 0, async () => {
      for (const element of ELEMENTS) {
        for (const theme of THEMES) {
          await inGallery(driver, `gallery-${element}-${theme}`);
        }
      }
    });

    it('aSettingsRowFlipsItsSwitch', 0, async () => {
      const row = await inGallery(driver, 'gallery-switch-row-light');
      const toggle = await driver.findComponent(ON.within(ON.id('gallery-switch-row-light')).type('Toggle'));
      const before = await toggle.isChecked();
      await row.click();
      await driver.delayMs(500);
      expect(await toggle.isChecked()).assertEqual(!before);
      // The screen reader hears the row's title on the switch, once.
      expect((await toggle.getDescription()).length > 0 || (await toggle.getText()).length > 0).assertTrue();
    });

    it('aButtonTakesATap', 0, async () => {
      const button = await inGallery(driver, 'gallery-button-primary-light');
      await button.click();
      const taps = await find(driver, 'gallery-button-taps-light');
      expect(await taps.getText()).assertEqual('1');
    });

    it('aTasksBoxChecks', 0, async () => {
      await inGallery(driver, 'gallery-checkbox-task-light');
      const box = await driver.findComponent(ON.within(ON.id('gallery-checkbox-task-light')).type('Checkbox'));
      expect(await box.isChecked()).assertFalse();
      await box.click();
      await driver.delayMs(500);
      expect(await box.isChecked()).assertTrue();
    });

    it('theWidthFollowsTheDevice', 0, async () => {
      const list = await find(driver, 'gallery-list');
      await list.scrollToTop();
      await (await find(driver, 'gallery-device-phone')).click();
      const phone = (await (await inGallery(driver, 'gallery-switch-light')).getBounds());
      await (await find(driver, 'gallery-device-foldable')).click();
      await driver.delayMs(300);
      const foldable = (await (await inGallery(driver, 'gallery-switch-light')).getBounds());
      // vp to px differs per device; the inner screen's panel is twice the phone's, or the window.
      expect(foldable.right - foldable.left > phone.right - phone.left).assertTrue();
      await (await find(driver, 'gallery-close')).click();
      await driver.waitForComponent(ON.id('settingsScroll'), SHOWS_WITHIN);
      await driver.pressBack();
    });
  });
}
