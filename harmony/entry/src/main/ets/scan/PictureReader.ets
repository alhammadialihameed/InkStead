// SPDX-License-Identifier: GPL-3.0-or-later

import { image } from '@kit.ImageKit';
import { InkLibrary, OcrInput } from 'libinkstead_ohos.so';
import { grayPixels } from './ScanImages';
import { canRecognize, OCR_ENGINE, readWords, recognitionLanguages } from './ScanOcr';

// Reads the printed text of a picture on a notebook page with Core Vision Kit and has the core keep
// it next to the picture (`assets/<file>.ocr.json`), so search finds its words as a Scan hit. Used
// right after a scan is saved as notebook pages, and by the background queue for pictures that
// were never read.

/** Pictures are read at most this long on the long side (about 250 dpi on a letter page). */
const READ_LONG_SIDE = 3000;

/** Pictures being read now (`<notebook>/assets/<file>`), so the save and the queue never read one twice. */
const reading: Set<string> = new Set();

/** Marks `notebookPath`/`src` as being read; false when it already is. */
export function startReading(notebookPath: string, src: string): boolean {
  const key = `${notebookPath}/${src}`;
  if (reading.has(key)) {
    return false;
  }
  reading.add(key);
  return true;
}

export function doneReading(notebookPath: string, src: string): void {
  reading.delete(`${notebookPath}/${src}`);
}

/** Reads `pixels` (the picture `src` of the notebook, `width` by `height` px as stored) and keeps the words. */
export async function readPixels(lib: InkLibrary, notebookPath: string, src: string, pixels: image.PixelMap,
  width: number, height: number): Promise<void> {
  const info = pixels.getImageInfoSync();
  const words = await readWords(pixels);
  // The words are kept in the picture's own pixels, whatever size it was read at.
  const input: OcrInput = {
    path: `${notebookPath}/${src}`, page: 0, unit: 'px', width: width, height: height,
    imageWidth: info.size.width, imageHeight: info.size.height
  };
  lib.finishOcrPage(input, grayPixels(pixels), OCR_ENGINE, words, recognitionLanguages());
}

/**
 * Reads the picture `src` of the notebook at `notebookPath` from its file. False without text
 * recognition, when the picture is being read already, or when it can't be decoded or read.
 */
export async function readNotebookPicture(lib: InkLibrary, notebookPath: string, src: string, file: string): Promise<boolean> {
  if (!canRecognize() || !startReading(notebookPath, src)) {
    return false;
  }
  let source: image.ImageSource | undefined = undefined;
  let pixels: image.PixelMap | undefined = undefined;
  try {
    source = image.createImageSource(file);
    const info = await source.getImageInfo();
    const w = info.size.width;
    const h = info.size.height;
    if (w <= 0 || h <= 0) {
      return false;
    }
    const k = Math.min(1, READ_LONG_SIDE / Math.max(w, h));
    const options: image.DecodingOptions = {
      desiredSize: { width: Math.round(w * k), height: Math.round(h * k) },
      desiredPixelFormat: image.PixelMapFormat.RGBA_8888
    };
    pixels = await source.createPixelMap(options);
    await readPixels(lib, notebookPath, src, pixels, w, h);
    lib.refreshSearchSources(notebookPath);
    return true;
  } catch (e) {
    return false;
  } finally {
    pixels?.release();
    source?.release();
    doneReading(notebookPath, src);
  }
}
