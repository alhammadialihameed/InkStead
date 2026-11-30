// SPDX-License-Identifier: GPL-3.0-or-later

// Gate: the App lock is in Settings, labelled, and off until the person turns it on. Turning it on asks
// for the device's own unlock (a lock screen PIN set on the device; see harmony-device-day.md), which
// UiTest can't answer, so that half is checked by hand. The lock itself covers the app: the tests lock it with the
// debug-only `applock.test` (GateSupport lockApp) and tap where something was.

import { afterEach, beforeAll, describe, expect, it } from '@ohos/hypium';
import { Driver, ON } from '@kit.TestKit';
import {
  BUNDLE,
  find,
  gone,
  lockApp,
  SHOWS_WITHIN,
  shows,
  showsText,
  startApp,
  startWindow,
  startWith,
  uniqueName
} from './GateSupport';

/** The covers that fail in a run of the tests that look at what is above the page. */
const FAILING: string[] = ['', 'window', 'layer'];

/** Parts of the full note editor and the library, which the quick note over the lock may not have. */
const FULL_EDITOR: string[] = ['noteEditor', 'noteMore', 'noteInfoButton', 'simpleBar', 'formatBar', 'noteTitle',
  'newButton'];

/** Opens New folder and types `text` there: something unsaved above the page. */
async function typeUnsaved(driver: Driver, text: string): Promise<void> {
  await (await find(driver, 'newButton')).click();
  await (await find(driver, 'new-folder')).click();
  const input = await find(driver, 'namePromptInput');
  await input.clearText();
  await input.inputText(text);
}

const MINUTE: number = 60 * 1000;

/** A new note with a name of its own, in the library's root. Returns to the library; the result is its path. */
async function newNote(driver: Driver, stem: string): Promise<string> {
  const name = uniqueName(stem);
  await (await find(driver, 'newButton')).click();
  await (await find(driver, 'new-note')).click();
  await (await find(driver, 'noteTitle')).click();
  const title = await find(driver, 'namePromptInput');
  await title.clearText();
  await title.inputText(name);
  await (await find(driver, 'namePromptDone')).click();
  await gone(driver, 'namePromptInput');
  await (await find(driver, 'noteBack')).click();
  await find(driver, 'newButton');
  return `${name}.md`;
}

/** Whether a window of Inkstead is in front. */
async function inFront(driver: Driver): Promise<boolean> {
  const window = await driver.findWindow({ bundleName: BUNDLE, focused: true });
  return window !== null && window !== undefined;
}

export default function appLockTest() {
  describe('AppLock', () => {
    const driver = Driver.create();
    beforeAll(async () => {
      await startApp(driver);
    });
    afterEach(async () => {
      // Also after a test that failed while it was locked or moved the clock; else this does nothing.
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

    for (const fail of FAILING) {
      it(`aSheetWithUnsavedTextStaysUnderTheLock_${fail.length === 0 ? 'both' : `without_${fail}`}`, 0, async () => {
        const typed = uniqueName('Unsaved');
        await typeUnsaved(driver, typed);
        const at = await (await find(driver, 'namePromptDone')).getBoundsCenter();
        await lockApp(driver, true, fail);
        await driver.click(at.x, at.y);
        await driver.delayMs(800);
        expect(await shows(driver, fail === 'window' ? 'appLockLayer' : 'appLockWindow')).assertTrue();
        await lockApp(driver, false);
        // Nothing was made, and the text is still there.
        expect(await (await find(driver, 'namePromptInput')).getText()).assertEqual(typed);
        await driver.pressBack();
        await gone(driver, 'namePromptInput');
        expect(await showsText(driver, typed, 500)).assertFalse();
      });
    }

    it('withoutAnyCoverInksteadLeavesAndLosesNothing', 0, async () => {
      const typed = uniqueName('Unsaved');
      await typeUnsaved(driver, typed);
      // All 5 tries of both covers fail.
      await startWith({ 'applock.test': 'on', 'applock.fail': 'layer,window' });
      await driver.delayMs(2500);
      expect(await inFront(driver)).assertFalse();
      expect(await shows(driver, 'namePromptInput')).assertFalse();
      // Coming back while they still fail doesn't open it either, and nothing unlocks.
      await startWith({});
      await driver.delayMs(2500);
      expect(await inFront(driver)).assertFalse();
      // Once they work again, coming back shows the lock.
      await startWith({ 'applock.fail': '' });
      await find(driver, 'appLockWindow');
      await driver.delayMs(2500);
      expect(await inFront(driver)).assertTrue();
      await lockApp(driver, false);
      expect(await (await find(driver, 'namePromptInput')).getText()).assertEqual(typed);
      await driver.pressBack();
      await gone(driver, 'namePromptInput');
    });

    // Two real windows over each other (full screen, not next to each other), with Lock after 5 minutes. The clock of
    // the times away moves with each start.
    for (const mainFirst of [true, false]) {
      it(`aWindowAwayTooLongLocksAllWhileTheOtherWasUsed_${mainFirst ? 'main' : 'extra'}`, 0, async () => {
        const path = await newNote(driver, 'Two windows');
        const id = uniqueName('lock').replace(' ', '');
        const main = async (minutes: number): Promise<void> =>
          startWith({ 'applock.test': 'timed', 'applock.clock': minutes * MINUTE });
        const extra = async (minutes: number): Promise<void> =>
          startWindow(id, path, { 'applock.test': 'timed', 'applock.clock': minutes * MINUTE });
        const away = mainFirst ? main : extra;
        const used = mainFirst ? extra : main;
        await away(0);
        await driver.delayMs(1500);
        // The control: 4 minutes away while the other one is used.
        await used(0);
        await driver.delayMs(1500);
        await away(4);
        await driver.delayMs(1500);
        expect(await shows(driver, 'appLockWindow')).assertFalse();
        // 6 minutes away, from here.
        await used(4);
        await driver.delayMs(1500);
        await away(10);
        await find(driver, 'appLockWindow');
        // The one that was used until now is locked too.
        await used(10);
        await find(driver, 'appLockWindow');
        // Unlocked: no old time locks it again, in either window.
        await startWith({ 'applock.test': 'off' });
        await gone(driver, 'appLockWindow');
        await extra(0);
        await driver.delayMs(1500);
        expect(await shows(driver, 'appLockWindow')).assertFalse();
        // Its note's tab closes it.
        await driver.pressBack();
        await startWith({ 'applock.test': 'off' });
        await find(driver, 'newButton');
      });
    }

    it('onlyTheExtraWindowComesBackAndLocks', 0, async () => {
      const path = await newNote(driver, 'One window');
      const id = uniqueName('lock').replace(' ', '');
      await startWith({ 'applock.test': 'timed', 'applock.clock': 0 });
      await startWindow(id, path);
      await driver.delayMs(1500);
      await driver.pressHome();
      await driver.delayMs(1500);
      expect(await inFront(driver)).assertFalse();
      await startWindow(id, '', { 'applock.test': 'timed', 'applock.clock': 6 * MINUTE });
      await find(driver, 'appLockWindow');
      expect(await shows(driver, 'noteEditor')).assertFalse();
      await startWith({ 'applock.test': 'off' });
      await gone(driver, 'appLockWindow');
      await find(driver, 'newButton');
    });

    it('backOnTheLockLeavesAndAReturnIsStillLocked', 0, async () => {
      await lockApp(driver, true);
      await driver.pressBack();
      await driver.delayMs(1000);
      expect(await inFront(driver)).assertFalse();
      await startWith({});
      await find(driver, 'appLockWindow');
      expect(await inFront(driver)).assertTrue();
      await lockApp(driver, false);
      await find(driver, 'newButton');
    });

    it('anExportThatTheLockOvertakesWaitsForTheUnlock', 0, async () => {
      await (await find(driver, 'openSettings')).click();
      const scroller = await find(driver, 'settingsScroll');
      const row = await scroller.scrollSearch(ON.id('settingsExportLibrary'));
      expect(row !== null && row !== undefined).assertTrue();
      // The lock comes on at the next check: after the export, right before the save screen opens.
      await startWith({ 'applock.test': 'due' });
      await driver.delayMs(800);
      await row.click();
      await find(driver, 'appLockWindow', 60000);
      await driver.delayMs(1500);
      expect(await shows(driver, 'appLockWindow')).assertTrue();
      expect(await inFront(driver)).assertTrue();
      // After the unlock, the save screen opens. It is the system's own, so a person checks that (step 14 of
      // docs/release/app-lock-harmony-device.md); here it only closes again.
      await startWith({ 'applock.test': 'off' });
      for (let i = 0; i < 4 && !await shows(driver, 'newButton'); i++) {
        await driver.delayMs(2000);
        await driver.pressBack();
      }
      await find(driver, 'newButton');
    });

    it('theQuickNoteOverTheLockShowsNothingElse', 0, async () => {
      // Another note: neither its name nor its text may be found from the quick note.
      const name = uniqueName('CANARY-NAME');
      const text = uniqueName('CANARY-TEXT');
      await (await find(driver, 'newButton')).click();
      await (await find(driver, 'new-note')).click();
      await (await find(driver, 'noteEditor')).inputText(text);
      await (await find(driver, 'noteTitle')).click();
      const title = await find(driver, 'namePromptInput');
      await title.clearText();
      await title.inputText(name);
      await (await find(driver, 'namePromptDone')).click();
      await gone(driver, 'namePromptInput');
      await driver.delayMs(1500);

      await lockApp(driver, true, '', true);
      await startWith({ 'capture': 'note' });
      const input = await find(driver, 'lockedNoteText');
      // The full editor and what it opens aren't there, and neither is the other note, also for a screen reader.
      for (const id of FULL_EDITOR) {
        expect(await shows(driver, id)).assertFalse();
      }
      const typed = uniqueName('Quick');
      // What opens the list of notes in the full editor.
      await input.inputText(`${typed} [[${name.substring(0, 6)}`);
      await driver.delayMs(1500);
      expect(await showsText(driver, name, 500)).assertFalse();
      expect(await showsText(driver, text, 500)).assertFalse();
      expect((await input.getText()).indexOf(typed) >= 0).assertTrue();
      // Back goes to the lock screen, not to the library.
      await driver.pressBack();
      await gone(driver, 'lockedNoteText');
      await find(driver, 'appLockWindow');
      expect(await shows(driver, 'appLockWindowUnlock')).assertTrue();
      expect(await showsText(driver, name, 500)).assertFalse();
      expect(await showsText(driver, text, 500)).assertFalse();
      expect(await showsText(driver, typed, 500)).assertFalse();
      // The control: after the unlock, both are found, so the checks above can fail.
      await lockApp(driver, false);
      expect(await showsText(driver, name)).assertTrue();
      expect(await showsText(driver, text)).assertTrue();
      await (await find(driver, 'noteMore')).click();
      await (await find(driver, 'noteTrash')).click();
      await find(driver, 'newButton');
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
