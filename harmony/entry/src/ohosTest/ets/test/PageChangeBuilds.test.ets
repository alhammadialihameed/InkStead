// SPDX-License-Identifier: GPL-3.0-or-later

// Gate: turning pages while scrolling builds nothing again around the page. The editor (debug builds)
// counts how often the page strip and the overview take in the page list (EditorBuilds); a page change
// may move the strip's highlight but must not hand them the list again.

import { afterEach, beforeAll, describe, expect, it } from '@ohos/hypium';
import { Driver } from '@kit.TestKit';
import { Rect } from '@ohos.UiTest';
import { addPages, closeEditor, editorBuilds, find, newNotebook, startApp } from './GateSupport';

export default function pageChangeBuildsTest() {
  describe('PageChangeBuilds', () => {
    const driver = Driver.create();
    beforeAll(async () => {
      await startApp(driver);
    });
    afterEach(async () => {
      await closeEditor(driver);
    });

    it('scrollingThroughPagesHandsThePageListToNothingAgain', 0, async () => {
      const page = await newNotebook(driver);
      await addPages(driver, 3);
      await (await find(driver, 'stripPage-0')).click();
      await driver.delayMs(800);
      const before = await editorBuilds(driver);
      // A debug build counts; a release build has no counter and the test says so.
      expect(await (await find(driver, 'editorBuilds')).getText() !== undefined).assertTrue();
      const r: Rect = await page.getBounds();
      const x = Math.round((r.left + r.right) / 2);
      for (let i = 0; i < 3; i++) {
        await driver.swipe(x, r.bottom - 200, x, r.top + 200, 4000);
        await driver.delayMs(1200);
      }
      const after = await editorBuilds(driver);
      expect(after.get('pageStripPages') ?? 0).assertEqual(before.get('pageStripPages') ?? 0);
      expect(after.get('pageOverviewPages') ?? 0).assertEqual(before.get('pageOverviewPages') ?? 0);
    });
  });
}
