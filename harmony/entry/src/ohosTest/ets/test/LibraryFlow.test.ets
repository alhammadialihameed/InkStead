// SPDX-License-Identifier: GPL-3.0-or-later

// Phase 4, flow 1 (Library) on HarmonyOS: the New menu in its groups, a folder that opens with its own name, the
// item menu from the ··· button (rename, move, pin, Move to Trash with Undo), Back closing a prompt before the folder
// moves, and the import sheet opening and closing. Each test makes its own folders with a unique name and puts them
// in the Trash at the end.

import { afterEach, beforeAll, describe, expect, it } from '@ohos/hypium';
import { Driver, ON } from '@kit.TestKit';
import { appString, find, shows, startApp } from './GateSupport';

/** A name no earlier run left behind. */
function uniqueName(stem: string): string {
  return `${stem} ${Date.now() % 1000000}`;
}

/** Types `name` into the open name prompt and confirms it. */
async function answerPrompt(driver: Driver, name: string): Promise<void> {
  const input = await find(driver, 'namePromptInput');
  await input.clearText();
  await input.inputText(name);
  await (await find(driver, 'namePromptDone')).click();
  await driver.delayMs(400);
}

/** A new folder in the open folder of the library, through New › Folder. */
async function newFolder(driver: Driver, name: string): Promise<void> {
  await (await find(driver, 'newButton')).click();
  await (await find(driver, 'new-folder')).click();
  await answerPrompt(driver, name);
  await find(driver, `item-${name}`);
}

/** Opens the item menu of `path` with its ··· button. */
async function openItemMenu(driver: Driver, path: string): Promise<void> {
  await (await find(driver, `more-${path}`)).click();
  await driver.delayMs(300);
}

/** Moves `path` to the Trash through its item menu. */
async function trash(driver: Driver, path: string): Promise<void> {
  if (!await shows(driver, `more-${path}`)) {
    return;
  }
  await openItemMenu(driver, path);
  await (await find(driver, 'trashItem')).click();
  await driver.delayMs(400);
}

/** Back to the library's root. */
async function toRoot(driver: Driver): Promise<void> {
  for (let i = 0; i < 4 && !await shows(driver, 'newButton'); i++) {
    await driver.pressBack();
    await driver.delayMs(300);
  }
}

export default function libraryFlowTest() {
  describe('LibraryFlow', () => {
    const driver = Driver.create();
    const made: string[] = [];
    beforeAll(async () => {
      await startApp(driver);
    });
    afterEach(async () => {
      await toRoot(driver);
      // Leave the library as it was: everything a test made goes to the Trash, newest first.
      while (made.length > 0) {
        await trash(driver, made.pop() as string);
      }
    });

    it('theNewMenuHasTheKindsCaptureAndImport', 0, async () => {
      await (await find(driver, 'newButton')).click();
      for (const id of ['new-notebook', 'new-note', 'new-whiteboard', 'new-folder', 'new-import']) {
        expect(await shows(driver, id)).assertTrue();
      }
      await driver.pressBack();
    });

    it('aFolderOpensWithItsNameAsTheTitle', 0, async () => {
      const name = uniqueName('Physics');
      await newFolder(driver, name);
      made.push(name);
      await (await find(driver, `item-${name}`)).click();
      // The title bar names the folder (it said "All notes"), with "Library ›" above it.
      expect((await driver.waitForComponent(ON.text(name), 4000)) !== null).assertTrue();
      expect((await driver.findComponent(ON.text(await appString('lib4_context_root')))) !== null).assertTrue();
      await driver.pressBack();
      expect((await find(driver, `item-${name}`)) !== undefined).assertTrue();
    });

    it('backClosesTheRenamePromptBeforeTheFolderMoves', 0, async () => {
      const outer = uniqueName('Semester');
      await newFolder(driver, outer);
      made.push(outer);
      await (await find(driver, `item-${outer}`)).click();
      const inner = uniqueName('Biology');
      await newFolder(driver, inner);
      await openItemMenu(driver, `${outer}/${inner}`);
      await (await find(driver, 'renameItem')).click();
      await find(driver, 'namePromptInput');
      await driver.pressBack();
      await driver.delayMs(300);
      // The prompt closed, and the library is still inside the outer folder.
      expect(await shows(driver, 'namePromptInput')).assertFalse();
      expect(await shows(driver, `item-${outer}/${inner}`)).assertTrue();
    });

    it('theItemMenuRenamesAnItem', 0, async () => {
      const name = uniqueName('Chemistry');
      await newFolder(driver, name);
      await openItemMenu(driver, name);
      await (await find(driver, 'renameItem')).click();
      const renamed = `${name} lab`;
      await answerPrompt(driver, renamed);
      made.push(renamed);
      expect((await find(driver, `item-${renamed}`)) !== undefined).assertTrue();
      expect(await shows(driver, `item-${name}`)).assertFalse();
    });

    it('theItemMenuMovesAnItemIntoAFolder', 0, async () => {
      const target = uniqueName('Lab reports');
      const moving = uniqueName('Week 3');
      await newFolder(driver, target);
      made.push(target);
      await newFolder(driver, moving);
      await openItemMenu(driver, moving);
      await (await find(driver, 'moveItem')).click();
      await find(driver, 'folderPicker');
      await (await find(driver, `moveTo-${target}`)).click();
      await driver.delayMs(400);
      expect(await shows(driver, `item-${moving}`)).assertFalse();
      await (await find(driver, `item-${target}`)).click();
      expect((await find(driver, `item-${target}/${moving}`)) !== undefined).assertTrue();
    });

    it('aPinnedItemSaysPinnedInWords', 0, async () => {
      const name = uniqueName('Exam');
      await newFolder(driver, name);
      made.push(name);
      await openItemMenu(driver, name);
      if (!await shows(driver, 'pinItem')) {
        // Looks (pins, covers) are off in this build: nothing to check.
        await driver.pressBack();
        return;
      }
      await (await find(driver, 'pinItem')).click();
      await find(driver, `pinned-${name}`);
      expect((await driver.findComponent(ON.text(await appString('lib4_pinned_badge')))) !== null).assertTrue();
      // Unpin, so the library's Pinned row is as it was.
      await openItemMenu(driver, name);
      await (await find(driver, 'pinItem')).click();
    });

    it('moveToTrashCanBeUndone', 0, async () => {
      const name = uniqueName('Draft');
      await newFolder(driver, name);
      made.push(name);
      await openItemMenu(driver, name);
      await (await find(driver, 'trashItem')).click();
      await driver.delayMs(400);
      expect(await shows(driver, `item-${name}`)).assertFalse();
      const undo = await driver.waitForComponent(ON.text(await appString('undo')), 3000);
      expect(undo !== null && undo !== undefined).assertTrue();
      await undo.click();
      expect((await find(driver, `item-${name}`)) !== undefined).assertTrue();
    });

    it('theImportSheetOpensFromNewAndBackClosesIt', 0, async () => {
      await (await find(driver, 'newButton')).click();
      await (await find(driver, 'new-import')).click();
      await find(driver, 'importSheet');
      await driver.pressBack();
      await driver.delayMs(400);
      expect(await shows(driver, 'importSheet')).assertFalse();
      expect(await shows(driver, 'newButton')).assertTrue();
    });

    it('theLibraryControlsAreLabelled', 0, async () => {
      const name = uniqueName('Biology');
      await newFolder(driver, name);
      made.push(name);
      for (const id of ['newButton', `more-${name}`]) {
        expect((await (await find(driver, id)).getDescription()).trim().length > 0).assertTrue();
      }
    });
  });
}
