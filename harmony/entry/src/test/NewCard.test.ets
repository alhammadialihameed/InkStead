// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { MadeCard, NewInkCard } from 'libinkstead_ohos.so';
import { StubLibrary } from '../main/ets/core/StubCore';
import {
  FACE_INK, FACE_TEXT, FIELD_BACK, FIELD_FRONT, FIRST_DECK, MODE_ADVANCED, MODE_SIMPLE, NewCardMaker, NewCardModel,
  NewCardPrefs, StudyCardMaker, TYPE_BOTH, TYPE_QA, TYPE_TYPED, typeIsBuilt
} from '../main/ets/study/NewCardModel';
import { Study } from '../main/ets/study/StudyCore';

class MemoryPrefs implements NewCardPrefs {
  savedMode: string = '';
  savedDeck: string = '';

  mode(): string {
    return this.savedMode;
  }

  setMode(mode: string): void {
    this.savedMode = mode;
  }

  deck(): string {
    return this.savedDeck;
  }

  setDeck(file: string): void {
    this.savedDeck = file;
  }
}

/** The stub library's maker, counting what was made and taken back. */
class CountingMaker implements NewCardMaker {
  inner: StudyCardMaker = new StudyCardMaker(new Study(new StubLibrary()));
  made: NewInkCard[] = [];
  removed: string[] = [];

  make(card: NewInkCard): MadeCard {
    this.made.push(card);
    return this.inner.make(card);
  }

  remove(made: MadeCard): boolean {
    this.removed.push(made.block);
    return this.inner.remove(made);
  }

  count(deckFile: string): number {
    return this.inner.count(deckFile);
  }
}

export default function newCardTest() {
  describe('NewCard', () => {
    it('simpleIsTheDefaultAndTheModeIsRemembered', 0, () => {
      // #185: Simple is the default; the last choice comes back.
      const prefs = new MemoryPrefs();
      const m = new NewCardModel(new CountingMaker(), [], prefs);
      expect(m.mode).assertEqual(MODE_SIMPLE);
      m.selectMode(MODE_ADVANCED);
      expect(new NewCardModel(new CountingMaker(), [], prefs).mode).assertEqual(MODE_ADVANCED);
    });

    it('aNewLibraryGetsTheCardsDeckAndTheDeckIsRemembered', 0, () => {
      const prefs = new MemoryPrefs();
      const empty = new NewCardModel(new CountingMaker(), [], prefs);
      expect(empty.deckFile).assertEqual(FIRST_DECK);
      expect(empty.deckName()).assertEqual('Cards');
      const files = ['Flashcards/Cell biology.md', 'Flashcards/Genetics.md'];
      const m = new NewCardModel(new CountingMaker(), files, prefs);
      expect(m.deckFile).assertEqual('Flashcards/Cell biology.md');
      m.selectDeck('Flashcards/Genetics.md');
      expect(new NewCardModel(new CountingMaker(), files, prefs).deckFile).assertEqual('Flashcards/Genetics.md');
      // A remembered deck that is gone falls back to the first.
      expect(new NewCardModel(new CountingMaker(), ['Flashcards/Other.md'], prefs).deckFile)
        .assertEqual('Flashcards/Other.md');
    });

    it('addNeedsBothSides', 0, () => {
      const m = new NewCardModel(new CountingMaker(), [], new MemoryPrefs());
      expect(m.canAdd()).assertFalse();
      m.front = 'Mitochondria';
      expect(m.canAdd()).assertFalse();
      m.back = '   ';
      expect(m.canAdd()).assertFalse();
      expect(m.add() === undefined).assertTrue();
      m.back = 'Makes energy';
      expect(m.canAdd()).assertTrue();
      expect(m.hasDraft()).assertTrue();
    });

    it('addClearsTheSidesAndCounts', 0, () => {
      const maker = new CountingMaker();
      const m = new NewCardModel(maker, ['Flashcards/Cell biology.md'], new MemoryPrefs());
      expect(m.deckCards).assertEqual(0);
      m.front = ' Mitochondria ';
      m.back = 'Makes energy';
      m.focus = FIELD_BACK;
      const made = m.add();
      expect(made !== undefined).assertTrue();
      expect(maker.made.length).assertEqual(1);
      expect(maker.made[0].question.text).assertEqual('Mitochondria');
      expect(maker.made[0].answer.text).assertEqual('Makes energy');
      expect(maker.made[0].deckFile).assertEqual('Flashcards/Cell biology.md');
      expect(maker.made[0].bothWays).assertFalse();
      expect(maker.made[0].includeBackground).assertFalse();
      expect(m.front).assertEqual('');
      expect(m.back).assertEqual('');
      expect(m.focus).assertEqual(FIELD_FRONT);
      expect(m.added).assertEqual(1);
      expect(m.deckCards).assertEqual(1);
      expect((m.lastMade as MadeCard).block).assertEqual((made as MadeCard).block);
      // The stub counts the card in its deck file too.
      expect(maker.count('Flashcards/Cell biology.md')).assertEqual(1);
    });

    it('returnOnFrontMovesToBackAndOnBackAdds', 0, () => {
      const maker = new CountingMaker();
      const m = new NewCardModel(maker, [], new MemoryPrefs());
      m.front = 'Nucleus';
      m.submitFront();
      expect(m.focus).assertEqual(FIELD_BACK);
      expect(m.submitBack() === undefined).assertTrue();
      expect(maker.made.length).assertEqual(0);
      m.back = 'Holds the DNA';
      expect(m.submitBack() !== undefined).assertTrue();
      expect(maker.made.length).assertEqual(1);
      expect(m.focus).assertEqual(FIELD_FRONT);
    });

    it('undoRemovesTheLastCardAndLowersTheCount', 0, () => {
      const maker = new CountingMaker();
      const m = new NewCardModel(maker, [], new MemoryPrefs());
      m.front = 'A';
      m.back = '1';
      m.add();
      m.front = 'B';
      m.back = '2';
      const last = m.add() as MadeCard;
      expect(m.added).assertEqual(2);
      m.undo();
      expect(maker.removed.length).assertEqual(1);
      expect(maker.removed[0]).assertEqual(last.block);
      expect(m.added).assertEqual(1);
      expect(m.deckCards).assertEqual(1);
      expect(m.lastMade === undefined).assertTrue();
      m.undo();
      expect(maker.removed.length).assertEqual(1);
    });

    it('advancedBothWaysMakesTwoCards', 0, () => {
      const maker = new CountingMaker();
      const m = new NewCardModel(maker, [], new MemoryPrefs());
      m.selectMode(MODE_ADVANCED);
      m.selectType(TYPE_BOTH);
      m.front = 'Hund';
      m.back = 'Dog';
      m.add();
      expect(maker.made[0].bothWays).assertTrue();
      expect(m.added).assertEqual(2);
      m.undo();
      expect(m.added).assertEqual(0);
    });

    it('onlyTheTwoTextTypesCanBePicked', 0, () => {
      expect(typeIsBuilt(TYPE_QA)).assertTrue();
      expect(typeIsBuilt(TYPE_BOTH)).assertTrue();
      expect(typeIsBuilt(TYPE_TYPED)).assertFalse();
      const m = new NewCardModel(new CountingMaker(), [], new MemoryPrefs());
      m.selectMode(MODE_ADVANCED);
      m.selectType(TYPE_TYPED);
      expect(m.type).assertEqual(TYPE_QA);
    });

    // F9: each side typed or written; a written side goes to the core as strokes.
    it('addsACardWithAWrittenFrontAndATypedBack', 0, () => {
      const maker = new CountingMaker();
      const m = new NewCardModel(maker, [], new MemoryPrefs());
      m.setFace(FACE_INK, FIELD_FRONT);
      expect(m.face(FIELD_FRONT)).assertEqual(FACE_INK);
      expect(m.focus).assertEqual('');
      m.back = 'Mitochondria';
      expect(m.canAdd()).assertFalse();
      m.frontInk.strokes.push([1, 2, 30, 40, 60, 20]);
      m.wrote();
      expect(m.canAdd()).assertTrue();
      expect(m.hasDraft()).assertTrue();
      const made = m.add();
      expect(made !== undefined).assertTrue();
      const card = maker.made[0];
      expect(card.question.kind).assertEqual('written');
      expect((card.question.strokes ?? []).length).assertEqual(1);
      expect((card.question.strokes ?? [])[0].points.length).assertEqual(3);
      expect(card.answer.kind).assertEqual('text');
      expect(card.answer.text).assertEqual('Mitochondria');
      // Ready for the next card: both sides empty, the faces kept, the keyboard on nothing (front is written).
      expect(m.frontInk.isEmpty()).assertTrue();
      expect(m.back).assertEqual('');
      expect(m.face(FIELD_FRONT)).assertEqual(FACE_INK);
      expect(m.focus).assertEqual('');
      expect(m.canAdd()).assertFalse();
    });

    it('keepsTheHandwritingWhileASideIsTyped', 0, () => {
      const m = new NewCardModel(new CountingMaker(), [], new MemoryPrefs());
      m.front = 'Q';
      m.setFace(FACE_INK, FIELD_BACK);
      m.backInk.strokes.push([5, 5, 9, 9]);
      expect(m.canAdd()).assertTrue();
      // Back to Text: the typed back is empty, so nothing to add; the ink waits for Handwriting again.
      m.setFace(FACE_TEXT, FIELD_BACK);
      expect(m.focus).assertEqual(FIELD_BACK);
      expect(m.canAdd()).assertFalse();
      expect(m.backInk.isEmpty()).assertFalse();
      m.setFace(FACE_INK, FIELD_BACK);
      expect(m.canAdd()).assertTrue();
      m.clearInk(FIELD_BACK);
      expect(m.canAdd()).assertFalse();
      expect(m.hasDraft()).assertTrue();
    });

    it('returnInFrontSkipsAWrittenBack', 0, () => {
      const m = new NewCardModel(new CountingMaker(), [], new MemoryPrefs());
      m.submitFront();
      expect(m.focus).assertEqual(FIELD_BACK);
      m.setFace(FACE_INK, FIELD_BACK);
      m.focus = FIELD_FRONT;
      m.submitFront();
      expect(m.focus).assertEqual('');
    });

    it('bringsBackAWrittenCardAfterASwipeAway', 0, () => {
      const files = ['Flashcards/A.md', 'Flashcards/B.md'];
      const kept = new NewCardModel(new CountingMaker(), files, new MemoryPrefs());
      kept.selectDeck('Flashcards/B.md');
      kept.setFace(FACE_INK, FIELD_FRONT);
      kept.frontInk.strokes.push([1, 1, 2, 2]);
      kept.back = 'Answer';
      const again = new NewCardModel(new CountingMaker(), files, new MemoryPrefs());
      again.takeDraft(kept);
      expect(again.face(FIELD_FRONT)).assertEqual(FACE_INK);
      expect(again.frontInk.isEmpty()).assertFalse();
      expect(again.back).assertEqual('Answer');
      expect(again.deckFile).assertEqual('Flashcards/B.md');
      expect(again.focus).assertEqual(FIELD_BACK);
      expect(again.canAdd()).assertTrue();
      // A deck that is gone stays the one the sheet picked.
      const other = new NewCardModel(new CountingMaker(), ['Flashcards/A.md'], new MemoryPrefs());
      other.takeDraft(kept);
      expect(other.deckFile).assertEqual('Flashcards/A.md');
    });

    it('addsATwoSidedWrittenCardBothWays', 0, () => {
      const maker = new CountingMaker();
      const m = new NewCardModel(maker, [], new MemoryPrefs());
      m.selectMode(MODE_ADVANCED);
      m.selectType(TYPE_BOTH);
      m.setFace(FACE_INK, FIELD_FRONT);
      m.setFace(FACE_INK, FIELD_BACK);
      m.frontInk.strokes.push([1, 1, 4, 4]);
      m.backInk.strokes.push([2, 2, 6, 6]);
      expect(m.add() !== undefined).assertTrue();
      expect(maker.made[0].bothWays).assertTrue();
      expect(maker.made[0].answer.kind).assertEqual('written');
      expect(m.added).assertEqual(2);
    });
  });
}
