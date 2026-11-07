// SPDX-License-Identifier: GPL-3.0-or-later

import { Rect, SourceHit } from 'libinkstead_ohos.so';

/*
 * Find in this notebook (flow 5, Main and Search A3), as Android has it: the core's hits for one
 * notebook in page order, "2 of 7", Ink or Ink and audio, the count on each page of the strip and
 * the matched words boxed on the page.
 */

export const FIND_INK: string = 'ink';
export const FIND_INK_AND_AUDIO: string = 'inkAudio';
/** The chevron for "Previous match". */
export const FIND_UP: string = 'M 6 14.5 L 12 8.5 L 18 14.5';

/** When a passage was said, as m:ss (h:mm:ss past an hour). */
export function clockOf(ms: number): string {
  const total = Math.max(0, Math.floor(ms / 1000));
  const h = Math.floor(total / 3600);
  const m = Math.floor((total % 3600) / 60);
  const sec = total % 60;
  const ss = sec < 10 ? `0${sec}` : `${sec}`;
  if (h > 0) {
    return `${h}:${m < 10 ? '0' + m : m}:${ss}`;
  }
  return `${m}:${ss}`;
}

/** One match the bar steps through: a page and, when the core knows them, the words' boxes. */
export interface FindMatch {
  pageId: string;
  boxes: Rect[];
  /** handwriting, text, scan, pdf or transcript. */
  source: string;
  snippet: string;
  /** For a passage said in a recording: when it was said. */
  atMs: number;
}

interface Indexed {
  m: FindMatch;
  i: number;
  page: number;
}

export class NotebookFindRules {
  /** The hits on this notebook's pages; with Ink only, what was said in recordings is left out. */
  static matches(hits: SourceHit[], pageIds: string[], scope: string): FindMatch[] {
    const out: FindMatch[] = [];
    for (const h of hits) {
      if (h.source === 'title') {
        continue;
      }
      const spoken = h.source === 'transcript';
      if (spoken && scope === FIND_INK) {
        continue;
      }
      const pageId = h.pageId ?? (h.page !== undefined && h.page >= 0 && h.page < pageIds.length ? pageIds[h.page] : '');
      if (pageId.length === 0 || pageIds.indexOf(pageId) < 0) {
        continue;
      }
      out.push({
        pageId: pageId,
        boxes: spoken ? [] : h.boxes.filter((b: Rect) => b.width > 0 && b.height > 0),
        source: h.source,
        snippet: h.snippet,
        atMs: h.atMs ?? -1
      });
    }
    // In page order, as the strip shows them.
    const order: Indexed[] = out.map((m: FindMatch, i: number): Indexed => {
      const o: Indexed = { m: m, i: i, page: pageIds.indexOf(m.pageId) };
      return o;
    });
    order.sort((a: Indexed, b: Indexed) => a.page !== b.page ? a.page - b.page : a.i - b.i);
    return order.map((o: Indexed) => o.m);
  }

  /** How many matches each page has, for the strip. */
  static perPage(matches: FindMatch[]): Map<string, number> {
    const counts = new Map<string, number>();
    for (const m of matches) {
      counts.set(m.pageId, (counts.get(m.pageId) ?? 0) + 1);
    }
    return counts;
  }

  /** The first match on or after the page now open, else the first one. */
  static startAt(matches: FindMatch[], pageIds: string[], currentIndex: number): number {
    for (let i = 0; i < matches.length; i++) {
      if (pageIds.indexOf(matches[i].pageId) >= currentIndex) {
        return i;
      }
    }
    return 0;
  }

  /** Previous and next go round at both ends. */
  static wrap(i: number, n: number): number {
    if (n <= 0) {
      return 0;
    }
    return ((i % n) + n) % n;
  }

  /** The boxes of the current page's matches; the current match's boxes come first. */
  static boxesOn(matches: FindMatch[], index: number): Rect[] {
    const m = matches[index];
    if (m === undefined) {
      return [];
    }
    const others = matches.filter((o: FindMatch, i: number) => i !== index && o.pageId === m.pageId);
    const out: Rect[] = m.boxes.slice();
    for (const o of others) {
      for (const b of o.boxes) {
        out.push(b);
      }
    }
    return out;
  }
}
