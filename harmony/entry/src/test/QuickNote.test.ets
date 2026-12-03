// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import {
  captureMayOpen,
  isNewNoteText,
  QuickNote,
  QuickNoteDone,
  QuickNoteFile,
  QuickNoteStore,
  unsavedSheetShows,
  UnsavedQuickNotes
} from '../main/ets/encryption/QuickNote';

const CANARY: string = 'CANARY-TEXT';
const PATH: string = 'Inbox/Now.md';

/** A note in the library. Two handles for it are the same object, as in the core. */
class FakeNote implements QuickNoteFile {
  noteId: string;
  body: string;
  /** What is in the file. */
  file: string;
  saves: number = 0;
  failSaves: number = 0;
  /** Another device's change, merged right before the next write. */
  onWrite: () => void = () => {
  };

  constructor(id: string, text: string) {
    this.noteId = id;
    this.body = text;
    this.file = text;
  }

  id(): string {
    return this.noteId;
  }

  text(): string {
    return this.body;
  }

  replace(start: number, len: number, text: string): void {
    this.onWrite();
    this.onWrite = () => {
    };
    this.body = this.body.substring(0, start) + text + this.body.substring(start + len);
  }

  save(): void {
    if (this.failSaves > 0) {
      this.failSaves--;
      throw new Error('full');
    }
    this.file = this.body;
    this.saves++;
  }
}

class FakeLibrary implements QuickNoteStore {
  notes: Map<string, FakeNote> = new Map();
  openNow: boolean = true;
  failCreate: boolean = false;
  made: number = 0;
  /** A new note is made, but it can't be read; or it isn't one that can be used here. */
  badNotes: string = '';

  isOpen(): boolean {
    return this.openNow;
  }

  open(path: string): QuickNoteFile {
    const note = this.notes.get(path);
    if (note === undefined) {
      throw new Error('no such note');
    }
    return note;
  }

  create(): string {
    if (this.failCreate) {
      throw new Error('full');
    }
    this.made++;
    const path = this.made === 1 ? PATH : `Inbox/Now ${this.made}.md`;
    this.notes.set(path, new FakeNote(this.badNotes === 'no id' ? '' : `id${this.made}`, '# Now\n'));
    return this.badNotes === 'not usable' ? '' : path;
  }

  note(path: string): FakeNote {
    return this.notes.get(path) as FakeNote;
  }

  /** How many files have `text` in them. */
  filesWith(text: string): number {
    let n = 0;
    this.notes.forEach((note: FakeNote) => {
      n += note.file.indexOf(text) >= 0 ? 1 : 0;
    });
    return n;
  }
}

async function wait(ms: number): Promise<void> {
  await new Promise<void>((resolve: () => void) => {
    setTimeout(() => resolve(), ms);
  });
}

/** A capture's new note. */
function capture(lib: FakeLibrary): QuickNote {
  return QuickNote.of(lib, lib.create()) as QuickNote;
}

/** The quick note only touches and shows its own note, and loses no text (UI-26). */
export default function quickNoteTest() {
  describe('QuickNote', () => {
    it('itSavesWhatIsTypedInItsOwnNote', 0, () => {
      const lib = new FakeLibrary();
      const quick = capture(lib);
      expect(quick.mayShow()).assertTrue();
      for (const text of ['# Now\nH', '# Now\nHello', '# Now\nHelp 😀', '# Now\nHelp 😁', '']) {
        quick.text = text;
        expect(quick.isSaved()).assertFalse();
        expect(quick.save()).assertTrue();
        expect(lib.note(PATH).file).assertEqual(text);
      }
      const saves = lib.note(PATH).saves;
      expect(quick.save()).assertTrue();
      expect(lib.note(PATH).saves).assertEqual(saves);
      expect(lib.made).assertEqual(1);
    });

    it('anotherDevicesTextStaysAndIsNotShown', 0, () => {
      const lib = new FakeLibrary();
      const quick = capture(lib);
      quick.text = '# Now\nMine';
      expect(quick.save()).assertTrue();
      lib.note(PATH).body += `\n${CANARY}`;
      lib.note(PATH).file = lib.note(PATH).body;
      quick.text = '# Now\nMine, more';
      expect(quick.save()).assertTrue();
      // Both texts are in a file, and the other one is untouched and never in the quick note.
      expect(lib.note(PATH).file).assertEqual(`# Now\nMine\n${CANARY}`);
      expect(lib.filesWith('Mine, more')).assertEqual(1);
      expect(lib.filesWith(CANARY)).assertEqual(1);
      expect(quick.text.indexOf(CANARY)).assertEqual(-1);
      // From here on, it saves in the new note.
      quick.text = '# Now\nMine, more and more';
      expect(quick.save()).assertTrue();
      expect(lib.made).assertEqual(2);
      expect(lib.note(PATH).file).assertEqual(`# Now\nMine\n${CANARY}`);
    });

    it('aChangeRightBeforeTheWriteIsNotLost', 0, () => {
      const lib = new FakeLibrary();
      const quick = capture(lib);
      quick.text = '# Now\nMine';
      expect(quick.save()).assertTrue();
      const note = lib.note(PATH);
      // After the check, so only an edit of what was typed leaves it there.
      note.onWrite = () => {
        note.body = `${note.body}\n${CANARY}`;
      };
      quick.text = '# Now\nMine, more';
      expect(quick.save()).assertFalse();
      expect(quick.isSaved()).assertFalse();
      expect(note.body.indexOf(CANARY) >= 0).assertTrue();
      // The whole text goes to a new note, and nothing more to the old one.
      const body = note.body;
      expect(quick.save()).assertTrue();
      expect(lib.filesWith('# Now\nMine, more')).assertEqual(1);
      expect(note.body).assertEqual(body);
      expect(quick.text.indexOf(CANARY)).assertEqual(-1);
    });

    it('anotherNoteAtItsPathIsNeverWrittenOrShown', 0, () => {
      const lib = new FakeLibrary();
      const quick = capture(lib);
      // Deleted, and another note has its name, even with the same text.
      for (const text of [CANARY, '# Now\n']) {
        const other = new FakeNote('other', text);
        lib.notes.set(PATH, other);
        expect(quick.mayShow()).assertFalse();
        expect(other.body).assertEqual(text);
      }
      const other = lib.note(PATH);
      quick.text = '# Now\nMine';
      expect(quick.save()).assertTrue();
      expect(other.body).assertEqual('# Now\n');
      expect(other.saves).assertEqual(0);
      expect(lib.filesWith('Mine')).assertEqual(1);
    });

    it('aNoteThatChangedBeforeItShowsIsNotShown', 0, () => {
      const lib = new FakeLibrary();
      const quick = capture(lib);
      lib.note(PATH).body = CANARY;
      expect(quick.mayShow()).assertFalse();
      // Nor one that is gone, or whose id isn't known.
      lib.notes.delete(PATH);
      expect(quick.mayShow()).assertFalse();
      lib.notes.set(PATH, new FakeNote('', '# Now\n'));
      expect(QuickNote.of(lib, PATH) === undefined).assertTrue();
      expect(QuickNote.of(lib, 'nowhere.md') === undefined).assertTrue();
    });

    it('itIsNeverSavedInAnotherLibrary', 0, () => {
      const lib = new FakeLibrary();
      const quick = capture(lib);
      quick.text = '# Now\nMine';
      lib.openNow = false;
      expect(quick.save()).assertFalse();
      expect(quick.mayShow()).assertFalse();
      expect(quick.text).assertEqual('# Now\nMine');
      expect(lib.note(PATH).file).assertEqual('# Now\n');
      expect(lib.made).assertEqual(1);
      lib.openNow = true;
      expect(quick.save()).assertTrue();
    });

    it('anOldDraftDoesNotOverwriteWhatWasTypedLater', 0, () => {
      const lib = new FakeLibrary();
      const quick = capture(lib);
      const unsaved = new UnsavedQuickNotes(100000);
      lib.note(PATH).failSaves = 1;
      quick.text = '# Now\nOld draft';
      expect(quick.save()).assertFalse();
      unsaved.keep(quick);
      // After the unlock, the person goes on in the same note in the editor, through another handle.
      const note = lib.note(PATH);
      note.body = `${note.body} and ${CANARY}`;
      note.save();
      expect(unsaved.save(false)).assertTrue();
      expect(note.file).assertEqual(`# Now\nOld draft and ${CANARY}`);
      expect(lib.filesWith('Old draft')).assertEqual(2);
    });

    it('aNoteThatIsOpenedAgainWithoutTheUnsavedTextGetsIt', 0, () => {
      const lib = new FakeLibrary();
      const quick = capture(lib);
      quick.text = '# Now\nSaved';
      expect(quick.save()).assertTrue();
      lib.note(PATH).failSaves = 1;
      quick.text = '# Now\nSaved, and not saved';
      expect(quick.save()).assertFalse();
      // Nothing kept that handle, so it reads the file again.
      lib.notes.set(PATH, new FakeNote('id1', lib.note(PATH).file));
      expect(quick.save()).assertTrue();
      expect(lib.note(PATH).file).assertEqual('# Now\nSaved, and not saved');
      expect(lib.made).assertEqual(1);
    });

    it('textThatCannotBeSavedStaysUntilItIs', 0, () => {
      const lib = new FakeLibrary();
      const unsaved = new UnsavedQuickNotes(100000);
      let changes = 0;
      unsaved.onChange = () => {
        changes++;
      };
      const first = capture(lib);
      unsaved.keep(first);
      expect(unsaved.count()).assertEqual(0);
      first.text = '# Now\nFirst';
      // Its note is gone, and no new one can be made.
      lib.notes.delete(PATH);
      lib.failCreate = true;
      expect(first.save()).assertFalse();
      unsaved.keep(first);
      unsaved.keep(first);
      expect(unsaved.texts().join()).assertEqual('# Now\nFirst');
      expect(changes).assertEqual(1);
      expect(unsaved.save(false)).assertFalse();
      expect(unsaved.texts().join()).assertEqual('# Now\nFirst');
      lib.failCreate = false;
      expect(unsaved.save(false)).assertTrue();
      expect(unsaved.count()).assertEqual(0);
      expect(changes).assertEqual(2);
      expect(lib.filesWith('First')).assertEqual(1);
    });

    it('aNewNoteThatCannotBeUsedIsNotMadeAgainAndAgain', 0, () => {
      // One that isn't usable here, as in an encrypted folder, has no path to come back to.
      const lib = new FakeLibrary();
      const quick = capture(lib);
      lib.note(PATH).body = CANARY;
      quick.text = '# Now\nMine';
      lib.badNotes = 'not usable';
      for (let i = 0; i < 5; i++) {
        expect(quick.save()).assertFalse();
      }
      expect(lib.made).assertEqual(2);
      expect(lib.note(PATH).body).assertEqual(CANARY);
      // Only when the person asks, once each time.
      expect(quick.save(true)).assertFalse();
      expect(quick.save()).assertFalse();
      expect(lib.made).assertEqual(3);
      lib.badNotes = '';
      expect(quick.save(true)).assertTrue();
      expect(lib.made).assertEqual(4);
      expect(lib.filesWith('Mine')).assertEqual(1);
    });

    it('theNewNoteOfAnEarlierTryIsUsedInsteadOfAnother', 0, () => {
      const lib = new FakeLibrary();
      const quick = capture(lib);
      lib.note(PATH).body = CANARY;
      quick.text = '# Now\nMine';
      // It's made, but it has no id yet.
      lib.badNotes = 'no id';
      expect(quick.save()).assertFalse();
      expect(lib.made).assertEqual(2);
      lib.badNotes = '';
      // Each try, also when the person asks, comes back to that one.
      for (let i = 0; i < 5; i++) {
        expect(quick.save(true)).assertFalse();
        expect(quick.save()).assertFalse();
      }
      expect(lib.made).assertEqual(2);
      lib.note('Inbox/Now 2.md').noteId = 'id2';
      expect(quick.save(true)).assertTrue();
      expect(lib.made).assertEqual(2);
      expect(lib.note('Inbox/Now 2.md').file).assertEqual('# Now\nMine');
      expect(lib.note(PATH).body).assertEqual(CANARY);
    });

    it('theNewNoteOfAnEarlierTryIsLeftWhenItHasMoreByNow', 0, () => {
      const lib = new FakeLibrary();
      const quick = capture(lib);
      lib.note(PATH).body = CANARY;
      quick.text = '# Now\nMine';
      lib.badNotes = 'no id';
      expect(quick.save()).assertFalse();
      lib.badNotes = '';
      // Something else wrote to it meanwhile: it stays as it is, and the text goes to another new note.
      const earlier = lib.note('Inbox/Now 2.md');
      earlier.noteId = 'id2';
      earlier.body = `# Now\n${CANARY}`;
      expect(quick.save(true)).assertTrue();
      expect(lib.made).assertEqual(3);
      expect(earlier.body).assertEqual(`# Now\n${CANARY}`);
      expect(lib.note('Inbox/Now 3.md').file).assertEqual('# Now\nMine');
    });

    it('aCaptureThatCouldNotBeCheckedOpensOnlyWhileItIsStillNew', 0, () => {
      const lib = new FakeLibrary();
      lib.create();
      expect(captureMayOpen(lib, PATH)).assertTrue();
      // Another note is at that path by now, or something was written to it.
      lib.note(PATH).body = `# Now\n${CANARY}`;
      expect(captureMayOpen(lib, PATH)).assertFalse();
      lib.note(PATH).body = '# Now\n';
      lib.note(PATH).noteId = '';
      expect(captureMayOpen(lib, PATH)).assertFalse();
      expect(captureMayOpen(lib, 'Inbox/Gone.md')).assertFalse();
      expect(isNewNoteText('')).assertTrue();
      expect(isNewNoteText('# Now')).assertTrue();
      expect(isNewNoteText('# Now\n')).assertTrue();
      expect(isNewNoteText('# Now\n\n')).assertFalse();
      expect(isNewNoteText('Now\n')).assertFalse();
      expect(isNewNoteText(`# Now\n${CANARY}`)).assertFalse();
    });

    it('doneAndBackAlwaysReachTheLockScreen', 0, () => {
      const lib = new FakeLibrary();
      const quick = capture(lib);
      const closing = new QuickNoteDone();
      // Nothing to save.
      expect(closing.done(quick)).assertTrue();
      quick.text = '# Now\nMine';
      lib.openNow = false;
      // The first failed Done stays, and says so; the next one closes it.
      expect(closing.done(quick)).assertFalse();
      expect(closing.done(quick)).assertTrue();
      expect(quick.text).assertEqual('# Now\nMine');
      // Typed in between, also when that was undone, or saved in between: it warns again.
      expect(closing.done(quick)).assertFalse();
      closing.changed();
      expect(closing.done(quick)).assertFalse();
      expect(closing.done(quick)).assertTrue();
      expect(closing.done(quick)).assertFalse();
      lib.openNow = true;
      expect(closing.done(quick)).assertTrue();
      quick.text = '# Now\nMore';
      lib.openNow = false;
      expect(closing.done(quick)).assertFalse();
    });

    it('aRetryThatFailsIsNotToldAndDoesNotOpenTheSheetAgain', 0, async () => {
      const lib = new FakeLibrary();
      const unsaved = new UnsavedQuickNotes(5);
      let told = 0;
      let open = false;
      let count = 0;
      // As Index does.
      unsaved.onChange = () => {
        told++;
        open = unsavedSheetShows(open, count, unsaved.count());
        count = unsaved.count();
      };
      const first = capture(lib);
      const second = capture(lib);
      first.text = '# Now\nFirst';
      second.text = '# Now\nSecond';
      lib.openNow = false;
      unsaved.keep(first);
      expect(open).assertTrue();
      // The person closes it. Retries fail for a while.
      open = false;
      await wait(60);
      expect(told).assertEqual(1);
      expect(open).assertFalse();
      expect(unsaved.texts().length).assertEqual(1);
      // A new one opens it. When one of them is saved, it stays as it is.
      unsaved.keep(second);
      expect(told).assertEqual(2);
      expect(open).assertTrue();
      open = false;
      lib.note('Inbox/Now 2.md').failSaves = 1000;
      lib.openNow = true;
      await wait(60);
      expect(told).assertEqual(3);
      expect(open).assertFalse();
      expect(unsaved.texts().join()).assertEqual('# Now\nSecond');
      // Opened again after the next unlock; it closes once everything is saved.
      open = unsavedSheetShows(open, 0, unsaved.count());
      expect(open).assertTrue();
      lib.note('Inbox/Now 2.md').failSaves = 0;
      await wait(60);
      expect(told).assertEqual(4);
      expect(open).assertFalse();
      expect(unsaved.count()).assertEqual(0);
    });

    it('moreThanTwoChangesFromOutsideDoNotStopIt', 0, () => {
      const lib = new FakeLibrary();
      const quick = capture(lib);
      for (let i = 1; i <= 5; i++) {
        lib.notes.forEach((note: FakeNote) => {
          note.body += CANARY;
        });
        quick.text = `# Now\nText ${i}`;
        expect(quick.save()).assertTrue();
        expect(lib.filesWith(`Text ${i}`)).assertEqual(1);
        expect(quick.text.indexOf(CANARY)).assertEqual(-1);
      }
      expect(lib.made).assertEqual(6);
    });
  });
}
