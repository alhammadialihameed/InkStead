// SPDX-License-Identifier: GPL-3.0-or-later

import { resourceManager } from '@kit.LocalizationKit';
import { InkLibrary, LibraryItem, NotebookImport, NotebookIssue } from 'libinkstead_ohos.so';
import { isNativeCore } from './CoreBridge';
import { normItem } from './LibraryApi';

// M8: import of Goodnotes (.goodnotes) and Notability (.note) notebooks. The core reads the file
// and writes a notebook, or PDFs with their ink; see docs/formats/goodnotes-notability.md. A
// native library built before M8, and the stub, have no importer; the file is then copied.

export const NOTEBOOK_IMPORT_SUFFIXES: string[] = ['.goodnotes', '.note'];

export function isNotebookName(name: string): boolean {
  const lower = name.toLowerCase();
  return NOTEBOOK_IMPORT_SUFFIXES.some((s: string) => lower.endsWith(s));
}

export function libraryImportsNotebooks(lib: InkLibrary): boolean {
  return isNativeCore() && typeof lib.importNotebook === 'function';
}

/** Imports one notebook into `parent`. Throws the core's error. */
export function importNotebook(lib: InkLibrary, sourcePath: string, parent: string): NotebookImport {
  const r = lib.importNotebook(sourcePath, parent);
  r.items = r.items.map((i: LibraryItem) => normItem(i));
  return r;
}

const ISSUE_KEYS: Record<string, string> = {
  'shape-as-ink': 'nbi_shape_as_ink',
  'shape-fill': 'nbi_shape_fill',
  'unknown-element': 'nbi_unknown_element',
  'unreadable-stroke': 'nbi_unreadable_stroke',
  'image-format': 'nbi_image_format',
  'missing-attachment': 'nbi_missing_attachment',
  'audio': 'nbi_audio',
  'text-style': 'nbi_text_style',
  'template': 'nbi_template',
  'pdf-split': 'nbi_pdf_split',
  'pdf-page-repeated': 'nbi_pdf_page_repeated'
};

/** What was imported and what was not, one line each. */
export function notebookSummary(rm: resourceManager.ResourceManager, r: NotebookImport): string {
  const lines: string[] = [rm.getStringByNameSync('nbi_summary', r.title, r.pages, r.strokes)];
  r.issues.forEach((issue: NotebookIssue) => lines.push(issueLine(rm, issue)));
  return lines.join('\n');
}

/** One issue of a notebook import, with its pages: "Shapes turned into lines: 3 (pages 2, 5)". */
export function issueLine(rm: resourceManager.ResourceManager, issue: NotebookIssue): string {
  const key = ISSUE_KEYS[issue.code] ?? 'nbi_other';
  let line = rm.getStringByNameSync(key, issue.count);
  if (issue.pages.length > 0) {
    line += ' ' + rm.getStringByNameSync('nbi_pages', issue.pages.join(', '));
  }
  return line;
}
