// SPDX-License-Identifier: GPL-3.0-or-later

import { StudyCard } from 'libinkstead_ohos.so';

/*
 * The numbers behind the statistics tab and the session summary (flow 6 "Stats" A1 and A2) that
 * the app works out itself from what the core reports: the ranges, the month labels under the
 * study days, the totals the charts read out, and what a session added up to.
 */

/** The ranges of the statistics tab, as the prototype has them: 7 and 30 days. */
export const STAT_RANGES: number[] = [7, 30];

/** A range the tab can show; anything else (an old "Year") becomes 30 days. */
export function statRange(days: number): number {
  return STAT_RANGES.indexOf(days) >= 0 ? days : 30;
}

export class MonthStart {
  /** The week (column) of the study days the month starts in. */
  col: number;
  /** The month's first day. */
  day: Date;

  constructor(col: number, day: Date) {
    this.col = col;
    this.day = day;
  }
}

const DAY_MS = 86400000;

function daysBetween(a: Date, b: Date): number {
  const ua = Date.UTC(a.getFullYear(), a.getMonth(), a.getDate());
  const ub = Date.UTC(b.getFullYear(), b.getMonth(), b.getDate());
  return Math.round((ub - ua) / DAY_MS);
}

/**
 * Where a month starts in the study days: the column (a week of [rows] days from [start]) and
 * the month's first day. Every [every]th month gets a label, as in the prototype (Nov, Jan, Mar,
 * …); a month that starts in the first column is left out, it has no room.
 */
export function monthStarts(start: Date, days: number, rows: number = 7, every: number = 2): MonthStart[] {
  const out: MonthStart[] = [];
  if (days <= 0) {
    return out;
  }
  const end = new Date(start.getFullYear(), start.getMonth(), start.getDate() + days - 1);
  let month = new Date(start.getFullYear(), start.getMonth() + 1, 1);
  let n = 0;
  while (month.getTime() <= end.getTime()) {
    const col = Math.floor(daysBetween(start, month) / rows);
    if (n % every === 0 && col > 0) {
      out.push(new MonthStart(col, month));
    }
    n++;
    month = new Date(month.getFullYear(), month.getMonth() + 1, 1);
  }
  return out;
}

/** The first day of the study days: `heatmapStart` (YYYY-MM-DD) when the core gave one, else counted back from [today]. */
export function heatStart(heatmapStart: string, days: number, today: Date): Date {
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(heatmapStart);
  if (m !== null) {
    return new Date(Number(m[1]), Number(m[2]) - 1, Number(m[3]));
  }
  return new Date(today.getFullYear(), today.getMonth(), today.getDate() - Math.max(0, days - 1));
}

export class ReviewTotals {
  right: number;
  again: number;
  most: number;

  constructor(right: number, again: number, most: number) {
    this.right = right;
    this.again = again;
    this.most = most;
  }
}

/** Totals over the reviews chart: right, again, and the busiest day. */
export function reviewTotals(right: number[], again: number[]): ReviewTotals {
  let r = 0;
  let a = 0;
  let most = 0;
  right.forEach((v: number, i: number) => {
    const g = again[i] ?? 0;
    r += v;
    a += g;
    most = Math.max(most, v + g);
  });
  return new ReviewTotals(r, a, most);
}

export class ForecastTotals {
  cards: number;
  /** The day (from today, 0) with the most cards, -1 when none are due. */
  busiest: number;
  most: number;

  constructor(cards: number, busiest: number, most: number) {
    this.cards = cards;
    this.busiest = busiest;
    this.most = most;
  }
}

export function forecastTotals(forecast: number[]): ForecastTotals {
  let cards = 0;
  let most = 0;
  let busiest = -1;
  forecast.forEach((v: number, i: number) => {
    cards += v;
    if (v > most) {
      most = v;
      busiest = i;
    }
  });
  return new ForecastTotals(cards, busiest, most);
}

class Rated {
  id: string;
  rating: number;
  wasNew: boolean;

  constructor(id: string, rating: number, wasNew: boolean) {
    this.id = id;
    this.rating = rating;
    this.wasNew = wasNew;
  }
}

/**
 * What a session added up to beyond the core's summary: new cards learned (rated while new) and
 * the cards answered Again, which the summary offers to go over once more.
 */
export class SessionTally {
  private missed: Map<string, StudyCard> = new Map<string, StudyCard>();
  private learned: Set<string> = new Set<string>();
  private history: Rated[] = [];

  get newLearned(): number {
    return this.learned.size;
  }

  get missedCards(): StudyCard[] {
    return Array.from(this.missed.values());
  }

  /** A rating of [card] in [phase] (`new`, `learning`, `review`, `relearning`). */
  rated(card: StudyCard, phase: string | undefined, rating: number): void {
    const wasNew = phase === 'new' && !this.learned.has(card.id);
    this.history.push(new Rated(card.id, rating, wasNew));
    if (wasNew) {
      this.learned.add(card.id);
    }
    if (rating === 1) {
      this.missed.set(card.id, card);
    }
  }

  /** Takes back the last rating, as Undo does. */
  undo(): void {
    const last = this.history.pop();
    if (last === undefined) {
      return;
    }
    if (last.wasNew) {
      this.learned.delete(last.id);
    }
    if (last.rating === 1 && !this.history.some((h: Rated) => h.id === last.id && h.rating === 1)) {
      this.missed.delete(last.id);
    }
  }
}
