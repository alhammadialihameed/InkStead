// SPDX-License-Identifier: GPL-3.0-or-later
// Type declarations for libinkstead_ohos.so (kept by hand; must match src/lib.rs).

export type NotebookKind = 'ink' | 'markdown';

export interface NotebookSummary {
  id: string;
  title: string;
  kind: NotebookKind;
  /** Last change, Unix milliseconds. */
  modifiedMs: number;
}

export class InkLibrary {
  id(): string;
  name(): string;
  deviceId(): string;
  /** Throws an Error with a readable message when the folder can't be read. */
  listNotebooks(): NotebookSummary[];
  createNotebook(title: string): NotebookSummary;
}

export const coreVersion: () => string;
export const newDeviceId: () => string;
/** Opens (and creates if needed) the library folder. Throws on failure. */
export const openLibrary: (path: string) => InkLibrary;
export const openLibraryAsDevice: (path: string, deviceId: string) => InkLibrary;
