// SPDX-License-Identifier: GPL-3.0-or-later

// Phase 4, flow 6 (Flashcards) on HarmonyOS, the prototype's main path (`f6_new_card`, `f6_study`, `f6_study_done`) as
// Android's FlashcardsFlowTest walks it, in English and in Arabic: Study → + New flashcard → a question and its answer
// → the card is added → Start → Show answer → Good, until the summary → Done, and nothing waits any more. On the
// device's own library: cards waiting from before are studied along (Good), so "All done for today" holds at the end.
// A device test: tools/gate/run-harmony.sh, under "Before release".

import { afterAll, afterEach, describe, expect, it } from '@ohos/hypium';
import { Driver } from '@kit.TestKit';
import {
  appStringIn, find, FLOW_LANGUAGES, gone, openAllNotes, openPlace, shows, startApp, uniqueName
} from './GateSupport';

export default function flashcardsFlowTest() {
  describe('FlashcardsFlow', () => {
    const driver = Driver.create();
    afterEach(async () => {
      for (let i = 0; i < 3 && (await shows(driver, 'studySession') || await shows(driver, 'newCardSheet')); i++) {
        await driver.pressBack();
        await driver.delayMs(400);
      }
      await openAllNotes(driver);
    });
    afterAll(async () => {
      // The device's language again.
      await startApp(driver, 'system');
    });

    for (const lang of FLOW_LANGUAGES) {
      it(`aNewCardIsStudiedAndTheDayIsDone_${lang}`, 0, async () => {
        await startApp(driver, lang);
        await openPlace(driver, 'study');
        await find(driver, 'studyScreen');

        // + in the title bar opens New flashcard on its question.
        await (await find(driver, 'studyNewCard')).click();
        await find(driver, 'newCardSheet');
        const question = uniqueName('What sets a pendulum\'s period?');
        await (await find(driver, 'newCardFront')).inputText(question);
        await (await find(driver, 'newCardBack')).inputText('Its length');
        // Simple adds and stays for the next card, then Done; Advanced saves and closes. The last choice is kept.
        if (await shows(driver, 'newCardAdd')) {
          await (await find(driver, 'newCardAdd')).click();
          await find(driver, 'newCardCount');
          await (await find(driver, 'newCardDone')).click();
        } else {
          await (await find(driver, 'newCardSave')).click();
        }
        await gone(driver, 'newCardSheet');

        // The card waits; Start studies it.
        await (await find(driver, 'studyStart')).click();
        await find(driver, 'studySession');
        // Good; a new card comes back for its learning steps until it is learned, then the summary follows.
        for (let i = 0; i < 60 && !await shows(driver, 'studySummary'); i++) {
          await (await find(driver, 'studyFlip')).click();
          await (await find(driver, 'studyRate3')).click();
          await driver.delayMs(500);
        }

        // The last card: the summary, then Done back to Study, where nothing waits.
        await find(driver, 'studySummary');
        await (await find(driver, 'studyDone')).click();
        await gone(driver, 'studySession');
        const today = await find(driver, 'studyToday');
        expect(await shows(driver, 'studyStart')).assertFalse();
        expect(await today.getText()).assertEqual(await appStringIn('study_all_done', lang));
      });
    }
  });
}
