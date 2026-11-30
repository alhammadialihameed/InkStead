// SPDX-License-Identifier: GPL-3.0-or-later

// Phase 4, flows 9 (Tasks) and 13 (Other: Trash) on HarmonyOS, their prototypes' main paths as Android's
// TasksTrashFlowTest and Apple's testFlow9 and testFlow13 walk them, in English and in Arabic. Flow 9: Tasks → New task
// → a name → Add task → the task is listed → its box ticks it off. Flow 13: a new note → More › Move to Trash → the
// Trash lists it → Restore → its folder lists it again. A device test: tools/gate/run-harmony.sh, under "Before
// release".

import { afterAll, afterEach, describe, expect, it } from '@ohos/hypium';
import { Driver } from '@kit.TestKit';
import {
  find, FLOW_LANGUAGES, gone, newFolder, openAllNotes, openPlace, shows, startApp, trashItem, uniqueName
} from './GateSupport';

/** The Trash: the last row of the Notes home on a phone, the last place in the side bar beside it. */
async function openTrash(driver: Driver): Promise<void> {
  if (await shows(driver, 'nav-trash')) {
    await openPlace(driver, 'trash');
  } else {
    await openAllNotes(driver);
    await (await find(driver, 'placeBack')).click();
    await (await find(driver, 'home-trash')).click();
  }
  await driver.delayMs(400);
}

export default function tasksTrashFlowTest() {
  describe('TasksTrashFlow', () => {
    const driver = Driver.create();
    let folder = '';
    afterEach(async () => {
      await openAllNotes(driver);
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
      it(`aNewTaskIsListedAndTicked_${lang}`, 0, async () => {
        await startApp(driver, lang);
        await openPlace(driver, 'tasks');
        await find(driver, 'tasksSubtitle');

        // New task: a name, due today, Add task.
        await (await find(driver, 'newTask')).click();
        const name = uniqueName('Buy graph paper');
        await (await find(driver, 'newTaskText')).inputText(name);
        await (await find(driver, 'addTask')).click();
        await gone(driver, 'newTaskText');

        // The row's box is a checkbox named after the task; a tap ticks it off.
        const box = await find(driver, `task-${name}`);
        expect(await box.isChecked()).assertFalse();
        await box.click();
        await driver.delayMs(600);
        // Ticked, or gone from the list where done tasks are hidden.
        expect(!await shows(driver, `task-${name}`) || await (await find(driver, `task-${name}`)).isChecked())
          .assertTrue();
      });

      it(`aNoteMovedToTheTrashIsRestored_${lang}`, 0, async () => {
        await startApp(driver, lang);
        await openAllNotes(driver);
        folder = uniqueName('Lab');
        await newFolder(driver, folder);
        await (await find(driver, 'newButton')).click();
        await (await find(driver, 'new-note')).click();
        await find(driver, 'noteEditor');
        // A name of its own (the title renames it), so the Trash's row is this note's.
        const name = uniqueName('Lab notes');
        await (await find(driver, 'noteTitle')).click();
        const input = await find(driver, 'namePromptInput');
        await input.clearText();
        await input.inputText(name);
        await (await find(driver, 'namePromptDone')).click();
        await gone(driver, 'namePromptInput');
        const note = `${name}.md`;

        // More › Move to Trash closes the note.
        await (await find(driver, 'noteMore')).click();
        await (await find(driver, 'noteTrash')).click();
        await gone(driver, 'noteEditor');
        await find(driver, 'newButton');
        expect(await shows(driver, `item-${folder}/${note}`)).assertFalse();

        // The Trash lists it; Restore takes it back to its folder.
        await openTrash(driver);
        await find(driver, 'trashList');
        // The Trash names items as the library does, without the extension.
        await find(driver, `trash-${name}`);
        await (await find(driver, `restore-${name}`)).click();
        await gone(driver, `trash-${name}`);
        await openAllNotes(driver);
        await (await find(driver, `item-${folder}`)).click();
        await find(driver, `item-${folder}/${note}`);
      });
    }
  });
}
