// SPDX-License-Identifier: GPL-3.0-or-later

import { MathWord, RecognizerWord } from 'libinkstead_ohos.so';

/**
 * The words of the lines Core Vision Kit read, for the core's math reader. The kit gives whole lines;
 * the core looks at each word, so "ax b" must reach it as "ax" and "b" for it to also offer a × b
 * (Ali's iPad beta notes 2026-11-27, Apple 100a9439). Pure.
 */
export function mathWordsOfLines(lines: RecognizerWord[]): MathWord[] {
  const words: MathWord[] = [];
  for (const line of lines) {
    for (const part of line.text.split(/\s+/)) {
      if (part.length > 0) {
        const word: MathWord = { text: part, alt: [], conf: line.conf };
        words.push(word);
      }
    }
  }
  return words;
}
