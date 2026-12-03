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

/** Where the app's library is: on this tablet, in a picked cloud folder, or in another picked folder. */
export enum LibraryPlace {
  Device,
  CloudFolder,
  Folder
}

/**
 * Where the app's library is opened (STUB-2). A picked cloud folder that's out of reach is still the library's place:
 * it doesn't open and the app shows that, never the library on this tablet in its place. Plain logic.
 */
export function libraryPlace(chosenPath: string, inCloudFolder: boolean, unreachable: boolean): LibraryPlace {
  if (chosenPath.length === 0) {
    return LibraryPlace.Device;
  }
  if (inCloudFolder) {
    // Out of reach or not, the picked folder: opening it fails, and the closed screen says so.
    return LibraryPlace.CloudFolder;
  }
  return LibraryPlace.Folder;
}

/**
 * Opens the library in its own place (STUB-2). A cloud folder that's out of reach throws before anything is opened, and
 * one that fails to open throws like any other failure, after `lost` notes it: no other library is opened instead, so
 * nothing new is saved anywhere until the picked folder opens. Plain logic.
 */
export function openInPlace(cloudFolder: boolean, unreachable: boolean, open: () => InkLibrary,
  lost: () => void): InkLibrary {
  if (cloudFolder && unreachable) {
    throw new Error('the library folder is out of reach');
  }
  try {
    return open();
  } catch (e) {
    if (cloudFolder) {
      lost();
    }
    throw e as Error;
  }
}
