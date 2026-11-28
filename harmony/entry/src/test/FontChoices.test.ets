// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { CatalogFont, KeptFont, NoteProperty } from 'libinkstead_ohos.so';
import {
  ARABIC_SAMPLE,
  builtInOptions,
  canRemove,
  CATALOG_GROUPS,
  CJK_SAMPLE,
  DOWNLOAD_OFFLINE,
  DOWNLOAD_OK,
  DOWNLOAD_WIFI,
  downloadBlock,
  filterCatalog,
  FontOption,
  fontStylePatch,
  isMobileOnly,
  keptFontDetails,
  keptFontLine,
  keptOptions,
  menuOptions,
  normalizedFont,
  noteFontFamily,
  noteFontOf,
  optionFor,
  previewLine,
  previewWords,
  SYSTEM_FAMILY
} from '../main/ets/fonts/FontChoices';
import { formatSize } from '../main/ets/common/Format';

function kept(id: string, name: string, size: number, notes: number): KeptFont {
  const font: KeptFont = { id: id, name: name, size: size, files: [], used: notes > 0, notes: notes };
  return font;
}

function catalogFont(id: string, name: string, group: string, scripts: string[]): CatalogFont {
  const font: CatalogFont = {
    id: id, name: name, group: group, license: 'OFL-1.1', scripts: scripts, size: 400000, kept: false
  };
  return font;
}

const usedIn = (n: number): string => n === 1 ? 'Used in 1 note' : `Used in ${n} notes`;

/** UI-27 on HarmonyOS: the font menu, More fonts and Settings › Fonts in this library (f2, f3, f8-m12). */
export default function fontChoicesTest() {
  describe('FontChoices', () => {
    it('theKeptFontLineReadsAsDesigned', 0, () => {
      // f8-m12: "Serif · 412 KB · Used in 3 notes", "Arabic · 1.1 MB · Used in 1 note", "… · Not used".
      expect(keptFontDetails(kept('fraunces', 'Fraunces', 412000, 3), 'Serif', 'en', usedIn, 'Not used'))
        .assertEqual('Serif · 412 KB · Used in 3 notes');
      expect(keptFontDetails(kept('naskh', 'Noto Naskh Arabic', 1100000, 1), 'Arabic', 'en', usedIn, 'Not used'))
        .assertEqual('Arabic · 1.1 MB · Used in 1 note');
      expect(keptFontDetails(kept('caveat', 'Caveat', 380000, 0), 'Handwriting', 'en', usedIn, 'Not used'))
        .assertEqual('Handwriting · 380 KB · Not used');
      // A family the catalog no longer lists has no group.
      expect(keptFontLine('', '412 KB', 'Not used')).assertEqual('412 KB · Not used');
    });

    it('theSizeTextIsKbOrMb', 0, () => {
      expect(formatSize(412000, 'en')).assertEqual('412 KB');
      expect(formatSize(1100000, 'en')).assertEqual('1.1 MB');
      expect(formatSize(820, 'en')).assertEqual('820 B');
    });

    it('onlyAFontNoNoteUsesHasRemove', 0, () => {
      expect(canRemove(kept('caveat', 'Caveat', 380000, 0))).assertTrue();
      expect(canRemove(kept('fraunces', 'Fraunces', 412000, 3))).assertFalse();
      // A core without the counts: "used" decides, and the line claims no count.
      const older: KeptFont = kept('lora', 'Lora', 300000, 0);
      older.used = true;
      expect(canRemove(older)).assertFalse();
      expect(keptFontDetails(older, 'Serif', 'en', usedIn, 'Not used')).assertEqual('Serif · 300 KB');
    });

    it('aDownloadWaitsForWifiOrACable', 0, () => {
      // Offline: only kept fonts can be picked.
      expect(downloadBlock(false, false, false)).assertEqual(DOWNLOAD_OFFLINE);
      expect(downloadBlock(false, true, true)).assertEqual(DOWNLOAD_OFFLINE);
      // Mobile data with the setting off: Needs Wi-Fi; on, it downloads.
      expect(downloadBlock(true, true, false)).assertEqual(DOWNLOAD_WIFI);
      expect(downloadBlock(true, true, true)).assertEqual(DOWNLOAD_OK);
      // Wi-Fi or a cable: always.
      expect(downloadBlock(true, false, false)).assertEqual(DOWNLOAD_OK);
      // Mobile only when neither Wi-Fi nor Ethernet carries the connection.
      expect(isMobileOnly(true, false, false)).assertTrue();
      expect(isMobileOnly(true, true, false)).assertFalse();
      expect(isMobileOnly(true, false, true)).assertFalse();
      expect(isMobileOnly(false, true, false)).assertFalse();
    });

    it('thePreviewIsThePersonsWordsInTheFontsScript', 0, () => {
      const fraunces = catalogFont('fraunces', 'Fraunces', 'serif', ['latin']);
      const naskh = catalogFont('noto-naskh-arabic', 'Noto Naskh Arabic', 'arabic', ['arabic', 'latin']);
      const jp = catalogFont('noto-serif-jp', 'Noto Serif JP', 'cjk', ['japanese']);
      expect(previewLine('The pendulum', fraunces)).assertEqual('The pendulum');
      expect(previewLine('The pendulum', naskh)).assertEqual(ARABIC_SAMPLE);
      expect(previewLine('The pendulum', jp)).assertEqual(CJK_SAMPLE);
      // Words in the font's own script stay the person's.
      expect(previewLine('البندول', naskh)).assertEqual('البندول');
      expect(previewLine('振り子', jp)).assertEqual('振り子');
      // No words: the font's name.
      expect(previewLine('', fraunces)).assertEqual('Fraunces');
      // The words come from the box or note: its first line with letters, without Markdown marks.
      expect(previewWords('\n## Lab 4: the **pendulum**\nGoal')).assertEqual('Lab 4: the pendulum');
      expect(previewWords('- [ ] measure each length')).assertEqual('measure each length');
      expect(previewWords('   ')).assertEqual('');
      expect(previewWords('x'.repeat(80)).length).assertEqual(60);
    });

    it('searchFiltersByNameAndGroup', 0, () => {
      const all = [
        catalogFont('fraunces', 'Fraunces', 'serif', ['latin']),
        catalogFont('nunito', 'Nunito', 'sans', ['latin']),
        catalogFont('caveat', 'Caveat', 'handwriting', ['latin']),
        catalogFont('noto-naskh-arabic', 'Noto Naskh Arabic', 'arabic', ['arabic'])
      ];
      expect(filterCatalog(all, '', '').length).assertEqual(4);
      expect(filterCatalog(all, 'NUN', '')[0].id).assertEqual('nunito');
      expect(filterCatalog(all, ' noto ', '').length).assertEqual(1);
      expect(filterCatalog(all, '', 'serif').length).assertEqual(1);
      expect(filterCatalog(all, 'caveat', 'serif').length).assertEqual(0);
      // The design's groups, by the core's ids; '' is All.
      expect(CATALOG_GROUPS.join(',')).assertEqual(',serif,sans,handwriting,mono,arabic,cjk');
    });

    it('theMenuListsBuiltInFontsThenKeptOnesByName', 0, () => {
      const builtIn = builtInOptions(['System', 'Monospace', 'Handwriting']);
      expect(builtIn.map((o: FontOption) => o.id).join(',')).assertEqual('system,monospace,handwriting');
      expect(builtIn[1].family).assertEqual('monospace');
      expect(builtIn[2].family).assertEqual('Caveat');
      const keptRows = keptOptions([kept('nunito', 'Nunito', 1, 0), kept('fraunces', 'Fraunces', 1, 2)],
        (id: string) => id === 'fraunces');
      expect(keptRows.map((o: FontOption) => o.id).join(',')).assertEqual('fraunces,nunito');
      // A registered family draws its name in itself; one that is not, in the system font.
      expect(keptRows[0].family).assertEqual('fraunces');
      expect(keptRows[1].family).assertEqual(SYSTEM_FAMILY);
      const rows = menuOptions(builtIn, keptRows);
      expect(rows.length).assertEqual(5);
      expect(rows[3].builtIn).assertFalse();
      // Older style names mean the same fonts; a font not kept here marks System.
      expect(normalizedFont('mono')).assertEqual('monospace');
      expect(normalizedFont('caveat')).assertEqual('handwriting');
      expect(optionFor(rows, 'caveat')?.id ?? '').assertEqual('handwriting');
      expect(optionFor(rows, 'fraunces')?.id ?? '').assertEqual('fraunces');
      expect(optionFor(rows, 'lora')?.id ?? '').assertEqual('system');
    });

    it('aPickGoesIntoTheStyleAndTheNotesFont', 0, () => {
      // One merge patch: the rest of the box's style stays.
      expect(fontStylePatch('fraunces')).assertEqual('{"style":{"font":"fraunces"}}');
      expect(fontStylePatch('a"b')).assertEqual('{"style":{"font":"a\\"b"}}');
      // A Markdown note draws in its font: built in, kept and registered, else the reading font.
      const registered = (id: string): boolean => id === 'fraunces';
      expect(noteFontFamily('', registered, 'Inkstead Text')).assertEqual('Inkstead Text');
      expect(noteFontFamily('fraunces', registered, 'Inkstead Text')).assertEqual('fraunces');
      expect(noteFontFamily('lora', registered, 'Inkstead Text')).assertEqual('Inkstead Text');
      expect(noteFontFamily('handwriting', registered, 'Inkstead Text')).assertEqual('Caveat');
      expect(noteFontFamily('system', registered, 'Inkstead Text')).assertEqual(SYSTEM_FAMILY);
      // The note's font is its `font` property, without quotes; none without it.
      const props: NoteProperty[] = [{ key: 'tags', value: '["lab"]' }, { key: 'font', value: '"caveat"' }];
      expect(noteFontOf(props)).assertEqual('caveat');
      const plain: NoteProperty[] = [{ key: 'Font', value: ' fraunces ' }];
      expect(noteFontOf(plain)).assertEqual('fraunces');
      expect(noteFontOf([])).assertEqual('');
    });
  });
}
