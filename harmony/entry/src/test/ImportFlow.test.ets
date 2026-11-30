// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { ImportIssue, ImportReport, NotebookImport } from 'libinkstead_ohos.so';
import {
  GetStarted, IMPORT_APPS, ImportApp, ImportAppGroup, importFailureOf, importGroups, ImportOutcome, ImportProgress, ImportStat
} from '../main/ets/core/ImportFlow';

function words(app: ImportApp): string {
  if (app.id === 'goodnotes') {
    return 'Notebooks with editable ink. .goodnotes files';
  }
  if (app.id === 'evernote') {
    return 'Notes from an .enex export';
  }
  if (app.id === 'noteful') {
    return 'Notebooks exported as PDF';
  }
  return '';
}

function app(id: string): ImportApp {
  return IMPORT_APPS.find((a: ImportApp) => a.id === id) as ImportApp;
}

function notebook(title: string, pages: number, issues: number): NotebookImport {
  const list: NotebookImport = {
    format: 'goodnotes', title: title, items: [], pages: pages, strokes: pages * 10, images: 0, texts: 0, issues: []
  };
  for (let i = 0; i < issues; i++) {
    list.issues.push({ code: 'audio', count: 1, pages: [] });
  }
  return list;
}

function exchange(notes: number, notebooks: number, files: number, missing: string[]): ImportReport {
  return {
    source: 'evernote', folder: 'Evernote', notes: notes, notebooks: notebooks, files: files, folders: 0, relinked: 0,
    issues: missing.map((p: string) => {
      const issue: ImportIssue = { kind: 'missingAttachment', path: p, detail: '' };
      return issue;
    }),
    issueCount: missing.length, unresolvedLinks: 0, plugins: []
  };
}

function ids(groups: ImportAppGroup[]): string {
  return groups.map((g: ImportAppGroup) => g.apps.map((a: ImportApp) => a.id).join('+')).join(',');
}

function stats(list: ImportStat[]): string {
  return list.map((s: ImportStat) => `${s.kind}:${s.count}:${s.skipped}`).join(',');
}

export default function importFlowTest() {
  describe('ImportFlow', () => {
    it('aFailedImportSaysWhatWasChosen', 0, () => {
      expect(importFailureOf(app('obsidian'), 1)).assertEqual('folder');
      expect(importFailureOf(app('niman'), 1)).assertEqual('folder');
      expect(importFailureOf(app('inkstead'), 1)).assertEqual('archive');
      expect(importFailureOf(app('evernote'), 1)).assertEqual('export');
      expect(importFailureOf(app('evernote'), 3)).assertEqual('exports');
      expect(importFailureOf(app('onenote'), 1)).assertEqual('export');
      // Signed in to an account: no file was chosen.
      expect(importFailureOf(app('onenote'), 0)).assertEqual('account');
    });

    it('givesEveryAppItsOwnMonogram', 0, () => {
      const seen: string[] = [];
      for (const a of IMPORT_APPS) {
        expect(seen.indexOf(a.initial)).assertEqual(-1);
        seen.push(a.initial);
      }
    });
    it('searchFiltersByNameAndWords', 0, () => {
      expect(importGroups('', IMPORT_APPS, words).length).assertEqual(3);
      expect(ids(importGroups('  GOODnotes ', IMPORT_APPS, words))).assertEqual('goodnotes');
      expect(ids(importGroups('.enex', IMPORT_APPS, words))).assertEqual('evernote');
      expect(importGroups('pdf', IMPORT_APPS, words)[0].group).assertEqual('handwriting');
      expect(importGroups('bear notes', IMPORT_APPS, words).length).assertEqual(0);
      expect(importGroups('', IMPORT_APPS, words)[1].apps.map((a: ImportApp) => a.id).join(','))
        .assertEqual('obsidian,evernote,niman');
    });

    it('leavesOutWhatThisBuildCannotRead', 0, () => {
      const shown = IMPORT_APPS.filter((a: ImportApp) => a.available(false, false)).map((a: ImportApp) => a.id);
      expect(shown.join(',')).assertEqual('noteful,starnote,other');
    });

    it('countsTheChecklist', 0, () => {
      const fresh = new GetStarted(false, false);
      expect(fresh.doneCount()).assertEqual(1);
      expect(fresh.total()).assertEqual(4);
      expect(fresh.fraction()).assertEqual(0.25);
      expect(new GetStarted(false, true).doneCount()).assertEqual(2);
    });

    it('namesTheItemBeingRead', 0, () => {
      const p = new ImportProgress(2, 12);
      expect(p.current()).assertEqual(3);
      expect(p.percent()).assertEqual(16);
      expect(p.counted()).assertTrue();
      expect(new ImportProgress(12, 12).current()).assertEqual(12);
      expect(new ImportProgress(0, 1).counted()).assertFalse();
      expect(new ImportProgress(0, 0).percent()).assertEqual(0);
    });

    it('countsNotebooksPagesAndStrokes', 0, () => {
      const o = new ImportOutcome(app('goodnotes'), '');
      o.notebooks = [notebook('Physics', 3, 1), notebook('Maths', 5, 0)];
      o.failed = ['Locked.goodnotes'];
      expect(o.unit()).assertEqual('notebooks');
      expect(o.count()).assertEqual(2);
      expect(stats(o.stats())).assertEqual('notebooks:2:1,pages:8:0,strokes:80:0');
      expect(o.lookCount()).assertEqual(2);
    });

    it('mergesCoreReports', 0, () => {
      const o = new ImportOutcome(app('evernote'), 'Evernote');
      o.exchange = [exchange(10, 0, 4, ['A']), exchange(5, 0, 0, ['B'])];
      expect(o.unit()).assertEqual('notes');
      expect(o.count()).assertEqual(15);
      expect(stats(o.stats())).assertEqual('notes:15:0,files:4:0');
      expect(o.findings().length).assertEqual(1);
      expect(o.findings()[0].count).assertEqual(2);
      expect(o.lookCount()).assertEqual(1);
    });

    it('callsPlainFilesItemsAndPdfExportsNotebooks', 0, () => {
      const other = new ImportOutcome(app('other'), '');
      other.files = 3;
      other.officeNote = 'Report.docx could not be read';
      expect(other.unit()).assertEqual('items');
      expect(stats(other.stats())).assertEqual('items:3:0');
      expect(other.lookCount()).assertEqual(1);
      const pdfs = new ImportOutcome(app('noteful'), '');
      pdfs.files = 2;
      pdfs.failed = ['x.pdf'];
      expect(pdfs.unit()).assertEqual('notebooks');
      expect(stats(pdfs.stats())).assertEqual('notebooks:2:1');
    });
  });
}
