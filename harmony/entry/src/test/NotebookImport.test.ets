// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { StubLibrary } from '../main/ets/core/StubCore';
import { isNotebookName, libraryImportsNotebooks, NOTEBOOK_IMPORT_SUFFIXES } from '../main/ets/core/NotebookImport';

export default function notebookImportTest() {
  describe('NotebookImport', () => {
    it('recognizesGoodnotesAndNotabilityFiles', 0, () => {
      expect(isNotebookName('Biology.goodnotes')).assertTrue();
      expect(isNotebookName('Lab.NOTE')).assertTrue();
      expect(isNotebookName('notes.txt')).assertFalse();
      expect(isNotebookName('Reading.notes')).assertFalse();
      expect(NOTEBOOK_IMPORT_SUFFIXES.length).assertEqual(2);
    });

    it('theStubCopiesInsteadOfImporting', 0, () => {
      expect(libraryImportsNotebooks(new StubLibrary())).assertFalse();
      let threw = false;
      try {
        new StubLibrary().importNotebook('/tmp/x.goodnotes', '');
      } catch (e) {
        threw = true;
      }
      expect(threw).assertTrue();
    });
  });
}
