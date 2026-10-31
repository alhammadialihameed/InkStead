// SPDX-License-Identifier: GPL-3.0-or-later

import { ExportFormat, ExchangeIssue, ImportReport, InkLibrary, ItemKind } from 'libinkstead_ohos.so';
import { isNativeCore } from './CoreBridge';

// M8 export and import (SYN-21, SYN-22, ORG-15, ORG-16). A native library built before M8 has
// none of these methods; then the menus leave them out.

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
  const of = (kind: string): ExchangeIssue[] => report.issues.filter((i: ExchangeIssue) => i.kind === kind);
  const paths = (list: ExchangeIssue[]): string[] => list.map((i: ExchangeIssue) => i.path);
  const out: ImportFinding[] = [];
  const links = Number(report.unresolvedLinks);
  if (links > 0) {
    out.push(new ImportFinding('links', links, of('unresolvedLink').map((i: ExchangeIssue) => `${i.path}: ${i.detail}`)));
  }
  const groups: string[][] = [['unsafe', 'unsafePath'], ['encrypted', 'encrypted'], ['unreadable', 'unreadable'],
    ['settings', 'appSettings']];
  for (const g of groups) {
    const list = of(g[1]);
    if (list.length > 0) {
      out.push(new ImportFinding(g[0], list.length, paths(list)));
    }
  }
  if (of('trash').length > 0) {
    out.push(new ImportFinding('trash', 1, []));
  }
  if (report.plugins.length > 0) {
    out.push(new ImportFinding('plugins', report.plugins.length, report.plugins));
  }
  return out;
}
