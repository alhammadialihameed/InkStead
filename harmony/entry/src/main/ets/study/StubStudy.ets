// SPDX-License-Identifier: GPL-3.0-or-later

import {
  CardMark,
  CornellBlock,
  InkSelection,
  MadeCard,
  NewInkCard,
  NewOcclusionCard,
  OcclusionMask,
  FocusRecord,
  PageCardMark,
  Quiz,
  QuizAnswer,
  QuizOptions,
  QuizQuestion,
  QuizResult,
  CardStateInfo,
  CardSyntax,
  DeckCount,
  RatingPreview,
  StudyCard,
  StudyOverview,
  StudyPreset,
  StudyQueue,
  StudySession,
  StudyStats,
  StudySummary,
  SubjectTime,
  TimerSettings,
  TimerState,
  TimerStats,
  TimerTick,
  TrainReport
} from 'libinkstead_ohos.so';

const MINUTE_MS = 60000;
const DAY_MS = 86400000;

class StubRating {
  card: string;
  rating: number;
  atMs: number;

  constructor(card: string, rating: number, atMs: number) {
    this.card = card;
    this.rating = rating;
    this.atMs = atMs;
  }
}

function stubCard(id: string, path: string, line: number, deck: string, front: string, back: string,
  form: string): StudyCard {
  return {
    id: id,
    block: id,
    path: path,
    line: line,
    deck: deck,
    form: form,
    side: 0,
    front: form === 'cloze' ? front.replace('==membrane==', '[...]') : front,
    back: back,
    image: null,
    masks: [],
    mode: '',
    asked: 0,
    source: null
  };
}

function inDeck(card: StudyCard, deck: string): boolean {
  return deck.length === 0 || card.deck === deck || card.deck.startsWith(`${deck}/`);
}

function zeros(n: number): number[] {
  const out: number[] = [];
  for (let i = 0; i < n; i++) {
    out.push(0);
  }
  return out;
}

/** A timer that is not running. */
export function emptyTimer(): TimerState {
  return {
    phase: '',
    running: false,
    paused: false,
    endsAtMs: 0,
    remainingMs: 0,
    elapsedMs: 0,
    durationMs: 0,
    subject: '',
    block: 0,
    longEvery: 4,
    next: '',
    device: ''
  };
}

function copyTimer(t: TimerState): TimerState {
  return {
    phase: t.phase,
    running: t.running,
    paused: t.paused,
    endsAtMs: t.endsAtMs,
    remainingMs: t.remainingMs,
    elapsedMs: t.elapsedMs,
    durationMs: t.durationMs,
    subject: t.subject,
    block: t.block,
    longEvery: t.longEvery,
    next: t.next,
    device: t.device
  };
}

/**
 * The M7 study calls without the native core: a small sample deck kept in memory, so the study
 * screens work with the stub core and in the unit tests. A rating moves a card out of today's
 * queue; there is no real scheduler.
 */
export class StubStudy {
  private cards: StudyCard[] = [
    stubCard('c_1', 'Biology.md', 2, 'biology/cell', 'What does the mitochondrion make?', 'ATP', 'inline'),
    stubCard('c_2', 'Biology.md', 3, 'biology/cell', 'Where is the DNA of a cell?', 'In the nucleus', 'inline'),
    stubCard('c_3', 'Biology.md', 4, 'biology/cell', 'The cell\'s ==membrane== keeps it apart.',
      'The cell\'s ==membrane== keeps it apart.', 'cloze'),
    stubCard('c_4', 'Words.md', 2, 'dutch', 'de appel', 'the apple', 'inline')
  ];
  private rated: Map<string, number> = new Map<string, number>();
  private suspended: Set<string> = new Set<string>();
  private starred: Set<string> = new Set<string>();
  private ratings: StubRating[] = [];
  private pageMarks: PageCardMark[] = [];
  private results: QuizResult[] = [];
  private timerNow: TimerState = emptyTimer();
  private sessions: StudySession[] = [];
  private focus: FocusRecord | null = null;
  private made: number = 0;

  private waiting(deck: string): StudyCard[] {
    return this.cards.filter((c: StudyCard) => inDeck(c, deck) && !this.rated.has(c.id) &&
      !this.suspended.has(c.id));
  }

  cardMarks(path: string): CardMark[] {
    return this.cards.filter((c: StudyCard) => c.path === path).map((c: StudyCard): CardMark => {
      return {
        id: c.id,
        line: c.line,
        endLine: c.line,
        form: c.form,
        deck: c.deck,
        sides: 1,
        warning: null
      };
    });
  }

  cardYamlError(path: string): boolean {
    return false;
  }

  cardSyntax(): CardSyntax {
    return {
      deckTag: 'flashcards',
      inline: '::',
      inlineBoth: ':::',
      multi: '?',
      multiBoth: '??',
      clozeHighlight: true,
      clozeBraces: true,
      clozeBold: false,
      folderDecks: false
    };
  }

  writesSrComments(): boolean {
    return false;
  }

  studyOverview(nowMs: number): StudyOverview {
    const names: string[] = [];
    for (const c of this.cards) {
      const parent = c.deck.lastIndexOf('/') > 0 ? c.deck.substring(0, c.deck.lastIndexOf('/')) : '';
      for (const d of [c.deck, parent]) {
        if (d.length > 0 && names.indexOf(d) < 0) {
          names.push(d);
        }
      }
    }
    names.sort();
    const decks = names.map((d: string): DeckCount => {
      return {
        deck: d,
        name: d.substring(d.lastIndexOf('/') + 1),
        depth: d.split('/').length - 1,
        new: this.waiting(d).length,
        learning: 0,
        due: 0,
        total: this.cards.filter((c: StudyCard) => inDeck(c, d)).length,
        preset: 'Default'
      };
    });
    return {
      decks: decks,
      streak: this.ratings.length === 0 ? 0 : 1,
      bestStreak: 1,
      studiedToday: this.ratings.length,
      dailyGoal: 20,
      nextDueMs: this.rated.size === 0 ? null : nowMs + DAY_MS
    };
  }

  studyQueue(deck: string, extraNew: number, nowMs: number): StudyQueue {
    const w = this.waiting(deck);
    return {
      cards: w,
      new: w.length,
      learning: 0,
      due: 0,
      nextDueMs: w.length === 0 && this.rated.size > 0 ? nowMs + DAY_MS : null
    };
  }

  studyPractice(deck: string, count: number, nowMs: number): StudyCard[] {
    return this.cards.filter((c: StudyCard) => inDeck(c, deck)).slice(0, count);
  }

  studyPreview(card: string, nowMs: number): RatingPreview[] {
    const steps: number[] = [MINUTE_MS, 6 * MINUTE_MS, 10 * MINUTE_MS, 4 * DAY_MS];
    return steps.map((ms: number, i: number): RatingPreview => {
      return { rating: i + 1, dueMs: nowMs + ms, intervalMs: ms };
    });
  }

  studyCardState(card: string, nowMs: number): CardStateInfo {
    const at = this.rated.get(card);
    return {
      phase: at === undefined ? 'new' : 'review',
      step: 0,
      stability: null,
      difficulty: null,
      dueMs: at === undefined ? nowMs : at + DAY_MS,
      lastMs: at === undefined ? null : at,
      ratings: this.ratings.filter((r: StubRating) => r.card === card).length,
      lapses: 0,
      suspended: this.suspended.has(card),
      buriedUntilMs: null,
      starred: this.starred.has(card)
    };
  }

  studyRate(card: string, rating: number, ms: number, nowMs: number): CardStateInfo {
    this.rated.set(card, nowMs);
    this.ratings.push(new StubRating(card, rating, nowMs));
    return this.studyCardState(card, nowMs);
  }

  studyUndo(nowMs: number): string | null {
    const last = this.ratings.pop();
    if (last === undefined) {
      return null;
    }
    this.rated.delete(last.card);
    return last.card;
  }

  studySuspend(card: string, suspend: boolean, nowMs: number): void {
    if (suspend) {
      this.suspended.add(card);
    } else {
      this.suspended.delete(card);
    }
  }

  studyStar(card: string, starred: boolean, nowMs: number): void {
    if (starred) {
      this.starred.add(card);
    } else {
      this.starred.delete(card);
    }
  }

  studyBury(card: string, nowMs: number): void {
    this.suspended.add(card);
  }

  studyReset(card: string, nowMs: number): void {
    this.rated.delete(card);
  }

  studySpreadBacklog(deck: string, days: number, nowMs: number): number {
    return 0;
  }

  studySummary(deck: string, sinceMs: number): StudySummary {
    const mine = this.ratings.filter((r: StubRating) => r.atMs >= sinceMs);
    const by: number[] = [1, 2, 3, 4].map((n: number) => mine.filter((r: StubRating) => r.rating === n).length);
    const cards: string[] = [];
    for (const r of mine) {
      if (cards.indexOf(r.card) < 0) {
        cards.push(r.card);
      }
    }
    return {
      cards: cards.length,
      ratings: mine.length,
      ms: mine.length * 8000,
      rightPercent: mine.length === 0 ? 0 : Math.floor(100 * mine.filter((r: StubRating) => r.rating > 1).length /
        mine.length),
      byRating: by
    };
  }

  studyStats(deck: string, days: number, nowMs: number): StudyStats {
    const heatmap = zeros(365);
    heatmap[364] = this.ratings.length;
    const right = zeros(days);
    const again = zeros(days);
    if (days > 0) {
      right[days - 1] = this.ratings.filter((r: StubRating) => r.rating > 1).length;
      again[days - 1] = this.ratings.filter((r: StubRating) => r.rating === 1).length;
    }
    const forecast = zeros(30);
    forecast[1] = this.rated.size;
    const start = new Date(nowMs - 364 * DAY_MS);
    return {
      heatmap: heatmap,
      heatmapStart: `${start.getFullYear()}-${(start.getMonth() + 1).toString().padStart(2, '0')}-${start.getDate()
        .toString().padStart(2, '0')}`,
      rightPerDay: right,
      againPerDay: again,
      months: [],
      retention: [],
      retentionPeriod: null,
      targetRetention: 0.9,
      forecast: forecast,
      stability: zeros(9),
      difficulty: zeros(10),
      ratingsPeriod: this.ratings.length,
      ratingsPerDay: days > 0 ? this.ratings.length / days : 0,
      msPerCard: this.ratings.length === 0 ? 0 : 8000,
      minutesPerDay: 0,
      streak: this.ratings.length === 0 ? 0 : 1,
      bestStreak: 1,
      totalCards: this.cards.length,
      newCards: this.cards.length - this.rated.size,
      learningCards: 0,
      youngCards: this.rated.size,
      matureCards: 0,
      suspendedCards: this.suspended.size
    };
  }

  studyPresets(): StudyPreset[] {
    return [{
      name: 'Default',
      w: [],
      retention: 0.9,
      decks: [],
      newPerDay: 20,
      reviewsPerDay: 200,
      learningSteps: [1, 10],
      relearningSteps: [10],
      maxInterval: 36500,
      order: 'reviews-first',
      buttons: 4,
      autoTrain: true,
      trainedAtMs: 0,
      errorBefore: null,
      errorAfter: null
    }];
  }

  setStudyPreset(preset: StudyPreset): void {
  }

  removeStudyPreset(name: string): void {
  }

  studyTrainingDue(preset: string, nowMs: number): boolean {
    return false;
  }

  studyTrain(preset: string, nowMs: number): TrainReport {
    throw new Error('Training needs the native core.');
  }

  studyResetParameters(preset: string): void {
  }

  // Cards from handwriting (LRN-06, LRN-07): the stub keeps the marks it made, so the editor can
  // be tried without the core. Its cards have no pictures.

  private addCard(deckFile: string, front: string, back: string, form: string, source: InkSelection | null): MadeCard {
    this.made++;
    const id = `c_made${this.made}`;
    const deck = deckFile.substring(deckFile.lastIndexOf('/') + 1).replace(/\.md$/, '').toLowerCase();
    const card = stubCard(id, deckFile, this.made * 2, deck, front, back, form);
    card.source = source === null ? null : `${source.notebook}#${source.page}`;
    this.cards.push(card);
    return { deckFile: deckFile, block: id, line: this.made * 2 };
  }

  private mark(sel: InkSelection | null, deckFile: string, block: string, side: string): void {
    if (sel !== null && sel.bbox.length === 4) {
      this.pageMarks.push({ deckFile: deckFile, block: block, side: side, bbox: sel.bbox.slice() });
    }
  }

  makeInkCard(card: NewInkCard, questionPng: Uint8Array | null, answerPng: Uint8Array | null): MadeCard {
    const back = card.answer.kind === 'text' ? (card.answer.text ?? '') : 'Handwriting';
    const made = this.addCard(card.deckFile, card.question.text ?? 'Handwriting', back,
      card.bothWays ? 'inline-both' : 'inline', card.question.selection);
    this.mark(card.question.selection, card.deckFile, made.block, 'question');
    this.mark(card.answer.selection, card.deckFile, made.block, 'answer');
    return made;
  }

  /** Undo on the "Added to …" toast (#185): the card made last goes again. */
  removeCard(deckFile: string, block: string): boolean {
    const i = this.cards.findIndex((c: StudyCard) => c.id === block);
    if (i < 0) {
      return false;
    }
    this.cards.splice(i, 1);
    this.pageMarks = this.pageMarks.filter((m: PageCardMark) => m.block !== block);
    return true;
  }

  defaultDeckFile(notebook: string): string {
    const leaf = notebook.substring(notebook.lastIndexOf('/') + 1).replace(/\.ink$/, '');
    return `Flashcards/${leaf.length > 0 ? leaf : 'Cards'}.md`;
  }

  updateInkCard(deckFile: string, block: string): void {
  }

  pageCardMarks(notebook: string, page: string): PageCardMark[] {
    return this.pageMarks.filter((m: PageCardMark) => this.cards.some((c: StudyCard) => c.id === m.block &&
      c.source === `${notebook}#${page}`));
  }

  cornellCards(notebook: string, page: string, cue: number, summary: number): CornellBlock[] {
    return [];
  }

  makeOcclusionCard(card: NewOcclusionCard, png: Uint8Array | null): MadeCard {
    if (card.masks.length === 0) {
      throw new Error('An occlusion card needs at least one shape.');
    }
    const made = this.addCard(card.deckFile, '', '', 'occlusion', card.selection);
    this.mark(card.selection, card.deckFile, made.block, 'question');
    return made;
  }

  setOcclusionMasks(deckFile: string, block: string, masks: OcclusionMask[], mode: string): void {
  }

  pageTapeMasks(notebook: string, page: string, area: number[]): OcclusionMask[] {
    return [];
  }

  occlusionFromTape(notebook: string, page: string, deckFile: string, png: Uint8Array | null): MadeCard {
    throw new Error('Tape on a page becomes cards with the native core.');
  }

  // Quizzes (LRN-08): typed questions of the sample cards, without the core's choice and match
  // questions and distractors.

  quizFromDeck(deck: string, options: QuizOptions, nowMs: number): Quiz {
    const asked = this.cards.filter((c: StudyCard) => c.form !== 'cloze' && c.form !== 'occlusion' && inDeck(c, deck))
      .slice(0, options.count);
    const questions: QuizQuestion[] = options.kinds.indexOf('type') < 0 ? [] : asked.map((c: StudyCard): QuizQuestion => {
      return {
        id: c.id,
        kind: 'type',
        prompt: c.front,
        options: [],
        correct: [],
        statement: null,
        accepted: [c.back],
        left: [],
        right: [],
        pairOf: [],
        cards: [c.id],
        imageAnswer: false
      };
    });
    return { source: `deck:${deck}`, title: deck.length > 0 ? deck : 'All decks', questions: questions,
      timeLimit: options.timeLimit };
  }

  quizFromFile(path: string, options: QuizOptions): Quiz {
    throw new Error('Quiz files need the native core.');
  }

  quizFinish(quiz: string, answers: QuizAnswer[], countsAsReview: boolean, nowMs: number): QuizResult {
    if (countsAsReview) {
      for (const a of answers) {
        for (const c of a.cards) {
          this.studyRate(c, a.right ? 3 : 1, 0, nowMs);
        }
      }
    }
    const r: QuizResult = {
      quiz: quiz,
      tMs: nowMs,
      score: answers.filter((a: QuizAnswer) => a.right).length,
      of: answers.length,
      wrong: answers.filter((a: QuizAnswer) => !a.right).map((a: QuizAnswer) => a.question)
    };
    this.results.push(r);
    return r;
  }

  quizResults(quiz: string): QuizResult[] {
    return this.results.filter((r: QuizResult) => quiz.length === 0 || r.quiz === quiz);
  }

  quizHtml(quiz: Quiz, lang: string): string {
    throw new Error('Export needs the native core.');
  }

  // The study timer and focus mode (LRN-09, LRN-10), in memory with the default settings.

  timerSettings(): TimerSettings {
    return { focusMin: 25, shortMin: 5, longMin: 15, longEvery: 4, autoContinue: false, dailyLine: false };
  }

  private at(nowMs: number): TimerState {
    const t = copyTimer(this.timerNow);
    if (!t.running || t.paused) {
      return t;
    }
    if (t.phase === 'stopwatch') {
      // A stopwatch keeps its start (less the paused time) in endsAtMs.
      t.elapsedMs = nowMs - t.endsAtMs;
    } else {
      t.remainingMs = Math.max(0, t.endsAtMs - nowMs);
    }
    return t;
  }

  private minutesOf(phase: string): number {
    const s = this.timerSettings();
    return phase === 'short-break' ? s.shortMin : phase === 'long-break' ? s.longMin : s.focusMin;
  }

  private nextPhase(t: TimerState): string {
    if (t.phase !== 'focus') {
      return 'focus';
    }
    return t.block >= t.longEvery ? 'long-break' : 'short-break';
  }

  timer(nowMs: number): TimerState {
    return this.at(nowMs);
  }

  timerStart(phase: string, subject: string, nowMs: number): TimerState {
    const every = this.timerSettings().longEvery;
    const block = phase === 'focus' ? (this.timerNow.block >= every ? 1 : this.timerNow.block + 1) : this.timerNow.block;
    const ms = phase === 'stopwatch' ? 0 : this.minutesOf(phase) * MINUTE_MS;
    const t = emptyTimer();
    t.phase = phase;
    t.running = true;
    t.endsAtMs = phase === 'stopwatch' ? nowMs : nowMs + ms;
    t.remainingMs = ms;
    t.durationMs = ms;
    t.subject = subject;
    t.block = Math.max(1, block);
    t.longEvery = every;
    this.timerNow = t;
    return copyTimer(t);
  }

  timerPause(nowMs: number): TimerState {
    const t = this.at(nowMs);
    t.paused = true;
    this.timerNow = t;
    return copyTimer(t);
  }

  timerResume(nowMs: number): TimerState {
    const t = copyTimer(this.timerNow);
    t.paused = false;
    t.endsAtMs = t.phase === 'stopwatch' ? nowMs - t.elapsedMs : nowMs + t.remainingMs;
    this.timerNow = t;
    return copyTimer(t);
  }

  timerStop(nowMs: number): StudySession | null {
    const t = this.at(nowMs);
    this.timerNow = emptyTimer();
    const ms = t.phase === 'stopwatch' ? t.elapsedMs : t.durationMs - t.remainingMs;
    if (!t.running || t.phase.endsWith('break') || ms < MINUTE_MS) {
      return null;
    }
    const session: StudySession = {
      subject: t.subject,
      startMs: nowMs - ms,
      minutes: Math.floor(ms / MINUTE_MS),
      kind: t.phase === 'stopwatch' ? 'stopwatch' : 'focus'
    };
    this.sessions.push(session);
    return session;
  }

  timerSkip(nowMs: number): TimerState {
    const t = copyTimer(this.timerNow);
    t.next = this.nextPhase(t);
    t.running = false;
    t.paused = false;
    this.timerNow = t;
    return copyTimer(t);
  }

  timerTick(nowMs: number): TimerTick {
    const t = this.at(nowMs);
    if (!t.running || t.paused || t.phase === 'stopwatch' || t.endsAtMs > nowMs) {
      return { state: t, ended: null };
    }
    if (t.phase === 'focus') {
      this.sessions.push({ subject: t.subject, startMs: t.endsAtMs - t.durationMs, minutes: Math.floor(t.durationMs /
        MINUTE_MS), kind: 'focus' });
    }
    const ended = t.phase;
    t.running = false;
    t.remainingMs = 0;
    t.next = this.nextPhase(t);
    this.timerNow = t;
    return { state: copyTimer(t), ended: ended };
  }

  studySessions(): StudySession[] {
    return this.sessions.slice();
  }

  timerStats(days: number, nowMs: number): TimerStats {
    const subjects: SubjectTime[] = [];
    let minutes = 0;
    for (const s of this.sessions) {
      minutes += s.minutes;
      const found = subjects.find((x: SubjectTime) => x.subject === s.subject);
      if (found === undefined) {
        subjects.push({ subject: s.subject, minutes: s.minutes, blocks: 1 });
      } else {
        found.minutes += s.minutes;
        found.blocks++;
      }
    }
    const perDay = zeros(days);
    if (days > 0) {
      perDay[days - 1] = minutes;
    }
    return { minutesPerDay: perDay, subjects: subjects, minutes: minutes, blocks: this.sessions.length };
  }

  focusBegin(dndBefore: number | null, nowMs: number): void {
    this.focus = { sinceMs: nowMs, dndBefore: dndBefore };
  }

  focusEnd(): FocusRecord | null {
    const f = this.focus;
    this.focus = null;
    return f;
  }

  focusStatus(): FocusRecord | null {
    return this.focus;
  }
}
