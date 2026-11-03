// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import {
  freshSampleId,
  isNewLibrary,
  SAMPLE_PLACEHOLDER,
  SampleFile,
  sampleFiles,
  sampleLanguage
} from '../main/ets/core/SampleNotebook';

const BUNDLE = '{"format":"inkstead-sample","version":1,"folder":"Welcome to Inkstead.ink","files":' +
  '{"book.json":"{\\"id\\": \\"b-SAMPLEID\\"}","p-SAMPLEID1.inkj":"{\\"id\\": \\"p-SAMPLEID1\\"}"}}';

export default function sampleNotebookTest() {
  describe('SampleNotebook', () => {
    it('replacesEveryPlaceholder', 0, () => {
      const files: SampleFile[] = sampleFiles(BUNDLE, 'ABC') ?? [];
      expect(files.length).assertEqual(3);
      expect(files[0].name).assertEqual('Welcome to Inkstead.ink');
      expect(files[2].name).assertEqual('p-ABC1.inkj');
      expect(files[2].text.indexOf(SAMPLE_PLACEHOLDER)).assertEqual(-1);
      expect(files[1].text).assertEqual('{"id": "b-ABC"}');
      expect(sampleFiles('{"format":"other"}', 'ABC') === undefined).assertTrue();
      expect(sampleFiles('not json', 'ABC') === undefined).assertTrue();
    });

    it('onlyANewLibraryGetsIt', 0, () => {
      expect(isNewLibrary([])).assertTrue();
      expect(isNewLibrary(['.DS_Store'])).assertTrue();
      expect(isNewLibrary(['.inkstead'])).assertFalse();
      expect(isNewLibrary(['Notes.md'])).assertFalse();
    });

    it('languagesAndIds', 0, () => {
      expect(sampleLanguage('nl-NL')).assertEqual('nl');
      expect(sampleLanguage('ar')).assertEqual('ar');
      expect(sampleLanguage('fr-FR')).assertEqual('en');
      const id = freshSampleId();
      expect(id.length).assertEqual(16);
      expect(/^[0-9A-HJKMNP-TV-Z]+$/.test(id)).assertTrue();
    });
  });
}
