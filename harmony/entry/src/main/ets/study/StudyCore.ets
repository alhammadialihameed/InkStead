// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import inkstead, {
  CardMark,
  CardStateInfo,
  DeckCount,
  InkLibrary,
  InkPoint,
  MadeCard,
  NewInkCard,
  NewOcclusionCard,
  OcclusionMask,
  PageCardMark,
  Quiz,
  QuizAnswer,
  QuizOptions,
  QuizQuestion,
  QuizResult,
  RatingPreview,
  StudyCard,
  StudyOverview,
  StudyPreset,
  StudyQueue,
  StudyStats,
  StudySession,
  StudySummary,
  SubjectTime,
  TimerSettings,
  TimerState,
  TimerStats,
  TimerTick,
  FocusRecord
} from 'libinkstead_ohos.so';
import { appLibrary, isNativeLibrary } from '../core/CoreBridge';

// The one place the M7 screens talk to the core. The stub library implements the same calls
// (study/StubStudy.ets), so there is no fallback here; records are copied into plain objects
// with plain numbers and null for missing values, as KnowledgeCore does for the M6 records.

function optNum(v: number | null | undefined): number | null {
  return v === undefined || v === null ? null : Number(v);
}

function optStr(v: string | null | undefined): string | null {
  return v === undefined || v === null ? null : v;
}

function nums(v: number[] | undefined): number[] {
  return (v ?? []).map((n: number) => Number(n));
}

export function normMask(m: OcclusionMask): OcclusionMask {
  return {
    id: Number(m.id),
    shape: m.shape,
    x: Number(m.x),
    y: Number(m.y),
    width: Number(m.width),
    height: Number(m.height),
    d: m.d ?? '',
    label: optStr(m.label)
  };
}

export function normCard(c: StudyCard): StudyCard {
  return {
    id: c.id,
    block: c.block,
    path: c.path,
    line: Number(c.line),
    deck: c.deck,
    form: c.form,
    side: Number(c.side),
    front: c.front,
    back: c.back,
    image: optStr(c.image),
    masks: (c.masks ?? []).map((m: OcclusionMask) => normMask(m)),
    mode: c.mode ?? '',
    asked: Number(c.asked),
    source: optStr(c.source)
  };
}

function normDeck(d: DeckCount): DeckCount {
  return {
    deck: d.deck,
    name: d.name,
    depth: Number(d.depth),
    new: Number(d.new),
    learning: Number(d.learning),
    due: Number(d.due),
    total: Number(d.total),
    preset: d.preset
  };
}

function normState(s: CardStateInfo): CardStateInfo {
  return {
    phase: s.phase,
    step: Number(s.step),
    stability: optNum(s.stability),
    difficulty: optNum(s.difficulty),
    dueMs: Number(s.dueMs),
    lastMs: optNum(s.lastMs),
    ratings: Number(s.ratings),
    lapses: Number(s.lapses),
    suspended: s.suspended === true,
    buriedUntilMs: optNum(s.buriedUntilMs),
    starred: s.starred === true
  };
}

function normMade(m: MadeCard): MadeCard {
  return { deckFile: m.deckFile, block: m.block, line: Number(m.line) };
}

/**
 * A freehand shape (page points in a box of width by height) as a relative 'M … Z' path. The
 * core simplifies it; without the core every fourth point is kept.
 */
export function freeformPath(points: InkPoint[], width: number, height: number): string {
  if (isNativeLibrary() && inkstead !== undefined && typeof inkstead.occlusionFreeformPath === 'function') {
    return inkstead.occlusionFreeformPath(points, width, height);
  }
  if (points.length < 3 || width <= 0 || height <= 0) {
    return '';
  }
  const parts: string[] = [];
  for (let i = 0; i < points.length; i += 4) {
    const p = points[i];
    parts.push(`${parts.length === 0 ? 'M' : 'L'}${(p.x / width).toFixed(4)} ${(p.y / height).toFixed(4)}`);
  }
  return `${parts.join(' ')} Z`;
}

/** The default quiz: 10 questions of multiple choice, type and mix and match, shuffled. */
export function defaultQuizOptions(): QuizOptions {
  if (isNativeLibrary() && inkstead !== undefined && typeof inkstead.defaultQuizOptions === 'function') {
    const o = inkstead.defaultQuizOptions();
    return {
      count: Number(o.count),
      kinds: o.kinds.slice(),
      hardOnly: o.hardOnly === true,
      shuffle: o.shuffle === true,
      timeLimit: Number(o.timeLimit),
      seed: Number(o.seed)
    };
  }
  return { count: 10, kinds: ['choice', 'type', 'match'], hardOnly: false, shuffle: true, timeLimit: 0, seed: 0 };
}

function oneEditApart(a: string, b: string): boolean {
  if (Math.abs(a.length - b.length) > 1) {
    return false;
  }
  let i = 0;
  while (i < a.length && i < b.length && a.charAt(i) === b.charAt(i)) {
    i++;
  }
  if (a.length === b.length) {
    return a.substring(i + 1) === b.substring(i + 1);
  }
  return a.length > b.length ? a.substring(i + 1) === b.substring(i) : a.substring(i) === b.substring(i + 1);
}

/**
 * Checks a typed answer: 'right', 'almost' (one letter off: "count it?") or 'wrong'. The core
 * also ignores accents, punctuation and Arabic marks; without it, case and the space around the
 * answer do not count.
 */
export function checkQuizAnswer(given: string, accepted: string[]): string {
  if (isNativeLibrary() && inkstead !== undefined && typeof inkstead.checkQuizAnswer === 'function') {
    return inkstead.checkQuizAnswer(given, accepted);
  }
  const g = given.trim().toLowerCase();
  if (g.length === 0) {
    return 'wrong';
  }
  const answers = accepted.map((a: string) => a.trim().toLowerCase());
  if (answers.indexOf(g) >= 0) {
    return 'right';
  }
  return answers.some((a: string) => a.length > 3 && oneEditApart(g, a)) ? 'almost' : 'wrong';
}

function normQuestion(q: QuizQuestion): QuizQuestion {
  return {
    id: q.id,
    kind: q.kind,
    prompt: q.prompt,
    options: q.options ?? [],
    correct: nums(q.correct),
    statement: optStr(q.statement),
    accepted: q.accepted ?? [],
    left: q.left ?? [],
    right: q.right ?? [],
    pairOf: nums(q.pairOf),
    cards: q.cards ?? [],
    imageAnswer: q.imageAnswer === true
  };
}

function normQuiz(q: Quiz): Quiz {
  return {
    source: q.source,
    title: q.title,
    questions: q.questions.map((x: QuizQuestion) => normQuestion(x)),
    timeLimit: Number(q.timeLimit)
  };
}

function normResult(r: QuizResult): QuizResult {
  return { quiz: r.quiz, tMs: Number(r.tMs), score: Number(r.score), of: Number(r.of), wrong: r.wrong ?? [] };
}

export function normTimer(t: TimerState): TimerState {
  return {
    phase: t.phase ?? '',
    running: t.running === true,
    paused: t.paused === true,
    endsAtMs: Number(t.endsAtMs),
    remainingMs: Number(t.remainingMs),
    elapsedMs: Number(t.elapsedMs),
    durationMs: Number(t.durationMs),
    subject: t.subject ?? '',
    block: Number(t.block),
    longEvery: Number(t.longEvery),
    next: t.next ?? '',
    device: t.device ?? ''
  };
}

function normSession(s: StudySession): StudySession {
  return { subject: s.subject, startMs: Number(s.startMs), minutes: Number(s.minutes), kind: s.kind };
}

function normFocus(f: FocusRecord | null | undefined): FocusRecord | null {
  return f === undefined || f === null ? null : { sinceMs: Number(f.sinceMs), dndBefore: optNum(f.dndBefore) };
}

/** True when the timer pill shows: a phase runs, or one ended and the next waits to start. */
export function timerVisible(t: TimerState): boolean {
  return t.running || t.next.length > 0;
}

/** New, learning and due cards of a deck together. */
export function waitingIn(d: DeckCount): number {
  return d.new + d.learning + d.due;
}

function parentOf(deck: string): string {
  const i = deck.lastIndexOf('/');
  return i > 0 ? deck.substring(0, i) : '';
}

/** The decks on the shelf: those without subdecks. */
export function shelfOf(o: StudyOverview): DeckCount[] {
  return o.decks.filter((d: DeckCount) => !o.decks.some((x: DeckCount) => parentOf(x.deck) === d.deck));
}

/** Every card waiting today: the top-level decks' counts already hold their subdecks. */
export function waitingToday(o: StudyOverview): number {
  let n = 0;
  for (const d of o.decks) {
    if (d.depth === 0) {
      n += waitingIn(d);
    }
  }
  return n;
}

export function emptyOverview(): StudyOverview {
  return {
    decks: [],
    streak: 0,
    bestStreak: 0,
    studiedToday: 0,
    dailyGoal: 0,
    nextDueMs: null
  };
}

export function emptySummary(): StudySummary {
  return { cards: 0, ratings: 0, ms: 0, rightPercent: 0, byRating: [0, 0, 0, 0] };
}

/** The study calls of the app's open library. */
export class Study {
  private lib: InkLibrary;

  constructor(lib: InkLibrary) {
    this.lib = lib;
  }

  static of(context: common.Context): Study {
    return new Study(appLibrary(context));
  }

  cardMarks(path: string): CardMark[] {
    return this.lib.cardMarks(path).map((m: CardMark): CardMark => {
      return {
        id: m.id,
        line: Number(m.line),
        endLine: Number(m.endLine),
        form: m.form,
        deck: m.deck,
        sides: Number(m.sides),
        warning: optStr(m.warning)
      };
    });
  }

  overview(nowMs: number): StudyOverview {
    const o = this.lib.studyOverview(nowMs);
    return {
      decks: o.decks.map((d: DeckCount) => normDeck(d)),
      streak: Number(o.streak),
      bestStreak: Number(o.bestStreak),
      studiedToday: Number(o.studiedToday),
      dailyGoal: Number(o.dailyGoal),
      nextDueMs: optNum(o.nextDueMs)
    };
  }

  queue(deck: string, extraNew: number, nowMs: number): StudyQueue {
    const q = this.lib.studyQueue(deck, extraNew, nowMs);
    return {
      cards: q.cards.map((c: StudyCard) => normCard(c)),
      new: Number(q.new),
      learning: Number(q.learning),
      due: Number(q.due),
      nextDueMs: optNum(q.nextDueMs)
    };
  }

  practice(deck: string, count: number, nowMs: number): StudyCard[] {
    return this.lib.studyPractice(deck, count, nowMs).map((c: StudyCard) => normCard(c));
  }

  preview(card: string, nowMs: number): RatingPreview[] {
    return this.lib.studyPreview(card, nowMs).map((p: RatingPreview): RatingPreview => {
      return { rating: Number(p.rating), dueMs: Number(p.dueMs), intervalMs: Number(p.intervalMs) };
    });
  }

  cardState(card: string, nowMs: number): CardStateInfo {
    return normState(this.lib.studyCardState(card, nowMs));
  }

  rate(card: string, rating: number, ms: number, nowMs: number): CardStateInfo {
    return normState(this.lib.studyRate(card, rating, Math.max(0, Math.min(Math.round(ms), 2147483647)), nowMs));
  }

  undo(nowMs: number): string | null {
    return optStr(this.lib.studyUndo(nowMs));
  }

  suspend(card: string, suspend: boolean, nowMs: number): void {
    this.lib.studySuspend(card, suspend, nowMs);
  }

  /**
   * Puts the star on a card or takes it off (flow 6, Review A1): a star or unstar event in the
   * review history, so it syncs; when the card comes back is not changed.
   */
  star(card: string, starred: boolean, nowMs: number): void {
    this.lib.studyStar(card, starred, nowMs);
  }

  bury(card: string, nowMs: number): void {
    this.lib.studyBury(card, nowMs);
  }

  summary(deck: string, sinceMs: number): StudySummary {
    const s = this.lib.studySummary(deck, sinceMs);
    return {
      cards: Number(s.cards),
      ratings: Number(s.ratings),
      ms: Number(s.ms),
      rightPercent: Number(s.rightPercent),
      byRating: nums(s.byRating)
    };
  }

  stats(deck: string, days: number, nowMs: number): StudyStats {
    const s = this.lib.studyStats(deck, days, nowMs);
    return {
      heatmap: nums(s.heatmap),
      heatmapStart: s.heatmapStart ?? '',
      rightPerDay: nums(s.rightPerDay),
      againPerDay: nums(s.againPerDay),
      months: s.months ?? [],
      retention: nums(s.retention),
      retentionPeriod: optNum(s.retentionPeriod),
      targetRetention: Number(s.targetRetention),
      forecast: nums(s.forecast),
      stability: nums(s.stability),
      difficulty: nums(s.difficulty),
      ratingsPeriod: Number(s.ratingsPeriod),
      ratingsPerDay: Number(s.ratingsPerDay),
      msPerCard: Number(s.msPerCard),
      minutesPerDay: Number(s.minutesPerDay),
      streak: Number(s.streak),
      bestStreak: Number(s.bestStreak),
      totalCards: Number(s.totalCards),
      newCards: Number(s.newCards),
      learningCards: Number(s.learningCards),
      youngCards: Number(s.youngCards),
      matureCards: Number(s.matureCards),
      suspendedCards: Number(s.suspendedCards)
    };
  }

  /** The preset trained last on the user's own reviews, if any. */
  trainedPreset(): StudyPreset | undefined {
    let best: StudyPreset | undefined = undefined;
    for (const p of this.lib.studyPresets()) {
      const at = Number(p.trainedAtMs);
      if (at > 0 && optNum(p.errorBefore) !== null && optNum(p.errorAfter) !== null &&
        (best === undefined || at > Number(best.trainedAtMs))) {
        best = p;
      }
    }
    return best;
  }

  // Cards from handwriting (LRN-06, LRN-07)

  makeInkCard(card: NewInkCard, questionPng: Uint8Array | null, answerPng: Uint8Array | null): MadeCard {
    return normMade(this.lib.makeInkCard(card, questionPng, answerPng));
  }

  /** Takes a card that was just made out of its deck file again (Undo, #185). */
  removeCard(deckFile: string, block: string): boolean {
    return this.lib.removeCard(deckFile, block);
  }

  defaultDeckFile(notebook: string): string {
    return this.lib.defaultDeckFile(notebook);
  }

  updateInkCard(deckFile: string, block: string): void {
    this.lib.updateInkCard(deckFile, block);
  }

  pageCardMarks(notebook: string, page: string): PageCardMark[] {
    return this.lib.pageCardMarks(notebook, page).map((m: PageCardMark): PageCardMark => {
      return { deckFile: m.deckFile, block: m.block, side: m.side, bbox: nums(m.bbox) };
    });
  }

  makeOcclusionCard(card: NewOcclusionCard, png: Uint8Array | null): MadeCard {
    return normMade(this.lib.makeOcclusionCard(card, png));
  }

  pageTapeMasks(notebook: string, page: string, area: number[]): OcclusionMask[] {
    return this.lib.pageTapeMasks(notebook, page, area).map((m: OcclusionMask) => normMask(m));
  }

  occlusionFromTape(notebook: string, page: string, deckFile: string): MadeCard {
    return normMade(this.lib.occlusionFromTape(notebook, page, deckFile, null));
  }

  // Quizzes (LRN-08)

  quizFromDeck(deck: string, options: QuizOptions, nowMs: number): Quiz {
    return normQuiz(this.lib.quizFromDeck(deck, options, nowMs));
  }

  quizFromFile(path: string, options: QuizOptions): Quiz {
    return normQuiz(this.lib.quizFromFile(path, options));
  }

  quizFinish(quiz: string, answers: QuizAnswer[], countsAsReview: boolean, nowMs: number): QuizResult {
    return normResult(this.lib.quizFinish(quiz, answers, countsAsReview, nowMs));
  }

  quizResults(quiz: string): QuizResult[] {
    return this.lib.quizResults(quiz).map((r: QuizResult) => normResult(r));
  }

  quizHtml(quiz: Quiz, lang: string): string {
    return this.lib.quizHtml(quiz, lang);
  }

  // The study timer and focus mode (LRN-09, LRN-10)

  timerSettings(): TimerSettings {
    const t = this.lib.timerSettings();
    return {
      focusMin: Number(t.focusMin),
      shortMin: Number(t.shortMin),
      longMin: Number(t.longMin),
      longEvery: Number(t.longEvery),
      autoContinue: t.autoContinue === true,
      dailyLine: t.dailyLine === true
    };
  }

  timer(nowMs: number): TimerState {
    return normTimer(this.lib.timer(nowMs));
  }

  timerStart(phase: string, subject: string, nowMs: number): TimerState {
    return normTimer(this.lib.timerStart(phase, subject, nowMs));
  }

  timerPause(nowMs: number): TimerState {
    return normTimer(this.lib.timerPause(nowMs));
  }

  timerResume(nowMs: number): TimerState {
    return normTimer(this.lib.timerResume(nowMs));
  }

  timerStop(nowMs: number): StudySession | null {
    const s = this.lib.timerStop(nowMs);
    return s === undefined || s === null ? null : normSession(s);
  }

  timerSkip(nowMs: number): TimerState {
    return normTimer(this.lib.timerSkip(nowMs));
  }

  timerTick(nowMs: number): TimerTick {
    const t = this.lib.timerTick(nowMs);
    return { state: normTimer(t.state), ended: optStr(t.ended) };
  }

  timerStats(days: number, nowMs: number): TimerStats {
    const t = this.lib.timerStats(days, nowMs);
    return {
      minutesPerDay: nums(t.minutesPerDay),
      subjects: (t.subjects ?? []).map((x: SubjectTime): SubjectTime => {
        return { subject: x.subject, minutes: Number(x.minutes), blocks: Number(x.blocks) };
      }),
      minutes: Number(t.minutes),
      blocks: Number(t.blocks)
    };
  }

  focusBegin(nowMs: number): void {
    this.lib.focusBegin(null, nowMs);
  }

  focusEnd(): FocusRecord | null {
    return normFocus(this.lib.focusEnd());
  }

  focusStatus(): FocusRecord | null {
    return normFocus(this.lib.focusStatus());
  }
}
