// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { AiCardDraft, AiCardsSettings, ItemKind, LibraryItem } from 'libinkstead_ohos.so';
import {
  addedLine, amountLine, canMakeCards, CardDraftList, CardsWords, countLine, detailLine, folderName, keepLabel,
  KeepStep, keepStep, NOTE_KIND_MARKDOWN, NOTE_KIND_NOTEBOOK, NOTE_KIND_PDF, noteKind, perThousand, shownQuestion
} from '../main/ets/study/CardsFromNote';
import { deckForFolder, folderOfPath } from '../main/ets/study/CardDecks';

/** The English of the board, without the app's strings. */
class PlainWords implements CardsWords {
  cards(n: number): string {
    return n === 1 ? '1 card' : `${n} cards`;
  }

  countLine(cards: string, kept: number): string {
    return `${cards} · ${kept} kept`;
  }

  keepIn(kept: number, deck: string): string {
    return `Keep ${kept} in ${deck}`;
  }

  added(cards: string, deck: string): string {
    return `${cards} added to ${deck}. First review today.`;
  }

  alreadyIn(deck: string): string {
    return `Already in ${deck}`;
  }

  cloze(): string {
    return 'Cloze';
  }

  amount(perThousand: number, kinds: string): string {
    return `About ${perThousand} per 1,000 words · ${kinds}`;
  }

  kinds(kinds: string): string {
    return kinds === 'both' ? 'questions and cloze' : kinds;
  }
}

function draft(question: string, answer: string, cloze: boolean, already: boolean): AiCardDraft {
  const d: AiCardDraft = {
    cloze: cloze,
    question: question,
    answer: answer,
    source: 'Physics/Pendulum lab#p-2',
    sourceLabel: 'Pendulum lab, p. 2',
    alreadyInDeck: already,
    keep: !already
  };
  return d;
}

/** The six drafts of the board: five new, one in Physics already. */
function boardDrafts(): AiCardDraft[] {
  return [
    draft('What sets the period of a pendulum?', 'Its length and g: T = 2π √(L / g).', false, false),
    draft('Does the mass of the bob change the period?', 'No, not for small swings.', false, false),
    draft('Up to which angle does the formula hold?', 'About 15°.', false, false),
    draft('Why time ten swings instead of one?', 'The reaction-time error is spread over ten.', false, false),
    draft('What did we measure at L = 0.50 m?', '1.43 s (predicted 1.42 s).', false, true),
    draft('T = 2π √(L / {{g}})', 'g', true, false)
  ];
}

function item(path: string, kind: ItemKind, parent: string): LibraryItem {
  const i: LibraryItem = {
    path: path,
    name: path,
    kind: kind,
    parent: parent,
    modifiedMs: 0,
    createdMs: 0,
    size: 0,
    childCount: 0
  };
  return i;
}

function settings(per: number, types: string): AiCardsSettings {
  const s: AiCardsSettings = { perThousandWords: per, types: types };
  return s;
}

export default function cardsFromNoteTest() {
  describe('CardsFromNote', () => {
    const w = new PlainWords();

    it('theCountAndTheKeepButtonFollowTheTicks', 0, () => {
      // f6-m12 "Cards from this note": the card in the deck already comes unticked.
      const list = new CardDraftList(boardDrafts());
      expect(countLine(list, w)).assertEqual('6 cards · 5 kept');
      expect(keepLabel(list, 'Physics', w)).assertEqual('Keep 5 in Physics');
      const fewer = list.toggle(0).toggle(1);
      expect(countLine(fewer, w)).assertEqual('6 cards · 3 kept');
      expect(keepLabel(fewer, 'Physics', w)).assertEqual('Keep 3 in Physics');
      // The list it came from is not changed.
      expect(list.kept()).assertEqual(5);
    });

    it('keepAllTicksEveryCard', 0, () => {
      const list = new CardDraftList(boardDrafts());
      expect(list.allKept()).assertFalse();
      const all = list.keepAll();
      expect(all.kept()).assertEqual(6);
      expect(all.allKept()).assertTrue();
      expect(new CardDraftList([]).allKept()).assertFalse();
    });

    it('aSwipeDeletesAndATapEdits', 0, () => {
      const list = new CardDraftList(boardDrafts());
      const fewer = list.remove(0);
      expect(fewer.total()).assertEqual(5);
      expect(countLine(fewer, w)).assertEqual('5 cards · 4 kept');
      expect(fewer.cards[0].question).assertEqual('Does the mass of the bob change the period?');
      // An edited card is kept, even the one in the deck already.
      const edited = list.edit(4, 'Period at L = 0.50 m?', '1.43 s');
      expect(edited.cards[4].question).assertEqual('Period at L = 0.50 m?');
      expect(edited.cards[4].answer).assertEqual('1.43 s');
      expect(edited.cards[4].keep).assertTrue();
      expect(edited.kept()).assertEqual(6);
    });

    it('onlyTheTickedCardsAreKept', 0, () => {
      const list = new CardDraftList(boardDrafts()).toggle(2);
      const ticked = list.ticked();
      expect(ticked.length).assertEqual(4);
      expect(ticked.every((d: AiCardDraft) => d.keep)).assertTrue();
      expect(ticked.some((d: AiCardDraft) => d.alreadyInDeck)).assertFalse();
      expect(new CardDraftList(boardDrafts()).toggle(0).toggle(1).toggle(2).toggle(3).toggle(5).ticked().length)
        .assertEqual(0);
    });

    it('theLineUnderACard', 0, () => {
      const d = boardDrafts();
      expect(detailLine(d[0], 'Physics', w)).assertEqual('Its length and g: T = 2π √(L / g). · Pendulum lab, p. 2');
      expect(detailLine(d[4], 'Physics', w)).assertEqual('1.43 s (predicted 1.42 s). · Already in Physics · Pendulum lab, p. 2');
      expect(detailLine(d[5], 'Physics', w)).assertEqual('g · Cloze · Pendulum lab, p. 2');
      expect(shownQuestion(d[5])).assertEqual('T = 2π √(L / …)');
      expect(shownQuestion(d[0])).assertEqual('What sets the period of a pendulum?');
    });

    it('theAmountLineIsPerThousandWords', 0, () => {
      expect(amountLine(settings(8, 'both'), w)).assertEqual('About 8 per 1,000 words · questions and cloze');
      expect(amountLine(settings(5, 'cloze'), w)).assertEqual('About 5 per 1,000 words · cloze');
      expect(amountLine(settings(12, 'questions'), w)).assertEqual('About 12 per 1,000 words · questions');
      // As the core keeps it: 1 to 40, the default for nothing set, both for a type it doesn't know.
      expect(perThousand(settings(0, 'both'))).assertEqual(8);
      expect(perThousand(settings(90, 'both'))).assertEqual(40);
      expect(amountLine(settings(8, 'other'), w)).assertEqual('About 8 per 1,000 words · questions and cloze');
    });

    it('theKeptLine', 0, () => {
      expect(addedLine(5, 'Physics', w)).assertEqual('5 cards added to Physics. First review today.');
      expect(addedLine(1, 'Physics', w)).assertEqual('1 card added to Physics. First review today.');
    });

    it('aPrivateNoteIntoAPlainDeckAsksFirst', 0, () => {
      expect(keepStep(5, 'Flashcards/Physics.md', false, false)).assertEqual(KeepStep.KEEP);
      expect(keepStep(5, 'Flashcards/Physics.md', true, false)).assertEqual(KeepStep.ASK);
      expect(keepStep(5, 'Flashcards/Physics.md', true, true)).assertEqual(KeepStep.KEEP_ANYWAY);
      expect(keepStep(0, 'Flashcards/Physics.md', true, false)).assertEqual(KeepStep.NOTHING);
      expect(keepStep(5, ' ', false, false)).assertEqual(KeepStep.NOTHING);
    });

    it('notebooksNotesAndPdfsMakeCards', 0, () => {
      expect(canMakeCards(item('Physics/Pendulum lab.ink', 'notebook', 'Physics'))).assertTrue();
      expect(canMakeCards(item('Physics/Lab notes/The pendulum.md', 'note', 'Physics/Lab notes'))).assertTrue();
      expect(canMakeCards(item('Physics/Lecture 4.PDF', 'file', 'Physics'))).assertTrue();
      expect(canMakeCards(item('Physics/photo.jpg', 'file', 'Physics'))).assertFalse();
      expect(canMakeCards(item('Physics', 'folder', ''))).assertFalse();
      expect(noteKind(item('a.ink', 'notebook', ''))).assertEqual(NOTE_KIND_NOTEBOOK);
      expect(noteKind(item('a.md', 'note', ''))).assertEqual(NOTE_KIND_MARKDOWN);
      expect(noteKind(item('a.pdf', 'file', ''))).assertEqual(NOTE_KIND_PDF);
      expect(folderName(item('Physics/Lab notes/The pendulum.md', 'note', 'Physics/Lab notes'))).assertEqual('Lab notes');
      expect(folderName(item('Top.md', 'note', ''))).assertEqual('');
    });

    // LRN-16 from a note view: the view's file is a Markdown note, so it makes cards as a note does (drafts first);
    // the deck still follows the note's own folder, not its views folder.
    it('aNoteViewMakesCardsFromItsFile', 0, () => {
      const view = item('Physics/Pendulum lab.views/Key points.md', 'note', 'Physics/Pendulum lab.views');
      expect(canMakeCards(view)).assertTrue();
      expect(noteKind(view)).assertEqual(NOTE_KIND_MARKDOWN);
      expect(folderOfPath('Physics/Pendulum lab.ink')).assertEqual('Physics');
      expect(folderOfPath(view.path)).assertEqual('Pendulum lab.views');
    });

    it('cardsFromThisNoteTakeTheDeckNamedLikeItsFolder', 0, () => {
      // Apple #873: the deck named like the note's folder, else the first deck.
      expect(folderOfPath('Courses/Physics/Pendulum.ink')).assertEqual('Physics');
      expect(folderOfPath('Pendulum.ink')).assertEqual('');
      const names = new Map<string, string>();
      names.set('Courses/Physics/Deck notes.md', 'Physics');
      const decks = ['Flashcards/Biology.md', 'Courses/Physics/Deck notes.md', 'Flashcards/Chemistry.md'];
      // By the shelf name, ignoring case and spaces at the ends.
      expect(deckForFolder(' physics ', decks, names)).assertEqual('Courses/Physics/Deck notes.md');
      // By the deck file's own name.
      expect(deckForFolder('Chemistry', decks, names)).assertEqual('Flashcards/Chemistry.md');
      // No such deck, or a note at the top: the first deck.
      expect(deckForFolder('History', decks, names)).assertEqual('Flashcards/Biology.md');
      expect(deckForFolder('', decks, names)).assertEqual('Flashcards/Biology.md');
      expect(deckForFolder('Physics', [], names)).assertEqual('');
    });
  });
}
