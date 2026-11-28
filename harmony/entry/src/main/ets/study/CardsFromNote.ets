// SPDX-License-Identifier: GPL-3.0-or-later

import { AiCardDraft, AiCardsSettings, LibraryItem } from 'libinkstead_ohos.so';

// LRN-16 (design f6-m12 "Make cards: pick a note", "Cards from this note", "Cards kept"): cards from a whole note,
// always as a draft first. The core writes the prompt, checks each answer against the note and marks the cards that
// are in the deck already; nothing joins a deck before the person keeps it, and drafts are not stored. These are the
// pure parts of the sheet: the draft list and its ticks, the words under each card, the amount line and the step
// before keeping. The sheet is CardsFromNoteSheet.

/** The words the lines are built from: from the app's strings on screen, plain English in the tests. */
export interface CardsWords {
  /** "6 cards". */
  cards(n: number): string;
  /** "6 cards · 5 kept", from cards(n). */
  countLine(cards: string, kept: number): string;
  /** "Keep 5 in Physics". */
  keepIn(kept: number, deck: string): string;
  /** "5 cards added to Physics. First review today.", from cards(n). */
  added(cards: string, deck: string): string;
  /** "Already in Physics". */
  alreadyIn(deck: string): string;
  /** "Cloze". */
  cloze(): string;
  /** "About 8 per 1,000 words · questions and cloze". */
  amount(perThousand: number, kinds: string): string;
  /** "questions and cloze", "questions" or "cloze", by CARD_KINDS_*. */
  kinds(kinds: string): string;
}

export const CARD_KINDS_BOTH: string = 'both';
export const CARD_KINDS_QUESTIONS: string = 'questions';
export const CARD_KINDS_CLOZE: string = 'cloze';

/** The core's default: about 8 cards per 1,000 words. */
export const DEFAULT_PER_THOUSAND: number = 8;

/** Cards per 1,000 words as the core uses it: 1 to 40, else the default. */
export function perThousand(settings: AiCardsSettings): number {
  const n = Math.round(Number(settings.perThousandWords));
  if (!Number.isFinite(n) || n <= 0) {
    return DEFAULT_PER_THOUSAND;
  }
  return Math.min(40, Math.max(1, n));
}

/** Which cards are written: questions, cloze or both (anything else is both, as in the core). */
export function cardKinds(types: string): string {
  return types === CARD_KINDS_QUESTIONS || types === CARD_KINDS_CLOZE ? types : CARD_KINDS_BOTH;
}

/** "About 8 per 1,000 words · questions and cloze": the Cards row of the picker. */
export function amountLine(settings: AiCardsSettings, w: CardsWords): string {
  return w.amount(perThousand(settings), w.kinds(cardKinds(settings.types)));
}

/** The notes cards can be made from: notebooks, Markdown notes and PDFs. */
export function canMakeCards(item: LibraryItem): boolean {
  if (item.kind === 'notebook' || item.kind === 'note') {
    return true;
  }
  return item.kind === 'file' && item.path.toLowerCase().endsWith('.pdf');
}

export const NOTE_KIND_NOTEBOOK: string = 'notebook';
export const NOTE_KIND_MARKDOWN: string = 'markdown';
export const NOTE_KIND_PDF: string = 'pdf';

/** What a picked note is, for the line under its name. */
export function noteKind(item: LibraryItem): string {
  if (item.kind === 'notebook') {
    return NOTE_KIND_NOTEBOOK;
  }
  return item.kind === 'note' ? NOTE_KIND_MARKDOWN : NOTE_KIND_PDF;
}

/** The folder a note is in, by its last name ('' at the top of the library). */
export function folderName(item: LibraryItem): string {
  const parts = item.parent.split('/').filter((p: string) => p.length > 0);
  return parts.length > 0 ? parts[parts.length - 1] : '';
}

/** A cloze card's question as the list shows it: each gap as "…" ("T = 2π √(L / …)"). */
export function shownQuestion(draft: AiCardDraft): string {
  return draft.cloze ? draft.question.replace(/\{\{[^{}]*\}\}/g, '…') : draft.question;
}

/** The line under a card: its answer, "Cloze", "Already in Physics" and where it came from. */
export function detailLine(draft: AiCardDraft, deck: string, w: CardsWords): string {
  const parts: string[] = [draft.answer.trim()];
  if (draft.cloze) {
    parts.push(w.cloze());
  }
  if (draft.alreadyInDeck) {
    parts.push(w.alreadyIn(deck));
  }
  parts.push(draft.sourceLabel.trim());
  return parts.filter((p: string) => p.length > 0).join(' · ');
}

/** A copy of a draft, so the list never changes a draft the screen still shows. */
export function copyDraft(d: AiCardDraft): AiCardDraft {
  const c: AiCardDraft = {
    cloze: d.cloze === true,
    question: d.question,
    answer: d.answer,
    source: d.source,
    sourceLabel: d.sourceLabel,
    alreadyInDeck: d.alreadyInDeck === true,
    keep: d.keep === true
  };
  return c;
}

/**
 * The drafts of "Cards from this note". Each change gives a new list (the sheet's state is replaced, so it draws
 * again). A card in the deck already comes unticked from the core.
 */
export class CardDraftList {
  readonly cards: AiCardDraft[];

  constructor(cards: AiCardDraft[]) {
    this.cards = cards.map((d: AiCardDraft) => copyDraft(d));
  }

  total(): number {
    return this.cards.length;
  }

  /** How many are ticked. */
  kept(): number {
    return this.cards.filter((d: AiCardDraft) => d.keep).length;
  }

  /** The ticked cards, for Keep. */
  ticked(): AiCardDraft[] {
    return this.cards.filter((d: AiCardDraft) => d.keep).map((d: AiCardDraft) => copyDraft(d));
  }

  /** Every card ticked. */
  allKept(): boolean {
    return this.cards.length > 0 && this.kept() === this.cards.length;
  }

  /** A tick on or off. */
  toggle(index: number): CardDraftList {
    return this.changed(index, (d: AiCardDraft) => {
      d.keep = !d.keep;
    });
  }

  /** Keep all: every card ticked, the ones in the deck already too. */
  keepAll(): CardDraftList {
    const next = this.cards.map((d: AiCardDraft) => {
      const c = copyDraft(d);
      c.keep = true;
      return c;
    });
    return new CardDraftList(next);
  }

  /** A swipe deletes the card from the drafts. */
  remove(index: number): CardDraftList {
    return new CardDraftList(this.cards.filter((d: AiCardDraft, i: number) => i !== index));
  }

  /** A tap edits the card: its question (or cloze sentence) and its answer. An edited card is kept. */
  edit(index: number, question: string, answer: string): CardDraftList {
    return this.changed(index, (d: AiCardDraft) => {
      d.question = question;
      d.answer = answer;
      d.keep = true;
    });
  }

  private changed(index: number, change: (d: AiCardDraft) => void): CardDraftList {
    const next = this.cards.map((d: AiCardDraft, i: number) => {
      const c = copyDraft(d);
      if (i === index) {
        change(c);
      }
      return c;
    });
    return new CardDraftList(next);
  }
}

/** "6 cards · 5 kept". */
export function countLine(list: CardDraftList, w: CardsWords): string {
  return w.countLine(w.cards(list.total()), list.kept());
}

/** "Keep 5 in Physics". */
export function keepLabel(list: CardDraftList, deck: string, w: CardsWords): string {
  return w.keepIn(list.kept(), deck);
}

/** "5 cards added to Physics. First review today." */
export function addedLine(added: number, deck: string, w: CardsWords): string {
  return w.added(w.cards(added), deck);
}

/** What "Keep N in the deck" does. */
export enum KeepStep {
  /** No card ticked or no deck: nothing is written. */
  NOTHING = 'nothing',
  /** Cards from an encrypted note or a locked notebook into a plain deck: "Keep in this deck anyway?" first. */
  ASK = 'ask',
  KEEP = 'keep',
  /** The person chose "Keep in this deck anyway". */
  KEEP_ANYWAY = 'keepAnyway'
}

/**
 * The step before keeping. `leavesEncryption` is the core's answer (cardsLeaveEncryption) for the ticked cards and
 * the deck; `anyway` is the person's own choice in the question.
 */
export function keepStep(ticked: number, deckFile: string, leavesEncryption: boolean, anyway: boolean): KeepStep {
  if (ticked <= 0 || deckFile.trim().length === 0) {
    return KeepStep.NOTHING;
  }
  if (anyway) {
    return KeepStep.KEEP_ANYWAY;
  }
  return leavesEncryption ? KeepStep.ASK : KeepStep.KEEP;
}
