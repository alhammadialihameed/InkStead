// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { image } from '@kit.ImageKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import inkstead, { BuiltinCover, InkLibrary, LibraryItem } from 'libinkstead_ohos.so';
import { appLibrary, errorText, isNativeCore } from '../core/CoreBridge';
import { bytesOf } from '../core/DocumentBridge';
import { LibraryApi } from '../core/LibraryApi';
import { stubBuiltinCoverPng, stubBuiltinCovers } from '../core/StubLooks';
import {
  COVER_PICTURE_MAX_PX,
  COVER_PICTURE_QUALITY,
  coverKey,
  fitWithin,
  PALETTE_NAMES,
  SYMBOL_NAMES
} from './LooksModel';

// M9: the core calls for folder looks and covers, with the stub's answers when the native module
// is missing, and the in-memory cache of decoded cover pictures.

/** Whether this library has folder colors, covers and pins (a core from M9 on). */
export function libraryHasLooks(lib: InkLibrary): boolean {
  return typeof lib.setFolderColor === 'function' && typeof lib.setPinned === 'function' &&
    typeof lib.pinnedItems === 'function' && typeof lib.setNotebookCover === 'function' &&
    typeof lib.notebookCover === 'function';
}

export function appHasLooks(context: common.Context): boolean {
  try {
    return libraryHasLooks(appLibrary(context));
  } catch (e) {
    return false;
  }
}

/** The core's palette names; the app's own list on an older core or the stub. */
export function folderColors(): string[] {
  if (isNativeCore() && typeof inkstead.folderColors === 'function') {
    return inkstead.folderColors();
  }
  return PALETTE_NAMES.slice();
}

export function folderSymbols(): string[] {
  if (isNativeCore() && typeof inkstead.folderSymbols === 'function') {
    return inkstead.folderSymbols();
  }
  return SYMBOL_NAMES.slice();
}

let coversCache: BuiltinCover[] | undefined = undefined;

/** The twelve built-in covers (asked once). */
export function builtinCovers(): BuiltinCover[] {
  if (coversCache === undefined) {
    let list: BuiltinCover[] = [];
    try {
      list = isNativeCore() && typeof inkstead.builtinCovers === 'function' ? inkstead.builtinCovers() :
        stubBuiltinCovers();
    } catch (e) {
      list = stubBuiltinCovers();
    }
    coversCache = list.map((c: BuiltinCover): BuiltinCover => {
      const copy: BuiltinCover = { id: c.id, name: c.name, color: c.color };
      return copy;
    });
  }
  return coversCache;
}

function builtinCoverPng(id: string, widthPx: number): ArrayBuffer {
  try {
    if (isNativeCore() && typeof inkstead.builtinCoverPng === 'function') {
      return bytesOf(inkstead.builtinCoverPng(id, Math.round(widthPx)));
    }
  } catch (e) {
    hilog.warn(0x0000, 'Inkstead', 'builtinCoverPng failed: %{public}s', errorText(e));
  }
  return bytesOf(stubBuiltinCoverPng(id, widthPx));
}

// Decoded covers, by coverKey (or 'builtin|id|width'). Dropped, not released, when the cache is
// full: a tile on screen may still show the picture.

const CACHE_SIZE = 64;

class CoverEntry {
  key: string;
  map: image.PixelMap | undefined;

  constructor(key: string, map: image.PixelMap | undefined) {
    this.key = key;
    this.map = map;
  }
}

const cache: CoverEntry[] = [];
const pending: Map<string, Promise<image.PixelMap | undefined>> = new Map();

function remember(key: string, map: image.PixelMap | undefined): void {
  cache.push(new CoverEntry(key, map));
  while (cache.length > CACHE_SIZE) {
    cache.shift();
  }
}

async function decode(buffer: ArrayBuffer, widthPx: number): Promise<image.PixelMap | undefined> {
  if (buffer.byteLength === 0) {
    return undefined;
  }
  const source = image.createImageSource(buffer);
  try {
    const info = await source.getImageInfo();
    const options: image.DecodingOptions = {};
    if (info.size.width > widthPx) {
      options.desiredSize = {
        width: widthPx, height: Math.max(1, Math.round(info.size.height * widthPx / info.size.width))
      };
    }
    return await source.createPixelMap(options);
  } finally {
    source.release();
  }
}

/** A decoded picture from the cache, or the one being made, or a new job (the bytes are read a frame later). */
function cachedPicture(key: string, widthPx: number, read: () => ArrayBuffer): Promise<image.PixelMap | undefined> {
  const hit = cache.find((e: CoverEntry) => e.key === key);
  if (hit !== undefined) {
    return Promise.resolve(hit.map);
  }
  const running = pending.get(key);
  if (running !== undefined) {
    return running;
  }
  const job = new Promise<ArrayBuffer>((resolve) => {
    // The core call is synchronous; a timer keeps it out of the frame that lays the tile out.
    setTimeout(() => {
      let bytes = new ArrayBuffer(0);
      try {
        bytes = read();
      } catch (e) {
        hilog.info(0x0000, 'Inkstead', 'cover %{public}s: %{public}s', key, errorText(e));
      }
      resolve(bytes);
    }, 0);
  }).then((bytes: ArrayBuffer) => decode(bytes, widthPx)).catch((e: Error): image.PixelMap | undefined => {
    hilog.info(0x0000, 'Inkstead', 'cover %{public}s: %{public}s', key, e.message);
    return undefined;
  }).then((map: image.PixelMap | undefined) => {
    remember(key, map);
    pending.delete(key);
    return map;
  });
  pending.set(key, job);
  return job;
}

/** A notebook's cover picture, undefined for the default cover, an encrypted notebook or one not here yet. */
export function notebookCoverPicture(context: common.Context, item: LibraryItem, widthPx: number):
  Promise<image.PixelMap | undefined> {
  const key = coverKey(item.path, item.cover, item.modifiedMs, widthPx);
  return cachedPicture(key, widthPx, () => {
    const bytes = LibraryApi.of(context).notebookCover(item.path, widthPx);
    return bytes === undefined ? new ArrayBuffer(0) : bytesOf(bytes);
  });
}

/** A built-in cover for the cover sheet; undefined when the core draws none (the stub). */
export function builtinCoverPicture(id: string, widthPx: number): Promise<image.PixelMap | undefined> {
  return cachedPicture(`builtin|${id}|${widthPx}`, widthPx, () => builtinCoverPng(id, widthPx));
}

/** A picked picture made ready for a cover: at most 1200 px on the long side, JPEG at 0.85. */
export class CoverPicture {
  bytes: Uint8Array;
  ext: string;

  constructor(bytes: Uint8Array, ext: string) {
    this.bytes = bytes;
    this.ext = ext;
  }
}

/** The system photo picker, one picture; undefined when cancelled. Re-encoding also drops EXIF data. */
export async function pickCoverPicture(): Promise<CoverPicture | undefined> {
  const options = new photoAccessHelper.PhotoSelectOptions();
  options.MIMEType = photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE;
  options.maxSelectNumber = 1;
  const result = await new photoAccessHelper.PhotoViewPicker().select(options);
  if (result.photoUris.length === 0) {
    return undefined;
  }
  const file = fs.openSync(result.photoUris[0], fs.OpenMode.READ_ONLY);
  try {
    const source = image.createImageSource(file.fd);
    try {
      const info = await source.getImageInfo();
      const size = fitWithin(info.size.width, info.size.height, COVER_PICTURE_MAX_PX);
      const options: image.DecodingOptions = { desiredSize: { width: size.width, height: size.height } };
      const pixels = await source.createPixelMap(options);
      const packer = image.createImagePacker();
      try {
        const packed = await packer.packing(pixels, { format: 'image/jpeg', quality: COVER_PICTURE_QUALITY });
        return new CoverPicture(new Uint8Array(packed), 'jpg');
      } finally {
        packer.release();
        pixels.release();
      }
    } finally {
      source.release();
    }
  } finally {
    fs.closeSync(file);
  }
}
