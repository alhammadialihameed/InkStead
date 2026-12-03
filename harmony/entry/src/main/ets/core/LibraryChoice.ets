// SPDX-License-Identifier: GPL-3.0-or-later

import { InkLibrary } from 'libinkstead_ohos.so';
import { ClosedLibrary } from './ClosedLibrary';

/** The library the app gets, and why it couldn't open ('' when it could). */
export class LibraryChoice {
  lib: InkLibrary;
  failure: string;

  constructor(lib: InkLibrary, failure: string) {
    this.lib = lib;
    this.failure = failure;
  }
}

/**
 * Which library the app gets (STUB-1). With the native core, the one `open` gives, or a ClosedLibrary when it throws:
 * never the sample and never another library, so nothing is kept in memory as if it were saved. Only a build without
 * the native core gets `sample`. Plain logic.
 */
export function openOrClosed(nativeCore: boolean, open: () => InkLibrary, sample: () => InkLibrary): LibraryChoice {
  if (!nativeCore) {
    return new LibraryChoice(sample(), '');
  }
  try {
    return new LibraryChoice(open(), '');
  } catch (e) {
    const why = e instanceof Error ? e.message : `${e}`;
    return new LibraryChoice(new ClosedLibrary(), why.length > 0 ? why : 'unknown');
  }
}
