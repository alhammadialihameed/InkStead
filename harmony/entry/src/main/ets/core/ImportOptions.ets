// SPDX-License-Identifier: GPL-3.0-or-later

import inkstead, {
  ImportOptions as CoreImportOptions,
  ImportReport,
  InkLibrary,
  NotebookImport,
  OneNoteNotebook,
  OneNoteProgress
} from 'libinkstead_ohos.so';
import { BuildConfig } from '../common/BuildConfig';
import { isNativeCore } from './CoreBridge';
import { ImportApp } from './ImportFlow';

// Finishing ORG-19 on HarmonyOS: the import sheet's options (flow 1, "3. Options"), PDF exports
// with their ink recovered, whole backups, and OneNote through a Microsoft account. The same rules
// as the Android app's ImportOptions.kt; the core does the work.

/** The sheet's choices. The first three go to the core; recognizeNow is the app's. */
export class ImportChoices {
  keepFolders: boolean = true;
  keepInk: boolean = true;
  recordings: boolean = true;
  recognizeNow: boolean = false;

  copy(): ImportChoices {
    const c = new ImportChoices();
    c.keepFolders = this.keepFolders;
    c.keepInk = this.keepInk;
    c.recordings = this.recordings;
    c.recognizeNow = this.recognizeNow;
    return c;
  }

  core(): CoreImportOptions {
    return { keepFolders: this.keepFolders, keepInk: this.keepInk, recordings: this.recordings };
  }
}

export type ImportOptionId = 'folders' | 'ink' | 'audio' | 'search';

export const IMPORT_OPTIONS: ImportOptionId[] = ['folders', 'ink', 'audio', 'search'];

export function optionOn(c: ImportChoices, id: ImportOptionId): boolean {
  if (id === 'folders') {
    return c.keepFolders;
  }
  if (id === 'ink') {
    return c.keepInk;
  }
  if (id === 'audio') {
    return c.recordings;
  }
  return c.recognizeNow;
}

export function optionToggled(c: ImportChoices, id: ImportOptionId): ImportChoices {
  const n = c.copy();
  if (id === 'folders') {
    n.keepFolders = !c.keepFolders;
  } else if (id === 'ink') {
    n.keepInk = !c.keepInk;
  } else if (id === 'audio') {
    n.recordings = !c.recordings;
  } else {
    n.recognizeNow = !c.recognizeNow;
  }
  return n;
}

/** The options that do something for this app. */
export function optionsOf(app: ImportApp): ImportOptionId[] {
  if (app.id === 'goodnotes' || app.id === 'noteful' || app.id === 'starnote') {
    return ['folders', 'ink', 'search'];
  }
  if (app.id === 'notability' || app.id === 'onenote') {
    return ['folders', 'ink', 'audio', 'search'];
  }
  return [];
}

/** OneNote can be read straight from a Microsoft account. */
export function signsIn(app: ImportApp): boolean {
  return app.id === 'onenote';
}

/** The apps whose whole backup folder or archive the core reads. */
export function takesBackup(app: ImportApp): boolean {
  return app.id === 'goodnotes' || app.id === 'notability' || app.id === 'noteful' || app.id === 'starnote';
}

/** Noteful and StarNote: their PDFs carry the handwriting to recover. */
export function readsPdfExports(app: ImportApp): boolean {
  return app.id === 'noteful' || app.id === 'starnote';
}

function suffix(name: string): string {
  const dot = name.lastIndexOf('.');
  return dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
}

/** A backup archive: a `.zip`, or Noteful's `.nbk`. */
export function isBackupName(name: string): boolean {
  const s = suffix(name);
  return s === 'zip' || s === 'nbk';
}

export function isPdfName(name: string): boolean {
  return suffix(name) === 'pdf';
}

/** Whether this library object has the ORG-19 imports with options; the stub has them. */
export function libraryImportsOptions(lib: InkLibrary): boolean {
  return typeof lib.importPdfExport === 'function' && typeof lib.importBackup === 'function' &&
    typeof lib.importNotebookWith === 'function' && typeof lib.importAppExportWith === 'function';
}

// OneNote through a Microsoft account

/** Where the sign-in comes back; module.json5 routes the scheme to EntryAbility. Register it with the Entra app. */
export const ONENOTE_REDIRECT_URI: string = 'org.inkstead.app://onenote';

/** The Entra application id of this build: OneNote's own, else OneDrive's. */
export function oneNoteClientId(own: string = BuildConfig.ONENOTE_CLIENT_ID,
  oneDrive: string = BuildConfig.ONEDRIVE_CLIENT_ID): string {
  const id = own.trim();
  return id.length > 0 ? id : oneDrive.trim();
}

/** True for the redirect of a OneNote sign-in: `org.inkstead.app://onenote?code=...` (one slash too). */
export function isOneNoteRedirect(uri: string | undefined): boolean {
  if (uri === undefined) {
    return false;
  }
  const s = uri.trim();
  const colon = s.indexOf(':');
  if (colon < 0 || s.substring(0, colon).toLowerCase() !== 'org.inkstead.app') {
    return false;
  }
  let path = s.substring(colon + 1);
  while (path.startsWith('/')) {
    path = path.substring(1);
  }
  const end = path.search(/[?#]/);
  if (end >= 0) {
    path = path.substring(0, end);
  }
  while (path.endsWith('/')) {
    path = path.substring(0, path.length - 1);
  }
  return path === 'onenote';
}

/** Signs in and reads a Microsoft account: the core's, or a made-up one without the core. */
export interface OneNoteService {
  /** The sign-in page to open. */
  start(clientId: string, redirectUri: string): string;
  /** Resolves to the account's handle. */
  finish(redirectUrl: string): Promise<string>;
  notebooks(handle: string): Promise<OneNoteNotebook[]>;
  importInto(lib: InkLibrary, handle: string, ids: string[], parent: string, choices: ImportChoices): Promise<ImportReport>;
  progress(handle: string): OneNoteProgress;
  cancel(handle: string): void;
  signOut(handle: string): void;
}

/** True when the packaged core can sign in to Microsoft. */
export function hasNativeOneNote(): boolean {
  return isNativeCore() && typeof inkstead.onenoteSignInStart === 'function' &&
    typeof inkstead.onenoteSignInFinish === 'function';
}

class NativeOneNote implements OneNoteService {
  start(clientId: string, redirectUri: string): string {
    return inkstead.onenoteSignInStart(clientId, redirectUri).url;
  }

  finish(redirectUrl: string): Promise<string> {
    return inkstead.onenoteSignInFinish(redirectUrl);
  }

  notebooks(handle: string): Promise<OneNoteNotebook[]> {
    return inkstead.onenoteNotebooks(handle);
  }

  importInto(lib: InkLibrary, handle: string, ids: string[], parent: string,
    choices: ImportChoices): Promise<ImportReport> {
    return lib.importOnenote(handle, ids, parent, choices.core());
  }

  progress(handle: string): OneNoteProgress {
    return inkstead.onenoteProgress(handle);
  }

  cancel(handle: string): void {
    inkstead.onenoteCancel(handle);
  }

  signOut(handle: string): void {
    inkstead.onenoteSignOut(handle);
  }
}

export const STUB_ONENOTE_BOOKS: OneNoteNotebook[] = [
  {
    id: 'nb-school', name: 'School', sections: [
      { id: 's-bio', name: 'Biology', groups: [] },
      { id: 's-chem', name: 'Chemistry', groups: ['Year 2'] }
    ]
  },
  { id: 'nb-home', name: 'Home', sections: [{ id: 's-recipes', name: 'Recipes', groups: [] }] }
];

/** A made-up account for the stub core and the tests: one note per section. */
export class StubOneNote implements OneNoteService {
  signedOut: boolean = false;
  private state: OneNoteProgress = { sectionsDone: 0, sections: 0, pagesDone: 0, pages: 0, title: '' };

  start(clientId: string, redirectUri: string): string {
    return 'https://login.example/onenote?state=stub';
  }

  finish(redirectUrl: string): Promise<string> {
    this.signedOut = false;
    return Promise.resolve('stub');
  }

  notebooks(handle: string): Promise<OneNoteNotebook[]> {
    return this.signedOut ? Promise.reject(new Error('signed out')) : Promise.resolve(STUB_ONENOTE_BOOKS);
  }

  importInto(lib: InkLibrary, handle: string, ids: string[], parent: string,
    choices: ImportChoices): Promise<ImportReport> {
    const books = STUB_ONENOTE_BOOKS.filter((b: OneNoteNotebook) => ids.indexOf(b.id) >= 0);
    const sections = books.flatMap((b: OneNoteNotebook) => b.sections);
    this.state = { sectionsDone: 0, sections: sections.length, pagesDone: 0, pages: sections.length, title: '' };
    const top = lib.createFolder(parent, books.length === 1 ? books[0].name : 'OneNote').path;
    sections.forEach((s, i: number) => {
      const folder = choices.keepFolders ? lib.createFolder(top, s.name).path : top;
      lib.createNote(folder, s.name);
      this.state = { sectionsDone: i + 1, sections: sections.length, pagesDone: i + 1, pages: sections.length, title: s.name };
    });
    const report: ImportReport = {
      source: 'onenote', folder: top, notes: sections.length, notebooks: 0, files: 0,
      folders: choices.keepFolders ? sections.length : 0, relinked: 0, issues: [], issueCount: 0,
      unresolvedLinks: 0, plugins: []
    };
    return Promise.resolve(report);
  }

  progress(handle: string): OneNoteProgress {
    return this.state;
  }

  cancel(handle: string): void {
  }

  signOut(handle: string): void {
    this.signedOut = true;
  }
}

/** The service of this build, or null when OneNote cannot be read from an account. */
export function oneNoteService(): OneNoteService | null {
  if (hasNativeOneNote()) {
    return new NativeOneNote();
  }
  return isNativeCore() ? null : new StubOneNote();
}

/** Whether "Sign in with Microsoft" works in this build. */
export function oneNoteConfigured(): boolean {
  if (!isNativeCore()) {
    return true;
  }
  return hasNativeOneNote() && oneNoteClientId().length > 0;
}

/** "5 sections" and so on: the count of a notebook's sections. */
export function sectionCount(book: OneNoteNotebook): number {
  return book.sections.length;
}

/** What one PDF or backup import brought, for the report. */
export function backupAsNotebook(report: ImportReport): NotebookImport {
  return {
    format: 'backup', title: report.folder.substring(report.folder.lastIndexOf('/') + 1), items: [], pages: 0,
    strokes: 0, images: 0, texts: 0, issues: []
  };
}
