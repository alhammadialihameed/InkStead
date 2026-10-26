// SPDX-License-Identifier: GPL-3.0-or-later

import { hilog } from '@kit.PerformanceAnalysisKit';
import { InkDocument, InkLibrary, LibraryItem } from 'libinkstead_ohos.so';
import { normItem } from './LibraryApi';

// M3 calls into the core that are not per document: opening a PDF or EPUB and the web page
// import. A native library built before M3 has neither method; then the app says it cannot
// open the file instead of failing.

/** True when this library can open documents (the M3 core, or the stub). */
export function libraryOpensDocuments(lib: InkLibrary): boolean {
  return typeof lib.openDocument === 'function';
}

export function libraryImportsWebPages(lib: InkLibrary): boolean {
  return typeof lib.importWebPage === 'function';
}

/** Opens a document by its library path. Throws when the core cannot open it. */
export function openInkDocument(lib: InkLibrary, path: string): InkDocument {
  if (!libraryOpensDocuments(lib)) {
    throw new Error('This core cannot open PDF or EPUB files yet');
  }
  return lib.openDocument(path);
}

export function importWebPage(lib: InkLibrary, url: string, html: string, parent: string): LibraryItem {
  if (!libraryImportsWebPages(lib)) {
    throw new Error('This core cannot import web pages yet');
  }
  return normItem(lib.importWebPage(url, html, parent));
}

/**
 * Bytes from the core as an ArrayBuffer holding exactly those bytes. napi-ohos hands a Vec<u8>
 * over as a Uint8Array (Buffer); an ArrayBuffer or a plain number array is accepted too.
 */
export function bytesOf(value: Object | null | undefined): ArrayBuffer {
  if (value === undefined || value === null) {
    return new ArrayBuffer(0);
  }
  if (value instanceof ArrayBuffer) {
    return value;
  }
  if (value instanceof Uint8Array) {
    const view = value as Uint8Array;
    if (view.byteOffset === 0 && view.byteLength === view.buffer.byteLength) {
      return view.buffer as ArrayBuffer;
    }
    return view.slice().buffer as ArrayBuffer;
  }
  if (value instanceof Array) {
    const list = value as number[];
    return new Uint8Array(list).buffer as ArrayBuffer;
  }
  hilog.warn(0x0000, 'Inkstead', 'core: unexpected byte value');
  return new ArrayBuffer(0);
}

/** Bytes for the core from an ArrayBuffer (the png of an excerpt). */
export function coreBytes(buffer: ArrayBuffer): Uint8Array {
  return new Uint8Array(buffer);
}
