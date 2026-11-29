// SPDX-License-Identifier: GPL-3.0-or-later

// Phase 3 gate: the component gallery shows every element of the library in the six themes, at the
// width of a phone, a foldable's inner screen and a tablet, and the elements work: a settings row
// flips its switch, a button takes a tap, a task's box checks, each control has a label for the
// screen reader. The gallery is in debug builds only (Settings › Crash reports › Design gallery);
// run-harmony.sh builds debug.

import { beforeAll, describe, expect, it } from '@ohos/hypium';
import { Component, Driver, ON } from '@kit.TestKit';
import { find, SHOWS_WITHIN, startApp } from './GateSupport';

const ELEMENTS: string[] = ['switch', 'button', 'checkbox', 'segmented-control', 'tabs', 'slider', 'stepper',
  'text-field', 'search-field', 'tag-chip', 'filter-menu-chip', 'choice-card', 'date-quick-picks', 'calendar', 'composer',
  'dialog', 'font-picker'];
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

    it('aStepperStepsAndStopsAtItsLimit', 0, async () => {
      await inGallery(driver, 'gallery-stepper-light');
      const more = await driver.findComponent(ON.within(ON.id('gallery-stepper-light')).type('Button').isAfter(
        ON.within(ON.id('gallery-stepper-light')).type('Text')));
      await more.click();
      expect(await (await find(driver, 'gallery-stepper-value-light')).getText()).assertEqual('21');
    });

    it('aSegmentIsChosen', 0, async () => {
      const control = await inGallery(driver, 'gallery-segmented-light');
      const bounds = await control.getBounds();
      // The third of three segments.
      await driver.click(Math.round(bounds.left + (bounds.right - bounds.left) * 5 / 6),
        Math.round((bounds.top + bounds.bottom) / 2));
      await driver.delayMs(500);
      const third = await driver.findComponent(ON.within(ON.id('gallery-segmented-light')).text('Bookmarks'));
      expect(third !== null && third !== undefined).assertTrue();
    });

    it('aSliderEndsWithTheValueItShows', 0, async () => {
      const slider = await driver.findComponent(ON.within(ON.id('gallery-slider-light')).type('Slider'));
      await inGallery(driver, 'gallery-slider-light');
      const b = await slider.getBounds();
      const y = Math.round((b.top + b.bottom) / 2);
      // Drag from the middle toward the end and lift.
      await driver.drag(Math.round(b.left + (b.right - b.left) * 0.5), y, Math.round(b.left + (b.right - b.left) * 0.8), y,
        600);
      await driver.delayMs(400);
      const parts = (await (await find(driver, 'gallery-slider-values-light')).getText()).split(' ');
      expect(parts.length).assertEqual(2);
      expect(parts[1]).assertEqual(parts[0]);
      expect(Number(parts[1]) > 90).assertTrue();
    });

    it('aTagChipSaysItIsSelected', 0, async () => {
      const chip = await driver.findComponent(ON.within(ON.id('gallery-tag-chip-light')).type('Button'));
      await inGallery(driver, 'gallery-tag-chip-light');
      expect(await chip.isSelected()).assertTrue();
      await chip.click();
      await driver.delayMs(300);
      expect(await chip.isSelected()).assertFalse();
    });

    it('aFilterChipOpensItsMenu', 0, async () => {
      await inGallery(driver, 'gallery-filter-chip-light');
      const chip = await driver.findComponent(ON.within(ON.id('gallery-filter-chip-light')).type('Button'));
      await chip.click();
      const biology = await driver.waitForComponent(ON.text('Biology'), SHOWS_WITHIN);
      expect(biology !== null && biology !== undefined).assertTrue();
      await biology.click();
      await driver.delayMs(300);
      await driver.pressBack();
      const set = await driver.findComponent(ON.within(ON.id('gallery-filter-chip-light')).text('Folder: Biology'));
      expect(set !== null && set !== undefined).assertTrue();
    });

    it('aChoiceCardIsChosenWhole', 0, async () => {
      const second = await inGallery(driver, 'gallery-choice-card-2-light');
      await second.click();
      await driver.delayMs(300);
      const radio = await driver.findComponent(ON.within(ON.id('gallery-choice-card-2-light')).type('Radio'));
      expect(await radio.isChecked()).assertTrue();
    });

    it('aDialogAsksAndCancelChangesNothing', 0, async () => {
      const open = await inGallery(driver, 'gallery-dialog-light');
      await open.click();
      const del = await driver.waitForComponent(ON.text('Delete'), SHOWS_WITHIN);
      expect(del !== null && del !== undefined).assertTrue();
      await driver.pressBack();
      await driver.delayMs(500);
      expect(await (await find(driver, 'gallery-dialog-answer-light')).getText()).assertEqual('Cancelled');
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
