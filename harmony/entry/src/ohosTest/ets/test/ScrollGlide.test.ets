// SPDX-License-Identifier: GPL-3.0-or-later

// Gate: a finger scrolls, never writes, and a flick glides on after the finger lifts.

import { afterEach, beforeAll, describe, expect, it } from '@ohos/hypium';
import { Driver } from '@kit.TestKit';
import { Rect } from '@ohos.UiTest';
import { addPages, closeEditor, find, newNotebook, pageCounter, startApp } from './GateSupport';

/** The page number in "Page N of M" (any language: the first number). */
function pageOf(counter: string): number {
  const m = counter.match(/\d+/);
  return m === null ? 0 : Number(m[0]);
}

export default function scrollGlideTest() {
  describe('ScrollGlide', () => {
    const driver = Driver.create();
    beforeAll(async () => {
      await startApp(driver);
    });
    afterEach(async () => {
      await closeEditor(driver);
    });

    it('aFingerScrollsWithoutWritingAndAFlickGlidesFurtherThanADrag', 0, async () => {
      const page = await newNotebook(driver);
      const r: Rect = await page.getBounds();
      const x = Math.round((r.left + r.right) / 2);
      const from = r.bottom - 200;
      const to = from - Math.round((r.bottom - r.top) * 0.4);
      // On the one page of a new notebook: a finger drag writes nothing (Undo stays off). Adding pages is
      // a step Undo takes back, so this goes first.
      await driver.swipe(x, from, x, to, 600);
      await driver.delayMs(800);
      expect(await (await find(driver, 'undo')).isEnabled()).assertFalse();
      await addPages(driver, 3);
      await (await find(driver, 'stripPage-0')).click();
      await driver.delayMs(500);
      expect(pageOf(await pageCounter(driver))).assertEqual(1);
      // A slow drag moves the page by the finger's way only.
      await driver.swipe(x, from, x, to, 300);
      await driver.delayMs(1200);
      const afterDrag = pageOf(await pageCounter(driver));
      // A flick of the same way glides on.
      await driver.swipe(x, from, x, to, 6000);
      await driver.delayMs(1500);
      const afterFlick = pageOf(await pageCounter(driver));
      // The flick, the same way as the drag, went further than the drag did.
      expect(afterFlick - afterDrag > afterDrag - 1).assertTrue();
    });
  });
}
