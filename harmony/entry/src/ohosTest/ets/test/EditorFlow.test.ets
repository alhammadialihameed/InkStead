// SPDX-License-Identifier: GPL-3.0-or-later

// Phase 4, flow 2 (Editor) on HarmonyOS, as Android's PageFlowTest and Apple's testFlow2EditorWriteIsSavedAcrossALaunch
// walk it, in English and in Arabic: New › Notebook → a stroke (Undo comes on) → Back saves it → the notebook opens
// again with its stroke → two more pages → scrolling on comes to rest on the next page, with the page number showing
// while the flow moves → side by side, a swipe turns the page in the reading direction (to the right in an Arabic
// notebook). Each walk makes its notebook in a folder of its own, so the notebook's name is known, and puts the folder
// in the Trash at the end. A device test: tools/gate/run-harmony.sh, under "Before release".

import { afterAll, afterEach, describe, expect, it } from '@ohos/hypium';
import { Driver } from '@kit.TestKit';
import { Rect } from '@ohos.UiTest';
import {
  addPages, appStringIn, closeEditor, editorBuilds, find, firstNumber, FLOW_LANGUAGES, newFolder, openAllNotes,
  pageCounter, shows, startApp, trashItem, uniqueName, writeStroke
} from './GateSupport';

/** Swipes across the page from `from` to `to` (fractions of its width and height), then waits for it to rest. */
async function swipeOnPage(driver: Driver, fromX: number, fromY: number, toX: number, toY: number,
  speed: number = 600): Promise<boolean> {
  const r: Rect = await (await find(driver, 'pageCanvas')).getBounds();
  const w = r.right - r.left;
  const h = r.bottom - r.top;
  await driver.swipe(r.left + Math.round(w * fromX), r.top + Math.round(h * fromY), r.left + Math.round(w * toX),
    r.top + Math.round(h * toY), speed);
  // The page number shows while the flow moves (PAG-09).
  const moving = await shows(driver, 'flowPageNumber');
  await driver.delayMs(900);
  return moving;
}

/** Closes what is still open over the page (More's menu or sheet, Notebook settings) with Back, and only that. */
async function closeOverPage(driver: Driver, openId: string): Promise<void> {
  for (let i = 0; i < 2 && (await shows(driver, 'moreMenu') || await shows(driver, 'moreSheet') ||
    await shows(driver, openId)); i++) {
    await driver.pressBack();
    await driver.delayMs(400);
  }
}

async function page(driver: Driver): Promise<number> {
  return firstNumber(await pageCounter(driver));
}

/** The open page's strokes, from the debug build's readout (EditorBuilds); -1 in a release build. */
async function pageStrokes(driver: Driver): Promise<number> {
  return (await editorBuilds(driver)).get('pageStrokes') ?? -1;
}

/** The editor's More, then the row `id` (a switch or a sheet); false, with More closed, when it has no such row. */
async function moreRow(driver: Driver, id: string): Promise<boolean> {
  await (await find(driver, 'editorMore')).click();
  await driver.delayMs(400);
  if (!await shows(driver, id)) {
    await driver.pressBack();
    return false;
  }
  await (await find(driver, id)).click();
  await driver.delayMs(400);
  return true;
}

export default function editorFlowTest() {
  describe('EditorFlow', () => {
    const driver = Driver.create();
    let folder = '';
    afterEach(async () => {
      await closeEditor(driver);
      if (folder.length > 0) {
        await trashItem(driver, folder);
        folder = '';
      }
    });
    afterAll(async () => {
      // The device's language again.
      await startApp(driver, 'system');
    });

    for (const lang of FLOW_LANGUAGES) {
      it(`aStrokeIsSavedAndThePagesFlowInTheReadingDirection_${lang}`, 0, async () => {
        await startApp(driver, lang);
        await openAllNotes(driver);
        folder = uniqueName('Mechanics');
        await newFolder(driver, folder);
        await (await find(driver, 'newButton')).click();
        await (await find(driver, 'new-notebook')).click();
        const canvas = await find(driver, 'pageCanvas');

        // A stroke lands: Undo comes on.
        const before = await pageStrokes(driver);
        await writeStroke(driver, canvas);
        await driver.delayMs(500);
        expect(await (await find(driver, 'undo')).isEnabled()).assertTrue();
        if (before >= 0) {
          expect(await pageStrokes(driver)).assertEqual(before + 1);
        }

        // Back saves it; the notebook opens again from its folder with the stroke on its page.
        await (await find(driver, 'editorBack')).click();
        const name = `${await appStringIn('untitled_notebook', lang)}.ink`;
        await (await find(driver, `item-${folder}/${name}`)).click();
        await find(driver, 'pageCanvas');
        await driver.delayMs(500);
        if (before >= 0) {
          expect(await pageStrokes(driver)).assertEqual(1);
        }

        // Two more pages; from the first, scrolling on comes to rest on the second, and writes nothing.
        await addPages(driver, 2);
        await (await find(driver, 'stripPage-0')).click();
        await driver.delayMs(600);
        expect(await page(driver)).assertEqual(1);
        let numberShowed = false;
        for (let attempt = 0; attempt < 10 && await page(driver) === 1; attempt++) {
          numberShowed = await swipeOnPage(driver, 0.5, 0.75, 0.5, 0.2) || numberShowed;
        }
        expect(await page(driver)).assertEqual(2);
        expect(numberShowed).assertTrue();

        // Side by side (More › Horizontal, with the core's canvas): a swipe to the left turns to the next page, to the
        // right back again.
        if (!await moreRow(driver, 'pageFlow')) {
          return;
        }
        await closeOverPage(driver, 'pageFlow');
        await (await find(driver, 'stripPage-0')).click();
        await driver.delayMs(600);
        await swipeOnPage(driver, 0.8, 0.5, 0.3, 0.5, 2000);
        expect(await page(driver)).assertEqual(2);
        await swipeOnPage(driver, 0.2, 0.5, 0.7, 0.5, 2000);
        expect(await page(driver)).assertEqual(1);

        if (lang === 'ar') {
          // An Arabic notebook (Notebook settings › right to left): the next page is on the left, so a swipe to the
          // right turns to it.
          expect(await moreRow(driver, 'notebookSettings')).assertTrue();
          await (await find(driver, 'direction-rtl')).click();
          await driver.delayMs(300);
          await closeOverPage(driver, 'direction-rtl');
          await swipeOnPage(driver, 0.2, 0.5, 0.7, 0.5, 2000);
          expect(await page(driver)).assertEqual(2);
        }
      });
    }
  });
}
