// SPDX-License-Identifier: GPL-3.0-or-later

// Phase 4, flow 3 (Markdown) on HarmonyOS, as Android's MarkdownFlowTest walks it, in English and in Arabic: New ›
// Note opens the note in Simple (decision 10A) → More names the editor "Editor: Simple" → Note info's Graph tab says
// "No links yet" → the title renames the note and keeps it open → More › Move to Trash closes it, and the library no
// longer lists it. HarmonyOS differences: New › Note opens an "Untitled" note at once (no name prompt), Note info
// has Info and Graph tabs (the links are on the Graph), a rename says so only when links were updated, and toasts only
// inform (no Undo; the note waits in the Trash). Each walk works in a folder of its own and puts it in the Trash at the
// end. A device test: tools/gate/run-harmony.sh, under "Before release".

import { afterAll, afterEach, describe, expect, it } from '@ohos/hypium';
import { Driver } from '@kit.TestKit';
import {
  appStringIn, find, FLOW_LANGUAGES, gone, newFolder, openAllNotes, shows, showsText, startApp, toLibraryRoot,
  trashItem, uniqueName
} from './GateSupport';

export default function markdownFlowTest() {
  describe('MarkdownFlow', () => {
    const driver = Driver.create();
    let folder = '';
    afterEach(async () => {
      await toLibraryRoot(driver);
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
      it(`aNewNoteOpensInSimpleIsRenamedAndGoesToTheTrash_${lang}`, 0, async () => {
        await startApp(driver, lang);
        await openAllNotes(driver);
        folder = uniqueName('Waves');
        await newFolder(driver, folder);

        // New › Note opens the note in Simple: the Simple bar with Bold, no format bar.
        await (await find(driver, 'newButton')).click();
        await (await find(driver, 'new-note')).click();
        await find(driver, 'noteEditor');
        await find(driver, 'simpleBar');
        expect(await shows(driver, 'simple-bold')).assertTrue();
        expect(await shows(driver, 'formatBar')).assertFalse();
        const untitled = await appStringIn('untitled_note', lang);
        expect(await (await find(driver, 'noteTitle')).getText()).assertEqual(untitled);

        // More names the editor and offers the other one.
        await (await find(driver, 'noteMore')).click();
        await find(driver, 'editorMode');
        expect(await showsText(driver, await appStringIn('md_editor_simple', lang))).assertTrue();
        await driver.pressBack();
        await gone(driver, 'editorMode');

        // Note info: a new note links to nothing yet, which the Graph tab says.
        await (await find(driver, 'noteInfoButton')).click();
        await (await find(driver, 'infoTab-graph')).click();
        await find(driver, 'graphEmpty');
        expect(await showsText(driver, await appStringIn('graph_no_links', lang))).assertTrue();
        if (await shows(driver, 'infoClose')) {
          await (await find(driver, 'infoClose')).click();
        } else {
          await driver.pressBack();
        }
        await gone(driver, 'graphEmpty');

        // The title renames the note; it stays open under its new name.
        const name = uniqueName('Tides');
        await (await find(driver, 'noteTitle')).click();
        const input = await find(driver, 'namePromptInput');
        await input.clearText();
        await input.inputText(name);
        await (await find(driver, 'namePromptDone')).click();
        await gone(driver, 'namePromptInput');
        expect(await (await find(driver, 'noteTitle')).getText()).assertEqual(name);
        expect(await shows(driver, 'noteEditor')).assertTrue();

        // More › Move to Trash says so, closes the note and takes it out of the folder.
        await (await find(driver, 'noteMore')).click();
        await (await find(driver, 'noteTrash')).click();
        expect(await showsText(driver, await appStringIn('toast_moved_to_trash', lang))).assertTrue();
        await gone(driver, 'noteEditor');
        await find(driver, 'newButton');
        expect(await shows(driver, `item-${folder}/${name}.md`)).assertFalse();
      });
    }
  });
}
