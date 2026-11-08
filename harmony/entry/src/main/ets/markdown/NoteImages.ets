// SPDX-License-Identifier: GPL-3.0-or-later

import inkstead from 'libinkstead_ohos.so';

/** An image embedded in a note: its link target and the embed's range (UTF-16, end exclusive). */
export interface NoteImageEmbed {
  target: string;
  start: number;
  end: number;
}

const EXT: string = 'png|jpe?g|gif|webp|heic|avif|bmp|svg';
const EMBED: RegExp = new RegExp(
  `!\\[\\[([^\\]|#\\n]+\\.(?:${EXT}))(?:[#|][^\\]\\n]*)?\\]\\]|!\\[[^\\]\\n]*\\]\\(<?([^)>\\n]+\\.(?:${EXT}))>?\\)`, 'gi');

function hasNative(): boolean {
  return inkstead !== undefined && typeof inkstead.imageEmbedAt === 'function';
}

/** The core's rule without the core (exported for the tests). */
export function stubImageEmbedAt(text: string, offset: number): NoteImageEmbed | undefined {
  EMBED.lastIndex = 0;
  let m: RegExpExecArray | null = EMBED.exec(text);
  while (m !== null) {
    const start = m.index;
    const end = start + m[0].length;
    if (start <= offset && offset <= end) {
      return { target: m[1] ?? m[2] ?? '', start: start, end: end };
    }
    m = EMBED.exec(text);
  }
  return undefined;
}

/**
 * The image embedded at the caret (M9), so it can be dragged out of the note: to another app or
 * to the other side of a split.
 */
export function imageEmbedAt(text: string, offset: number): NoteImageEmbed | undefined {
  if (hasNative()) {
    try {
      const e = inkstead.imageEmbedAt(text, Math.max(0, offset));
      return e === null || e === undefined ? undefined : { target: e.target, start: e.start, end: e.end };
    } catch (e) {
      // Fall back to the stand-in.
    }
  }
  return stubImageEmbedAt(text, offset);
}

/** The file name of a path. */
export function fileName(path: string): string {
  const i = path.lastIndexOf('/');
  return i >= 0 ? path.substring(i + 1) : path;
}
