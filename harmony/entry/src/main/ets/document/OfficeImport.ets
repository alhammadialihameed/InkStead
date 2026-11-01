// SPDX-License-Identifier: GPL-3.0-or-later

import { resourceManager } from '@kit.LocalizationKit';
import { InkLibrary, LibraryItem } from 'libinkstead_ohos.so';
import { isNativeCore } from '../core/CoreBridge';
import { normItem } from '../core/LibraryApi';

// DOC-11 on HarmonyOS: the core reads the text of Word, Excel and PowerPoint files (also the
// 97-2003 formats) and writes a text PDF in Inkstead Text, without PDFium, which opens in the PDF
// reader and can be searched. The layout of the original is not kept, so the original goes into
// the library next to the PDF, as on the iPad. A core built before this, and the stub, have no
// conversion; the file is then copied as before.

/** What the picker offers and the import hands to the core: Office, OpenDocument and RTF. */
export const OFFICE_IMPORT_SUFFIXES: string[] = [
  '.docx', '.docm', '.dotx', '.dotm', '.doc', '.dot',
  '.xlsx', '.xlsm', '.xltx', '.xltm', '.xls', '.xlt',
  '.pptx', '.pptm', '.potx', '.potm', '.ppsx', '.ppsm', '.ppt', '.pot', '.pps',
  '.odt', '.ods', '.odp', '.rtf'
];

export function isOfficeName(name: string): boolean {
  const lower = name.toLowerCase();
  return OFFICE_IMPORT_SUFFIXES.some((s: string) => lower.endsWith(s));
}

export function libraryImportsOffice(lib: InkLibrary): boolean {
  return isNativeCore() && typeof lib.importOffice === 'function';
}

/** Why the core did not convert a file. */
export type OfficeFailure = 'password' | 'unsupported' | 'damaged' | 'empty';

/** Picks the failure from the core's `office:` messages; anything else counts as unreadable. */
export function officeFailureOf(message: string): OfficeFailure {
  const text = message.toLowerCase();
  if (text.includes('password protected')) {
    return 'password';
  }
  if (text.includes('cannot be converted')) {
    return 'unsupported';
  }
  if (text.includes('no text')) {
    return 'empty';
  }
  return 'damaged';
}

/** What came of one file: `failure` is '' when it was converted. */
export interface OfficeOutcome {
  name: string;
  failure: OfficeFailure | '';
}

/** The core's conversion of the file at `path` into `parent`. Throws the core's error. */
export function importOffice(lib: InkLibrary, path: string, parent: string): LibraryItem {
  return normItem(lib.importOffice(path, parent));
}

/** A string resource name with the file name it takes ('' for none). */
export interface OfficeMessagePart {
  key: string;
  name: string;
}

const FAILURE_KEYS: Record<string, string> = {
  'password': 'office_failed_password',
  'unsupported': 'office_failed_unsupported',
  'damaged': 'office_failed_damaged',
  'empty': 'office_failed_empty'
};

/**
 * The message after an import: one line per file that was not converted, then a note that the
 * original was kept; only the "converted" line when all were. Empty without Office files.
 */
export function officeMessageParts(outcomes: OfficeOutcome[]): OfficeMessagePart[] {
  if (outcomes.length === 0) {
    return [];
  }
  const failed = outcomes.filter((o: OfficeOutcome) => o.failure !== '');
  if (failed.length === 0) {
    return [{ key: 'office_converted', name: '' }];
  }
  const parts: OfficeMessagePart[] = failed.map((o: OfficeOutcome): OfficeMessagePart => {
    return { key: FAILURE_KEYS[o.failure], name: o.name };
  });
  parts.push({ key: 'office_original_kept', name: '' });
  return parts;
}

export function officeSummary(rm: resourceManager.ResourceManager, outcomes: OfficeOutcome[]): string {
  return officeMessageParts(outcomes).map((p: OfficeMessagePart) => {
    return p.name.length > 0 ? rm.getStringByNameSync(p.key, p.name) : rm.getStringByNameSync(p.key);
  }).join('\n\n');
}
