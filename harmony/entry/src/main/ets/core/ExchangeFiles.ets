// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { fileIo as fs, fileUri, picker } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { lastSegment } from '../common/Format';
import { LockState } from '../encryption/LockState';
import { errorText } from './CoreBridge';

// Files for export and import (M8): exports are written into the app cache, then saved where
// the user picks with DocumentViewPicker.save (SYN-21 platform notes); a picked .zip or folder
// is copied into the cache first, because the core reads plain paths.

function baseName(path: string): string {
  const i = path.lastIndexOf('/');
  return i < 0 ? path : path.substring(i + 1);
}

/** A new, empty folder in the app cache. */
export function freshCacheDir(context: common.Context, kind: string): string {
  const dir = `${context.cacheDir}/${kind}/${Date.now()}`;
  fs.mkdirSync(dir, true);
  return dir;
}

export function removeDir(dir: string): void {
  try {
    fs.rmdirSync(dir);
  } catch (e) {
    hilog.warn(0x0000, 'Inkstead', 'could not remove %{public}s: %{public}s', dir, errorText(e));
  }
}

/** The cache folders with copies for the save screen and the share panel (also document/DocExport and QuizView). */
const EXPORT_DIRS: string[] = ['export', 'quiz-export', 'share'];
let cleaned: boolean = false;

/**
 * Once, when the app's process starts: removes the copies for the save screen and the share panel that were left
 * behind, because the app ended while one still waited for the unlock (UI-26), or after a share.
 */
export function cleanExports(context: common.Context): void {
  if (cleaned) {
    return;
  }
  cleaned = true;
  try {
    for (const dir of EXPORT_DIRS) {
      const path = `${context.cacheDir}/${dir}`;
      if (fs.accessSync(path)) {
        removeDir(path);
      }
    }
    for (const name of fs.listFileSync(context.cacheDir)) {
      if (/^export-\d+\.pdf$/.test(name)) {
        fs.unlinkSync(`${context.cacheDir}/${name}`);
      }
    }
  } catch (e) {
    hilog.warn(0x0000, 'Inkstead', 'removing old export copies failed: %{public}s', errorText(e));
  }
}

/** Asks where to save the files and copies them there; resolves to how many were saved. */
export async function saveExports(context: common.UIAbilityContext, files: string[]): Promise<number> {
  const options = new picker.DocumentSaveOptions();
  options.newFileNames = files.map((f: string) => baseName(f));
  // An export can end while Inkstead is locked: the save screen waits for the unlock (UI-26).
  const uris = await LockState.whileUnlocked(context, () => new picker.DocumentViewPicker(context).save(options));
  let saved = 0;
  for (let i = 0; i < uris.length && i < files.length; i++) {
    try {
      const out = fs.openSync(uris[i], fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
      const input = fs.openSync(files[i], fs.OpenMode.READ_ONLY);
      fs.copyFileSync(input.fd, out.fd);
      fs.closeSync(input);
      fs.closeSync(out);
      saved++;
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'saving %{public}s failed: %{public}s', files[i], errorText(e));
    }
  }
  return saved;
}

/** Picks a .zip and copies it into `dir`; undefined when nothing was picked. */
export async function pickZip(context: common.UIAbilityContext, dir: string): Promise<string | undefined> {
  return pickFile(context, dir, ['.zip']);
}

/** Picks one file with one of these suffixes and copies it into `dir`; undefined when nothing was picked. */
export async function pickFile(context: common.UIAbilityContext, dir: string,
  suffixes: string[]): Promise<string | undefined> {
  const options = new picker.DocumentSelectOptions();
  options.maxSelectNumber = 1;
  options.fileSuffixFilters = suffixes;
  const uris = await new picker.DocumentViewPicker(context).select(options);
  if (uris.length === 0) {
    return undefined;
  }
  const target = `${dir}/${decodeURIComponent(lastSegment(uris[0]))}`;
  const file = fs.openSync(uris[0], fs.OpenMode.READ_ONLY);
  fs.copyFileSync(file.fd, target);
  fs.closeSync(file);
  return target;
}

/**
 * Picks a folder (an Obsidian vault) and copies its tree into `dir`; undefined when nothing was
 * picked. The core checks the copied tree again (unsafe names, links).
 */
export async function pickFolder(context: common.UIAbilityContext, dir: string): Promise<string | undefined> {
  const options = new picker.DocumentSelectOptions();
  options.maxSelectNumber = 1;
  options.selectMode = picker.DocumentSelectMode.FOLDER;
  const uris = await new picker.DocumentViewPicker(context).select(options);
  if (uris.length === 0) {
    return undefined;
  }
  const source = new fileUri.FileUri(uris[0]).path;
  const target = `${dir}/${decodeURIComponent(lastSegment(uris[0])) || 'Vault'}`;
  fs.mkdirSync(target, true);
  copyTree(source, target, 0);
  return target;
}

/** Copies the tree at `from` into `to`, skipping links; the core checks it again. */
export function copyTree(from: string, to: string, depth: number): void {
  if (depth > 64) {
    return;
  }
  for (const name of fs.listFileSync(from)) {
    if (name === '.' || name === '..' || name.indexOf('/') >= 0) {
      continue;
    }
    const src = `${from}/${name}`;
    const dst = `${to}/${name}`;
    try {
      const stat = fs.lstatSync(src);
      if (stat.isSymbolicLink()) {
        continue;
      }
      if (stat.isDirectory()) {
        fs.mkdirSync(dst);
        copyTree(src, dst, depth + 1);
      } else if (stat.isFile()) {
        fs.copyFileSync(src, dst);
      }
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'copying %{public}s failed: %{public}s', src, errorText(e));
    }
  }
}

/** Writes the report text into the cache and returns the file. */
export function writeTextFile(dir: string, name: string, text: string): string {
  const path = `${dir}/${name}`;
  const file = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
  fs.writeSync(file.fd, text);
  fs.closeSync(file);
  return path;
}
