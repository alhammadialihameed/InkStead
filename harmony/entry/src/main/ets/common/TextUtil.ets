// SPDX-License-Identifier: GPL-3.0-or-later

import { TagCount } from 'libinkstead_ohos.so';

// Text helpers without platform imports, so the unit tests can load them.

/**
 * Natural order, case-insensitive: "Lesson 2" before "Lesson 10". Runs of digits compare by
 * value; everything else by UTF-16 code after lowercasing (the core does the real collation).
 */
export function naturalCompare(a: string, b: string): number {
  const x = a.normalize('NFC').toLowerCase();
  const y = b.normalize('NFC').toLowerCase();
  let i = 0;
  let j = 0;
  while (i < x.length && j < y.length) {
    const cx = x.charCodeAt(i);
    const cy = y.charCodeAt(j);
    if (isDigit(cx) && isDigit(cy)) {
      let ei = i;
      while (ei < x.length && isDigit(x.charCodeAt(ei))) {
        ei++;
      }
      let ej = j;
      while (ej < y.length && isDigit(y.charCodeAt(ej))) {
        ej++;
      }
      const nx = x.substring(i, ei).replace(/^0+(?=\d)/, '');
      const ny = y.substring(j, ej).replace(/^0+(?=\d)/, '');
      if (nx.length !== ny.length) {
        return nx.length - ny.length;
      }
      if (nx !== ny) {
        return nx < ny ? -1 : 1;
      }
      i = ei;
      j = ej;
      continue;
    }
    if (cx !== cy) {
      return cx - cy;
    }
    i++;
    j++;
  }
  return (x.length - i) - (y.length - j);
}

function isDigit(c: number): boolean {
  return c >= 48 && c <= 57;
}

/** One run of a search snippet; `hit` runs are the matched words. */
export class SnippetRun {
  text: string;
  hit: boolean;

  constructor(text: string, hit: boolean) {
    this.text = text;
    this.hit = hit;
  }
}

/** Splits a core snippet on its U+0002 ... U+0003 markers. */
export function snippetRuns(snippet: string): SnippetRun[] {
  const runs: SnippetRun[] = [];
  let rest = snippet;
  while (rest.length > 0) {
    const open = rest.indexOf('\u0002');
    if (open < 0) {
      runs.push(new SnippetRun(rest, false));
      break;
    }
    if (open > 0) {
      runs.push(new SnippetRun(rest.substring(0, open), false));
    }
    let close = rest.indexOf('\u0003', open + 1);
    if (close < 0) {
      close = rest.length;
    }
    runs.push(new SnippetRun(rest.substring(open + 1, close), true));
    rest = rest.substring(Math.min(rest.length, close + 1));
  }
  return runs;
}

/**
 * A written sum waiting for its answer: a line with a digit that ends in "=" ("12 × 4 =", "x = 3 + 4 ="). The live math
 * Off tip (owner, 27 Nov 2026) offers live math the first time one is written while it is off.
 */
export function hasOpenSum(text: string): boolean {
  return text.split('\n').some((line: string) => /[0-9]/.test(line) && /[=＝]\s*$/.test(line.trim()));
}

/** Wraps a name in first-strong isolates so it does not reorder the text around it (UI-08). */
export function isolate(name: string): string {
  return `⁨${name}⁩`;
}

/** The folder part of an item path ("" for the root). */
export function folderOf(path: string): string {
  const i = path.lastIndexOf('/');
  return i < 0 ? '' : path.substring(0, i);
}

/** The last segment of an item path. */
export function lastSegment(path: string): string {
  return path.substring(path.lastIndexOf('/') + 1);
}

/** True when the first strong character of the text is right-to-left (Arabic, Hebrew, ...). */
export function firstStrongIsRtl(text: string): boolean {
  for (let i = 0; i < text.length; i++) {
    const c = text.charCodeAt(i);
    if ((c >= 0x0590 && c <= 0x08FF) || (c >= 0xFB1D && c <= 0xFDFF) || (c >= 0xFE70 && c <= 0xFEFF)) {
      return true;
    }
    if ((c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A) || (c >= 0xC0 && c <= 0x024F) ||
      (c >= 0x0370 && c <= 0x058F)) {
      return false;
    }
  }
  return false;
}

/** One row of the tag tree: the full tag, its depth and the notes counted on it. */
export class TagNode {
  tag: string;
  depth: number;
  count: number;

  constructor(tag: string, depth: number, count: number) {
    this.tag = tag;
    this.depth = depth;
    this.count = count;
  }
}

/** Nested tags as a flat tree: parents that only exist through children are added (MD-09). */
export function tagTree(tags: TagCount[]): TagNode[] {
  const counts: Map<string, number> = new Map();
  for (const t of tags) {
    const parts = t.tag.split('/');
    let path = '';
    for (let i = 0; i < parts.length; i++) {
      path = i === 0 ? parts[0] : `${path}/${parts[i]}`;
      counts.set(path, (counts.get(path) ?? 0) + (i === parts.length - 1 ? t.count : 0));
    }
  }
  const keys: string[] = [];
  counts.forEach((n: number, k: string) => keys.push(k));
  keys.sort((a: string, b: string) => a.toLowerCase() < b.toLowerCase() ? -1 : (a.toLowerCase() > b.toLowerCase() ? 1 : 0));
  return keys.map((k: string) => new TagNode(k, k.split('/').length - 1, counts.get(k) ?? 0));
}
