// SPDX-License-Identifier: GPL-3.0-or-later

// Phase 4, flow 1 (Library) on HarmonyOS: the New menu in its groups, a folder that opens with its own name (and opens
// on Create), a used name offering the next free one, the
// item menu from the ··· button (rename, move with the Move sheet and its New folder, pin, Move to Trash), Back closing a prompt before the folder
// moves, the import sheet opening and closing, and its Export library as .zip with a folder open. Each test makes its own folders with a unique name and puts them
// in the Trash at the end.

import { afterEach, beforeAll, describe, expect, it } from '@ohos/hypium';
import { Driver, MatchPattern, ON } from '@kit.TestKit';
import { fileIo } from '@kit.CoreFileKit';
import { appString, exportedZip, find, libraryFolder, shows, startApp } from './GateSupport';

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

/**
 * A new folder in the open folder `parent` ('' for the root), through New › Folder. Create opens the new folder;
 * Back returns to `parent`, where its tile is.
 */
async function newFolder(driver: Driver, name: string, parent: string = ''): Promise<void> {
  await (await find(driver, 'newButton')).click();
  await (await find(driver, 'new-folder')).click();
  await answerPrompt(driver, name);
  await driver.pressBack();
  await driver.delayMs(300);
  await find(driver, `item-${parent.length === 0 ? name : `${parent}/${name}`}`);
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

/**
 * Back to the library's root: whatever is open closes, then the title bar's Back goes up a folder at a time. On a
 * phone that ends on the Notes home, and All notes opens from it.
 */
async function toRoot(driver: Driver): Promise<void> {
  for (let i = 0; i < 8; i++) {
    if (await shows(driver, 'notesHome')) {
      break;
    }
    if (!await shows(driver, 'newButton')) {
      await driver.pressBack();
    } else if (await shows(driver, 'placeBack')) {
      await (await find(driver, 'placeBack')).click();
    } else {
      return;
    }
    await driver.delayMs(300);
  }
  if (await shows(driver, 'notesHome')) {
    await (await find(driver, 'home-allNotes')).click();
    await driver.delayMs(300);
  }
}

export default function libraryFlowTest() {
  describe('LibraryFlow', () => {
    const driver = Driver.create();
    const made: string[] = [];
    beforeAll(async () => {
      await startApp(driver);
      await toRoot(driver);
    });
    afterEach(async () => {
      await toRoot(driver);
      // Leave the library as it was: everything a test made goes to the Trash, newest first.
      while (made.length > 0) {
        await trash(driver, made.pop() as string);
      }
    });

    it('thePhoneOpensTheLibraryOnTheNotesHome', 0, async () => {
      if (!await shows(driver, 'tabBar')) {
        // Beside the side bar the library opens on All notes; there is no Notes home.
        return;
      }
      const name = uniqueName('Geology');
      await newFolder(driver, name);
      made.push(name);
      // Back from All notes lands on the Notes home: the places, the folders and the end group.
      await (await find(driver, 'placeBack')).click();
      await find(driver, 'notesHome');
      for (const id of ['home-recent', 'home-pinned', 'home-allNotes', 'home-tags', 'home-trash', 'home-libraries']) {
        expect(await shows(driver, id)).assertTrue();
      }
      // A folder row opens the folder; Back comes home again.
      await (await find(driver, `home-folder-${name}`)).click();
      expect((await driver.waitForComponent(ON.text(name), 4000)) !== null).assertTrue();
      await driver.pressBack();
      await find(driver, 'notesHome');
    });

    it('theNewMenuHasTheKindsCaptureAndImport', 0, async () => {
      await (await find(driver, 'newButton')).click();
      // A tablet's menu keeps the extras under More; a phone's sheet lists them (flow 1 `new-menu-phone`).
      const phone = await shows(driver, 'newSheet');
      for (const id of ['new-notebook', 'new-note', 'new-whiteboard', 'new-folder', 'new-import',
        phone ? 'new-planner' : 'new-more']) {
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
      await newFolder(driver, inner, outer);
      await openItemMenu(driver, `${outer}/${inner}`);
      await (await find(driver, 'renameItem')).click();
      await find(driver, 'namePromptInput');
      await driver.pressBack();
      await driver.delayMs(300);
      // The prompt closed, and the library is still inside the outer folder.
      expect(await shows(driver, 'namePromptInput')).assertFalse();
      expect(await shows(driver, `item-${outer}/${inner}`)).assertTrue();
    });

    it('createOpensTheNewFolder', 0, async () => {
      const name = uniqueName('Physics');
      await (await find(driver, 'newButton')).click();
      await (await find(driver, 'new-folder')).click();
      await answerPrompt(driver, name);
      made.push(name);
      // The new folder is open: its name is the title, and it is empty.
      expect((await driver.waitForComponent(ON.text(name), 4000)) !== null).assertTrue();
      expect(await shows(driver, 'empty')).assertTrue();
    });

    it('aUsedNameOffersTheNextFreeOne', 0, async () => {
      const name = uniqueName('Biology');
      await newFolder(driver, name);
      made.push(name);
      await (await find(driver, 'newButton')).click();
      await (await find(driver, 'new-folder')).click();
      await answerPrompt(driver, name);
      // "Use “Biology (2)”": the folder is made under the free name, and nothing is overwritten.
      const use = await driver.waitForComponent(ON.text(`${name} (2)`, MatchPattern.CONTAINS), 4000);
      expect(use !== null && use !== undefined).assertTrue();
      await use.click();
      made.push(`${name} (2)`);
      await driver.delayMs(400);
      await driver.pressBack();
      expect((await find(driver, `item-${name} (2)`)) !== undefined).assertTrue();
      expect(await shows(driver, `item-${name}`)).assertTrue();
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
      // The folder it is in now can't be chosen; Move waits for a choice.
      expect(await (await find(driver, 'moveTo-')).isEnabled()).assertFalse();
      await (await find(driver, `moveTo-${target}`)).click();
      await (await find(driver, 'moveDone')).click();
      await driver.delayMs(400);
      expect(await shows(driver, `item-${moving}`)).assertFalse();
      await (await find(driver, `item-${target}`)).click();
      expect((await find(driver, `item-${target}/${moving}`)) !== undefined).assertTrue();
    });

    it('theMoveSheetMakesANewFolderAndChoosesIt', 0, async () => {
      const moving = uniqueName('Week 4');
      await newFolder(driver, moving);
      made.push(moving);
      await openItemMenu(driver, moving);
      await (await find(driver, 'moveItem')).click();
      await (await find(driver, 'moveNewFolder')).click();
      const target = uniqueName('Lab work');
      await answerPrompt(driver, target);
      made.push(target);
      // The new folder is chosen in the sheet; Move takes the item there.
      await find(driver, `moveTo-${target}`);
      await (await find(driver, 'moveDone')).click();
      await driver.delayMs(400);
      expect(await shows(driver, `item-${moving}`)).assertFalse();
      made.splice(made.indexOf(moving), 1);
    });

    it('selectMovesSeveralItemsToTheTrash', 0, async () => {
      const first = uniqueName('Draft A');
      const second = uniqueName('Draft B');
      await newFolder(driver, first);
      await newFolder(driver, second);
      await (await find(driver, 'selectButton')).click();
      await find(driver, 'selectBar');
      await (await find(driver, `item-${first}`)).click();
      await (await find(driver, `item-${second}`)).click();
      // "2 selected" in the header; Delete takes both to the Trash and ends Select.
      expect(await shows(driver, 'selectedTitle')).assertTrue();
      await (await find(driver, 'selectDelete')).click();
      await driver.delayMs(400);
      expect(await shows(driver, `item-${first}`)).assertFalse();
      expect(await shows(driver, `item-${second}`)).assertFalse();
      expect(await shows(driver, 'selectBar')).assertFalse();
    });

    it('anEmptyFoldersMoveHereBringsItemsIn', 0, async () => {
      const moving = uniqueName('Week 5');
      await newFolder(driver, moving);
      const target = uniqueName('Exam prep');
      await (await find(driver, 'newButton')).click();
      await (await find(driver, 'new-folder')).click();
      await answerPrompt(driver, target);
      made.push(target);
      // The new folder is open and empty: Move here goes to Select in the library, with Move going here.
      await (await find(driver, 'emptyThird')).click();
      await find(driver, 'selectHeader');
      await (await find(driver, `item-${moving}`)).click();
      await (await find(driver, 'selectMove')).click();
      await find(driver, 'folderPicker');
      await (await find(driver, 'moveDone')).click();
      await driver.delayMs(400);
      expect(await shows(driver, `item-${moving}`)).assertFalse();
      await (await find(driver, `item-${target}`)).click();
      expect((await find(driver, `item-${target}/${moving}`)) !== undefined).assertTrue();
    });

    it('thePhonesItemMenuIsASheetWithTheItemOnTop', 0, async () => {
      const name = uniqueName('Optics');
      await newFolder(driver, name);
      made.push(name);
      await openItemMenu(driver, name);
      if (!await shows(driver, 'itemSheet')) {
        // A tablet's item menu is a menu by the button.
        await driver.pressBack();
        return;
      }
      expect(await shows(driver, 'itemSheetHead')).assertTrue();
      expect(await shows(driver, 'trashItem')).assertTrue();
      await (await find(driver, 'sheetCancel')).click();
      await driver.delayMs(400);
      expect(await shows(driver, 'itemSheet')).assertFalse();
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

    it('moveToTrashTakesTheItemAway', 0, async () => {
      // HarmonyOS toasts only inform (no Undo in them); the item waits in the Trash.
      const name = uniqueName('Draft');
      await newFolder(driver, name);
      await openItemMenu(driver, name);
      await (await find(driver, 'trashItem')).click();
      await driver.delayMs(400);
      expect(await shows(driver, `item-${name}`)).assertFalse();
    });

    it('theImportSheetOpensFromNewAndBackClosesIt', 0, async () => {
      await (await find(driver, 'newButton')).click();
      await (await find(driver, 'new-import')).click();
      await find(driver, 'importSheet');
      // "Step 1 of 4" over the apps.
      expect(await shows(driver, 'importStepOf')).assertTrue();
      await driver.pressBack();
      await driver.delayMs(400);
      expect(await shows(driver, 'importSheet')).assertFalse();
      expect(await shows(driver, 'newButton')).assertTrue();
    });

    it('theImportSheetExportsTheWholeLibraryWithAFolderOpen', 0, async () => {
      const folder = uniqueName('Inside');
      await newFolder(driver, folder);
      made.push(folder);
      // A file beside the folder: an export of only the open folder doesn't have it.
      const outside = `${uniqueName('Outside')}.csv`;
      const path = `${await libraryFolder()}/${outside}`;
      fileIo.closeSync(fileIo.openSync(path, fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY));
      try {
        await (await find(driver, `item-${folder}`)).click();
        await driver.delayMs(500);
        await (await find(driver, 'newButton')).click();
        await (await find(driver, 'new-import')).click();
        await find(driver, 'importSheet');
        const button = await (await find(driver, 'importApps')).scrollSearch(ON.id('exportFolder'));
        expect(button !== null && button !== undefined).assertTrue();
        const since = Date.now();
        await button.click();
        const zip = await exportedZip(driver, since);
        expect(zip.indexOf(`/${outside}`) > 0).assertTrue();
        expect(zip.indexOf(`/${folder}/`) > 0).assertTrue();
        // Its label doesn't promise the history.
        expect(zip.indexOf('/.inkstead/crdt/')).assertEqual(-1);
        // Back closes the system's save screen without saving.
        await driver.pressBack();
        await driver.delayMs(500);
      } finally {
        fileIo.unlinkSync(path);
      }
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
