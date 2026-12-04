// SPDX-License-Identifier: GPL-3.0-or-later

// Run ClosedCloudLibraryStart on its own in a fresh process. In a test profile, pick a folder
// as the library and make that folder unavailable before starting this class.
import { describe, expect, it } from '@ohos/hypium';
import { Driver, UIElementInfo } from '@kit.TestKit';
import { appString, BUNDLE, find, gone, openSettings, sendToApp } from './GateSupport';

export default function closedCloudLibraryStartTest() {
  describe('ClosedCloudLibraryStart', () => {
    it('usingTheTabletLibraryShowsOnlyItsConfirmation', 0, async () => {
      const driver = Driver.create();
      const confirmation = await appString('library_tablet_open');
      const observer = driver.createUIEventObserver();
      const toasts: string[] = [];
      await sendToApp(driver, { 'ui.language': 'system' });
      await find(driver, 'libraryClosed');
      const tablet = await find(driver, 'libraryUseTablet');
      observer.once('toastShow', (error, info: UIElementInfo) => {
        if (!error && info.bundleName === BUNDLE) {
          toasts.push(info.text);
        }
      });
      await tablet.click();
      await find(driver, 'newButton');
      await gone(driver, 'libraryClosed');
      expect(toasts.join()).assertEqual(confirmation);
    });

    it('returnToTheUnavailableFolderUsesTheLocalizedMessage', 0, async () => {
      const driver = Driver.create();
      const lost = await appString('loc_lost');
      await openSettings(driver, 'general');
      await (await find(driver, 'settingsLocation')).click();
      const backToFolder = await find(driver, 'locationGoBackFolder');
      const observer = driver.createUIEventObserver();
      const toasts: string[] = [];
      observer.once('toastShow', (error, info: UIElementInfo) => {
        if (!error && info.bundleName === BUNDLE) {
          toasts.push(info.text);
        }
      });
      await backToFolder.click();
      for (let elapsed = 0; toasts.length === 0 && elapsed < 4000; elapsed += 100) {
        await driver.delayMs(100);
      }
      expect(toasts.join()).assertEqual(lost);
    });
  });
}
