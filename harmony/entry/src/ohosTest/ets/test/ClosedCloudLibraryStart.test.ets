// SPDX-License-Identifier: GPL-3.0-or-later

// Run ClosedCloudLibraryStart on its own in a fresh process. In a test profile, pick a folder
// as the library and make that folder unavailable before starting this class.
import { describe, expect, it } from '@ohos/hypium';
import { Component, Driver, UIElementInfo } from '@kit.TestKit';
import { appString, BUNDLE, find, gone, openSettings, sendToApp, settingsRow } from './GateSupport';

async function clickAndReadFirstToast(driver: Driver, button: Component): Promise<string> {
  const observer = driver.createUIEventObserver();
  let toast = '';
  observer.once('toastShow', (error, info: UIElementInfo) => {
    if (!error && info.bundleName === BUNDLE) {
      toast = info.text;
    }
  });
  await button.click();
  for (let elapsed = 0; toast.length === 0 && elapsed < 4000; elapsed += 100) {
    await driver.delayMs(100);
  }
  return toast;
}

export default function closedCloudLibraryStartTest() {
  describe('ClosedCloudLibraryStart', () => {
    it('usingTheTabletLibraryShowsItsConfirmationThenReturnShowsTheLocalizedFailure', 0, async () => {
      const driver = Driver.create();
      const confirmation = await appString('library_tablet_open');
      const lost = await appString('loc_lost');
      await sendToApp(driver, { 'ui.language': 'system' });
      await find(driver, 'libraryClosed');
      const tablet = await find(driver, 'libraryUseTablet');
      expect(await clickAndReadFirstToast(driver, tablet)).assertEqual(confirmation);
      await find(driver, 'newButton');
      await gone(driver, 'libraryClosed');

      await openSettings(driver, 'general');
      await (await settingsRow(driver, 'settingsLocation')).click();
      const backToFolder = await find(driver, 'locationGoBackFolder');
      expect(await clickAndReadFirstToast(driver, backToFolder)).assertEqual(lost);
    });
  });
}
