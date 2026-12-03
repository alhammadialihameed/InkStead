// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { InkLibrary, SortOrder } from 'libinkstead_ohos.so';
import { ClosedLibrary, LibraryNotOpen } from '../main/ets/core/ClosedLibrary';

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
  });
}
