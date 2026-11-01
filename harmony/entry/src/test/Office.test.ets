// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { StubLibrary } from '../main/ets/core/StubCore';
import {
  isOfficeName, libraryImportsOffice, OFFICE_IMPORT_SUFFIXES, officeFailureOf, officeMessageParts,
  OfficeMessagePart
} from '../main/ets/document/OfficeImport';

function keys(parts: OfficeMessagePart[]): string {
  return parts.map((p: OfficeMessagePart) => p.name.length > 0 ? `${p.key}:${p.name}` : p.key).join(',');
}

export default function officeTest() {
  describe('OfficeImport', () => {
    it('recognizesOfficeFiles', 0, () => {
      expect(isOfficeName('Plan.docx')).assertTrue();
      expect(isOfficeName('Budget.XLS')).assertTrue();
      expect(isOfficeName('Deck.pptx')).assertTrue();
      expect(isOfficeName('Old.ppt')).assertTrue();
      expect(isOfficeName('Letter.odt')).assertTrue();
      expect(isOfficeName('Paper.pdf')).assertFalse();
      expect(isOfficeName('notes.md')).assertFalse();
      expect(isOfficeName('docx')).assertFalse();
      expect(OFFICE_IMPORT_SUFFIXES.indexOf('.xlsx') >= 0).assertTrue();
    });

    it('readsTheCoreMessages', 0, () => {
      expect(officeFailureOf('invalid argument: office: the file is password protected')).assertEqual('password');
      expect(officeFailureOf('invalid argument: office: this kind of file cannot be converted')).assertEqual('unsupported');
      expect(officeFailureOf('invalid argument: office: the file is damaged or not an Office file')).assertEqual('damaged');
      expect(officeFailureOf('invalid argument: office: the file has no text to convert')).assertEqual('empty');
      expect(officeFailureOf('No space left on device')).assertEqual('damaged');
    });

    it('explainsWhatWasNotConverted', 0, () => {
      expect(officeMessageParts([]).length).assertEqual(0);
      expect(keys(officeMessageParts([{ name: 'A.docx', failure: '' }]))).assertEqual('office_converted');
      expect(keys(officeMessageParts([
        { name: 'A.docx', failure: '' },
        { name: 'B.doc', failure: 'unsupported' },
        { name: 'C.xlsx', failure: 'password' }
      ]))).assertEqual('office_failed_unsupported:B.doc,office_failed_password:C.xlsx,office_original_kept');
    });

    it('theStubCopiesInsteadOfConverting', 0, () => {
      expect(libraryImportsOffice(new StubLibrary())).assertFalse();
      let threw = false;
      try {
        new StubLibrary().importOffice('/tmp/x.docx', '');
      } catch (e) {
        threw = true;
      }
      expect(threw).assertTrue();
    });
  });
}
