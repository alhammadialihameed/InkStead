// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { InkSide, MadeCard, NewInkCard } from 'libinkstead_ohos.so';
import { writtenInk } from './NotebookCards';
import { ScratchModel } from './ScratchPad';
import { Study } from './StudyCore';

// The New flashcard sheet of flow 6 (#185, owner decision 11A): Simple is a front and a back in
// seconds, Advanced picks the card type first. Each side is typed words or handwriting (F9, a picture comes later).
// The model holds what the sheet needs and is tested without a screen.

export const MODE_SIMPLE: string = 'simple';
export const MODE_ADVANCED: string = 'advanced';

/** The card types of the Advanced tiles. Only the first two are made here. */
export const TYPE_QA: string = 'questionAnswer';
export const TYPE_BOTH: string = 'bothWays';
export const TYPE_BLANK: string = 'fillBlank';
export const TYPE_TYPED: string = 'typeAnswer';
export const TYPE_PICTURE: string = 'pictureCovers';
export const TYPE_INK: string = 'handwriting';
export const CARD_TYPES: string[] = [TYPE_QA, TYPE_BOTH, TYPE_BLANK, TYPE_TYPED, TYPE_PICTURE, TYPE_INK];

/** The core can make it from two text sides. */
export function typeIsBuilt(type: string): boolean {
  return type === TYPE_QA || type === TYPE_BOTH;
}

export const FIELD_FRONT: string = 'front';
export const FIELD_BACK: string = 'back';

/** F9: what a side is made of. */
export const FACE_TEXT: string = 'text';
export const FACE_INK: string = 'handwriting';

/** The deck a library without one gets. */
export const FIRST_DECK: string = 'Flashcards/Cards.md';

/** The deck's name from its file: `Flashcards/Cell biology.md` is "Cell biology". */
export function deckFileName(file: string): string {
  return file.substring(file.lastIndexOf('/') + 1).replace(/\.md$/, '');
}

/** What the sheet calls on the library. */
export interface NewCardMaker {
  make(card: NewInkCard): MadeCard;
  remove(made: MadeCard): boolean;
  /** How many cards a deck file holds now (0 when it doesn't exist yet). */
  count(deckFile: string): number;
}

/** The maker on the app's library. */
export class StudyCardMaker implements NewCardMaker {
  private study: Study;

  constructor(study: Study) {
    this.study = study;
  }

  make(card: NewInkCard): MadeCard {
    return this.study.makeInkCard(card, null, null);
  }

  remove(made: MadeCard): boolean {
    return this.study.removeCard(made.deckFile, made.block);
  }

  count(deckFile: string): number {
    try {
      let n = 0;
      for (const m of this.study.cardMarks(deckFile)) {
        n += Math.max(1, m.sides);
      }
      return n;
    } catch (e) {
      return 0;
    }
  }
}

/** Where the sheet remembers the mode and the deck. */
export interface NewCardPrefs {
  mode(): string;
  setMode(mode: string): void;
  deck(): string;
  setDeck(file: string): void;
}

/** The preferences file 'study' of the app. */
export class StoredNewCardPrefs implements NewCardPrefs {
  private store: preferences.Preferences | undefined = undefined;

  constructor(context: common.Context) {
    try {
      this.store = preferences.getPreferencesSync(context, { name: 'study' });
    } catch (e) {
      this.store = undefined;
    }
  }

  mode(): string {
    return this.get('study.newCard.mode');
  }

  setMode(mode: string): void {
    this.put('study.newCard.mode', mode);
  }

  deck(): string {
    return this.get('study.newCard.deck');
  }

  setDeck(file: string): void {
    this.put('study.newCard.deck', file);
  }

  private get(key: string): string {
    try {
      return this.store === undefined ? '' : (this.store.getSync(key, '') as string);
    } catch (e) {
      return '';
    }
  }

  private put(key: string, value: string): void {
    const s = this.store;
    if (s === undefined) {
      return;
    }
    try {
      s.putSync(key, value);
      s.flush();
    } catch (e) {
      // Kept in memory for this time only.
    }
  }
}

@Observed
export class NewCardModel {
  mode: string = MODE_SIMPLE;
  type: string = TYPE_QA;
  front: string = '';
  back: string = '';
  /** F9: each side typed (FACE_TEXT) or written (FACE_INK). */
  frontFace: string = FACE_TEXT;
  backFace: string = FACE_TEXT;
  /** The handwriting of each side, kept while its face is text too, so switching back loses nothing. */
  frontInk: ScratchModel = new ScratchModel();
  backInk: ScratchModel = new ScratchModel();
  /** Bumped when either side's handwriting changes, so the sheet works out Add card again. */
  inkRevision: number = 0;
  /** The field the keyboard is in; '' while neither side is typed into. */
  focus: string = FIELD_FRONT;
  /** Deck files to choose from, the chosen one among them. */
  decks: string[] = [];
  /** F8: a shelf deck's name by the file that holds its cards; Flashcards/ files show their own name. */
  names: Map<string, string> = new Map<string, string>();
  deckFile: string = FIRST_DECK;
  /** Cards added to the chosen deck since the sheet opened. */
  added: number = 0;
  /** Cards in the chosen deck now. */
  deckCards: number = 0;
  /** The card added last, for Undo. */
  lastMade: MadeCard | undefined = undefined;
  errorMessage: string = '';
  private lastMadeCount: number = 0;
  private known: Map<string, number> = new Map<string, number>();
  private maker: NewCardMaker;
  private prefs: NewCardPrefs;

  /** deckFiles are the `.md` files of `Flashcards/`. */
  constructor(maker: NewCardMaker, deckFiles: string[], prefs: NewCardPrefs) {
    this.maker = maker;
    this.prefs = prefs;
    this.mode = prefs.mode() === MODE_ADVANCED ? MODE_ADVANCED : MODE_SIMPLE;
    this.decks = deckFiles.length > 0 ? deckFiles.slice() : [FIRST_DECK];
    const remembered = prefs.deck();
    this.deckFile = this.decks.indexOf(remembered) >= 0 ? remembered : this.decks[0];
    this.deckCards = maker.count(this.deckFile);
  }

  deckName(): string {
    return this.nameOf(this.deckFile);
  }

  nameOf(file: string): string {
    return this.names.get(file) ?? deckFileName(file);
  }

  face(field: string): string {
    return field === FIELD_BACK ? this.backFace : this.frontFace;
  }

  /** Text or handwriting for a side; the keyboard goes to a side that is typed into. */
  setFace(face: string, field: string): void {
    const f = face === FACE_INK ? FACE_INK : FACE_TEXT;
    if (field === FIELD_BACK) {
      this.backFace = f;
    } else {
      this.frontFace = f;
    }
    this.focus = f === FACE_TEXT ? field : '';
  }

  ink(field: string): ScratchModel {
    return field === FIELD_BACK ? this.backInk : this.frontInk;
  }

  /** A side's handwriting changed (a stroke ended, or Clear). */
  wrote(): void {
    this.inkRevision++;
  }

  /** Clear on a written side. */
  clearInk(field: string): void {
    this.ink(field).clear();
    this.wrote();
  }

  /** A side as the core takes it, or undefined while it is empty. */
  side(field: string): InkSide | undefined {
    if (this.face(field) === FACE_INK) {
      const written = writtenInk(this.ink(field).strokes);
      if (written.length === 0) {
        return undefined;
      }
      const side: InkSide = { kind: 'written', selection: null, text: null, strokes: written };
      return side;
    }
    const words = (field === FIELD_BACK ? this.back : this.front).trim();
    if (words.length === 0) {
      return undefined;
    }
    const typed: InkSide = { kind: 'text', selection: null, text: words, strokes: null };
    return typed;
  }

  /** Both sides hold something, and the type can be made here. */
  canAdd(): boolean {
    return this.side(FIELD_FRONT) !== undefined && this.side(FIELD_BACK) !== undefined &&
      (this.mode === MODE_SIMPLE || typeIsBuilt(this.type));
  }

  /** Something typed or written that closing would lose. */
  hasDraft(): boolean {
    return this.front.trim().length > 0 || this.back.trim().length > 0 || !this.frontInk.isEmpty() ||
      !this.backInk.isEmpty();
  }

  /**
   * F11: a card swiped away half made comes back as it was: both sides (words, handwriting and which of the two)
   * and its deck when that deck is still here.
   */
  takeDraft(kept: NewCardModel): void {
    this.front = kept.front;
    this.back = kept.back;
    this.frontFace = kept.frontFace;
    this.backFace = kept.backFace;
    this.frontInk = kept.frontInk;
    this.backInk = kept.backInk;
    this.focus = this.frontFace === FACE_TEXT ? FIELD_FRONT : (this.backFace === FACE_TEXT ? FIELD_BACK : '');
    if (this.decks.indexOf(kept.deckFile) >= 0) {
      this.selectDeck(kept.deckFile);
    }
    this.wrote();
  }

  selectMode(mode: string): void {
    this.mode = mode;
    this.prefs.setMode(mode);
  }

  /** Only the types that can be made here can be picked. */
  selectType(type: string): void {
    if (typeIsBuilt(type)) {
      this.type = type;
    }
  }

  selectDeck(file: string): void {
    if (file === this.deckFile) {
      return;
    }
    this.known.set(this.deckFile, this.deckCards);
    this.deckFile = file;
    this.prefs.setDeck(file);
    this.added = 0;
    const known = this.known.get(file);
    this.deckCards = known !== undefined ? known : this.maker.count(file);
  }

  /** Return in Front moves to Back (or ends typing when Back is handwriting). */
  submitFront(): void {
    this.focus = this.backFace === FACE_TEXT ? FIELD_BACK : '';
  }

  /**
   * Adds the card to the deck. The sides clear and the focus goes back to Front, so the next card
   * can be made at once; the faces stay as they were. Undefined while a side is empty or when the core said no.
   */
  add(): MadeCard | undefined {
    const question = this.side(FIELD_FRONT);
    const answer = this.side(FIELD_BACK);
    if (!this.canAdd() || question === undefined || answer === undefined) {
      return undefined;
    }
    const bothWays = this.mode === MODE_ADVANCED && this.type === TYPE_BOTH;
    const card: NewInkCard = {
      question: question,
      answer: answer,
      deckFile: this.deckFile,
      bothWays: bothWays,
      includeBackground: false
    };
    let made: MadeCard;
    try {
      made = this.maker.make(card);
    } catch (e) {
      this.errorMessage = e instanceof Error ? e.message : `${e}`;
      return undefined;
    }
    const n = bothWays ? 2 : 1;
    this.added += n;
    this.deckCards += n;
    this.lastMade = made;
    this.lastMadeCount = n;
    this.front = '';
    this.back = '';
    this.frontInk.clear();
    this.backInk.clear();
    this.wrote();
    this.focus = this.frontFace === FACE_TEXT ? FIELD_FRONT : '';
    this.errorMessage = '';
    return made;
  }

  /** Return in Back adds the card (when both sides hold something). */
  submitBack(): MadeCard | undefined {
    return this.add();
  }

  /** Undo: the card added last goes again. */
  undo(): void {
    const made = this.lastMade;
    if (made === undefined) {
      return;
    }
    try {
      if (this.maker.remove(made)) {
        this.added = Math.max(0, this.added - this.lastMadeCount);
        this.deckCards = Math.max(0, this.deckCards - this.lastMadeCount);
      }
    } catch (e) {
      this.errorMessage = e instanceof Error ? e.message : `${e}`;
    }
    this.forgetLast();
  }

  /** The Undo time is over. */
  forgetLast(): void {
    this.lastMade = undefined;
    this.lastMadeCount = 0;
  }
}
