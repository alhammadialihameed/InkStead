// SPDX-License-Identifier: GPL-3.0-or-later

import { hilog } from '@kit.PerformanceAnalysisKit';
import { CardStateInfo, RatingPreview, StudyCard, StudyQueue, StudySummary } from 'libinkstead_ohos.so';
import { errorText } from '../core/CoreBridge';
import { emptySummary, Study } from './StudyCore';

/** What to study in a session. */
export class StudyRequest {
  deck: string;
  title: string;
  practice: boolean;

  constructor(deck: string, title: string, practice: boolean) {
    this.deck = deck;
    this.title = title;
    this.practice = practice;
  }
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
  private study: Study;
  private now: () => number;
  private shownAt: number;
  private extraNew: number = 0;
  private practiceCards: StudyCard[] = [];

  constructor(study: Study, request: StudyRequest, now: () => number) {
    this.study = study;
    this.request = request;
    this.now = now;
    this.startMs = now();
    this.shownAt = this.startMs;
  }

  start(): void {
    if (this.request.practice) {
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
      this.shownAt = now;
      return;
    }
    let queue: StudyQueue = { cards: [], new: 0, learning: 0, due: 0, nextDueMs: null };
    try {
      queue = this.study.queue(this.request.deck, this.extraNew, now);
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
    try {
      this.study.rate(c.id, rating, this.now() - this.shownAt, this.now());
      this.done++;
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
        this.finished = false;
        this.summary = emptySummary();
      }
    } catch (e) {
      this.failed = errorText(e);
    }
    this.next();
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
