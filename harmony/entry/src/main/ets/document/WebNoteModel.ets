// SPDX-License-Identifier: GPL-3.0-or-later

import { PendingWebPage } from 'libinkstead_ohos.so';

// DOC-16 (design f4-m12 "Save a web page", "Web page as a note", "Refresh from the web"): the pure parts of a web page
// kept as a Markdown note, for the tests. The core fetches the page once, as an anonymous visitor, keeps its readable
// part with its pictures and writes `source:`, `site:` and `saved:` at the top. Save as PDF stays DOC-12's full page.

/** The folder at the library's root that web pages are saved in (as on iPad and Android). */
export const WEB_FOLDER: string = 'Web';

/** How a web page is kept. */
export type WebSaveChoice = 'note' | 'pdf';

/** The choice kept with "Remember my choice" (a device setting); undefined when the sheet asks each time. */
export function rememberedChoice(stored: string): WebSaveChoice | undefined {
  if (stored === 'note') {
    return 'note';
  }
  if (stored === 'pdf') {
    return 'pdf';
  }
  return undefined;
}

/** What the device setting keeps after Save: the choice with "Remember my choice", else '' (ask each time). */
export function storedChoice(choice: WebSaveChoice, remember: boolean): string {
  return remember ? choice : '';
}

/** Why "Save as note" failed, from the core's error: `no-readable-part…` or `network:…`. */
export type WebNoteFailure = 'noReadablePart' | 'offline' | 'other';

export function webNoteFailureOf(message: string): WebNoteFailure {
  if (message.includes('no-readable-part')) {
    return 'noReadablePart';
  }
  if (message.includes('network:')) {
    return 'offline';
  }
  return 'other';
}

/** What the sheet does after a failed "Save as note". */
export type WebSaveNext = 'offerPdf' | 'keepForLater' | 'showError';

/**
 * A page with no readable part (mostly script or pictures) switches the sheet to Save as PDF and says so; with no
 * connection the link is kept and saved as a note once the library shows again; anything else is said as it is.
 */
export function nextAfterNoteFailure(message: string): WebSaveNext {
  const failure = webNoteFailureOf(message);
  if (failure === 'noReadablePart') {
    return 'offerPdf';
  }
  return failure === 'offline' ? 'keepForLater' : 'showError';
}

/** The lines of a text, without Windows line ends. */
function linesOf(text: string): string[] {
  return text.replace(/\r\n/g, '\n').split('\n');
}

/** Index of the line that closes the front matter, or -1 when the text has none. */
function frontMatterEnd(lines: string[]): number {
  if (lines.length === 0 || lines[0].trim() !== '---') {
    return -1;
  }
  for (let i = 1; i < lines.length; i++) {
    const t = lines[i].trim();
    if (t === '---' || t === '...') {
      return i;
    }
  }
  return -1;
}

/** A property of the note's front matter, without quotes; '' when it has none. */
export function webProperty(text: string, name: string): string {
  const lines = linesOf(text);
  const end = frontMatterEnd(lines);
  if (end < 0) {
    return '';
  }
  const prefix = `${name}:`;
  for (let i = 1; i < end; i++) {
    const t = lines[i].trim();
    if (t.startsWith(prefix)) {
      return t.substring(prefix.length).trim().replace(/^["']+/, '').replace(/["']+$/, '');
    }
  }
  return '';
}

/** The page a note was saved from (its `source:`), or '' when it is no web note. */
export function webNoteSource(text: string): string {
  const source = webProperty(text, 'source');
  return /^https?:\/\//i.test(source) ? source : '';
}

/** A note saved from the web shows "Refresh from the web". */
export function isWebNote(text: string): boolean {
  return webNoteSource(text).length > 0;
}

/** The text after the front matter. */
export function webNoteBody(text: string): string {
  const lines = linesOf(text);
  const end = frontMatterEnd(lines);
  return end < 0 ? text : lines.slice(end + 1).join('\n');
}

/** One paragraph that differs: what was saved and what the page has now (either may be ''). */
export class WebNoteChange {
  removed: string;
  added: string;

  constructor(removed: string, added: string) {
    this.removed = removed;
    this.added = added;
  }
}

/** The paragraphs of a note's text: split at blank lines, trimmed, empty ones left out. */
export function webParagraphs(text: string): string[] {
  return webNoteBody(text).split(/\n[ \t]*\n/)
    .map((p: string) => p.trim())
    .filter((p: string) => p.length > 0);
}

/**
 * "The page changed": the paragraphs that differ between what was saved and the page now, in order. A paragraph only
 * on one side pairs with the next one only on the other side, so a changed paragraph shows as − old, + new.
 */
export function webNoteChanges(saved: string, now: string): WebNoteChange[] {
  let before = webParagraphs(saved);
  let after = webParagraphs(now);
  // The same opening and closing paragraphs are left out first: most of a page stays as it was.
  let head = 0;
  while (head < before.length && head < after.length && before[head] === after[head]) {
    head++;
  }
  let endBefore = before.length;
  let endAfter = after.length;
  while (endBefore > head && endAfter > head && before[endBefore - 1] === after[endAfter - 1]) {
    endBefore--;
    endAfter--;
  }
  before = before.slice(head, endBefore);
  after = after.slice(head, endAfter);
  const n = before.length;
  const m = after.length;
  // The longest common run of paragraphs (LCS); what is outside it was removed or added.
  const width = m + 1;
  const table = new Int32Array((n + 1) * width);
  for (let i = n - 1; i >= 0; i--) {
    for (let j = m - 1; j >= 0; j--) {
      table[i * width + j] = before[i] === after[j] ? table[(i + 1) * width + j + 1] + 1 :
        Math.max(table[(i + 1) * width + j], table[i * width + j + 1]);
    }
  }
  const removed: string[] = [];
  const added: string[] = [];
  let i = 0;
  let j = 0;
  while (i < n && j < m) {
    if (before[i] === after[j]) {
      i++;
      j++;
    } else if (table[(i + 1) * width + j] >= table[i * width + j + 1]) {
      removed.push(before[i]);
      i++;
    } else {
      added.push(after[j]);
      j++;
    }
  }
  for (; i < n; i++) {
    removed.push(before[i]);
  }
  for (; j < m; j++) {
    added.push(after[j]);
  }
  const changes: WebNoteChange[] = [];
  for (let k = 0; k < Math.max(removed.length, added.length); k++) {
    changes.push(new WebNoteChange(k < removed.length ? removed[k] : '', k < added.length ? added[k] : ''));
  }
  return changes;
}

/** The address as the design shows it: no scheme, no `www.` (en.wikipedia.org/wiki/Pendulum). */
export function shownAddress(address: string): string {
  return address.trim().replace(/^https?:\/\//i, '').replace(/^www\./i, '');
}

/**
 * The web address in what another app shared: a link, or the first web link in shared text ("Look: https://…").
 * Trailing punctuation of the sentence is left out; a closing bracket stays when the link opened one. '' when none.
 */
export function sharedWebAddress(text: string): string {
  const found = /https?:\/\/[^\s<>"'“”‘’]+/i.exec(text);
  if (found === null) {
    return '';
  }
  let url = found[0];
  for (; ;) {
    const last = url.charAt(url.length - 1);
    if ('.,;:!?»'.includes(last)) {
      url = url.substring(0, url.length - 1);
    } else if (last === ')' && url.split('(').length < url.split(')').length) {
      url = url.substring(0, url.length - 1);
    } else {
      break;
    }
  }
  return /^https?:\/\/[^\/?#]+/i.test(url) ? url : '';
}

// Links kept while offline, for a core without savePendingWebPages: the app saves them one by one and remembers which
// it saved (that core never takes a link off its list), so none is saved twice.

/** One kept link, as the remembered list names it. */
export function pendingKey(url: string, parent: string): string {
  return `${parent}\n${url}`;
}

/** The kept links not saved yet, oldest first. */
export function pendingToSave(pending: PendingWebPage[], done: string[]): PendingWebPage[] {
  return pending.filter((p: PendingWebPage) => done.indexOf(pendingKey(p.url, p.parent)) < 0);
}

/** The remembered list, without the links the core no longer keeps. */
export function doneStillPending(pending: PendingWebPage[], done: string[]): string[] {
  const keys = pending.map((p: PendingWebPage) => pendingKey(p.url, p.parent));
  return done.filter((k: string) => keys.indexOf(k) >= 0);
}

/** The remembered list as stored (JSON); a damaged value reads as empty. */
export function parseDone(stored: string): string[] {
  if (stored.length === 0) {
    return [];
  }
  try {
    const v: Object | null = JSON.parse(stored) as Object | null;
    if (!Array.isArray(v)) {
      return [];
    }
    const out: string[] = [];
    (v as Object[]).forEach((x: Object) => {
      if (typeof x === 'string') {
        out.push(x as string);
      }
    });
    return out;
  } catch (e) {
    return [];
  }
}
