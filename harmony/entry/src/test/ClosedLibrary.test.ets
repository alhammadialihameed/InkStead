// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { InkLibrary, SortOrder } from 'libinkstead_ohos.so';
import { ClosedLibrary, LibraryNotOpen } from '../main/ets/core/ClosedLibrary';
import { StubLibrary } from '../main/ets/core/StubCore';
import { isLibraryOpen, libraryOpenFailed } from '../main/ets/core/CoreBridge';
import { syncRemindersWhenOpen } from '../main/ets/tasks/ReminderScheduler';
import {
  ClosedScreen, ClosedScreenActions, LibraryPlace, libraryPlace, openInPlace, openOrClosed, placeToSave
} from '../main/ets/core/LibraryChoice';

const BY_NAME: SortOrder = { field: 'name', ascending: true, foldersFirst: true };

/** Whether `call` throws LibraryNotOpen. */
function notOpen(call: () => void): boolean {
  try {
    call();
  } catch (e) {
    return e instanceof LibraryNotOpen;
  }
  return false;
}

/** A library that couldn't be opened (STUB-1): no call looks like an empty library, and nothing is kept in memory. */
export default function closedLibraryTest() {
  describe('ClosedLibrary', () => {
    it('foregroundReminderSyncCannotOpenTheLibraryBeforeFolderActivation', 0, async () => {
      // On the first foreground callback the folder permission can still be activating.
      expect(isLibraryOpen()).assertFalse();
      expect(libraryOpenFailed()).assertFalse();
      let started = false;
      await syncRemindersWhenOpen(async (): Promise<void> => {
        started = true;
      });
      expect(started).assertFalse();
    });

    it('everyReadThrowsSoNothingLooksLikeAnEmptyLibrary', 0, () => {
      const lib: InkLibrary = new ClosedLibrary();
      // A reminder sync that got an empty list would cancel every reminder.
      expect(notOpen(() => lib.reminders(0, 200))).assertTrue();
      expect(notOpen(() => lib.remindersChecked?.(0, 200))).assertTrue();
      expect(notOpen(() => lib.reminderTask?.('library-id', 'task-id'))).assertTrue();
      expect(notOpen(() => lib.listFolder('', BY_NAME))).assertTrue();
      expect(notOpen(() => lib.id())).assertTrue();
    });

    it('anOptionalMemberAlsoRefusesTheRead', 0, () => {
      const lib: InkLibrary = new ClosedLibrary();
      expect(notOpen(() => lib.keptFonts?.())).assertTrue();
    });

    it('nothingIsSavedIntoMemory', 0, () => {
      const lib: InkLibrary = new ClosedLibrary();
      expect(notOpen(() => lib.createNote('', 'CANARY-TEXT'))).assertTrue();
      expect(notOpen(() => lib.listFolder('', BY_NAME))).assertTrue();
    });

    it('aLibraryThatFailsToOpenIsNeverTheSample', 0, () => {
      const sample = (): InkLibrary => StubLibrary.withSamples();
      const fails = (): InkLibrary => {
        throw new Error('CANARY-TEXT cannot open');
      };
      // The native core and an open that fails: the closed library, with the reason.
      const closed = openOrClosed(true, fails, sample);
      expect(closed.lib instanceof ClosedLibrary).assertTrue();
      expect(closed.failure).assertEqual('CANARY-TEXT cannot open');
      // An open that works is the library itself.
      const real = new StubLibrary();
      const opened = openOrClosed(true, (): InkLibrary => real, sample);
      expect(opened.lib === real).assertTrue();
      expect(opened.failure).assertEqual('');
      // Only a build without the native core gets the sample.
      expect(openOrClosed(false, fails, sample).lib instanceof StubLibrary).assertTrue();
    });

    it('aPromiseIsRefusedWithARejectedPromise', 0, async () => {
      const lib: InkLibrary = new ClosedLibrary();
      // A caller's `.catch` gets the refusal; nothing is thrown before the promise.
      let thrown = false;
      let refused = false;
      try {
        await lib.backUpNow('CANARY-TEXT').catch((e: Error) => {
          refused = e instanceof LibraryNotOpen;
        });
      } catch (e) {
        thrown = true;
      }
      expect(thrown).assertFalse();
      expect(refused).assertTrue();
    });

    it('anEmptyFailureMessageStillMarksTheLibraryClosed', 0, () => {
      const closed = openOrClosed(true, () => {
        throw new Error('');
      }, () => StubLibrary.withSamples());
      expect(closed.lib instanceof ClosedLibrary).assertTrue();
      expect(closed.failure).assertEqual('unknown');
    });

    it('aNonCloudOpenFailureDoesNotMarkThePickedFolderLost', 0, () => {
      let lost = false;
      const closed = openOrClosed(true, () => openInPlace(false, false, () => {
        throw new Error('device library unavailable');
      }, () => {
        lost = true;
      }), () => StubLibrary.withSamples());
      expect(closed.lib instanceof ClosedLibrary).assertTrue();
      expect(lost).assertFalse();
    });

    it('theTabletLibraryOpensOnlyOnItsTap', 0, async () => {
      const taps: string[] = [];
      const actions: ClosedScreenActions = {
        tryAgain: (): boolean => {
          taps.push('again');
          return false;
        },
        chooseFolder: async (): Promise<boolean> => {
          taps.push('folder');
          return true;
        },
        useTablet: (): boolean => {
          taps.push('tablet');
          return true;
        }
      };
      // A cloud folder: the screen offers both, and nothing opens until a tap.
      const screen = new ClosedScreen(true, actions);
      expect(screen.offersOtherPlaces).assertTrue();
      expect(taps.length).assertEqual(0);
      expect(screen.tapTryAgain()).assertFalse();
      expect(taps.join()).assertEqual('again');
      expect(await screen.tapChooseFolder()).assertTrue();
      expect(screen.tapUseTablet()).assertTrue();
      expect(taps.join()).assertEqual('again,folder,tablet');
      // The library on this tablet that couldn't open: no other place is offered, and none opens.
      taps.length = 0;
      const plain = new ClosedScreen(false, actions);
      expect(plain.offersOtherPlaces).assertFalse();
      expect(plain.tapUseTablet()).assertFalse();
      expect(await plain.tapChooseFolder()).assertFalse();
      expect(taps.length).assertEqual(0);
      // The tablet's library for now saves nothing: the picked folder stays the library's place.
      expect(placeToSave(true, '/data/library', '/data/library', false, '', false) === undefined).assertTrue();
      // Any other switch saves its place: the default folder as '', a picked cloud folder with its uri.
      const tablet = placeToSave(false, '/data/library', '/data/library', false, '', false);
      expect(tablet?.libraryPath).assertEqual('');
      expect(tablet?.cloudFolder).assertFalse();
      const folder = placeToSave(false, '/cloud/Notes', '/data/library', false, 'file://cloud/Notes', true);
      expect(folder?.libraryPath).assertEqual('/cloud/Notes');
      expect(folder?.folderUri).assertEqual('file://cloud/Notes');
      expect(folder?.cloudFolder).assertTrue();
      expect(folder?.ownLibrary).assertTrue();
      // A shared library leaves the person's own folder choice alone.
      expect(placeToSave(false, '/data/shared/a', '/data/library', true, '', false)?.ownLibrary).assertFalse();
    });

    it('aCloudFolderThatCantOpenIsNeverAnotherLibrary', 0, () => {
      const sample = (): InkLibrary => StubLibrary.withSamples();
      const real = new StubLibrary();
      // STUB-2: a picked cloud folder out of reach is still where the library is, never the tablet's library.
      expect(libraryPlace('/cloud/Notes', true)).assertEqual(LibraryPlace.CloudFolder);
      expect(libraryPlace('/Documents/Notes', false)).assertEqual(LibraryPlace.Folder);
      expect(libraryPlace('', false)).assertEqual(LibraryPlace.Device);
      // Out of reach: nothing is opened, and the app gets the closed library.
      let opened = false;
      let lost = false;
      const outOfReach = openOrClosed(true, () => openInPlace(true, true, (): InkLibrary => {
        opened = true;
        return real;
      }, () => {
        lost = true;
      }), sample);
      expect(outOfReach.lib instanceof ClosedLibrary).assertTrue();
      expect(opened).assertFalse();
      // A cloud folder that fails to open: noted as lost, and closed, with nothing opened in its place.
      const failed = openOrClosed(true, () => openInPlace(true, false, (): InkLibrary => {
        throw new Error('CANARY-TEXT folder gone');
      }, () => {
        lost = true;
      }), sample);
      expect(failed.lib instanceof ClosedLibrary).assertTrue();
      expect(failed.failure).assertEqual('CANARY-TEXT folder gone');
      expect(lost).assertTrue();
      // A folder in reach opens as itself.
      expect(openInPlace(true, false, (): InkLibrary => real, () => {}) === real).assertTrue();
    });
  });
}
