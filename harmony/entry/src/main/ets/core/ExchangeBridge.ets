// SPDX-License-Identifier: GPL-3.0-or-later

import { ExportFormat, ImportIssue, ImportReport, InkLibrary, ItemKind } from 'libinkstead_ohos.so';
import { isNativeCore } from './CoreBridge';

// M8 export and import (SYN-21, SYN-22, ORG-15, ORG-16). A native library built before M8 has
// none of these methods; then the menus leave them out.

/** What the OneNote item of Import › From another app picks: a section, a notebook package or a page
 * saved as a web page (ORG-19). */
export const ONENOTE_SUFFIXES: string[] = ['.one', '.onepkg', '.mht', '.mhtml'];

/** True when this library reads exports of other note apps (ORG-19). */
export function libraryImportsAppExports(lib: InkLibrary): boolean {
  return libraryExchanges(lib) && typeof lib.importAppExport === 'function';
}

/** True when this library can export and import (the M8 core; the stub cannot). */
export function libraryExchanges(lib: InkLibrary): boolean {
  return isNativeCore() && typeof lib.exportItem === 'function' && typeof lib.importArchive === 'function';
}

/** What an item of this kind can be exported as, in menu order; the core's rule. */
export function exportFormatsOf(kind: ItemKind): ExportFormat[] {
  if (kind === 'notebook') {
    return ['pdf', 'png', 'markdown'];
  }
  if (kind === 'note') {
    return ['pdf', 'markdown'];
  }
  if (kind === 'folder') {
    return ['zip'];
  }
  return [];
}

/**
 * The whole library as one .zip in `dir`: Settings › Backup and the import sheet's "Export library as .zip". It takes
 * no folder, so it can't be the open one. `withHistory` adds the history of every note.
 */
export function exportWholeLibrary(lib: InkLibrary, dir: string, withHistory: boolean): string[] {
  return lib.exportItem('', 'zip', dir, 300, withHistory);
}

/** One group of issues in the import report, in the order it shows them. */
export class ImportFinding {
  id: string;
  count: number;
  entries: string[];

  constructor(id: string, count: number, entries: string[]) {
    this.id = id;
    this.count = count;
    this.entries = entries;
  }
}

export function importFindings(report: ImportReport): ImportFinding[] {
  const of = (kind: string): ImportIssue[] => report.issues.filter((i: ImportIssue) => i.kind === kind);
  const paths = (list: ImportIssue[]): string[] => list.map((i: ImportIssue) => i.path);
  const out: ImportFinding[] = [];
  const links = Number(report.unresolvedLinks);
  if (links > 0) {
    out.push(new ImportFinding('links', links, of('unresolvedLink').map((i: ImportIssue) => `${i.path}: ${i.detail}`)));
  }
  const groups: string[][] = [['unsafe', 'unsafePath'], ['encrypted', 'encrypted'], ['unreadable', 'unreadable'],
    ['encryptedText', 'encryptedText'], ['missing', 'missingAttachment']];
  for (const g of groups) {
    const list = of(g[1]);
    if (list.length > 0) {
      out.push(new ImportFinding(g[0], list.length, paths(list)));
    }
  }
  // From other note apps (ORG-19): the entry names what was left out.
  const detailed: string[][] = [['unsupported', 'unsupported'], ['appLinks', 'appLink']];
  for (const g of detailed) {
    const list = of(g[1]);
    if (list.length > 0) {
      out.push(new ImportFinding(g[0], list.length, list.map((i: ImportIssue) => `${i.path}: ${i.detail}`)));
    }
  }
  const settings = of('appSettings');
  if (settings.length > 0) {
    out.push(new ImportFinding('settings', settings.length, paths(settings)));
  }
  if (of('trash').length > 0) {
    out.push(new ImportFinding('trash', 1, []));
  }
  if (report.plugins.length > 0) {
    out.push(new ImportFinding('plugins', report.plugins.length, report.plugins));
  }
  return out;
}
