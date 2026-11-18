// SPDX-License-Identifier: GPL-3.0-or-later

import { textRecognition } from '@kit.CoreVisionKit';
import { image } from '@kit.ImageKit';
import {
  CoreBytes,
  InkPage,
  MathRecognition,
  MathWord,
  RecognizedText,
  RecognizerInfo,
  RecognizerWord,
  RecognizeSettings,
  Rect,
  TextRecognition
} from 'libinkstead_ohos.so';
import { AppSettings } from '../common/AppSettings';
import { MathPrefs, mathFromWords } from './MathModel';

// "Math" on a lasso selection (AUD-18). With the math model downloaded the core reads the strokes
// itself, fractions and roots included. Without it the core draws the strokes into a gray picture,
// Core Vision Kit reads its lines, and the core turns the words into LaTeX candidates. Undefined
// when there is nothing to read or the kit is not available.

const ENGINE_ID = 'harmony-vision';

export async function readFormula(page: InkPage, ids: string[]): Promise<MathRecognition | undefined> {
  if (typeof page.recognizeMathWithModel === 'function') {
    try {
      const own = await page.recognizeMathWithModel(ids, MathPrefs.settings());
      if (own !== null && own !== undefined) {
        return own;
      }
    } catch (e) {
      // The model did not load: read the handwriting as text instead.
    }
  }
  const tag = AppSettings.languageTag();
  const langs: string[] = tag.startsWith('en') ? [tag] : [tag, 'en'];
  const settings: RecognizeSettings = { langs: langs, ignoreMarks: true };
  const input: TextRecognition = page.prepareSelection(ids, 'image', settings);
  const lines = await readImageLines(input);
  if (lines === undefined) {
    return undefined;
  }
  const words: MathWord[] = lines.map((l: RecognizerWord) => {
    const word: MathWord = { text: l.text, alt: [], conf: l.conf };
    return word;
  });
  return mathFromWords(words, ENGINE_ID);
}

/**
 * Reads the lines in the core's gray picture of some ink with Core Vision Kit, in image pixels.
 * Undefined when there is nothing to read; also used by Recognize this page (UI-20).
 */
export async function readImageLines(input: TextRecognition): Promise<RecognizerWord[] | undefined> {
  if (input.isEmpty) {
    return undefined;
  }
  return readGrayLines(input.image(), Number(input.imageWidth), Number(input.imageHeight));
}

/**
 * The page read pass by pass (#248): ink written over earlier ink is its own pass, so a sum written
 * over a word is read on its own. One pass on a page where nothing is written over. Undefined when
 * there is nothing to read or the kit could not read a pass. An older core without passes reads the
 * page in one go.
 */
export async function readImagePasses(input: TextRecognition): Promise<RecognizerWord[][] | undefined> {
  if (input.isEmpty) {
    return undefined;
  }
  const count = typeof input.passImage === 'function' ? Number(input.passes) : 1;
  if (count <= 1) {
    const words = await readImageLines(input);
    return words === undefined ? undefined : [words];
  }
  const out: RecognizerWord[][] = [];
  for (let n = 0; n < count; n++) {
    const words = await readGrayLines(input.passImage(n), Number(input.passImageWidth(n)), Number(input.passImageHeight(n)));
    if (words === undefined) {
      return undefined;
    }
    out.push(words);
  }
  return out;
}

/** The finished result of readImagePasses' words: in passes when there was more than one. */
export function finishPasses(input: TextRecognition, engine: RecognizerInfo, passes: RecognizerWord[][]): RecognizedText {
  if (passes.length > 1) {
    return input.finishPasses(engine, passes);
  }
  return input.finish(engine, passes.length === 1 ? passes[0] : []);
}

async function readGrayLines(gray: CoreBytes | null, w: number, h: number): Promise<RecognizerWord[] | undefined> {
  if (gray === null || w <= 0 || h <= 0 || gray.length < w * h) {
    return undefined;
  }
  // The kit takes color pixels; gray is the same value in every channel.
  const rgba = new Uint8Array(w * h * 4);
  for (let i = 0; i < w * h; i++) {
    const v = gray[i];
    rgba[i * 4] = v;
    rgba[i * 4 + 1] = v;
    rgba[i * 4 + 2] = v;
    rgba[i * 4 + 3] = 255;
  }
  const opts: image.InitializationOptions = {
    size: { width: w, height: h },
    srcPixelFormat: image.PixelMapFormat.RGBA_8888,
    pixelFormat: image.PixelMapFormat.RGBA_8888,
    editable: false
  };
  const pixelMap: image.PixelMap = await image.createPixelMap(rgba.buffer, opts);
  try {
    const info: textRecognition.VisionInfo = { pixelMap: pixelMap };
    const config: textRecognition.TextRecognitionConfiguration = { isDirectionDetectionSupported: false };
    const result: textRecognition.TextRecognitionResult = await textRecognition.recognizeText(info, config);
    const words: RecognizerWord[] = [];
    for (const block of result.blocks) {
      for (const line of block.lines) {
        if (line.value.trim().length > 0) {
          const word: RecognizerWord = { text: line.value, alt: [], conf: 0.8, rect: boxOf(line.cornerPoints), line: words.length };
          words.push(word);
        }
      }
    }
    if (words.length === 0 && result.value.trim().length > 0) {
      const word: RecognizerWord = { text: result.value, alt: [], conf: 0.6 };
      words.push(word);
    }
    return words;
  } finally {
    pixelMap.release();
  }
}

/** The box around a line's corner points. */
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
