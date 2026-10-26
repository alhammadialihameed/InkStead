// SPDX-License-Identifier: GPL-3.0-or-later

import { hilog } from '@kit.PerformanceAnalysisKit';
import { InkLibrary, InkNote } from 'libinkstead_ohos.so';
import { bumpLibrary } from '../common/Breakpoints';
import { errorText } from '../core/CoreBridge';

const SAVE_DELAY_MS = 800;

/**
 * One open Markdown note: edits go to the core's note (one undo step each), and the file is
 * saved 800 ms after the last edit, on close and when the app goes to the background.
 */
export class NoteSession {
  private note: InkNote | undefined = undefined;
  private dirty: boolean = false;
  private saveTimer: number = -1;
  /** Mirror of the note's text, so the editor never has to ask the core for it. */
  text: string = '';
  path: string = '';
  title: string = '';

  open(lib: InkLibrary, path: string): boolean {
    this.close();
    try {
      const note = lib.openNote(path);
      this.note = note;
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

  /** The path changed (rename or move); the note object stays valid in the core. */
  movedTo(path: string, title: string): void {
    this.path = path;
    this.title = title;
  }

  saveNow(): void {
    clearTimeout(this.saveTimer);
    const note = this.note;
    if (note === undefined || !this.dirty) {
      return;
    }
    try {
      note.save();
      this.dirty = false;
      bumpLibrary();
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'note save failed: %{public}s', errorText(e));
    }
  }

  close(): void {
    this.saveNow();
    this.note = undefined;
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
  }
}
