// SPDX-License-Identifier: GPL-3.0-or-later

import { ImportReport, NotebookImport } from 'libinkstead_ohos.so';
import { ImportFinding, importFindings } from './ExchangeBridge';

// The logic behind the empty library and the import sheet of flow 1 (Empty library A1, Choose
// app A1, Choose backup A1, Importing A2, Report A2): which apps the sheet lists, the search over
// them, the "Get started" checklist, the progress line and what the report counts. The same
// rules as the Android app's ImportFlow.kt; the words live in the string files.

/** How an app's export is picked and read: files one by one, a folder, an app export, an Inkstead .zip. */
export type ImportPick = 'files' | 'folder' | 'appExport' | 'archive';

/** What an import needs from this build. */
export type ImportNeeds = 'nothing' | 'notebookImporter' | 'exchange';

export type ImportGroupId = 'handwriting' | 'text' | 'other';

export class ImportApp {
  id: string;
  /** The app's own name (not translated); "Other files" is translated in the sheet. */
  title: string;
  initial: string;
  group: ImportGroupId;
  pick: ImportPick;
  needs: ImportNeeds;
  /** File suffixes for the picker; empty for a folder or for anything the library imports. */
  suffixes: string[];

  constructor(id: string, title: string, initial: string, group: ImportGroupId, pick: ImportPick, needs: ImportNeeds,
    suffixes: string[]) {
    this.id = id;
    this.title = title;
    this.initial = initial;
    this.group = group;
    this.pick = pick;
    this.needs = needs;
    this.suffixes = suffixes;
  }

  available(exchange: boolean, notebookImporter: boolean): boolean {
    if (this.needs === 'notebookImporter') {
      return notebookImporter;
    }
    if (this.needs === 'exchange') {
      return exchange;
    }
    return true;
  }

  /** Notebooks come in from the handwriting apps, even as PDFs (Noteful, StarNote). */
  bringsNotebooks(): boolean {
    return this.group === 'handwriting';
  }
}

/**
 * Flow 1 (`import-options`, the reports): a handwriting app's files go into a new folder "Imported from Goodnotes".
 * Other files go where Import was pressed; folders, app exports and archives make their own place in the core.
 */
export function importsIntoOwnFolder(app: ImportApp): boolean {
  return app.pick === 'files' && app.id !== 'other';
}

/**
 * What a failed import was of (flow 1 `import-error`): a picked folder, one .zip, one or more exports of an app, or
 * notebooks from an account, where nothing was picked. Files that come in one by one fail in the report instead.
 */
export type ImportFailure = 'folder' | 'archive' | 'export' | 'exports' | 'account';

export function importFailureOf(app: ImportApp, picked: number): ImportFailure {
  if (picked === 0) {
    return 'account';
  }
  if (app.pick === 'folder') {
    return 'folder';
  }
  if (picked > 1) {
    return 'exports';
  }
  return app.pick === 'archive' ? 'archive' : 'export';
}

/** The apps of the import sheet, in the order of the prototype's groups. */
export const IMPORT_APPS: ImportApp[] = [
  new ImportApp('goodnotes', 'Goodnotes', 'G', 'handwriting', 'files', 'notebookImporter', ['.goodnotes']),
  new ImportApp('notability', 'Notability', 'N', 'handwriting', 'files', 'notebookImporter', ['.note']),
  new ImportApp('onenote', 'OneNote', 'O', 'handwriting', 'appExport', 'exchange', ['.one', '.onepkg', '.mht', '.mhtml']),
  new ImportApp('noteful', 'Noteful', 'Nf', 'handwriting', 'files', 'nothing', ['.pdf']),
  new ImportApp('starnote', 'StarNote', 'S', 'handwriting', 'files', 'nothing', ['.pdf']),
  new ImportApp('obsidian', 'Obsidian', 'Ob', 'text', 'folder', 'exchange', []),
  new ImportApp('evernote', 'Evernote', 'E', 'text', 'appExport', 'exchange', ['.enex']),
  new ImportApp('niman', 'Niman', 'Ni', 'text', 'folder', 'exchange', []),
  new ImportApp('other', 'Other files', '+', 'other', 'files', 'nothing', []),
  new ImportApp('inkstead', 'Inkstead', 'I', 'other', 'archive', 'exchange', ['.zip'])
];

export class ImportAppGroup {
  group: ImportGroupId;
  apps: ImportApp[];

  constructor(group: ImportGroupId, apps: ImportApp[]) {
    this.group = group;
    this.apps = apps;
  }
}

const GROUPS: ImportGroupId[] = ['handwriting', 'text', 'other'];

/**
 * The groups with the apps whose name, what-line or accepts-line holds `query` (any case, spaces
 * at the ends ignored); groups left empty are dropped. `words` gives an app's translated lines.
 */
export function importGroups(query: string, apps: ImportApp[], words: (app: ImportApp) => string): ImportAppGroup[] {
  const needle = query.trim().toLowerCase();
  const matches = (app: ImportApp): boolean =>
    needle.length === 0 || `${app.title} ${words(app)}`.toLowerCase().indexOf(needle) >= 0;
  return GROUPS
    .map((g: ImportGroupId) => new ImportAppGroup(g, apps.filter((a: ImportApp) => a.group === g && matches(a))))
    .filter((g: ImportAppGroup) => g.apps.length > 0);
}

/**
 * "Get started": where the library lives (done), bring notes over and write a first page (done
 * once the library holds something; the card is then gone), and other devices (done with sync).
 */
export class GetStarted {
  done: boolean[];

  constructor(hasNotes: boolean, syncOn: boolean) {
    this.done = [true, hasNotes, hasNotes, syncOn];
  }

  doneCount(): number {
    return this.done.filter((d: boolean) => d).length;
  }

  total(): number {
    return this.done.length;
  }

  fraction(): number {
    return this.doneCount() / this.total();
  }
}

/** The progress of a running import, item by item. */
export class ImportProgress {
  done: number;
  total: number;

  constructor(done: number, total: number) {
    this.done = done;
    this.total = total;
  }

  /** The item being read now, from 1: "Notebook 3 of 12". */
  current(): number {
    return this.total <= 0 ? 0 : Math.min(this.done + 1, this.total);
  }

  percent(): number {
    return this.total <= 0 ? 0 : Math.max(0, Math.min(100, Math.floor(this.done * 100 / this.total)));
  }

  /** One import call with no steps inside it: the line says "Reading the export" instead. */
  counted(): boolean {
    return this.total > 1;
  }
}

export type ImportUnit = 'notebooks' | 'notes' | 'items';

export type StatKind = 'notebooks' | 'notes' | 'items' | 'files' | 'pages' | 'strokes' | 'links';

export class ImportStat {
  kind: StatKind;
  count: number;
  skipped: number;

  constructor(kind: StatKind, count: number, skipped: number) {
    this.kind = kind;
    this.count = count;
    this.skipped = skipped;
  }
}

/** What an import brought in, from the core's reports. */
export class ImportOutcome {
  app: ImportApp;
  /** The folder the import went into: the new folder of a core import, else where Import was. */
  folder: string;
  notebooks: NotebookImport[] = [];
  exchange: ImportReport[] = [];
  /** Plain files copied as they are. */
  files: number = 0;
  /** Names of files that could not be read at all. */
  failed: string[] = [];
  /** Office files that could not become PDFs, as text; '' when none. */
  officeNote: string = '';

  constructor(app: ImportApp, folder: string) {
    this.app = app;
    this.folder = folder;
  }

  private notes(): number {
    return this.exchange.reduce((n: number, r: ImportReport) => n + Number(r.notes), 0);
  }

  private exchangeNotebooks(): number {
    return this.exchange.reduce((n: number, r: ImportReport) => n + Number(r.notebooks), 0);
  }

  private exchangeFiles(): number {
    return this.exchange.reduce((n: number, r: ImportReport) => n + Number(r.files), 0);
  }

  unit(): ImportUnit {
    if (this.exchange.length > 0) {
      const books = this.exchangeNotebooks();
      const notes = this.notes();
      if (books > 0 && notes === 0) {
        return 'notebooks';
      }
      return notes > 0 && books === 0 ? 'notes' : 'items';
    }
    return this.app.bringsNotebooks() || (this.notebooks.length > 0 && this.files === 0) ? 'notebooks' : 'items';
  }

  /** The headline's number: "12 notebooks are here". */
  count(): number {
    if (this.exchange.length > 0) {
      const unit = this.unit();
      if (unit === 'notebooks') {
        return this.exchangeNotebooks();
      }
      return unit === 'notes' ? this.notes() : this.notes() + this.exchangeNotebooks() + this.exchangeFiles();
    }
    return this.notebooks.length + this.files;
  }

  stats(): ImportStat[] {
    const out: ImportStat[] = [];
    if (this.exchange.length > 0) {
      out.push(new ImportStat('notes', this.notes(), 0));
      if (this.exchangeNotebooks() > 0) {
        out.push(new ImportStat('notebooks', this.exchangeNotebooks(), 0));
      }
      out.push(new ImportStat('files', this.exchangeFiles(), 0));
      const links = this.exchange.reduce((n: number, r: ImportReport) => n + Number(r.relinked), 0);
      if (links > 0) {
        out.push(new ImportStat('links', links, 0));
      }
      return out;
    }
    out.push(new ImportStat(this.unit() === 'notebooks' ? 'notebooks' : 'items', this.notebooks.length + this.files,
      this.failed.length));
    if (this.notebooks.length > 0) {
      out.push(new ImportStat('pages', this.notebooks.reduce((n: number, r: NotebookImport) => n + Number(r.pages), 0), 0));
      out.push(new ImportStat('strokes', this.notebooks.reduce((n: number, r: NotebookImport) => n + Number(r.strokes), 0), 0));
    }
    return out;
  }

  /** The core's findings of every vault, archive and app export, merged by kind. */
  findings(): ImportFinding[] {
    const out: ImportFinding[] = [];
    this.exchange.forEach((r: ImportReport) => {
      importFindings(r).forEach((f: ImportFinding) => {
        const same = out.find((o: ImportFinding) => o.id === f.id);
        if (same === undefined) {
          out.push(new ImportFinding(f.id, f.count, f.entries.slice()));
        } else {
          same.count += f.count;
          same.entries = same.entries.concat(f.entries);
        }
      });
    });
    return out;
  }

  notebooksWithIssues(): NotebookImport[] {
    return this.notebooks.filter((n: NotebookImport) => n.issues.length > 0);
  }

  /** "N things need a look": one row per finding, per notebook with issues, the failures and the Office files. */
  lookCount(): number {
    return this.findings().length + this.notebooksWithIssues().length + (this.failed.length > 0 ? 1 : 0) +
      (this.officeNote.length > 0 ? 1 : 0);
  }
}
