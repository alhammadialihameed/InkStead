// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { ImportReport, LibraryItem, OneNoteNotebook } from 'libinkstead_ohos.so';
import { StubLibrary } from '../main/ets/core/StubCore';
import { IMPORT_APPS, ImportApp } from '../main/ets/core/ImportFlow';
import {
  ImportChoices, ImportOptionId, isBackupName, isOneNoteRedirect, isPdfName, ONENOTE_REDIRECT_URI, libraryImportsOptions, oneNoteClientId,
  optionOn, optionsOf, optionToggled, readsPdfExports, signsIn, StubOneNote, takesBackup
} from '../main/ets/core/ImportOptions';

function app(id: string): ImportApp {
  return IMPORT_APPS.find((a: ImportApp) => a.id === id) as ImportApp;
}

/** Finishing ORG-19: the sheet's options, backups, and OneNote through a Microsoft account. */
export default function importOptionsTest() {
  describe('ImportOptions', () => {
    it('optionsArePerAppAndStartAsThePrototype', 0, () => {
      expect(optionsOf(app('goodnotes')).join(',')).assertEqual('folders,ink,search');
      expect(optionsOf(app('notability')).join(',')).assertEqual('folders,ink,audio,search');
      expect(optionsOf(app('onenote')).join(',')).assertEqual('folders,ink,audio,search');
      expect(optionsOf(app('obsidian')).length).assertEqual(0);
      const c = new ImportChoices();
      const ids: ImportOptionId[] = ['folders', 'ink', 'audio', 'search'];
      expect(ids.map((id: ImportOptionId) => `${optionOn(c, id)}`).join(',')).assertEqual('true,true,true,false');
      const flat = optionToggled(c, 'ink');
      expect(flat.keepInk).assertFalse();
      expect(flat.keepFolders).assertTrue();
      expect(c.keepInk).assertTrue();
      expect(JSON.stringify(flat.core())).assertEqual('{"keepFolders":true,"keepInk":false,"recordings":true}');
    });

    it('backupsAndSignIn', 0, () => {
      expect(signsIn(app('onenote'))).assertTrue();
      expect(signsIn(app('evernote'))).assertFalse();
      expect(IMPORT_APPS.filter((a: ImportApp) => takesBackup(a)).map((a: ImportApp) => a.id).join(','))
        .assertEqual('goodnotes,notability,noteful,starnote');
      expect(readsPdfExports(app('starnote'))).assertTrue();
      expect(readsPdfExports(app('goodnotes'))).assertFalse();
      expect(isBackupName('Noteful Backup.NBK')).assertTrue();
      expect(isBackupName('export.zip')).assertTrue();
      expect(isBackupName('Biology.pdf')).assertFalse();
      expect(isPdfName('Biology.PDF')).assertTrue();
    });

    it('oneNoteClientIdAndRedirect', 0, () => {
      expect(oneNoteClientId('abc', 'drive')).assertEqual('abc');
      expect(oneNoteClientId(' ', 'drive')).assertEqual('drive');
      expect(oneNoteClientId('', '')).assertEqual('');
      expect(ONENOTE_REDIRECT_URI).assertEqual('org.inkstead.app://onenote');
      expect(isOneNoteRedirect(`${ONENOTE_REDIRECT_URI}?code=x&state=y`)).assertTrue();
      expect(isOneNoteRedirect('org.inkstead.app:/onenote?code=x&state=y')).assertTrue();
      expect(isOneNoteRedirect('org.inkstead.app://oauth?code=x&state=y')).assertFalse();
      expect(isOneNoteRedirect('org.inkstead.app:/oauth?code=x&state=y')).assertFalse();
      expect(isOneNoteRedirect('https://evil.example/onenote?code=x')).assertFalse();
      expect(isOneNoteRedirect(undefined)).assertFalse();
    });

    it('theStubHasTheNewImports', 0, () => {
      expect(libraryImportsOptions(new StubLibrary())).assertTrue();
    });

    it('aStubAccountImportsTheChosenNotebook', 0, async () => {
      const lib = new StubLibrary();
      const service = new StubOneNote();
      const handle = await service.finish('org.inkstead.app:/onenote?code=x&state=stub');
      const books = await service.notebooks(handle);
      expect(books.map((b: OneNoteNotebook) => b.name).join(',')).assertEqual('School,Home');
      const report: ImportReport = await service.importInto(lib, handle, ['nb-school'], '', new ImportChoices());
      expect(report.folder).assertEqual('School');
      expect(report.notes).assertEqual(2);
      expect(service.progress(handle).pagesDone).assertEqual(2);
      expect(lib.listFolder('School', { field: 'name', ascending: true, foldersFirst: true }).some((i: LibraryItem) => i.name === 'Chemistry')).assertTrue();
      service.signOut(handle);
      let failed = false;
      try {
        await service.notebooks(handle);
      } catch (e) {
        failed = true;
      }
      expect(failed).assertTrue();
    });
  });
}
