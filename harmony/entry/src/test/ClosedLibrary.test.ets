// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { InkLibrary, SortOrder } from 'libinkstead_ohos.so';
import { ClosedLibrary, LibraryNotOpen } from '../main/ets/core/ClosedLibrary';
import { StubLibrary } from '../main/ets/core/StubCore';
import { openOrClosed } from '../main/ets/core/LibraryChoice';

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
    it('everyReadThrowsSoNothingLooksLikeAnEmptyLibrary', 0, () => {
      const lib: InkLibrary = new ClosedLibrary();
      // A reminder sync that got an empty list would cancel every reminder.
      expect(notOpen(() => lib.reminders(0, 200))).assertTrue();
      expect(notOpen(() => lib.listFolder('', BY_NAME))).assertTrue();
      expect(notOpen(() => lib.id())).assertTrue();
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
  });
}
