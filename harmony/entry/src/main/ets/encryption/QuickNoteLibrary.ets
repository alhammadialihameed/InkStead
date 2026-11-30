// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { InkLibrary, InkNote, LibraryItem } from 'libinkstead_ohos.so';
import { bumpLibrary } from '../common/Breakpoints';
import { WindowSync } from '../common/WindowSync';
import { appLibrary, isLibraryOpen } from '../core/CoreBridge';
import { Knowledge } from '../knowledge/KnowledgeCore';
import { isLockedNoteItem } from './AppLockModel';
import { QuickNoteFile, QuickNoteStore } from './QuickNote';

/** One of the core's notes. */
class CoreNote implements QuickNoteFile {
  private note: InkNote;
  private token: number;

  constructor(note: InkNote, token: number) {
    this.note = note;
    this.token = token;
  }

  id(): string {
    return this.note.docId?.() ?? '';
  }

  text(): string {
    return this.note.text();
  }

  replace(start: number, len: number, text: string): void {
    this.note.replace(start, len, text);
    // Windows that have this note open take the change in, as from any other window.
    WindowSync.post(this.note.path(), this.token);
  }

  save(): void {
    this.note.save();
    bumpLibrary();
  }
}

/** The library that a quick note was captured in. */
export class QuickNoteLibrary implements QuickNoteStore {
  private context: common.Context;
  private lib: InkLibrary;
  private token: number = WindowSync.token();

  constructor(context: common.Context) {
    this.context = context;
    this.lib = appLibrary(context);
  }

  isOpen(): boolean {
    return isLibraryOpen() && appLibrary(this.context) === this.lib;
  }

  open(path: string): QuickNoteFile {
    return new CoreNote(this.lib.openNote(path), this.token);
  }

  create(): string {
    const item: LibraryItem = Knowledge.of(this.context).quickCapture('note', 'shortcut');
    bumpLibrary();
    if (!isLockedNoteItem(item)) {
      throw new Error('the new note is not one that anyone can read');
    }
    return item.path;
  }
}
