// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { LibraryMemory, LibraryState } from '../main/ets/components/LibraryMemory';

function state(selecting: boolean): LibraryState {
  return {
    selecting: selecting,
    selected: selecting ? ['Physics/Lab.ink'] : [],
    moveHere: '',
    sheetItem: null,
    itemSheetShown: false,
    newSheetShown: false,
    importOpen: false,
    promptMode: '',
    promptInitial: '',
    promptPath: '',
    firstShown: 12
  };
}

export default function libraryMemoryTest() {
  describe('LibraryMemory', () => {
    it('aFrameSwapKeepsSelectAndThePlace', 0, () => {
      LibraryMemory.keep('Physics', state(true), 1000);
      const back = LibraryMemory.take('Physics', 1500);
      expect(back !== undefined).assertTrue();
      expect((back as LibraryState).selected.length).assertEqual(1);
      expect((back as LibraryState).firstShown).assertEqual(12);
      // Taken once.
      expect(LibraryMemory.take('Physics', 1600) === undefined).assertTrue();
    });

    it('anotherFolderOrLaterStartsFresh', 0, () => {
      LibraryMemory.keep('Physics', state(true), 1000);
      expect(LibraryMemory.take('Biology', 1100) === undefined).assertTrue();
      LibraryMemory.keep('Physics', state(true), 1000);
      expect(LibraryMemory.take('Physics', 1000 + LibraryMemory.SWAP_MS + 1) === undefined).assertTrue();
    });
  });
}
