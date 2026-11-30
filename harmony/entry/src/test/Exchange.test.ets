// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { ExportFormat, ImportReport } from 'libinkstead_ohos.so';
import {
  exportFormatsOf, exportWholeLibrary, ImportFinding, importFindings, libraryExchanges, libraryImportsAppExports,
  ONENOTE_SUFFIXES
} from '../main/ets/core/ExchangeBridge';
import { StubLibrary } from '../main/ets/core/StubCore';

function report(): ImportReport {
  return {
    source: 'obsidian',
    folder: 'Imports/Vault',
    notes: 3,
    notebooks: 0,
    files: 2,
    folders: 1,
    relinked: 1,
    issues: [
      { kind: 'appSettings', path: '.obsidian', detail: '' },
      { kind: 'unresolvedLink', path: 'Vault/Ideas.md', detail: 'Missing' },
      { kind: 'unsafePath', path: '../evil.md', detail: '' },
      { kind: 'trash', path: '.trash', detail: '' }
    ],
    issueCount: 4,
    unresolvedLinks: 7,
    plugins: ['dataview']
  };
}

/** Keeps what it is asked to export. */
class ExportCalls extends StubLibrary {
  calls: string[] = [];

  exportItem(path: string, format: ExportFormat, destDir: string, dpi: number, withHistory: boolean): string[] {
    this.calls.push(`'${path}' ${format} ${destDir} ${dpi} ${withHistory}`);
    return [`${destDir}/Inkstead.zip`];
  }
}

export default function exchangeTest() {
  describe('Exchange', () => {
    it('lists the export formats per kind', 0, () => {
      expect(exportFormatsOf('notebook').join(',')).assertEqual('pdf,png,markdown');
      expect(exportFormatsOf('note').join(',')).assertEqual('pdf,markdown');
      expect(exportFormatsOf('folder').join(',')).assertEqual('zip');
      expect(exportFormatsOf('file').length).assertEqual(0);
    });

    it('exports the whole library from its root, with or without the history', 0, () => {
      const lib = new ExportCalls();
      expect(exportWholeLibrary(lib, '/cache', true).join(',')).assertEqual('/cache/Inkstead.zip');
      exportWholeLibrary(lib, '/cache', false);
      expect(lib.calls.join(',')).assertEqual(`'' zip /cache 300 true,'' zip /cache 300 false`);
    });

    it('groups the findings of a report in order', 0, () => {
      const findings = importFindings(report());
      expect(findings.map((f: ImportFinding) => f.id).join(',')).assertEqual('links,unsafe,settings,trash,plugins');
      expect(findings[0].count).assertEqual(7);
      expect(findings[0].entries[0]).assertEqual('Vault/Ideas.md: Missing');
    });

    it('has nothing to report for a clean import', 0, () => {
      const clean = report();
      clean.issues = [];
      clean.unresolvedLinks = 0;
      clean.plugins = [];
      expect(importFindings(clean).length).assertEqual(0);
    });

    it('lists what an import from another app left out', 0, () => {
      const r = report();
      r.source = 'evernote';
      r.unresolvedLinks = 0;
      r.plugins = [];
      r.issues = [
        { kind: 'appLink', path: 'Travel/List.md', detail: 'Old note' },
        { kind: 'encryptedText', path: 'Travel/List.md', detail: '' },
        { kind: 'unsupported', path: 'Travel/Map.md', detail: 'iframe' },
        { kind: 'missingAttachment', path: 'Travel/Map.md', detail: '' }
      ];
      const findings = importFindings(r);
      expect(findings.map((f: ImportFinding) => f.id).join(',')).assertEqual('encryptedText,missing,unsupported,appLinks');
      expect(findings[2].entries[0]).assertEqual('Travel/Map.md: iframe');
      expect(findings[3].entries[0]).assertEqual('Travel/List.md: Old note');
    });

    it('picks OneNote sections, packages and web pages', 0, () => {
      expect(ONENOTE_SUFFIXES.join(',')).assertEqual('.one,.onepkg,.mht,.mhtml');
    });

    it('hides export and import with the stub', 0, () => {
      expect(libraryExchanges(new StubLibrary())).assertFalse();
      expect(libraryImportsAppExports(new StubLibrary())).assertFalse();
    });
  });
}
