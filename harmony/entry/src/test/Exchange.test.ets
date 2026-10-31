// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { ImportReport } from 'libinkstead_ohos.so';
import { exportFormatsOf, ImportFinding, importFindings, libraryExchanges } from '../main/ets/core/ExchangeBridge';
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

export default function exchangeTest() {
  describe('Exchange', () => {
    it('lists the export formats per kind', 0, () => {
      expect(exportFormatsOf('notebook').join(',')).assertEqual('pdf,png,markdown');
      expect(exportFormatsOf('note').join(',')).assertEqual('pdf,markdown');
      expect(exportFormatsOf('folder').join(',')).assertEqual('zip');
      expect(exportFormatsOf('file').length).assertEqual(0);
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

    it('hides export and import with the stub', 0, () => {
      expect(libraryExchanges(new StubLibrary())).assertFalse();
    });
  });
}
