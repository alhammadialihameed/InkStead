// SPDX-License-Identifier: GPL-3.0-or-later

import {
  CanvasObject, InkLibrary, InkPage, RecognizedText, RecognizedWord, RecognizerInfo, RecognizeSettings, Rect,
  TaskItem, TextRecognition
} from 'libinkstead_ohos.so';
import { AppSettings } from '../common/AppSettings';
import { readImageLines } from '../math/MathReader';

/*
 * "Correct" under "Read as" (flow 9, Main), as on the iPad and Android: the words a handwritten task
 * was read as, each to type again. The core keeps a correction by the word's strokes in the page's
 * text file, so search, Tasks and every device read it, and a new recognition keeps it while that
 * ink is unchanged. The ink on the page stays as it was written. An empty word takes its
 * correction off: the core then keeps the corrected text until the page is read again, so the
 * word's strokes are read on their own first and that reading is put back before the correction
 * goes.
 */

const MAX_GAP = 120;
const ENGINE: RecognizerInfo = { id: 'harmony-vision', version: '1' };

/** One word of a task as read: its text, place and strokes. */
export class TaskWord {
  text: string = '';
  rect: Rect = { x: 0, y: 0, width: 0, height: 0 };
  strokes: string[] = [];

  static of(w: RecognizedWord): TaskWord {
    const t = new TaskWord();
    t.text = w.text;
    t.rect = { x: Number(w.rect.x), y: Number(w.rect.y), width: Number(w.rect.width), height: Number(w.rect.height) };
    t.strokes = w.strokes;
    return t;
  }
}

/** A correction to store: the word's strokes and the text typed for it ('' takes it off). */
export class WordChange {
  strokes: string[] = [];
  text: string = '';
}

function sameLine(box: Rect, r: Rect): boolean {
  const pad = Math.max(box.height * 0.5, 4);
  const mid = box.y + box.height / 2;
  return r.y - pad <= mid && mid <= r.y + r.height + pad;
}

export function isRightToLeftWord(text: string): boolean {
  for (let i = 0; i < text.length; i++) {
    const c = text.charCodeAt(i);
    const letter = text.charAt(i).toLowerCase() !== text.charAt(i).toUpperCase() || c >= 0x0590;
    if (!letter) {
      continue;
    }
    return (c >= 0x0590 && c <= 0x08FF) || (c >= 0xFB1D && c <= 0xFDFF) || (c >= 0xFE70 && c <= 0xFEFF);
  }
  return false;
}

class Gapped {
  gap: number;
  word: TaskWord;

  constructor(gap: number, word: TaskWord) {
    this.gap = gap;
    this.word = word;
  }
}

/**
 * Which recognized words make up a checkbox's task, as the core reads them (`tasks/notebook.rs`,
 * `label_of`): the strokes the box names as its label, or the words on its line beside it, up to
 * the next box, each within reach of the one before, on the right (or on the left for
 * right-to-left words). Pure, unit tested.
 */
export function taskWordsOf(box: Rect, label: string[], otherBoxes: Rect[], words: TaskWord[]): TaskWord[] {
  if (label.length > 0) {
    const named = words.filter((w: TaskWord) => w.strokes.some((s: string) => label.indexOf(s) >= 0))
      .sort((a: TaskWord, b: TaskWord) => a.rect.x - b.rect.x);
    if (named.length > 0) {
      return named.some((w: TaskWord) => isRightToLeftWord(w.text)) ? named.reverse() : named;
    }
  }
  const peers = otherBoxes.filter((r: Rect) => sameLine(box, r));
  const sides: boolean[] = [false, true];
  for (const rtl of sides) {
    let stop = Number.MAX_VALUE;
    for (const p of peers) {
      const d = rtl ? box.x - (p.x + p.width) : p.x - (box.x + box.width);
      if (d > 0 && d < stop) {
        stop = d;
      }
    }
    const row: Gapped[] = [];
    for (const w of words) {
      if (!sameLine(box, w.rect)) {
        continue;
      }
      const d = rtl ? box.x - (w.rect.x + w.rect.width) : w.rect.x - (box.x + box.width);
      if (d > -2 && d < stop) {
        row.push(new Gapped(d, w));
      }
    }
    row.sort((a: Gapped, b: Gapped) => a.gap - b.gap);
    if (row.length === 0 || row[0].gap > MAX_GAP || (rtl && !row.some((g: Gapped) => isRightToLeftWord(g.word.text)))) {
      continue;
    }
    const kept: TaskWord[] = [row[0].word];
    for (let i = 1; i < row.length; i++) {
      const a = row[i - 1].word.rect;
      const b = row[i].word.rect;
      const space = rtl ? a.x - (b.x + b.width) : b.x - (a.x + a.width);
      if (space > MAX_GAP) {
        break;
      }
      kept.push(row[i].word);
    }
    return kept;
  }
  return [];
}

/** The changes to store: each word whose text was changed, trimmed ('' takes the correction off). Pure. */
export function wordChanges(words: TaskWord[], typed: string[]): WordChange[] {
  const out: WordChange[] = [];
  for (let i = 0; i < words.length && i < typed.length; i++) {
    const clean = typed[i].trim();
    if (clean !== words[i].text) {
      const c = new WordChange();
      c.strokes = words[i].strokes;
      c.text = clean;
      out.push(c);
    }
  }
  return out;
}

function pageOf(library: InkLibrary, task: TaskItem): InkPage | undefined {
  const pageId = task.pageId;
  if (task.source !== 'notebook' || pageId === undefined || pageId === null) {
    return undefined;
  }
  try {
    const item = library.item(task.path);
    const id = item.notebookId;
    if (item.encrypted === true || item.locked === true || id === undefined || id === null) {
      return undefined;
    }
    return library.openNotebook(id).openPage(pageId);
  } catch (e) {
    return undefined;
  }
}

/** The words [task] was read as; empty when its page was never read. */
export function taskWords(library: InkLibrary, task: TaskItem): TaskWord[] {
  const page = pageOf(library, task);
  if (page === undefined) {
    return [];
  }
  try {
    const objects = page.objects();
    const box = objects.find((o: CanvasObject) => o.id === task.objectId);
    if (box === undefined) {
      return [];
    }
    let label: string[] = [];
    try {
      const fields = JSON.parse(box.json) as Record<string, Object>;
      const raw = fields['label'];
      if (Array.isArray(raw)) {
        label = (raw as Object[]).filter((v: Object) => typeof v === 'string').map((v: Object) => v as string);
      }
    } catch (e) {
      label = [];
    }
    const others: Rect[] = objects.filter((o: CanvasObject) => (o.kind as string) === 'checkbox' && o.id !== task.objectId)
      .map((o: CanvasObject): Rect => {
        const r: Rect = { x: o.x, y: o.y, width: o.w, height: o.h };
        return r;
      });
    const read: RecognizedText | null = page.recognizedText(true);
    const words = read === null ? [] : read.words.map((w: RecognizedWord) => TaskWord.of(w));
    const boxRect: Rect = { x: box.x, y: box.y, width: box.w, height: box.h };
    return taskWordsOf(boxRect, label, others, words);
  } catch (e) {
    return [];
  }
}

/** Reads [strokes] on their own with Core Vision Kit; nothing is stored. */
async function readStrokes(page: InkPage, strokes: string[]): Promise<string> {
  const tag = AppSettings.languageTag();
  const settings: RecognizeSettings = { langs: tag.startsWith('en') ? [tag] : [tag, 'en'], ignoreMarks: true };
  const input: TextRecognition = page.prepareSelection(strokes, 'image', settings);
  const words = await readImageLines(input);
  return words === undefined ? '' : input.finish(ENGINE, words).text.trim();
}

/** Stores the corrections; a word left empty loses its correction and reads as recognized again. */
export async function saveCorrections(library: InkLibrary, task: TaskItem, changes: WordChange[]): Promise<void> {
  if (changes.length === 0) {
    return;
  }
  const page = pageOf(library, task);
  if (page === undefined) {
    throw new Error('The page could not be opened');
  }
  for (const c of changes) {
    if (c.text.length === 0) {
      let read = '';
      try {
        read = await readStrokes(page, c.strokes);
      } catch (e) {
        read = '';
      }
      if (read.length > 0) {
        page.correctRecognizedWord(c.strokes, read);
      }
    }
    if (page.correctRecognizedWord(c.strokes, c.text) === null) {
      throw new Error('The word could not be corrected');
    }
  }
}
