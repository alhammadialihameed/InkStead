// SPDX-License-Identifier: GPL-3.0-or-later

import { hilog } from '@kit.PerformanceAnalysisKit';
import { InkDocument, InkLibrary, LibraryItem } from 'libinkstead_ohos.so';
import { normItem } from './LibraryApi';

// M3 calls into the core that are not per document: opening a PDF or EPUB, the web page
// import and the front matter of PDFs the app made. A native library built before M3 has none
// of these methods; then the app says it cannot open the file instead of failing.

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

/**
 * DOC-12, the core's route: the core lays the page's text out in Inkstead Text (Arabic shaped)
 * and writes `<title>.pdf` into `parent` itself, without PDFium, so it works on HarmonyOS. The
 * core also writes source-url and saved into the PDF's front matter. Throws the core's error.
 */
export function importWebPage(lib: InkLibrary, url: string, html: string, parent: string): LibraryItem {
  if (!libraryImportsWebPages(lib)) {
    throw new Error('This core cannot import web pages');
  }
  return normItem(lib.importWebPage(url, html, parent));
}

/** True when the core can write the front matter of a PDF the app made (setDocumentMeta). */
export function libraryHasDocumentMeta(lib: InkLibrary): boolean {
  return typeof lib.setDocumentMeta === 'function';
}

/**
 * Front matter for a PDF or EPUB the app made itself. Only the keys the core knows are kept
 * (source-url, saved, author, published, source-original, conversion-method). Throws the core's
 * error; does nothing on a core without the call.
 */
export function setDocumentMeta(lib: InkLibrary, path: string, keys: string[], values: string[]): void {
  if (keys.length !== values.length) {
    throw new Error('keys and values differ in length');
  }
  if (!libraryHasDocumentMeta(lib)) {
    hilog.warn(0x0000, 'Inkstead', 'core: no setDocumentMeta, front matter not written');
    return;
  }
  lib.setDocumentMeta(path, keys, values);
}

/**
 * DOC-12, the full-page route: a PDF the web view printed (at `pdfPath`, outside the library)
 * goes into `parent` like any import, then gets source-url and saved (UTC) in its front matter.
 * The PDF stays when only the front matter fails.
 */
export function importPrintedWebPage(lib: InkLibrary, pdfPath: string, parent: string, url: string,
  saved: string): LibraryItem {
  const item = normItem(lib.importFile(pdfPath, parent));
  try {
    setDocumentMeta(lib, item.path, ['source-url', 'saved'], [url, saved]);
  } catch (e) {
    hilog.warn(0x0000, 'Inkstead', 'web page front matter failed: %{public}s',
      e instanceof Error ? e.message : `${e}`);
  }
  return item;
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
