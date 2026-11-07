// SPDX-License-Identifier: GPL-3.0-or-later

import { hilog } from '@kit.PerformanceAnalysisKit';
import { CardStateInfo, MadeCard, RatingPreview, StudyCard, StudyQueue, StudySummary } from 'libinkstead_ohos.so';
import { errorText } from '../core/CoreBridge';
import { emptySummary, Study } from './StudyCore';
import { SessionTally } from './StatsMath';

/** What to study in a session. */
export class StudyRequest {
  deck: string;
  title: string;
  practice: boolean;
  /** Practice these cards (the summary's "Review the cards you missed"), not the deck's. */
  cards: StudyCard[] | undefined;
  /** Only the cards one call made (flow 6, Tape A3 "Study them now"), rated as usual. */
  only: MadeCard | undefined;

  constructor(deck: string, title: string, practice: boolean, cards: StudyCard[] | undefined = undefined,
    only: MadeCard | undefined = undefined) {
    this.deck = deck;
    this.title = title;
    this.practice = practice;
    this.cards = cards;
    this.only = only;
  }
}

/** As many new cards as a session of only the made cards needs past the day's limit. */
export const ONLY_MADE_EXTRA_NEW = 500;

/** The cards of the queue that belong to [made]'s block (and its file, when the card says). Pure. */
export function onlyMade(cards: StudyCard[], made: MadeCard): StudyCard[] {
  return cards.filter((c: StudyCard) => c.block === made.block &&
    (made.deckFile.length === 0 || c.path.length === 0 || c.path === made.deckFile));
}

/**
 * The state of one review session (LRN-05): the card shown, whether it is turned, the rating
 * previews, progress, and the summary after the last card. "Practice more" shows cards most at
 * risk without rating them. No UI, so it runs in the unit tests against the stub.
 */
@Observed
export class ReviewModel {
  readonly request: StudyRequest;
  readonly startMs: number;
  card: StudyCard | undefined = undefined;
  previews: RatingPreview[] = [];
  state: CardStateInfo | undefined = undefined;
  flipped: boolean = false;
  done: number = 0;
  total: number = 0;
  finished: boolean = false;
  summary: StudySummary = emptySummary();
  streak: number = 0;
  nextDueMs: number | null = null;
  failed: string = '';
  /** Bumped when a card's pictures were drawn again, so they load anew. */
  imageRevision: number = 0;
  /** Ratings on each of the last 7 days, for the summary's week. */
  week: number[] = [];
  /** New cards learned and cards missed in this session (flow 6 "Stats" A2). */
  readonly tally: SessionTally = new SessionTally();
  private study: Study;
  private now: () => number;
  private shownAt: number;
  private extraNew: number = 0;
  private practiceCards: StudyCard[] = [];

  constructor(study: Study, request: StudyRequest, now: () => number) {
    this.extraNew = request.only !== undefined ? ONLY_MADE_EXTRA_NEW : 0;
    this.study = study;
    this.request = request;
    this.now = now;
    this.startMs = now();
    this.shownAt = this.startMs;
  }

  start(): void {
    if (this.request.cards !== undefined) {
      this.practiceCards = this.request.cards.slice();
      this.total = this.practiceCards.length;
    } else if (this.request.practice) {
      try {
        this.practiceCards = this.study.practice(this.request.deck, 20, this.now());
      } catch (e) {
        this.practiceCards = [];
      }
      this.total = this.practiceCards.length;
    }
    this.next();
  }

  /** Two buttons (Wrong, Right): practice, or a preset that asks for two. */
  twoButtons(): boolean {
    return this.request.practice || this.previews.length === 2;
  }

  /** The ratings the buttons give. */
  ratings(): number[] {
    return this.request.practice ? [1, 3] : this.previews.map((p: RatingPreview) => p.rating);
  }

  /** Shows the queue's first card, or the summary when it is empty. */
  next(): void {
    this.flipped = false;
    const now = this.now();
    if (this.request.practice) {
      const c = this.practiceCards.shift();
      if (c === undefined) {
        this.finish();
        return;
      }
      this.card = c;
      this.previews = [];
      // Practice rates nothing, but the star still shows and works.
      try {
        this.state = this.study.cardState(c.id, now);
      } catch (e) {
        this.state = undefined;
      }
      this.shownAt = now;
      return;
    }
    let queue: StudyQueue = { cards: [], new: 0, learning: 0, due: 0, nextDueMs: null };
    try {
      queue = this.study.queue(this.request.deck, this.extraNew, now);
      const only = this.request.only;
      if (only !== undefined) {
        const cards = onlyMade(queue.cards, only);
        queue = { cards: cards, new: queue.new, learning: queue.learning, due: queue.due, nextDueMs: queue.nextDueMs };
      }
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'study queue failed: %{public}s', errorText(e));
    }
    this.total = Math.max(this.total, this.done + queue.cards.length);
    const first = queue.cards.length > 0 ? queue.cards[0] : undefined;
    if (first === undefined) {
      this.nextDueMs = queue.nextDueMs;
      this.finish();
      return;
    }
    this.card = first;
    try {
      this.previews = this.study.preview(first.id, now);
      this.state = this.study.cardState(first.id, now);
    } catch (e) {
      this.previews = [];
      this.state = undefined;
    }
    this.shownAt = now;
  }

  private finish(): void {
    this.card = undefined;
    this.finished = true;
    try {
      this.summary = this.study.summary(this.request.deck, this.startMs);
      this.streak = this.study.overview(this.now()).streak;
    } catch (e) {
      this.summary = emptySummary();
    }
    try {
      const w = this.study.stats('', 7, this.now());
      this.week = w.rightPerDay.map((r: number, i: number) => r + (w.againPerDay[i] ?? 0));
    } catch (e) {
      this.week = [];
    }
  }

  /** Before the card is turned, a rating turns it; after, it rates and shows the next. */
  rate(rating: number): void {
    const c = this.card;
    if (c === undefined) {
      return;
    }
    if (!this.flipped && !this.request.practice) {
      this.flipped = true;
      return;
    }
    if (this.request.practice) {
      this.done++;
      this.next();
      return;
    }
    const phase = this.state?.phase;
    try {
      this.study.rate(c.id, rating, this.now() - this.shownAt, this.now());
      this.done++;
      this.tally.rated(c, phase, rating);
    } catch (e) {
      this.failed = errorText(e);
    }
    this.next();
  }

  undo(): void {
    if (this.request.practice) {
      return;
    }
    try {
      if (this.study.undo(this.now()) !== null) {
        this.done = Math.max(0, this.done - 1);
        this.tally.undo();
        this.finished = false;
        this.summary = emptySummary();
      }
    } catch (e) {
      this.failed = errorText(e);
    }
    this.next();
  }

  /** The card on screen carries the star (flow 6, Review A1). */
  starred(): boolean {
    return this.state !== undefined && this.state.starred === true;
  }

  /**
   * The star on the card on screen, or off again. It goes into the review history and syncs; when
   * the card comes back is not changed. Returns the new value, or undefined when it failed.
   */
  toggleStar(): boolean | undefined {
    const c = this.card;
    if (c === undefined) {
      return undefined;
    }
    const on = !this.starred();
    try {
      this.study.star(c.id, on, this.now());
    } catch (e) {
      this.failed = errorText(e);
      return undefined;
    }
    const base: CardStateInfo = this.state !== undefined ? this.state : {
      phase: 'new', step: 0, stability: null, difficulty: null, dueMs: 0, lastMs: null, ratings: 0, lapses: 0,
      suspended: false, buriedUntilMs: null
    };
    const next: CardStateInfo = {
      phase: base.phase, step: base.step, stability: base.stability, difficulty: base.difficulty, dueMs: base.dueMs,
      lastMs: base.lastMs, ratings: base.ratings, lapses: base.lapses, suspended: base.suspended,
      buriedUntilMs: base.buriedUntilMs, starred: on
    };
    this.state = next;
    return on;
  }

  suspendCard(): void {
    const c = this.card;
    if (c === undefined || this.request.practice) {
      return;
    }
    try {
      this.study.suspend(c.id, true, this.now());
    } catch (e) {
      this.failed = errorText(e);
    }
    this.next();
  }

  bury(): void {
    const c = this.card;
    if (c === undefined || this.request.practice) {
      return;
    }
    try {
      this.study.bury(c.id, this.now());
    } catch (e) {
      this.failed = errorText(e);
    }
    this.next();
  }

  /** "Update from source": draws a handwriting card's pictures again from its strokes. */
  updateFromSource(): void {
    const c = this.card;
    if (c === undefined || c.source === null) {
      return;
    }
    try {
      this.study.updateInkCard(c.path, c.block);
      this.imageRevision++;
    } catch (e) {
      this.failed = errorText(e);
    }
  }

  studyMoreNew(): void {
    this.extraNew += 10;
    this.finished = false;
    this.summary = emptySummary();
    this.next();
  }
}
