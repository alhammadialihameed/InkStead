// SPDX-License-Identifier: GPL-3.0-or-later

// The flow 3 owner-kept rows on HarmonyOS (docs/release/owner-kept-rows.md), each used once in a new note: Insert ›
// Embed a note or file, Callout › Foldable, More › Save as a template (and the gallery's Start blank), the graph's
// three kind filters, a built-in template, Present's split, Block options (line numbers, and a Dataview query made a
// base) and File gone. Some tests write their note's file into the library folder, as PdfFlow does, and File gone
// deletes it there, outside the app. The notes go to the Trash at the end. View file has no device test: the import
// sheet starts with the system's file picker. A device test: tools/gate/run-harmony.sh, under "Before release".

import { afterEach, beforeAll, describe, expect, it } from '@ohos/hypium';
import { Driver, ON } from '@kit.TestKit';
import { fileIo } from '@kit.CoreFileKit';
import {
  appString, find, gone, libraryFolder, openAllNotes, sendToApp, shows, showsText, startApp, trashItem, uniqueName
} from './GateSupport';

/** The Escape key, which closes a presentation. */
const KEY_ESCAPE = 2070;

/** A new note, in Advanced (where the format bar has Insert and Callout). */
async function newAdvancedNote(driver: Driver): Promise<void> {
  await (await find(driver, 'newButton')).click();
  await (await find(driver, 'new-note')).click();
  await find(driver, 'noteEditor');
  await toAdvanced(driver);
}

async function toAdvanced(driver: Driver): Promise<void> {
  if (!await shows(driver, 'fmt-insert')) {
    await (await find(driver, 'noteMore')).click();
    await (await find(driver, 'editorMode')).click();
    await (await find(driver, 'editorModeAdvanced')).click();
    await (await find(driver, 'editorModeDone')).click();
  }
  await find(driver, 'fmt-insert');
}

/** Writes a note's file into the library folder and opens the note; coming back to the front reads the folder. */
async function openWritten(driver: Driver, name: string, text: string): Promise<string> {
  const path = `${await libraryFolder()}/${name}.md`;
  const file = fileIo.openSync(path, fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC);
  fileIo.writeSync(file.fd, text);
  fileIo.closeSync(file);
  await awayAndBack(driver);
  await openAllNotes(driver);
  await (await find(driver, `item-${name}.md`, 20000)).click();
  await find(driver, 'noteEditor');
  return path;
}

async function awayAndBack(driver: Driver): Promise<void> {
  await driver.pressHome();
  await driver.delayMs(1000);
  await sendToApp(driver, {});
}

async function noteText(driver: Driver): Promise<string> {
  return await (await find(driver, 'noteEditor')).getText();
}

export default function ownerRowsMarkdownTest() {
  describe('OwnerRowsMarkdown', () => {
    const driver = Driver.create();
    beforeAll(async () => {
      await startApp(driver);
    });
    afterEach(async () => {
      if (await shows(driver, 'noteMore')) {
        await (await find(driver, 'noteMore')).click();
        await (await find(driver, 'noteTrash')).click();
        await driver.delayMs(500);
      }
    });

    it('insertEmbedsANoteOrFile', 0, async () => {
      await newAdvancedNote(driver);
      await (await find(driver, 'fmt-insert')).click();
      await (await find(driver, 'insert-embed')).click();
      await driver.delayMs(500);
      // `![[` on a line of its own, where the note picker opens.
      expect((await noteText(driver)).indexOf('![[') >= 0).assertTrue();
      await driver.pressBack();
    });

    it('aNoteIsSavedAsATemplate', 0, async () => {
      await newAdvancedNote(driver);
      await (await find(driver, 'noteMore')).click();
      await (await find(driver, 'noteSaveTemplate')).click();
      await driver.delayMs(800);
      // Back in the library, the templates folder holds the copy; it goes to the Trash with the folder's item.
      await (await find(driver, 'noteBack')).click();
      await find(driver, 'newButton');
      await (await find(driver, 'item-Templates')).click();
      const copy = await driver.waitForComponent(ON.id('item-Templates/Untitled.md'), 4000);
      expect(copy !== null && copy !== undefined).assertTrue();
      await (await find(driver, 'more-Templates/Untitled.md')).click();
      await (await find(driver, 'trashItem')).click();
      await driver.pressBack();
      // The note itself, opened again from the library, goes to the Trash in afterEach.
      await (await find(driver, 'item-Untitled.md')).click();
      await find(driver, 'noteEditor');
    });

    it('theGraphFilterHasTheThreeKinds', 0, async () => {
      await newAdvancedNote(driver);
      await (await find(driver, 'noteInfoButton')).click();
      await (await find(driver, 'infoTab-graph')).click();
      await (await find(driver, 'graphFilter')).click();
      for (const id of ['graphDaily', 'graphHandwriting', 'graphFiles']) {
        expect(await (await find(driver, id)).isSelected()).assertTrue();
      }
      // Files off: the filter is on; then on again.
      await (await find(driver, 'graphFiles')).click();
      await driver.delayMs(400);
      if (!await shows(driver, 'graphFiles')) {
        await (await find(driver, 'graphFilter')).click();
      }
      expect(await (await find(driver, 'graphFiles')).isSelected()).assertFalse();
      await (await find(driver, 'graphFiles')).click();
      await driver.pressBack();
      if (await shows(driver, 'infoClose')) {
        await (await find(driver, 'infoClose')).click();
      }
    });

    it('aBuiltInTemplateMakesANoteAndBecomesAFile', 0, async () => {
      await openAllNotes(driver);
      const template = `Templates/Work/${await appString('okr3_tpl_project')}.md`;
      const name = uniqueName('Pendulum');
      await (await find(driver, 'newButton')).click();
      await (await find(driver, 'new-template')).click();
      const card = await (await find(driver, 'galleryGrid')).scrollSearch(ON.id('builtIn-project'));
      expect(card !== null && card !== undefined).assertTrue();
      await card.click();
      await (await find(driver, 'galleryUse')).click();
      await (await find(driver, 'templateTitle')).inputText(name);
      await (await find(driver, 'templateConfirm')).click();
      expect((await noteText(driver)).indexOf(name) >= 0).assertTrue();
      // The template is a file now: it goes again, so the next run has its card.
      expect(fileIo.accessSync(`${await libraryFolder()}/${template}`)).assertTrue();
      fileIo.unlinkSync(`${await libraryFolder()}/${template}`);
    });

    it('presentingWithoutBreaksAsksHowToSplit', 0, async () => {
      await openWritten(driver, uniqueName('Slides'), '# Waves\n\nFirst\n\n## Tides\n\nSecond\n\n## Wind\n\nThird\n');
      await (await find(driver, 'noteMore')).click();
      await (await find(driver, 'notePresent')).click();
      for (const id of ['slideSplit-h1', 'slideSplit-h2', 'slideSplit-whole']) {
        await find(driver, id);
      }
      await (await find(driver, 'slideSplit-h2')).click();
      await (await find(driver, 'slideSplitStart')).click();
      await find(driver, 'presentation');
      expect(await showsText(driver, '1 / 3')).assertTrue();
      await driver.triggerKey(KEY_ESCAPE);
      await gone(driver, 'presentation');
      // The breaks are only the presentation's.
      expect((await noteText(driver)).indexOf('---')).assertEqual(-1);
    });

    it('blockOptionsTurnLineNumbersOnAndOff', 0, async () => {
      await newAdvancedNote(driver);
      await (await find(driver, 'fmt-codeblock')).click();
      await driver.delayMs(500);
      await (await find(driver, 'fmt-blockoptions')).click();
      const before = await (await find(driver, 'blockLineNumbers')).isSelected();
      for (const now of [!before, before]) {
        await (await find(driver, 'blockLineNumbers')).click();
        await driver.delayMs(500);
        if (!await shows(driver, 'blockLineNumbers')) {
          await (await find(driver, 'fmt-blockoptions')).click();
        }
        expect(await (await find(driver, 'blockLineNumbers')).isSelected()).assertEqual(now);
      }
      await driver.pressBack();
    });

    it('aDataviewQueryIsMadeABase', 0, async () => {
      const name = uniqueName('Query');
      // The query fills the top of the note, so a tap there lands in it.
      await openWritten(driver, name, '```dataview\nTABLE\nstatus,\ndate\nFROM #lab\n```\n');
      await toAdvanced(driver);
      if (await shows(driver, 'view-source')) {
        await (await find(driver, 'view-source')).click();
      } else {
        await (await find(driver, 'noteMore')).click();
        await (await find(driver, 'noteViewMore')).click();
        await (await driver.waitForComponent(ON.text(await appString('view_source')), 4000)).click();
      }
      await driver.delayMs(800);
      const r = await (await find(driver, 'noteEditor')).getBounds();
      await driver.click(r.left + 120, r.top + 120);
      await driver.delayMs(500);
      await (await find(driver, 'fmt-blockoptions')).click();
      await (await find(driver, 'blockMakeBase')).click();
      await driver.delayMs(800);
      const base = `${name}.base`;
      expect((await noteText(driver)).indexOf(`![[${base}]]`) >= 0).assertTrue();
      const yaml = fileIo.readTextSync(`${await libraryFolder()}/${base}`);
      expect(yaml.indexOf('file.hasTag("lab")') > 0).assertTrue();
      // The note closes before its base goes to the Trash; afterEach takes the note.
      await (await find(driver, 'noteBack')).click();
      await trashItem(driver, base);
      await openAllNotes(driver);
      await (await find(driver, `item-${name}.md`)).click();
      await find(driver, 'noteEditor');
    });

    it('aDeletedFileIsSavedAgain', 0, async () => {
      const text = '# Waves\n\nThe last version\n';
      const path = await openWritten(driver, uniqueName('Gone'), text);
      // Deleted outside the app, which sees it when it comes back to the front.
      fileIo.unlinkSync(path);
      await awayAndBack(driver);
      await find(driver, 'fileGone');
      expect((await noteText(driver)).indexOf('The last version') >= 0).assertTrue();
      expect(fileIo.accessSync(path)).assertFalse();
      await (await find(driver, 'fileGoneAction')).click();
      await gone(driver, 'fileGone');
      expect(fileIo.readTextSync(path)).assertEqual(text);
    });

    it('aFoldableCalloutStartsFolded', 0, async () => {
      await newAdvancedNote(driver);
      await (await find(driver, 'fmt-callout')).click();
      await (await find(driver, 'calloutFoldable')).click();
      await driver.delayMs(300);
      if (!await shows(driver, 'callout-tip')) {
        // The menu closed with the check: open it again.
        await (await find(driver, 'fmt-callout')).click();
      }
      await (await find(driver, 'callout-tip')).click();
      await driver.delayMs(500);
      expect((await noteText(driver)).indexOf('[!tip]-') >= 0).assertTrue();
    });
  });
}
