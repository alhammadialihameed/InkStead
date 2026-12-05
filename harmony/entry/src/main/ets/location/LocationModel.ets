// SPDX-License-Identifier: GPL-3.0-or-later

import { CloudFolderStatus, InkLibrary } from 'libinkstead_ohos.so';

// Plain logic for Settings › Library location (M8, docs/cloud-folders.md), kept apart from the
// picker, the file permissions and the UI so it can be unit tested: folder paths from picker
// URIs, the name of a new library, which provider syncs a folder, and the status line.

/** 'inkstead.locationVersion': bumped when the library's place, access or folder status changes. */
export const LOCATION_VERSION_KEY: string = 'inkstead.locationVersion';

/** How often the folder is read again while the app is in the foreground. */
export const RESCAN_INTERVAL_MS: number = 30000;

/** Whether the current choice has a permission that lasts beyond this run. */
export class FolderPermission {
  kept: boolean = true;

  /** Going back to the picked folder changes the permission state only if the library switches. */
  async restore(activate: () => Promise<boolean>, openIfReachable: () => InkLibrary | undefined):
    Promise<InkLibrary | undefined> {
    const activated = await activate();
    const library = openIfReachable();
    if (library !== undefined) {
      this.kept = activated;
    }
    return library;
  }
}

/** The name a new library in a folder gets unless the person types another. */
export const DEFAULT_LIBRARY_NAME: string = 'Inkstead';

/**
 * The path in a picker URI (`file://docs/storage/Users/currentUser/Documents/Inkstead` becomes
 * `/storage/Users/currentUser/Documents/Inkstead`), decoded. The app uses fileUri.FileUri; this
 * is the fallback for a URI it cannot read. '' for anything that is not a file URI.
 */
export function pathFromFileUri(uri: string): string {
  const scheme = 'file://';
  if (uri.length <= scheme.length || uri.substring(0, scheme.length).toLowerCase() !== scheme) {
    return '';
  }
  let rest = uri.substring(scheme.length);
  const end = rest.search(/[?#]/);
  if (end >= 0) {
    rest = rest.substring(0, end);
  }
  const slash = rest.indexOf('/');
  if (slash < 0) {
    return '';
  }
  let path = rest.substring(slash);
  try {
    path = decodeURIComponent(path);
  } catch (e) {
    // Keep it as it came.
  }
  return trimSlashes(path);
}

function trimSlashes(path: string): string {
  let p = path;
  while (p.length > 1 && p.endsWith('/')) {
    p = p.substring(0, p.length - 1);
  }
  return p;
}

/** The last part of a path: the folder's name as the Files app shows it. */
export function folderName(path: string): string {
  const p = trimSlashes(path.trim());
  const i = p.lastIndexOf('/');
  return i < 0 ? p : p.substring(i + 1);
}

/**
 * The name for a new library's folder: trimmed, without path separators or characters folders
 * cannot have, not starting with a dot (that would hide it). Empty becomes "Inkstead".
 */
export function libraryFolderName(name: string): string {
  let n = name.replace(/[\/\\:*?"<>|\u0000-\u001f]/g, ' ').replace(/\s+/g, ' ').trim();
  while (n.startsWith('.')) {
    n = n.substring(1).trim();
  }
  if (n.length > 120) {
    n = n.substring(0, 120).trim();
  }
  return n.length > 0 ? n : DEFAULT_LIBRARY_NAME;
}

/** The folder a new library goes to: `name` inside the picked folder. */
export function subfolderPath(parent: string, name: string): string {
  const p = trimSlashes(parent);
  const leaf = libraryFolderName(name);
  return p === '/' ? `/${leaf}` : `${p}/${leaf}`;
}

class ProviderHint {
  part: string;
  name: string;

  constructor(part: string, name: string) {
    this.part = part;
    this.name = name;
  }
}

// Folder names the providers' apps use on the device, compared without case, spaces or dashes.
const PROVIDER_HINTS: ProviderHint[] = [
  new ProviderHint('huaweidrive', 'Huawei Drive'),
  new ProviderHint('huaweicloud', 'Huawei Drive'),
  new ProviderHint('clouddrive', 'Huawei Drive'),
  new ProviderHint('clouddisk', 'Huawei Drive'),
  new ProviderHint('onedrive', 'OneDrive'),
  new ProviderHint('googledrive', 'Google Drive'),
  new ProviderHint('dropbox', 'Dropbox'),
  new ProviderHint('nextcloud', 'Nextcloud'),
  new ProviderHint('icloud', 'iCloud')
];

/**
 * Which provider syncs the folder, from the folders on its path ("Huawei Drive", "OneDrive",
 * ...); '' when the path does not say. Product names are not translated.
 */
export function providerOf(path: string): string {
  const parts = path.split('/').map((s: string) => s.replace(/[\s_\-]/g, '').toLowerCase());
  for (const part of parts) {
    for (const hint of PROVIDER_HINTS) {
      if (part === hint.part || part.startsWith(hint.part)) {
        return hint.name;
      }
    }
  }
  return '';
}

/** A short, stable folder name for the search index of a library at `path` (app storage). */
export function indexDirName(path: string): string {
  // FNV-1a, 32 bits.
  let h = 0x811c9dc5;
  for (let i = 0; i < path.length; i++) {
    h ^= path.charCodeAt(i);
    h = Math.imul(h, 0x01000193) >>> 0;
  }
  return `index-folder-${h.toString(36)}`;
}

export type FolderStatusKind = 'upToDate' | 'waiting' | 'checking';

/** The status line of a library in a folder. */
export class FolderStatusLine {
  kind: FolderStatusKind = 'upToDate';
  /** Files not on the device yet ('waiting') or changes waiting to settle ('checking'). */
  count: number = 0;
  /** For 'waiting': who brings the files; '' when not known. */
  provider: string = '';
}

/**
 * "Waiting for N files from <provider>" while the provider has not brought every file, else
 * "Checking N changes" while changes settle, else "Up to date".
 */
export function statusLine(status: CloudFolderStatus | undefined | null, provider: string): FolderStatusLine {
  const line = new FolderStatusLine();
  if (status === undefined || status === null) {
    return line;
  }
  const notLocal = Array.isArray(status.notLocal) ? status.notLocal.length : 0;
  const waiting = Array.isArray(status.waiting) ? status.waiting.length : 0;
  if (notLocal > 0) {
    line.kind = 'waiting';
    line.count = notLocal;
    line.provider = provider;
  } else if (waiting > 0) {
    line.kind = 'checking';
    line.count = waiting;
  }
  return line;
}

/** What Settings › Library location shows. */
export class LocationView {
  /** The library is in a folder the person picked (else it is the one on this tablet). */
  inFolder: boolean = false;
  path: string = '';
  /** The folder's name and the provider below it ('' when not known). */
  name: string = '';
  provider: string = '';
  /** False when the folder could not be opened at start (no permission any more, or gone). */
  reachable: boolean = true;
  /** False when the permission lasts only until the app closes (no FILE_ACCESS_PERSIST). */
  permissionKept: boolean = true;
  status: FolderStatusLine = new FolderStatusLine();

  static of(inFolder: boolean, path: string, reachable: boolean, permissionKept: boolean,
    status: CloudFolderStatus | undefined | null): LocationView {
    const v = new LocationView();
    v.inFolder = inFolder && path.length > 0;
    if (!v.inFolder) {
      return v;
    }
    v.path = path;
    v.name = folderName(path);
    v.provider = providerOf(path);
    v.reachable = reachable;
    v.permissionKept = permissionKept;
    v.status = statusLine(status, v.provider);
    return v;
  }

  /** Whether the provider line shows under the folder's name. */
  hasProvider(): boolean {
    return this.provider.length > 0;
  }
}
