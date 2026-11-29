// SPDX-License-Identifier: GPL-3.0-or-later

// Phase 4, flow 5 (Recording) on HarmonyOS, the prototype's main path as Android's RecordingInkFlowTest and Apple's
// Flow5E2E walk it, in English and in Arabic: in a new notebook, Record → (the microphone prompt, Allow) → write while
// it records → Stop → the player → the transcript. HarmonyOS differences: the first recording says so with a toast
// (no Start question), Stop may ask whether to transcribe (Not now here), the player is the capsule above the pen
// tray, and the transcript is a panel beside the page on a tablet and in the recordings sheet on a phone. A device's
// room may be quiet, so the transcript's words are not checked. Each walk makes its notebook in a folder of its own and
// puts the folder in the Trash at the end. A device test: tools/gate/run-harmony.sh, under "Before release".

import { afterAll, afterEach, describe, expect, it } from '@ohos/hypium';
import { Driver } from '@kit.TestKit';
import {
  allowSystemPrompt, closeEditor, find, FLOW_LANGUAGES, gone, newFolder, openAllNotes, shows, startApp, tapAppText,
  trashItem, uniqueName, writeStroke
} from './GateSupport';

/** Recording: the bar under the title bar on a phone, the red capsule in the title bar beside the side bar. */
async function recording(driver: Driver): Promise<boolean> {
  return await shows(driver, 'recordingBar') || await shows(driver, 'recordingCapsule');
}

export default function recordingFlowTest() {
  describe('RecordingFlow', () => {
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
      it(`recordWriteStopThenTheTranscript_${lang}`, 0, async () => {
        await startApp(driver, lang);
        await openAllNotes(driver);
        folder = uniqueName('Lecture');
        await newFolder(driver, folder);
        await (await find(driver, 'newButton')).click();
        await (await find(driver, 'new-notebook')).click();
        const page = await find(driver, 'pageCanvas');

        // Record is in the bar's Insert group, in More on a phone.
        if (await shows(driver, 'audioRecord')) {
          await (await find(driver, 'audioRecord')).click();
        } else {
          await (await find(driver, 'editorMore')).click();
          await (await find(driver, 'moreRecord')).click();
        }
        await allowSystemPrompt(driver);
        for (let waited = 0; waited < 8000 && !await recording(driver); waited += 400) {
          await driver.delayMs(400);
        }
        expect(await recording(driver)).assertTrue();

        // Written while it records: the stroke is timed against the recording.
        await writeStroke(driver, page);
        await driver.delayMs(1500);

        // Stop is in the bar on a phone; beside the side bar the title bar's capsule opens the card that has it.
        if (await shows(driver, 'recordingStop')) {
          await (await find(driver, 'recordingStop')).click();
        } else {
          await (await find(driver, 'recordingCapsule')).click();
          await (await find(driver, 'capsule-stop')).click();
        }
        // With "when to transcribe" on Ask, Stop asks first; the transcript opens on its own below.
        await tapAppText(driver, 'speech_ask_not_now', lang);
        await gone(driver, 'recordingBar');
        await gone(driver, 'recordingCapsule');

        // The recording plays from the player capsule above the pen tray (or its Show player pill).
        await driver.delayMs(800);
        if (!await shows(driver, 'playerCapsule') && await shows(driver, 'showPlayer')) {
          await (await find(driver, 'showPlayer')).click();
        }
        await find(driver, 'playerCapsule');

        // The transcript: its panel beside the page, or the recordings sheet on a phone.
        if (await shows(driver, 'transcriptButton')) {
          await (await find(driver, 'transcriptButton')).click();
          await find(driver, 'transcriptPanel');
          expect(await shows(driver, 'transcriptClose')).assertTrue();
          await (await find(driver, 'transcriptClose')).click();
          await gone(driver, 'transcriptPanel');
        } else {
          await (await find(driver, 'editorMore')).click();
          await (await find(driver, 'moreRecordings')).click();
          await driver.delayMs(600);
          // The sheet's player; the transcript, or what stands in its place on this device, is under the recording.
          expect(await shows(driver, 'toggle')).assertTrue();
          await driver.pressBack();
        }
      });
    }
  });
}
