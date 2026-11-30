// SPDX-License-Identifier: GPL-3.0-or-later

import { hilog } from '@kit.PerformanceAnalysisKit';
import { InkLibrary, InkNote, TextEdit } from 'libinkstead_ohos.so';
import { bumpLibrary } from '../common/Breakpoints';
import { errorText } from '../core/CoreBridge';
import { applyEdits } from '../core/SyncModel';
import { WindowEdit, WindowSync } from '../common/WindowSync';
import { trashedNote } from './FileGone';

const SAVE_DELAY_MS = 800;

/**
 * One open Markdown note: edits go to the core's note (one undo step each), and the file is
 * saved 800 ms after the last edit, on close and when the app goes to the background.
 */
export class NoteSession {
  private note: InkNote | undefined = undefined;
  private lib: InkLibrary | undefined = undefined;
  /** When the note was opened: what went to the Trash before is not this note (saveAgain). */
  private openedAt: number = 0;
  private dirty: boolean = false;
  private saveTimer: number = -1;
  /** M9: tells this session's edits from those of the same note in another window. */
  readonly token: number = WindowSync.token();
  /** Mirror of the note's text, so the editor never has to ask the core for it. */
  text: string = '';
  path: string = '';
  title: string = '';

  open(lib: InkLibrary, path: string): boolean {
    this.close();
    try {
      const note = lib.openNote(path);
      this.note = note;
      this.lib = lib;
      this.openedAt = Date.now();
      this.path = note.path();
      this.title = note.title();
      this.text = note.text();
      return true;
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'openNote failed: %{public}s', errorText(e));
      this.note = undefined;
      this.path = path;
      this.text = '';
      return false;
    }
  }

  isOpen(): boolean {
    return this.note !== undefined;
  }

  /** Replaces `len` UTF-16 units at `start`. */
  replace(start: number, len: number, insert: string): void {
    const note = this.note;
    if (note === undefined) {
      return;
    }
    const s = Math.max(0, Math.min(this.text.length, start));
    const n = Math.max(0, Math.min(this.text.length - s, len));
    if (n === 0 && insert.length === 0) {
      return;
    }
    try {
      note.replace(s, n, insert);
      this.text = this.text.substring(0, s) + insert + this.text.substring(s + n);
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'note replace failed: %{public}s', errorText(e));
      this.text = note.text();
    }
    this.scheduleSave();
  }

  /** Makes the note's text equal to `text` (used when the editor and the note drift apart). */
  setText(text: string): void {
    const note = this.note;
    if (note === undefined || text === this.text) {
      return;
    }
    try {
      note.setText(text);
      this.text = text;
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'note setText failed: %{public}s', errorText(e));
      this.text = note.text();
    }
    this.scheduleSave();
  }

  /**
   * Replaces the text with `text`, each changed part its own edit but one undo step (DOC-16 "Update the note"), so
   * marks in unchanged paragraphs stay put. A core without it replaces the whole text.
   */
  setTextInParts(text: string): void {
    const note = this.note;
    if (note === undefined || text === this.text) {
      return;
    }
    try {
      if (typeof note.setTextInParts === 'function') {
        note.setTextInParts(text);
      } else {
        note.setText(text);
      }
      this.text = note.text();
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'note setTextInParts failed: %{public}s', errorText(e));
      this.text = note.text();
    }
    this.scheduleSave();
  }

  undo(): boolean {
    return this.step(true);
  }

  redo(): boolean {
    return this.step(false);
  }

  canUndo(): boolean {
    return this.note?.canUndo() ?? false;
  }

  canRedo(): boolean {
    return this.note?.canRedo() ?? false;
  }

  /**
   * Edits from other devices since the last call, already applied to `text`. The core merged
   * them into the note, so they are not unsaved local edits. Empty when there are none.
   */
  takeRemoteEdits(): TextEdit[] {
    const note = this.note;
    if (note === undefined || typeof note.takeRemoteEdits !== 'function') {
      return [];
    }
    const before = this.text;
    let edits: TextEdit[] = [];
    try {
      edits = note.takeRemoteEdits().map((e: TextEdit): TextEdit => {
        return { start: Number(e.start), len: Number(e.len), text: e.text };
      });
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'note remote edits failed: %{public}s', errorText(e));
    }
    if (edits.length > 0) {
      this.text = applyEdits(before, edits);
    }
    // The core gave the edits to this window only; the others follow (M9).
    if (edits.length > 0) {
      WindowSync.post(this.path, this.token);
    }
    // If the mirror and the note ever disagree (another window typed into the same note), the
    // note wins as the one edit between the two texts, so the caret keeps its place.
    try {
      const actual = note.text();
      const change: WindowEdit | undefined = WindowSync.edit(this.text, actual);
      if (change !== undefined) {
        edits = edits.length > 0 ? [{ start: 0, len: before.length, text: actual }] :
          [{ start: change.start, len: change.len, text: change.text }];
        this.text = actual;
      }
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'note text failed: %{public}s', errorText(e));
    }
    return edits;
  }

  /** The path changed (rename or move); the note object stays valid in the core. */
  movedTo(path: string, title: string): void {
    this.path = path;
    this.title = title;
  }

  /** After each save, for the screen reader's "Saved" (UI-20). */
  onSaved: () => void = () => {
  };

  /** A save was held back because the note's file is gone (fileGone). */
  onFileGone: () => void = () => {
  };

  /**
   * The note's file is no longer in the library (flow 3 `3:md-file-gone`). Asked with the core's path, which follows
   * a rename or a move made anywhere in the app.
   */
  fileGone(): boolean {
    const note = this.note;
    const lib = this.lib;
    if (note === undefined || lib === undefined) {
      return false;
    }
    const path = note.path();
    try {
      lib.item(path);
      return false;
    } catch (e) {
      return true;
    }
  }

  /**
   * File gone › Save again: the note on screen, back in the library. Once the core has seen that the file is gone, the
   * note is in the Trash: it comes back from there, with its history. Until then saving writes its file again. A new
   * note is never made at the same path: the core would take this open note for it and put the new note's text in it.
   * Throws when it can't be written.
   */
  saveAgain(): void {
    const lib = this.lib;
    let note = this.note;
    if (lib === undefined || note === undefined) {
      return;
    }
    clearTimeout(this.saveTimer);
    const text = this.text;
    const trashed = this.fileGone() ? trashedNote(lib.listTrash(), note.path(), this.openedAt) : undefined;
    if (trashed !== undefined) {
      note = lib.openNote(lib.restoreTrash(trashed.id).path);
      this.note = note;
      this.path = note.path();
      this.title = note.title();
    }
    // What is on screen wins, with the edits made while the file was gone.
    if (note.text() !== text) {
      note.setText(text);
    }
    this.text = text;
    note.save();
    this.dirty = false;
    this.onSaved();
  }

  saveNow(): void {
    clearTimeout(this.saveTimer);
    const note = this.note;
    if (note === undefined || !this.dirty) {
      return;
    }
    // Writing would bring a deleted file back before anyone chose to (Save again or Close).
    if (this.fileGone()) {
      this.onFileGone();
      return;
    }
    try {
      note.save();
      this.dirty = false;
      bumpLibrary();
      this.onSaved();
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'note save failed: %{public}s', errorText(e));
    }
  }

  close(): void {
    this.saveNow();
    this.note = undefined;
    this.dirty = false;
  }

  /** Takes the note's text again after the core changed it (a restored version, ORG-12). */
  reload(): void {
    const note = this.note;
    if (note === undefined) {
      return;
    }
    try {
      this.text = note.text();
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'note text failed: %{public}s', errorText(e));
    }
  }

  private step(back: boolean): boolean {
    const note = this.note;
    if (note === undefined) {
      return false;
    }
    try {
      const changed = back ? note.undo() : note.redo();
      if (changed) {
        this.text = note.text();
        this.scheduleSave();
      }
      return changed;
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'note undo failed: %{public}s', errorText(e));
      return false;
    }
  }

  private scheduleSave(): void {
    this.dirty = true;
    clearTimeout(this.saveTimer);
    this.saveTimer = setTimeout(() => this.saveNow(), SAVE_DELAY_MS);
    WindowSync.post(this.path, this.token);
  }
}
