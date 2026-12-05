// SPDX-License-Identifier: GPL-3.0-or-later

// STUB-1: the app starts while its library can't be opened. It must not crash, it shows only that the library
// couldn't be opened, and Try again opens it. Run this class on its own in a fresh process
// (tools/gate/run-harmony.sh -s class ClosedLibraryStart), because the library is opened once per process.
// Debug builds only: `library.failOpen` makes the next open fail.

import { describe, expect, it } from '@ohos/hypium';
import { KeyCode } from '@kit.InputKit';
import { Driver } from '@kit.TestKit';
import { find, gone, sendToApp, shows } from './GateSupport';

export default function closedLibraryStartTest() {
  describe('ClosedLibraryStart', () => {
    it('aLibraryThatCannotOpenShowsOnlyThatAndTryAgainOpensIt', 0, async () => {
      const driver = Driver.create();
      await sendToApp(driver, { 'library.failOpen': '1' });
      // The closed screen, and nothing of the library: no sample notes, no other library.
      await find(driver, 'libraryClosed');
      expect(await shows(driver, 'librarySearch')).assertFalse();
      expect(await shows(driver, 'newButton')).assertFalse();
      await driver.triggerCombineKeys(KeyCode.KEYCODE_CTRL_LEFT, KeyCode.KEYCODE_O);
      await find(driver, 'libraryTryAgain');
      expect(await shows(driver, 'switcherField')).assertFalse();
      // Try again: the next open works, and the library shows.
      const again = await find(driver, 'libraryTryAgain');
      await again.click();
      await driver.delayMs(1500);
      expect(await shows(driver, 'libraryClosed')).assertFalse();
      // The New button is in both layouts. The library search control is only in the tablet title bar.
      expect(await shows(driver, 'libraryTryAgain')).assertFalse();
      await find(driver, 'newButton');
      await driver.triggerCombineKeys(KeyCode.KEYCODE_CTRL_LEFT, KeyCode.KEYCODE_O);
      await find(driver, 'switcherField');
      await driver.pressBack();
      await gone(driver, 'switcherField');
    });
  });
}
