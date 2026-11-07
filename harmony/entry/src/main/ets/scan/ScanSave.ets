// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { textRecognition } from '@kit.CoreVisionKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { image } from '@kit.ImageKit';
import { InkLibrary, LibraryItem, OcrInput, Rect, RecognizerInfo, RecognizerWord } from 'libinkstead_ohos.so';
import { AppSettings } from '../common/AppSettings';
import { appLibrary } from '../core/CoreBridge';
import { LibraryApi } from '../core/LibraryApi';
import { grayPixels, jpegOf, renderPage, SAVE_MAX } from './ScanImages';
import { cleanScanName, PdfScanPage, ScanDestination, ScanPage, scanPdf } from './ScanModel';

const ENGINE: RecognizerInfo = { id: 'harmony-vision', version: '1' };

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

/** What a scan became: the new PDF or notebook, and the text recognition still to come. */
export class SavedScan {
  item: LibraryItem;
  /** Resolves with the pages recognized; undefined without recognition. */
  recognized: Promise<number> | undefined;

  constructor(item: LibraryItem, recognized: Promise<number> | undefined) {
    this.item = item;
    this.recognized = recognized;
  }
}

/**
 * Saves the scan (Save A1): a PDF through the core's import, or a new notebook whose pages carry
 * the scans as pictures to write on. With [recognize], Core Vision Kit reads each page afterwards
 * and the core keeps the words next to the file (DOC-13), so library search finds them.
 */
export async function saveScan(context: common.Context, pages: ScanPage[], dest: ScanDestination, name: string, folder: string,
  recognize: boolean): Promise<SavedScan> {
  const stem = cleanScanName(name);
  if (stem.length === 0) {
    throw new Error('no name');
  }
  const prepared: Prepared[] = [];
  for (const p of pages) {
    const pixels = await renderPage(p, SAVE_MAX);
    const info = pixels.getImageInfoSync();
    prepared.push(new Prepared(await jpegOf(pixels), info.size.width, info.size.height, pixels));
  }
  const lib = appLibrary(context);
  if (dest === 'notebook') {
    const item = LibraryApi.of(context).createNotebook(folder, stem);
    const book = lib.openNotebook(item.notebookId ?? '');
    const srcs: string[] = [];
    prepared.forEach((p: Prepared, i: number) => {
      const existing = book.pages();
      const summary = i === 0 && existing.length > 0 ? existing[0] : book.addPage(i, 'blank');
      if (i === 0) {
        book.setTemplate(summary.id, 'blank');
      }
      const page = book.openPage(summary.id);
      const src = book.addAsset(p.jpeg, 'jpg');
      srcs.push(src);
      const k = Math.min(summary.width / p.width, summary.height / p.height);
      const w = p.width * k;
      const h = p.height * k;
      page.addObject(scanImage(src, (summary.width - w) / 2, (summary.height - h) / 2, w, h));
      page.save();
    });
    const recognized = recognize ? recognizeAll(lib, prepared, (i: number, p: Prepared): OcrInput => {
      const input: OcrInput = { path: item.path + '/' + srcs[i], page: 0, unit: 'px', width: p.width, height: p.height, imageWidth: p.width, imageHeight: p.height };
      return input;
    }, item.path) : release(prepared);
    return new SavedScan(item, recognize ? recognized : undefined);
  }
  const pdfPages = prepared.map((p: Prepared) => new PdfScanPage(p.jpeg, p.width, p.height));
  const dir = `${context.cacheDir}/scan-out`;
  if (!fs.accessSync(dir)) {
    fs.mkdirSync(dir);
  }
  const path = `${dir}/${stem}.pdf`;
  const file = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
  try {
    const bytes = scanPdf(pdfPages, stem);
    fs.writeSync(file.fd, bytes.buffer);
  } finally {
    fs.closeSync(file);
  }
  const item = LibraryApi.of(context).importFile(path, folder);
  fs.unlinkSync(path);
  const recognized = recognize ? recognizeAll(lib, prepared, (i: number, p: Prepared): OcrInput => {
    const input: OcrInput = {
      path: item.path, page: i, unit: 'pt', width: pdfPages[i].widthPt, height: pdfPages[i].heightPt, imageWidth: p.width, imageHeight: p.height
    };
    return input;
  }, item.path) : release(prepared);
  return new SavedScan(item, recognize ? recognized : undefined);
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

/** Reads every page with Core Vision Kit and stores the words with the core. */
async function recognizeAll(lib: InkLibrary, prepared: Prepared[], inputOf: (i: number, p: Prepared) => OcrInput,
  searchPath: string): Promise<number> {
  const tag = AppSettings.languageTag();
  const langs: string[] = tag.startsWith('en') ? [tag] : [tag, 'en'];
  let done = 0;
  for (let i = 0; i < prepared.length; i++) {
    const p = prepared[i];
    try {
      const words = await readWords(p.pixels);
      lib.finishOcrPage(inputOf(i, p), grayPixels(p.pixels), ENGINE, words, langs);
      done++;
    } finally {
      p.pixels.release();
    }
  }
  lib.refreshSearchSources(searchPath);
  return done;
}

/** The words of a page, one entry per word of each line, with boxes in picture pixels. */
async function readWords(pixels: image.PixelMap): Promise<RecognizerWord[]> {
  const info: textRecognition.VisionInfo = { pixelMap: pixels };
  const config: textRecognition.TextRecognitionConfiguration = { isDirectionDetectionSupported: false };
  const result: textRecognition.TextRecognitionResult = await textRecognition.recognizeText(info, config);
  const out: RecognizerWord[] = [];
  let line = 0;
  for (const block of result.blocks) {
    for (const l of block.lines) {
      const words = l.words;
      if (words.length === 0 && l.value.trim().length > 0) {
        out.push({ text: l.value, alt: [], conf: 0.8, rect: boxOf(l.cornerPoints), line: line });
      }
      for (const w of words) {
        if (w.value.trim().length > 0) {
          out.push({ text: w.value, alt: [], conf: 0.8, rect: boxOf(w.cornerPoints), line: line });
        }
      }
      line++;
    }
  }
  return out;
}

function boxOf(points: textRecognition.PixelPoint[]): Rect | undefined {
  if (points.length === 0) {
    return undefined;
  }
  const xs = points.map((p: textRecognition.PixelPoint) => p.x);
  const ys = points.map((p: textRecognition.PixelPoint) => p.y);
  const x = Math.min(...xs);
  const y = Math.min(...ys);
  return { x: x, y: y, width: Math.max(...xs) - x, height: Math.max(...ys) - y };
}
