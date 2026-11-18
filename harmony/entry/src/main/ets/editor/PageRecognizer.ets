// SPDX-License-Identifier: GPL-3.0-or-later

import { InkPage, RecognizedText, RecognizerInfo, RecognizeSettings, TextRecognition } from 'libinkstead_ohos.so';
import { AppSettings } from '../common/AppSettings';
import { finishPasses, readImagePasses } from '../math/MathReader';

// Recognize this page (UI-20 item 8): the background recognition for search, run now. The core
// draws the page, Core Vision Kit reads it, and the core stores the result next to the page.

const ENGINE: RecognizerInfo = { id: 'harmony-vision', version: '1' };

/** The page's handwriting, or undefined when there is none or the kit is not available. */
export async function recognizeWholePage(page: InkPage): Promise<string | undefined> {
  const tag = AppSettings.languageTag();
  const langs: string[] = tag.startsWith('en') ? [tag] : [tag, 'en'];
  const settings: RecognizeSettings = { langs: langs, ignoreMarks: true };
  const input: TextRecognition | null = page.prepareForSearch('image', settings);
  if (input === null) {
    // The stored result is current.
    const stored: RecognizedText | null = page.recognizedText(true);
    return stored !== null && stored.text.trim().length > 0 ? stored.text : undefined;
  }
  const passes = await readImagePasses(input);
  if (passes === undefined) {
    return undefined;
  }
  const done: RecognizedText = finishPasses(input, ENGINE, passes);
  return done.text.trim().length > 0 ? done.text : undefined;
}

/**
 * Background recognition for search (HandwritingQueue): stores the page's recognized text next to
 * it unless the stored one is current. True when the page is done, false when the kit could not
 * read it.
 */
export async function readPageForSearch(page: InkPage): Promise<boolean> {
  const tag = AppSettings.languageTag();
  const langs: string[] = tag.startsWith('en') ? [tag] : [tag, 'en'];
  const settings: RecognizeSettings = { langs: langs, ignoreMarks: true };
  const input: TextRecognition | null = page.prepareForSearch('image', settings);
  if (input === null) {
    return true;
  }
  if (input.isEmpty) {
    // Nothing to read: an empty result keeps the page from waiting.
    input.finish(ENGINE, []);
    return true;
  }
  const passes = await readImagePasses(input);
  if (passes === undefined) {
    return false;
  }
  finishPasses(input, ENGINE, passes);
  return true;
}
