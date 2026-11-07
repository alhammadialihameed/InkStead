// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { image } from '@kit.ImageKit';
import { InkLibrary, InkNotebook, LibraryItem, PageSummary } from 'libinkstead_ohos.so';
import { isolate, lastSegment } from '../common/Format';
import { appLibrary } from '../core/CoreBridge';
import { LibraryApi } from '../core/LibraryApi';
import { HandwritingQueue } from '../search/HandwritingQueue';
import { doneReading, readPixels, startReading } from './PictureReader';
import { jpegOf, renderPage, SAVE_MAX } from './ScanImages';
import { canRecognize, PreparedSource, ScanOcr } from './ScanOcr';
import {
  cleanScanName, embedAtEnd, folderOfPath, insertIndex, PdfScanPage, picturesReadAtSave, ScanDestination, ScanInsert,
  ScanPage, scanPdf
} from './ScanModel';

/** True on devices with the system document scanner (Vision Kit's DocumentScanner). */
export function canScan(): boolean {
  return canIUse('SystemCapability.AI.Component.DocScan');
}

/** A page ready to save: its JPEG, its size, and the picture for text recognition. */
class Prepared {
  jpeg: Uint8Array;
  width: number;
  height: number;
  pixels: image.PixelMap;

  constructor(jpeg: Uint8Array, width: number, height: number, pixels: image.PixelMap) {
    this.jpeg = jpeg;
    this.width = width;
    this.height = height;
    this.pixels = pixels;
  }
}

/**
 * The open notebook a scan started in (Capture A3): the pages go into it, before or after the
 * open page or at the end. [onInserted] runs on the main thread with the first new page.
 */
export class ScanNotebookTarget {
  book: InkNotebook;
  path: string;
  title: string;
  pageCount: number;
  current: number;
  onInserted: (firstPageId: string) => void;

  constructor(book: InkNotebook, path: string, title: string, pageCount: number, current: number,
    onInserted: (firstPageId: string) => void) {
    this.book = book;
    this.path = path;
    this.title = title;
    this.pageCount = pageCount;
    this.current = current;
    this.onInserted = onInserted;
  }
}

/** What the scan became. */
export type SavedKind = 'pdf' | 'notebook' | 'pages' | 'note';

/** What a scan became: the new PDF, notebook or pages, the note it went into, and the recognition still to come. */
export class SavedScan {
  kind: SavedKind;
  /** The new PDF or notebook; for pages, the notebook they went into. */
  item: LibraryItem | undefined;
  /** Note attachment: the note the PDF is embedded in. */
  note: LibraryItem | undefined = undefined;
  /** Pages: how many went in, and the first of them. */
  added: number = 0;
  firstPageId: string = '';
  /** Resolves with the pages recognized; undefined without recognition. */
  recognized: Promise<number> | undefined;

  constructor(kind: SavedKind, item: LibraryItem | undefined, recognized: Promise<number> | undefined) {
    this.kind = kind;
    this.item = item;
    this.recognized = recognized;
  }
}

/** What the save sheet holds (Save A1 to A3). */
export class SaveForm {
  dest: ScanDestination = 'pdf';
  name: string = '';
  folder: string = '';
  recognize: boolean = true;
  /** Note attachment: the note's library path. */
  notePath: string = '';
  /** Notebook pages into the open notebook: where they go. */
  insertAt: ScanInsert = 'after';
}

/**
 * Saves the scan (Save A1 to A3): a PDF through the core's import; a new notebook, or pages in the
 * open one, with the scans as pictures to write on; or a PDF next to a note, embedded at its end.
 * With Recognize text, Core Vision Kit reads each page afterwards and the core keeps the words
 * next to the file (DOC-13), so library search finds them and the reader selects them.
 */
export async function saveScan(context: common.Context, pages: ScanPage[], form: SaveForm,
  target: ScanNotebookTarget | undefined): Promise<SavedScan> {
  const stem = cleanScanName(form.name);
  if (stem.length === 0 && !(form.dest === 'notebook' && target !== undefined)) {
    throw new Error('no name');
  }
  const prepared: Prepared[] = [];
  for (const p of pages) {
    const pixels = await renderPage(p, SAVE_MAX);
    const info = pixels.getImageInfoSync();
    prepared.push(new Prepared(await jpegOf(pixels), info.size.width, info.size.height, pixels));
  }
  const lib = appLibrary(context);
  const api = LibraryApi.of(context);
  if (form.dest === 'notebook') {
    let book: InkNotebook;
    let path: string;
    let item: LibraryItem | undefined;
    let at = 0;
    if (target !== undefined) {
      book = target.book;
      path = target.path;
      item = api.find(target.path);
      at = insertIndex(form.insertAt, target.current, target.pageCount);
    } else {
      item = api.createNotebook(form.folder, stem);
      book = lib.openNotebook(item.notebookId ?? '');
      path = item.path;
    }
    const added = addScanPages(book, prepared, at, target === undefined);
    const reads = picturesReadAtSave(form.dest, form.recognize, canRecognize(), prepared.length) > 0;
    const recognized = reads ? recognizeAssets(lib, prepared, added.srcs, path) : release(prepared);
    const saved = new SavedScan(target !== undefined ? 'pages' : 'notebook', item, reads ? recognized : undefined);
    saved.added = prepared.length;
    saved.firstPageId = added.first;
    return saved;
  }
  const folder = form.dest === 'note' ? folderOfPath(form.notePath) : form.folder;
  const pdfPages = prepared.map((p: Prepared) => new PdfScanPage(p.jpeg, p.width, p.height));
  const item = importPdf(context, api, pdfPages, stem, folder);
  let note: LibraryItem | undefined = undefined;
  if (form.dest === 'note') {
    // The editor's embed: the PDF next to the note, on a line of its own at the end.
    const handle = lib.openNote(form.notePath);
    handle.setText(embedAtEnd(handle.text(), item.path.substring(item.path.lastIndexOf('/') + 1)));
    handle.save();
    note = api.find(form.notePath);
  }
  let recognized: Promise<number> | undefined = undefined;
  if (form.recognize) {
    const source = new PreparedSource(prepared.map((p: Prepared) => p.pixels),
      pdfPages.map((p: PdfScanPage) => [p.widthPt, p.heightPt]));
    recognized = ScanOcr.startPrepared(lib, item.path, source);
  } else {
    release(prepared);
  }
  const saved = new SavedScan(form.dest === 'note' ? 'note' : 'pdf', item, recognized);
  saved.note = note;
  return saved;
}

/** Writes the PDF in the cache and imports it into [folder] (the core keeps the name free). */
function importPdf(context: common.Context, api: LibraryApi, pages: PdfScanPage[], stem: string, folder: string): LibraryItem {
  const dir = `${context.cacheDir}/scan-out`;
  if (!fs.accessSync(dir)) {
    fs.mkdirSync(dir);
  }
  const path = `${dir}/${stem}.pdf`;
  const file = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
  try {
    const bytes = scanPdf(pages, stem);
    fs.writeSync(file.fd, bytes.buffer);
  } finally {
    fs.closeSync(file);
  }
  try {
    return api.importFile(path, folder);
  } finally {
    fs.unlinkSync(path);
  }
}

class AddedPages {
  first: string = '';
  srcs: string[] = [];
}

/**
 * One page per scan from [at], each with the scan as a locked picture filling the page, so the
 * pen writes on it (Capture A3: "You can write on it like any page"). A new notebook's first
 * page takes the first scan ([reuseFirst]).
 */
function addScanPages(book: InkNotebook, prepared: Prepared[], at: number, reuseFirst: boolean): AddedPages {
  const out = new AddedPages();
  prepared.forEach((p: Prepared, i: number) => {
    const existing = book.pages();
    let summary: PageSummary;
    if (i === 0 && reuseFirst && existing.length > 0) {
      summary = existing[0];
      book.setTemplate(summary.id, 'blank');
    } else {
      summary = book.addPage(reuseFirst ? i : at + i, 'blank');
    }
    if (i === 0) {
      out.first = summary.id;
    }
    const page = book.openPage(summary.id);
    const src = book.addAsset(p.jpeg, 'jpg');
    out.srcs.push(src);
    const k = Math.min(summary.width / p.width, summary.height / p.height);
    const w = p.width * k;
    const h = p.height * k;
    page.addObject(scanImage(src, (summary.width - w) / 2, (summary.height - h) / 2, w, h));
    page.save();
  });
  return out;
}

/** A locked picture filling the page: the pen writes on the scan, it does not move it. */
function scanImage(src: string, x: number, y: number, w: number, h: number): string {
  return `{"type":"image","x":${x.toFixed(2)},"y":${y.toFixed(2)},"w":${w.toFixed(2)},"h":${h.toFixed(2)},"rot":0,` +
    `"src":${JSON.stringify(src)},"alt":"","opacity":1,"locked":true}`;
}

async function release(prepared: Prepared[]): Promise<number> {
  prepared.forEach((p: Prepared) => p.pixels.release());
  return 0;
}

/**
 * Reads the pictures on notebook pages with Core Vision Kit; the core keeps the words with each
 * picture. Search takes each page in as it is done; the background queue reads any it misses.
 */
async function recognizeAssets(lib: InkLibrary, prepared: Prepared[], srcs: string[], notebookPath: string): Promise<number> {
  let done = 0;
  for (let i = 0; i < prepared.length; i++) {
    const p = prepared[i];
    if (!startReading(notebookPath, srcs[i])) {
      p.pixels.release();
      continue;
    }
    try {
      await readPixels(lib, notebookPath, srcs[i], p.pixels, p.width, p.height);
      lib.refreshSearchSources(notebookPath);
      HandwritingQueue.shared().pictureRead();
      done++;
    } catch (e) {
      // Left for the background queue.
    } finally {
      doneReading(notebookPath, srcs[i]);
      p.pixels.release();
    }
  }
  return done;
}

/** What the toast says after saving (Result A1): "Saved to School as Lab 4 worksheet.pdf" and the like. */
export function savedMessage(context: common.Context, saved: SavedScan, folder: string): string {
  const rm = context.resourceManager;
  try {
    const where = isolate(folder.length > 0 ? folder : rm.getStringSync($r('app.string.sc_all_notes').id));
    const item = saved.item;
    switch (saved.kind) {
      case 'pdf':
        return rm.getStringSync($r('app.string.sc_saved_pdf').id, where, isolate(lastSegment(item?.path ?? '')));
      case 'notebook':
        return withReading(context, saved,
          rm.getStringSync($r('app.string.sc_notebook_created').id, isolate(item?.name ?? ''), where));
      case 'pages':
        return withReading(context, saved, rm.getStringSync($r('app.string.sc_pages_added').id,
          rm.getPluralStringValueSync($r('app.plural.sc_pages').id, saved.added), isolate(item?.name ?? '')));
      default:
        return rm.getStringSync($r('app.string.sc_attached').id, isolate(saved.note?.name ?? ''));
    }
  } catch (e) {
    return '';
  }
}

/** "2 pages added to Physics lab. Recognizing text on 2 pages": the notebook editor has no progress bar. */
function withReading(context: common.Context, saved: SavedScan, text: string): string {
  if (saved.recognized === undefined || saved.added <= 0) {
    return text;
  }
  return `${text}. ${context.resourceManager.getPluralStringValueSync($r('app.plural.sc_recognizing_pages').id, saved.added)}`;
}

/** "Text recognized on 4 pages. Search and selection work now." */
export function recognizedMessage(context: common.Context, pages: number): string {
  try {
    return context.resourceManager.getPluralStringValueSync($r('app.plural.sc_ocr_done').id, pages);
  } catch (e) {
    return '';
  }
}
