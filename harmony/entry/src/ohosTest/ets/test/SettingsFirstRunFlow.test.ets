// SPDX-License-Identifier: GPL-3.0-or-later

// Phase 4, flows 8 (Settings) and 11 (Onboarding) on HarmonyOS, their prototypes' main paths as Android's
// SettingsFirstRunFlowTest walks them, in English and in Arabic. Flow 8: Settings › Privacy has App lock, and Preview
// lock screen shows the lock screen until Back (turning the lock on asks the system's PIN or face check, which UiTest
// can't answer). Flow 11: the first run from Welcome to the library, brought back with Settings › General › Start the
// welcome tour again: Start → On this device → Continue → Right hand → Continue → sync: Not now → the library. The
// writing hand stays Right afterwards; Continue on the hand step is enabled from the start once a hand was ever chosen.
// A device test: tools/gate/run-harmony.sh, under "Before release".

import { afterAll, afterEach, describe, expect, it } from '@ohos/hypium';
import { Driver } from '@kit.TestKit';
import {
  appStringIn, closeSettings, find, FLOW_LANGUAGES, gone, openSettings, settingsRow, shows, startApp
} from './GateSupport';

export default function settingsFirstRunFlowTest() {
  describe('SettingsFirstRunFlow', () => {
    const driver = Driver.create();
    afterEach(async () => {
      await closeSettings(driver);
    });
    afterAll(async () => {
      // The device's language again.
      await startApp(driver, 'system');
    });

    for (const lang of FLOW_LANGUAGES) {
      it(`privacyHasAppLockAndPreviewsTheLockScreen_${lang}`, 0, async () => {
        await startApp(driver, lang);
        await openSettings(driver, 'privacy');
        // App lock leads the Privacy page.
        expect((await (await settingsRow(driver, 'appLockToggle')).getDescription()).length > 0).assertTrue();
        await (await settingsRow(driver, 'settingsLockPreview')).click();
        await find(driver, 'lockPreview');
        expect(await shows(driver, 'appLockScreen')).assertTrue();
        await (await find(driver, 'lockPreviewBack')).click();
        await gone(driver, 'lockPreview');
        await find(driver, 'settingsPage-privacy');
        expect(await shows(driver, 'settingsLockPreview')).assertTrue();
      });

      it(`theFirstRunFromWelcomeToTheLibrary_${lang}`, 0, async () => {
        await startApp(driver, lang);
        await openSettings(driver, 'general');
        await (await settingsRow(driver, 'settingsWelcome')).click();

        // Welcome: the promises, then Start.
        await find(driver, 'onboarding');
        expect(await shows(driver, 'onboardingPromises')).assertTrue();
        await (await find(driver, 'onboardingStart')).click();

        // Where the notes live: this device is the recommended answer; Back is there from here on.
        await find(driver, 'onboarding-device');
        expect(await shows(driver, 'onboardingBack')).assertTrue();
        await (await find(driver, 'onboarding-device')).click();
        await (await find(driver, 'onboardingNext')).click();

        // Which hand writes: Continue with a hand chosen.
        await (await find(driver, 'hand-right')).click();
        const next = await find(driver, 'handContinue');
        expect(await next.isEnabled()).assertTrue();
        await next.click();

        // A library is asked about sync; Not now goes to the library.
        await find(driver, 'onboardingSync');
        const skip = await find(driver, 'onboardingSkip');
        expect(await skip.getText()).assertEqual(await appStringIn('onb_not_now', lang));
        await skip.click();
        await gone(driver, 'onboarding');
        await find(driver, 'newButton');
      });
    }
  });
}
