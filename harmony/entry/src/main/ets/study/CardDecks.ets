// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { LibraryItem } from 'libinkstead_ohos.so';
import { LibraryApi } from '../core/LibraryApi';
import { shelfOf, Study } from './StudyCore';
import { DECK_FOLDER } from './StudyFormat';
import { deckFileName } from './NewCardModel';

/**
 * The deck files cards can go into, with the shelf decks' names by file in `names`: the shelf decks
 * first, each by the note that holds its cards (F8, Ali 2026-11-26), then Flashcards/. Used by Study's
 * New flashcard and Make cards from a note, and by Make cards from this note in a notebook.
 */
export function deckFilesOf(ctx: common.Context, names: Map<string, string>): string[] {
  let files: string[] = [];
  try {
    files = LibraryApi.of(ctx).list(DECK_FOLDER, { field: 'name', ascending: true, foldersFirst: true })
      .map((i: LibraryItem) => i.path)
      .filter((p: string) => p.endsWith('.md'));
  } catch (e) {
    files = [];
  }
  const shelf: string[] = [];
  try {
    const study = Study.of(ctx);
    const now = Date.now();
    for (const d of shelfOf(study.overview(now))) {
      const cards = study.practice(d.deck, 1, now);
      if (cards.length > 0 && shelf.indexOf(cards[0].path) < 0) {
        shelf.push(cards[0].path);
        names.set(cards[0].path, d.name);
      }
    }
  } catch (e) {
    // Flashcards/ only.
  }
  return shelf.concat(files.filter((f: string) => shelf.indexOf(f) < 0));
}

/**
 * Make cards from this note (Apple #873, f6-m12): the deck named like the note's folder ("Physics" for
 * Courses/Physics/Pendulum.ink), else the first deck; '' when there is no deck. Case and spaces at the
 * ends don't count. Pure.
 */
export function deckForFolder(folder: string, decks: string[], names: Map<string, string>): string {
  if (decks.length === 0) {
    return '';
  }
  const want = folder.trim().toLocaleLowerCase();
  if (want.length > 0) {
    for (const file of decks) {
      const name = names.get(file) ?? deckFileName(file);
      if (name.trim().toLocaleLowerCase() === want) {
        return file;
      }
    }
  }
  return decks[0];
}

/** The last folder name of a library path's parent ('' at the top): "Physics" for "Courses/Physics/Lab.ink". Pure. */
export function folderOfPath(path: string): string {
  const parts = path.split('/').filter((p: string) => p.length > 0);
  return parts.length >= 2 ? parts[parts.length - 2] : '';
}
