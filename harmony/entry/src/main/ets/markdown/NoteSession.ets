// SPDX-License-Identifier: GPL-3.0-or-later

import { hilog } from '@kit.PerformanceAnalysisKit';
import { InkLibrary, InkNote, TextEdit } from 'libinkstead_ohos.so';
import { bumpLibrary } from '../common/Breakpoints';
import { errorText } from '../core/CoreBridge';
import { applyEdits } from '../core/SyncModel';
import { WindowEdit, WindowSync } from '../common/WindowSync';

const SAVE_DELAY_MS = 800;

/**
 * One open Markdown note: edits go to the core's note (one undo step each), and the file is
 * saved 800 ms after the last edit, on close and when the app goes to the background.
 */
export class NoteSession {
  private note: InkNote | undefined = undefined;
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
      this.onSaved();
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'note save failed: %{public}s', errorText(e));
    }
  }

  /** Saves what isn't saved yet; false when that failed, and it stays here. */
  trySave(): boolean {
    this.saveNow();
    return !this.dirty;
  }

  close(): void {
    this.saveNow();
    this.note = undefined;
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
