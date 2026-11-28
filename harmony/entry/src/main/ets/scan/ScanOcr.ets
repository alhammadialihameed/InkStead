// SPDX-License-Identifier: GPL-3.0-or-later

import { textRecognition } from '@kit.CoreVisionKit';
import { image } from '@kit.ImageKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { InkLibrary, OcrInput, OcrPageText, Rect, RecognizedWord, RecognizerInfo, RecognizerWord, TextRun } from 'libinkstead_ohos.so';
import { AppSettings } from '../common/AppSettings';
import { errorText, isNativeLibrary, libraryRootPath } from '../core/CoreBridge';
import { PdfKitEngine } from '../document/PdfKitEngine';
import { grayPixels } from './ScanImages';
import { OcrBox, OcrLine, ocrLanguages, ocrLines, ocrRenderScale, OcrState, OcrWordBox } from './ScanModel';

// Text recognition of scans (DOC-13, Result A1 to A3): Core Vision Kit reads a page rendered as a
// picture, the core keeps the words next to the file (`<file>.ocr.json`) with finishOcrPage, and
// ocrPlan and ocrProgress say which pages are left. The reader's bar shows the state kept here.

export const OCR_ENGINE: RecognizerInfo = { id: 'harmony-vision', version: '1' };

/** True when this device and build can recognize text: the Inkstead core and Core Vision Kit. */
export function canRecognize(): boolean {
  return isNativeLibrary() && canIUse('SystemCapability.AI.OCR.TextRecognition');
}

/** The languages stored with the words: the app's language, then English. */
export function recognitionLanguages(): string[] {
  return ocrLanguages(AppSettings.languageTag());
}

/** The words of a page, one entry per word of each line, with boxes in picture pixels. */
export async function readWords(pixels: image.PixelMap): Promise<RecognizerWord[]> {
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

/** The recognized text of a page as text runs, so the reader selects and finds it (Result A3). */
export function recognizedRuns(page: OcrPageText | null): TextRun[] {
  if (page === null || page === undefined) {
    return [];
  }
  const words = page.words.map((w: RecognizedWord) =>
    new OcrWordBox(w.text, new OcrBox(Number(w.rect.x), Number(w.rect.y), Number(w.rect.width), Number(w.rect.height)), Number(w.line)));
  return ocrLines(words).map((l: OcrLine): TextRun => {
    return {
      text: l.text, rects: l.boxes.map((b: OcrBox): Rect => {
        return { x: b.x, y: b.y, width: b.width, height: b.height };
      })
    };
  });
}

/** One page to recognize: its picture (released after use) and where the words go. */
export interface OcrSource {
  pageCount(): number;

  /** Pages with text of their own, which need no recognition. */
  textLayer(): number[];

  /** The page as a picture, and its size in points. */
  render(page: number): Promise<OcrRendered | undefined>;

  close(): void;
}

export class OcrRendered {
  pixels: image.PixelMap;
  widthPt: number;
  heightPt: number;

  constructor(pixels: image.PixelMap, widthPt: number, heightPt: number) {
    this.pixels = pixels;
    this.widthPt = widthPt;
    this.heightPt = heightPt;
  }
}

/** A PDF in the library, drawn by PDF Kit page by page. */
class PdfSource implements OcrSource {
  private kit: PdfKitEngine | undefined;

  constructor(path: string) {
    const root = libraryRootPath();
    this.kit = root.length === 0 ? undefined : PdfKitEngine.open(`${root}/${path}`);
  }

  pageCount(): number {
    return this.kit?.pageCount() ?? 0;
  }

  textLayer(): number[] {
    const out: number[] = [];
    const kit = this.kit;
    if (kit === undefined) {
      return out;
    }
    for (let p = 0; p < kit.pageCount(); p++) {
      if (kit.pageText(p).some((r: TextRun) => r.text.trim().length > 0)) {
        out.push(p);
      }
    }
    return out;
  }

  async render(page: number): Promise<OcrRendered | undefined> {
    const kit = this.kit;
    const size = kit?.pageSize(page);
    if (kit === undefined || size === undefined) {
      return undefined;
    }
    const map = kit.pixelMap(page, ocrRenderScale(size.width, size.height));
    return map === undefined ? undefined : new OcrRendered(map, size.width, size.height);
  }

  close(): void {
    this.kit?.close();
    this.kit = undefined;
  }
}

/** The pages of a scan just saved as a PDF: the pictures it was made of, at their PDF size. */
export class PreparedSource implements OcrSource {
  private pages: (image.PixelMap | undefined)[];
  private sizes: number[][];

  constructor(pages: (image.PixelMap | undefined)[], sizes: number[][]) {
    this.pages = pages;
    this.sizes = sizes;
  }

  pageCount(): number {
    return this.pages.length;
  }

  textLayer(): number[] {
    return [];
  }

  async render(page: number): Promise<OcrRendered | undefined> {
    const map = this.pages[page];
    if (map === undefined) {
      return undefined;
    }
    // Recognition releases the picture it was given; each page is read once.
    this.pages[page] = undefined;
    return new OcrRendered(map, this.sizes[page][0], this.sizes[page][1]);
  }

  close(): void {
    this.pages.forEach((p: image.PixelMap | undefined) => p?.release());
    this.pages = [];
  }
}

type OcrListener = (path: string, page: number) => void;

/**
 * Recognizes scanned PDFs in the background, the open page first, one file at a time, and keeps
 * how far each is for the reader's bar. A page done is announced to the listeners at once, so
 * the open reader selects and finds its words without waiting for the rest.
 */
export class ScanOcr {
  private static states: Map<string, OcrState> = new Map();
  private static paused: Set<string> = new Set();
  private static listeners: OcrListener[] = [];
  private static running: Set<string> = new Set();

  static state(path: string): OcrState | undefined {
    return ScanOcr.states.get(path);
  }

  static isRunning(path: string): boolean {
    return ScanOcr.running.has(path);
  }

  /** A listener hears (path, -1) for a state change and (path, page) when a page is done. */
  static listen(l: OcrListener): void {
    ScanOcr.listeners.push(l);
  }

  static unlisten(l: OcrListener): void {
    ScanOcr.listeners = ScanOcr.listeners.filter((x: OcrListener) => x !== l);
  }

  static pause(path: string): void {
    ScanOcr.paused.add(path);
    ScanOcr.update(path, (s: OcrState) => {
      s.paused = true;
    });
  }

  static resume(path: string): void {
    ScanOcr.paused.delete(path);
    ScanOcr.update(path, (s: OcrState) => {
      s.paused = false;
    });
  }

  /** Recognizes the PDF at library [path] from its pages, [openPage] first. Resolves with the pages done. */
  static startPdf(lib: InkLibrary, path: string, openPage: number): Promise<number> {
    return ScanOcr.run(lib, path, openPage, new PdfSource(path));
  }

  /** Recognizes a scan just saved as the PDF at [path], from the pictures it was made of. */
  static startPrepared(lib: InkLibrary, path: string, source: PreparedSource): Promise<number> {
    return ScanOcr.run(lib, path, 0, source);
  }

  private static async run(lib: InkLibrary, path: string, openPage: number, source: OcrSource): Promise<number> {
    if (ScanOcr.running.has(path)) {
      source.close();
      return 0;
    }
    ScanOcr.running.add(path);
    ScanOcr.paused.delete(path);
    const langs = recognitionLanguages();
    let recognized = 0;
    try {
      const count = source.pageCount();
      const textLayer = source.textLayer();
      const plan = lib.ocrPlan(path, count, Math.max(0, openPage), textLayer);
      const progress = lib.ocrProgress(path, count, textLayer);
      let done = Number(progress.done);
      const total = Number(progress.total);
      ScanOcr.set(path, new OcrState(done, total, true, false));
      for (const p of plan) {
        const page = Number(p);
        while (ScanOcr.paused.has(path)) {
          await wait(250);
        }
        const drawn = await source.render(page);
        if (drawn === undefined) {
          continue;
        }
        try {
          const words = await readWords(drawn.pixels);
          const info = drawn.pixels.getImageInfoSync();
          const input: OcrInput = {
            path: path, page: page, unit: 'pt', width: drawn.widthPt, height: drawn.heightPt,
            imageWidth: info.size.width, imageHeight: info.size.height
          };
          lib.finishOcrPage(input, grayPixels(drawn.pixels), OCR_ENGINE, words, langs);
          recognized++;
          done++;
        } catch (pageError) {
          // Flow 10 bug (as on Android): one page the kit can't read no longer stops the others; it is skipped and
          // read again on a later run.
          hilog.warn(0x0000, 'Inkstead', 'scan: page %{public}d not read: %{public}s', page, errorText(pageError));
        } finally {
          drawn.pixels.release();
        }
        ScanOcr.set(path, new OcrState(done, total, done < total, ScanOcr.paused.has(path)));
        ScanOcr.tell(path, page);
        // Lets the screen draw between pages.
        await wait(0);
      }
      // Library search finds the words now.
      lib.refreshSearchSources(path);
      ScanOcr.set(path, new OcrState(done, total, false, false));
      return recognized;
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'scan: recognition stopped: %{public}s', errorText(e));
      const s = ScanOcr.states.get(path);
      if (s !== undefined) {
        ScanOcr.set(path, new OcrState(s.done, s.total, false, false));
      }
      throw e as Error;
    } finally {
      source.close();
      ScanOcr.running.delete(path);
      ScanOcr.paused.delete(path);
    }
  }

  private static set(path: string, state: OcrState): void {
    ScanOcr.states.set(path, state);
    ScanOcr.tell(path, -1);
  }

  private static update(path: string, change: (s: OcrState) => void): void {
    const s = ScanOcr.states.get(path);
    if (s !== undefined) {
      const next = new OcrState(s.done, s.total, s.running, s.paused);
      change(next);
      ScanOcr.set(path, next);
    }
  }

  private static tell(path: string, page: number): void {
    ScanOcr.listeners.slice().forEach((l: OcrListener) => {
      try {
        l(path, page);
      } catch (e) {
        hilog.warn(0x0000, 'Inkstead', 'scan: listener failed');
      }
    });
  }
}

function wait(ms: number): Promise<void> {
  return new Promise<void>((resolve: () => void) => {
    setTimeout(resolve, ms);
  });
}
