// SPDX-License-Identifier: GPL-3.0-or-later

/** The part of one of the library's notes that the quick note uses. Each step throws when it fails. */
export interface QuickNoteFile {
  /** The note's own id, not its path; '' when it isn't known. */
  id(): string;
  text(): string;
  replace(start: number, len: number, text: string): void;
  save(): void;
}

/** The library that the capture was made in. */
export interface QuickNoteStore {
  /** Whether it is still the open one. A quick note is never saved in another library. */
  isOpen(): boolean;
  /** The note at `path` now, whichever it is. */
  open(path: string): QuickNoteFile;
  /**
   * A new, empty typed note, as a capture makes it: its path. '' when one was made that can't be used here, as in an
   * encrypted folder. Throws when none was made.
   */
  create(): string;
}

/** How many new notes one quick note may need. With more, its text stays here until the person saves or copies it. */
const NEW_NOTES: number = 20;

/**
 * The quick note of a capture while locked (UI-26). It only writes to the note that the capture made, and only while
 * that note has exactly the text it wrote there itself. The path isn't enough: another note can be there by now. When
 * something else changed the note (sync, another window, a file), it leaves the note alone, and the whole text goes to
 * a new note. It never takes over or shows text that it didn't get from the person. What can't be saved stays in
 * `text`, only in memory, so no unprotected draft is ever written.
 *
 * Between the check and the write, the core can still merge a change (CG-1): the write then only adds and removes
 * what the person did, and the difference is seen right after, so the next text goes to a new note.
 *
 * Plain logic, so it can be unit tested.
 */
export class QuickNote {
  private store: QuickNoteStore;
  private path: string;
  private id: string;
  /** What this wrote to the note last, or what the capture made it with. */
  private written: string;
  /** What it saved last: the note can be opened again without what was written after that. */
  private saved: string;
  /** Something else changed the note: nothing more is written to it. */
  private left: boolean = false;
  private newNotes: number = 0;
  /** A new note was made that can't be used. Trying again would only make more of them. */
  private stuck: boolean = false;
  /** That note's path, to use it on the next try while it's still new, instead of making another one. */
  private made: string = '';
  /** The person's text. */
  text: string;

  private constructor(store: QuickNoteStore, path: string, id: string, text: string) {
    this.store = store;
    this.path = path;
    this.id = id;
    this.written = text;
    this.saved = text;
    this.text = text;
  }

  /** Right after the capture made the note at `path`. Undefined when it can't be sure which note that is. */
  static of(store: QuickNoteStore, path: string): QuickNote | undefined {
    try {
      const file = store.open(path);
      const id = file.id();
      return id.length > 0 ? new QuickNote(store, path, id, file.text()) : undefined;
    } catch (e) {
      return undefined;
    }
  }

  /**
   * Whether it may show, checked right before that. The text it shows is only what the capture made and what the
   * person typed; when nothing was typed yet, the note must still be that new one.
   */
  mayShow(): boolean {
    return this.store.isOpen() && (this.text !== this.saved || this.newNotes > 0 || this.ours() !== undefined);
  }

  /** Whether all of the text is saved. */
  isSaved(): boolean {
    return this.text === this.saved;
  }

  /** Saves the text. False when it couldn't, and the text stays here. `asked`: the person asked for it, not a timer. */
  save(asked: boolean = false): boolean {
    if (this.isSaved()) {
      return true;
    }
    if (asked) {
      this.stuck = false;
    }
    if (this.stuck || !this.store.isOpen()) {
      return false;
    }
    try {
      let file = this.ours();
      if (file === undefined) {
        this.toNewNote();
        file = this.ours();
      }
      if (file === undefined) {
        return false;
      }
      this.write(file);
      return this.isSaved();
    } catch (e) {
      return false;
    }
  }

  /** The note, when it is still the one, with nothing in it that this didn't write. */
  private ours(): QuickNoteFile | undefined {
    if (this.left) {
      return undefined;
    }
    try {
      const file = this.store.open(this.path);
      const now = file.text();
      if (file.id() === this.id && (now === this.written || now === this.saved)) {
        this.written = now;
        return file;
      }
    } catch (e) {
      // Gone, or it can't be read.
    }
    return undefined;
  }

  /** From here on, a new note gets the text. The old one stays as it is. */
  private toNewNote(): void {
    this.left = true;
    if (this.made.length > 0 && this.adopt(this.made)) {
      return;
    }
    if (this.newNotes >= NEW_NOTES) {
      throw new Error('too many new notes');
    }
    const path = this.store.create();
    this.newNotes++;
    this.made = path;
    // From here on, a note was made. Until it is known which one that is, another one isn't made by itself, and the
    // path isn't enough to come back to it.
    this.stuck = true;
    const file = this.store.open(path);
    const id = file.id();
    if (id.length === 0) {
      throw new Error('the new note has no id');
    }
    this.stuck = false;
    this.made = '';
    this.path = path;
    this.id = id;
    this.written = file.text();
    // Nothing of the person's text is in it yet.
    this.saved = '';
    this.left = false;
  }

  /**
   * The note made on an earlier try, when it can be used now and still has only what a new note has: nothing in it can
   * be lost or shown. False when it has more by now, or is gone: then it's left as it is. When it can't be used yet,
   * this throws, so no other note is made, and the text stays here.
   */
  private adopt(path: string): boolean {
    let file: QuickNoteFile;
    try {
      file = this.store.open(path);
    } catch (e) {
      // Gone: a new one may be made.
      this.made = '';
      return false;
    }
    const id = file.id();
    const text = file.text();
    if (!isNewNoteText(text)) {
      // Something else wrote to it, or another note is there now.
      this.made = '';
      return false;
    }
    if (id.length === 0) {
      throw new Error('the new note has no id yet');
    }
    this.made = '';
    this.path = path;
    this.id = id;
    this.written = text;
    this.saved = '';
    this.left = false;
    return true;
  }

  private write(file: QuickNoteFile): void {
    const text = this.text;
    const was = this.written;
    let start = 0;
    while (start < was.length && start < text.length && was.charCodeAt(start) === text.charCodeAt(start)) {
      start++;
    }
    let end = 0;
    while (end < was.length - start && end < text.length - start &&
      was.charCodeAt(was.length - 1 - end) === text.charCodeAt(text.length - 1 - end)) {
      end++;
    }
    // Never half of a character that takes two units.
    if (start > 0 && QuickNote.isHigh(was, start - 1)) {
      start--;
    }
    if (end > 0 && QuickNote.isHigh(was, was.length - end - 1)) {
      end--;
    }
    if (was.length - end > start || text.length - end > start) {
      file.replace(start, was.length - end - start, text.substring(start, text.length - end));
    }
    this.written = text;
    if (file.id() !== this.id || file.text() !== text) {
      // Something else came in between. It stays, and this text goes to a new note.
      this.left = true;
      throw new Error('the note changed while it was written');
    }
    file.save();
    this.saved = text;
  }

  private static isHigh(text: string, at: number): boolean {
    const unit = text.charCodeAt(at);
    return unit >= 0xD800 && unit <= 0xDBFF;
  }
}

/**
 * After the unlock: whether a capture's note that couldn't be checked when it was made may open (HC-14). Only while
 * the note at its path still has an id and only what a new note has: by then another note can be at that path, and
 * its text may not show. Plain logic.
 */
export function captureMayOpen(store: QuickNoteStore, path: string): boolean {
  try {
    const file = store.open(path);
    return file.id().length > 0 && isNewNoteText(file.text());
  } catch (e) {
    return false;
  }
}

/** What a new typed note has: nothing, or only its title line, as the core makes it. */
export function isNewNoteText(text: string): boolean {
  if (text.length === 0) {
    return true;
  }
  const end = text.indexOf('\n');
  return text.startsWith('# ') && (end < 0 || end === text.length - 1);
}

/** The action of a waiting 'open' that a capture left: it only opens after captureMayOpen. */
export const CAPTURE_TO_CHECK: string = 'capture';

/**
 * Done and Back on the quick note. The first time that its text can't be saved, it stays open and says so. When nothing
 * was typed or saved since, the next time closes it all the same, so the person can always get to Unlock. Its text is
 * kept (UnsavedQuickNotes) and never shows over the lock again. Plain logic.
 */
export class QuickNoteDone {
  private warned: boolean = false;

  /** Something was typed, or saved. */
  changed(): void {
    this.warned = false;
  }

  /** True when the note closes. */
  done(note: QuickNote): boolean {
    if (note.save() || this.warned) {
      this.warned = false;
      return true;
    }
    this.warned = true;
    return false;
  }
}

/**
 * Whether the sheet with the notes that aren't saved is open, after their number went from `before` to `now`: it opens
 * for a new one, and closes when none is left. Otherwise it stays as the person left it.
 */
export function unsavedSheetShows(open: boolean, before: number, now: number): boolean {
  return now > before || (open && now > 0);
}

/**
 * Quick notes that could not be saved when they closed: their text stays in memory and is saved again every `retryMs`,
 * under the same checks. After the unlock the person can read, save and copy it. Plain logic.
 */
export class UnsavedQuickNotes {
  private notes: QuickNote[] = [];
  private retryMs: number;
  private waiting: boolean = false;
  /** One was added, or one was saved. A try that fails changes nothing. */
  onChange: () => void = () => {
  };

  constructor(retryMs: number) {
    this.retryMs = retryMs;
  }

  keep(note: QuickNote): void {
    if (!note.isSaved() && this.notes.indexOf(note) < 0) {
      this.notes.push(note);
      this.onChange();
      this.retry();
    }
  }

  /** The texts that aren't saved, the oldest first. Only for after the unlock. */
  texts(): string[] {
    return this.notes.map((note: QuickNote) => note.text);
  }

  count(): number {
    return this.notes.length;
  }

  /** Tries to save each again. `asked`: the person asked for it. True when none is left. */
  save(asked: boolean): boolean {
    const before = this.notes.length;
    this.notes = this.notes.filter((note: QuickNote) => !note.save(asked));
    if (this.notes.length !== before) {
      this.onChange();
    }
    return this.notes.length === 0;
  }

  private retry(): void {
    if (this.waiting || this.notes.length === 0) {
      return;
    }
    this.waiting = true;
    setTimeout(() => {
      this.waiting = false;
      this.save(false);
      this.retry();
    }, this.retryMs);
  }
}
