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
export function libraryPlace(chosenPath: string, inCloudFolder: boolean): LibraryPlace {
  if (chosenPath.length === 0) {
    return LibraryPlace.Device;
  }
  if (inCloudFolder) {
    // Out of reach or not, the picked folder: opening it fails then, and the closed screen says so.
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

/** What a library switch saves on this device as the library's place (M8). */
export class SavedPlace {
  /** The library's folder; '' for the default folder on this tablet. */
  libraryPath: string = '';
  /** The person's own library (not a shared one): its home path and its picked folder are saved too. */
  ownLibrary: boolean = false;
  folderUri: string = '';
  cloudFolder: boolean = false;
}

/**
 * What a switch to the library in `path` saves as the library's place (M8), or undefined when it saves nothing. The
 * closed screen's tablet library for now (`forNow`) saves nothing: the picked cloud folder stays the place, so the next
 * start and Settings › Library location go back to it (STUB-2). Plain logic.
 */
export function placeToSave(forNow: boolean, path: string, defaultPath: string, shared: boolean, folderUri: string,
  cloudFolder: boolean): SavedPlace | undefined {
  if (forNow) {
    return undefined;
  }
  const place = new SavedPlace();
  // The default folder keeps its own setting (''), and with it the index folder it always had.
  place.libraryPath = path === defaultPath ? '' : path;
  place.ownLibrary = !shared;
  place.folderUri = folderUri;
  place.cloudFolder = cloudFolder;
  return place;
}

/** What the closed screen can do; each runs only when the person taps its button. */
export interface ClosedScreenActions {
  /** Opens the app's library again; true when it opened. */
  tryAgain: () => boolean;
  /** Opens the folder picker and the picked folder; true when a library opened. */
  chooseFolder: () => Promise<boolean>;
  /** Opens the library on this tablet for now, leaving the folder as the library's place; true when it opened. */
  useTablet: () => boolean;
}

/**
 * The closed screen (STUB-1, STUB-2). For a picked cloud folder it also offers to choose the folder again or to use the
 * library on this tablet, which is a different library. Nothing opens until the person taps one. Plain logic.
 */
export class ClosedScreen {
  /** The folder buttons show: the library is in a picked cloud folder. */
  readonly offersOtherPlaces: boolean;
  private actions: ClosedScreenActions;

  constructor(inCloudFolder: boolean, actions: ClosedScreenActions) {
    this.offersOtherPlaces = inCloudFolder;
    this.actions = actions;
  }

  tapTryAgain(): boolean {
    return this.actions.tryAgain();
  }

  tapChooseFolder(): Promise<boolean> {
    return this.offersOtherPlaces ? this.actions.chooseFolder() : Promise.resolve(false);
  }

  tapUseTablet(): boolean {
    return this.offersOtherPlaces ? this.actions.useTablet() : false;
  }
}
