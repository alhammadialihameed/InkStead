// SPDX-License-Identifier: GPL-3.0-or-later

// Phase 4, flows 7 (Sync) and 14 (Smart notes) on HarmonyOS, their prototypes' main paths as Android's
// SyncSmartNotesFlowTest walks them, in English and in Arabic. Flow 7: Settings › Sync and devices › Sync → your own
// server (an address nobody answers: turning on returns at once and registers in the background) → Turn on sync → the
// recovery code → I saved it → the status → Add device → the pairing sheet (the QR code, and the six words where this
// core offers them; with the native core and no server the sheet says pairing waits for the setup) → Turn off sync,
// which leaves the device as it was. A device where sync is already on is left alone. Flow 14: Settings › Audio and
// AI → AI features on → Ask about your notes is offered → AI features as they were. Choosing an engine, the next
// step, needs a model, a server or a key. A device test: tools/gate/run-harmony.sh, under "Before release".

import { afterAll, afterEach, describe, expect, it } from '@ohos/hypium';
import { Driver } from '@kit.TestKit';
import {
  closeSettings, find, FLOW_LANGUAGES, gone, openSettings, settingsRow, shows, startApp, tapAppText
} from './GateSupport';

export default function syncSmartNotesFlowTest() {
  describe('SyncSmartNotesFlow', () => {
    const driver = Driver.create();
    afterEach(async () => {
      for (let i = 0; i < 2 && await shows(driver, 'syncBack'); i++) {
        await (await find(driver, 'syncBack')).click();
        await driver.delayMs(400);
      }
      await closeSettings(driver);
    });
    afterAll(async () => {
      // The device's language again.
      await startApp(driver, 'system');
    });

    for (const lang of FLOW_LANGUAGES) {
      it(`turnOnSyncThenAddADevice_${lang}`, 0, async () => {
        await startApp(driver, lang);
        await openSettings(driver, 'sync');
        await (await settingsRow(driver, 'settingsSync')).click();
        await find(driver, 'syncBack');
        await driver.delayMs(500);
        if (await shows(driver, 'syncStatus')) {
          // This device syncs already: the test leaves its sync alone.
          return;
        }

        // Your own server: an address and this device's name, then Turn on.
        if (await shows(driver, 'syncMethod-server')) {
          await (await find(driver, 'syncMethod-server')).click();
        }
        const server = await find(driver, 'syncServer');
        await server.clearText();
        await server.inputText('sync.example.org');
        const device = await find(driver, 'syncDeviceName');
        if ((await device.getText()).trim().length === 0) {
          await device.inputText('Test tablet');
        }
        const turnOn = await find(driver, 'syncTurnOn');
        expect(await turnOn.isEnabled()).assertTrue();
        await turnOn.click();

        // The recovery code first, then the status with a way to turn it off.
        await find(driver, 'recoveryCode', 20000);
        await (await find(driver, 'recoverySaved')).click();
        await find(driver, 'syncStatus');
        expect(await shows(driver, 'syncTurnOff')).assertTrue();

        // Add device: the pairing sheet; the QR code and the six words where this core can pair without the server.
        await (await find(driver, 'syncAddDevice')).click();
        await driver.delayMs(1500);
        expect(await shows(driver, 'pairQr') || await shows(driver, 'pairDone')).assertTrue();
        if (await shows(driver, 'pairToggle')) {
          await (await find(driver, 'pairToggle')).click();
          await find(driver, 'pairWords');
        }
        if (await shows(driver, 'pairDone')) {
          await (await find(driver, 'pairDone')).click();
        } else {
          await driver.pressBack();
        }
        await driver.delayMs(500);

        // Turn off sync, after its question: the device is as it was.
        await (await find(driver, 'syncTurnOff')).click();
        expect(await tapAppText(driver, 'turn_off_sync', lang)).assertTrue();
        await gone(driver, 'syncStatus');
        expect(await shows(driver, 'syncTurnOn')).assertTrue();
      });

      it(`aiFeaturesOfferAskAboutYourNotes_${lang}`, 0, async () => {
        await startApp(driver, lang);
        await openSettings(driver, 'audio');
        const ai = await settingsRow(driver, 'aiFeaturesSwitch');
        const wasOn = await ai.isChecked();
        if (!wasOn) {
          await ai.click();
          await driver.delayMs(500);
        }
        expect(await (await find(driver, 'aiFeaturesSwitch')).isChecked()).assertTrue();
        // Ask about your notes is offered, with its own switch.
        await settingsRow(driver, 'aiFeature-ask');
        if (!wasOn) {
          await (await settingsRow(driver, 'aiFeaturesSwitch')).click();
          await driver.delayMs(400);
          expect(await (await find(driver, 'aiFeaturesSwitch')).isChecked()).assertFalse();
        }
      });
    }
  });
}
