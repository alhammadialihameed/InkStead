// SPDX-License-Identifier: GPL-3.0-or-later

// The flow 3 owner-kept rows on HarmonyOS (docs/release/owner-kept-rows.md), each used once in a new note: Insert ›
// Embed a note or file, and Callout › Foldable. The note goes to the Trash at the end. A device test:
// tools/gate/run-harmony.sh, under "Before release".

import { afterEach, beforeAll, describe, expect, it } from '@ohos/hypium';
import { Driver } from '@kit.TestKit';
import { find, shows, startApp } from './GateSupport';

/** A new note, in Advanced (where the format bar has Insert and Callout). */
async function newAdvancedNote(driver: Driver): Promise<void> {
  await (await find(driver, 'newButton')).click();
  await (await find(driver, 'new-note')).click();
  await find(driver, 'noteEditor');
  if (!await shows(driver, 'fmt-insert')) {
    await (await find(driver, 'noteMore')).click();
    await (await find(driver, 'editorMode')).click();
    await (await find(driver, 'editorModeAdvanced')).click();
    await (await find(driver, 'editorModeDone')).click();
  }
  await find(driver, 'fmt-insert');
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
