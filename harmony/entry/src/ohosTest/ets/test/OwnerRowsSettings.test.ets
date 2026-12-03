// SPDX-License-Identifier: GPL-3.0-or-later

// The flow 8 owner-kept rows on HarmonyOS (docs/release/owner-kept-rows.md), each opened in Settings, used once, and
// checked: PDF and ePub (text size for new books, page turn, the page strip, the scan question, the two-finger tap),
// Markdown (Write dates as: Plain date),
// Accessibility (Increase contrast, Colors for color blindness, Read recognized handwriting aloud), Appearance (Sunset
// to sunrise), Privacy (What leaves this device) and Backup (Export the whole library). Each test sets back what it
// changed. A device test: tools/gate/run-harmony.sh, under "Before release".

import { afterEach, beforeAll, describe, expect, it } from '@ohos/hypium';
import { Component, Driver, MatchPattern, ON } from '@kit.TestKit';
import { appString, exportedZip, find, shows, startApp } from './GateSupport';

/** Settings › `group`: its page. */
async function openGroup(driver: Driver, group: string): Promise<void> {
  await (await find(driver, 'openSettings')).click();
  await (await find(driver, `settingsGroup-${group}`)).click();
  await find(driver, `settingsPage-${group}`);
}

/** The control `id` on the open Settings page, scrolled to. */
async function row(driver: Driver, id: string): Promise<Component> {
  const c = await (await find(driver, 'settingsScroll')).scrollSearch(ON.id(id));
  if (c === null || c === undefined) {
    throw new Error(`Settings has no ${id}`);
  }
  return c;
}

/** Turns the switch `id` over, checks it turned, and returns how it was. */
async function flip(driver: Driver, id: string): Promise<boolean> {
  const before = await (await row(driver, id)).isChecked();
  await (await row(driver, id)).click();
  await driver.delayMs(300);
  expect(await (await row(driver, id)).isChecked()).assertEqual(!before);
  return before;
}

/** Taps the words of the app's string `name` (a segment of a segmented control). */
async function tapWords(driver: Driver, name: string): Promise<void> {
  const c = await driver.waitForComponent(ON.text(await appString(name), MatchPattern.EQUALS), 4000);
  expect(c !== null && c !== undefined).assertTrue();
  await c.click();
  await driver.delayMs(300);
}

export default function ownerRowsSettingsTest() {
  describe('OwnerRowsSettings', () => {
    const driver = Driver.create();
    beforeAll(async () => {
      await startApp(driver);
    });
    afterEach(async () => {
      for (let i = 0; i < 4 && !await shows(driver, 'newButton'); i++) {
        if (await shows(driver, 'settingsClose')) {
          await (await find(driver, 'settingsClose')).click();
        } else {
          await driver.pressBack();
        }
        await driver.delayMs(400);
      }
    });

    it('pdfAndEpubKeepTheirFiveRows', 0, async () => {
      await openGroup(driver, 'documents');
      // Text size for new books: 115 %, then back to 100 %.
      await (await row(driver, 'bookText-115')).click();
      await driver.delayMs(300);
      expect(await (await row(driver, 'bookText-115')).isSelected()).assertTrue();
      await (await row(driver, 'bookText-100')).click();
      // Page turn: Page by page, then Scroll.
      await row(driver, 'docPageTurn');
      await tapWords(driver, 'okr_page_turn_pages');
      await tapWords(driver, 'okr_page_turn_scroll');
      // The page strip and the scan question turn over, and back.
      await flip(driver, 'docShowPages');
      await flip(driver, 'docShowPages');
      await flip(driver, 'docOfferOcr');
      await flip(driver, 'docOfferOcr');
      // Two-finger tap: Show or hide the page strip, then Undo again.
      await (await row(driver, 'pdfTap-pages')).click();
      await driver.delayMs(300);
      expect(await (await row(driver, 'pdfTap-pages')).isSelected()).assertTrue();
      await (await row(driver, 'pdfTap-undo')).click();
    });

    it('accessibilityKeepsContrastShapesAndHandwriting', 0, async () => {
      await openGroup(driver, 'accessibility');
      // Increase contrast: On draws the high-contrast theme; Follows the system again.
      await row(driver, 'contrast-segments');
      await tapWords(driver, 'reduce_motion_on');
      await tapWords(driver, 'reduce_motion_system');
      await flip(driver, 'settingsColorBlind');
      await flip(driver, 'settingsColorBlind');
      await flip(driver, 'settingsReadHandwriting');
      await flip(driver, 'settingsReadHandwriting');
    });

    it('datesCanBeWrittenAsPlainDates', 0, async () => {
      await openGroup(driver, 'markdown');
      // Write dates as: the choice now, Plain date, then the choice again.
      let was = 'emoji';
      for (const v of ['emoji', 'dataview', 'plain']) {
        if (await (await row(driver, `knSetting-tasks.syntax-${v}`)).isSelected()) {
          was = v;
        }
      }
      await (await row(driver, 'knSetting-tasks.syntax-plain')).click();
      await driver.delayMs(300);
      expect(await (await row(driver, 'knSetting-tasks.syntax-plain')).isSelected()).assertTrue();
      await (await row(driver, `knSetting-tasks.syntax-${was}`)).click();
    });

    it('eyeComfortCanFollowTheSun', 0, async () => {
      await openGroup(driver, 'appearance');
      const wasOn = await (await row(driver, 'eyeComfortOn')).isChecked();
      if (!wasOn) {
        await (await row(driver, 'eyeComfortOn')).click();
        await driver.delayMs(300);
      }
      const wasScheduled = await (await row(driver, 'eyeComfortScheduled')).isChecked();
      if (!wasScheduled) {
        await (await row(driver, 'eyeComfortScheduled')).click();
        await driver.delayMs(300);
      }
      // Sunset to sunrise shows today's estimate instead of From and To.
      await row(driver, 'eyeComfortSchedule');
      await tapWords(driver, 'okr_schedule_sunset');
      await row(driver, 'eyeComfortSunset');
      expect(await shows(driver, 'eyeComfortFrom')).assertFalse();
      await tapWords(driver, 'okr_schedule_times');
      await row(driver, 'eyeComfortFrom');
      if (!wasScheduled) {
        await (await row(driver, 'eyeComfortScheduled')).click();
      }
      if (!wasOn) {
        await (await row(driver, 'eyeComfortOn')).click();
      }
    });

    it('privacyShowsWhatLeavesThisDevice', 0, async () => {
      await openGroup(driver, 'privacy');
      await (await row(driver, 'privacyData')).click();
      await find(driver, 'privacyData-speech');
      // Sync opens its own settings.
      await (await find(driver, 'privacyData-sync')).click();
      await find(driver, 'settingsPage-sync');
    });

    it('backupOffersTheWholeLibrary', 0, async () => {
      await openGroup(driver, 'backup');
      const exportRow = await row(driver, 'settingsExportLibrary');
      expect(await exportRow.isEnabled()).assertTrue();
      // The history stays off for now: the .zip has none. Back closes the system's save screen without saving.
      const since = Date.now();
      await exportRow.click();
      const zip = await exportedZip(driver, since);
      expect(zip.length > 0).assertTrue();
      expect(zip.indexOf('.inkstead/crdt/') < 0).assertTrue();
      await driver.pressBack();
    });
  });
}
