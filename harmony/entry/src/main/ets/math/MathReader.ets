// SPDX-License-Identifier: GPL-3.0-or-later

import { textRecognition } from '@kit.CoreVisionKit';
import { image } from '@kit.ImageKit';
import { InkPage, MathRecognition, MathWord, RecognizeSettings, TextRecognition } from 'libinkstead_ohos.so';
import { AppSettings } from '../common/AppSettings';
import { mathFromWords } from './MathModel';

// "Math" on a lasso selection (AUD-18). The core has no math model yet, so the core draws the
// strokes into a gray picture, Core Vision Kit reads its lines, and the core turns the words into
// LaTeX candidates. Undefined when there is nothing to read or the kit is not available.

const ENGINE_ID = 'harmony-vision';

export async function readFormula(page: InkPage, ids: string[]): Promise<MathRecognition | undefined> {
  const tag = AppSettings.languageTag();
  const langs: string[] = tag.startsWith('en') ? [tag] : [tag, 'en'];
  const settings: RecognizeSettings = { langs: langs, ignoreMarks: true };
  const input: TextRecognition = page.prepareSelection(ids, 'image', settings);
  if (input.isEmpty) {
    return undefined;
  }
  const gray = input.image();
  const w = Number(input.imageWidth);
  const h = Number(input.imageHeight);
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
    const words: MathWord[] = [];
    for (const block of result.blocks) {
      for (const line of block.lines) {
        if (line.value.trim().length > 0) {
          const word: MathWord = { text: line.value, alt: [], conf: 0.8 };
          words.push(word);
        }
      }
    }
    if (words.length === 0 && result.value.trim().length > 0) {
      const word: MathWord = { text: result.value, alt: [], conf: 0.6 };
      words.push(word);
    }
    return mathFromWords(words, ENGINE_ID);
  } finally {
    pixelMap.release();
  }
}
