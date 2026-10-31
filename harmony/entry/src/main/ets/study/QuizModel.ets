// SPDX-License-Identifier: GPL-3.0-or-later

import { Quiz, QuizAnswer, QuizQuestion, QuizResult } from 'libinkstead_ohos.so';
import { checkQuizAnswer, Study } from './StudyCore';

/** The question kinds offered on HarmonyOS. "Write" needs a handwriting check the app does not have. */
export const QUIZ_KINDS: string[] = ['choice', 'true-false', 'type', 'match'];

/** Verdicts of a question: not checked yet, wrong, right. */
export const UNCHECKED: number = -1;
export const WRONG: number = 0;
export const RIGHT: number = 1;

/** A quiz from a deck has 'deck:<deck>' as its source. */
export function isDeckQuiz(quiz: Quiz): boolean {
  return quiz.source.startsWith('deck:');
}

/** The right answer of a question as text, for the list of mistakes. */
export function answerText(q: QuizQuestion, trueLabel: string, falseLabel: string): string {
  switch (q.kind) {
    case 'choice':
      return q.correct.filter((i: number) => i >= 0 && i < q.options.length).map((i: number) => q.options[i]).join(', ');
    case 'true-false':
      return q.correct.length > 0 && q.correct[0] === 0 ? trueLabel : falseLabel;
    case 'match':
      return q.left.map((l: string, i: number) => {
        const j = i < q.pairOf.length ? q.pairOf[i] : -1;
        return `${l} → ${j >= 0 && j < q.right.length ? q.right[j] : ''}`;
      }).join('\n');
    default:
      return q.accepted.join(' | ');
  }
}

/**
 * One quiz being answered (LRN-08). A written answer from a quiz file is graded by the one who
 * wrote it, after the answer is shown. No UI, so it runs in the unit tests against the stub.
 */
@Observed
export class QuizModel {
  quiz: Quiz;
  readonly countsAsReview: boolean;
  readonly startMs: number;
  index: number = 0;
  answers: QuizAnswer[] = [];
  checked: number = UNCHECKED;
  chosen: number = -1;
  typed: string = '';
  almost: boolean = false;
  /** A written answer whose answer is shown, waiting for the user's own verdict. */
  revealed: boolean = false;
  /** Match: pairs[i] is the right item paired with left item i, or -1. */
  pairs: number[] = [];
  pickedLeft: number = -1;
  result: QuizResult | undefined = undefined;
  finished: boolean = false;
  private study: Study;

  constructor(study: Study, quiz: Quiz, countsAsReview: boolean, nowMs: number) {
    this.study = study;
    this.quiz = quiz;
    this.countsAsReview = countsAsReview;
    this.startMs = nowMs;
    this.resetPairs();
  }

  question(): QuizQuestion | undefined {
    return this.index < this.quiz.questions.length ? this.quiz.questions[this.index] : undefined;
  }

  /** Seconds left, or -1 without a time limit. */
  remaining(nowMs: number): number {
    if (this.quiz.timeLimit <= 0) {
      return -1;
    }
    return Math.max(0, this.quiz.timeLimit - Math.floor((nowMs - this.startMs) / 1000));
  }

  private resetPairs(): void {
    const q = this.question();
    this.pairs = q === undefined ? [] : q.left.map(() => -1);
    this.pickedLeft = -1;
  }

  choose(i: number): void {
    if (this.checked !== UNCHECKED) {
      return;
    }
    this.chosen = i;
    this.check();
  }

  /** Match: a tap on a right item pairs it with the left item picked before. */
  pairWith(j: number): void {
    const i = this.pickedLeft;
    if (i < 0 || this.checked !== UNCHECKED) {
      return;
    }
    this.pairs = this.pairs.map((v: number, k: number) => k === i ? j : (v === j ? -1 : v));
    this.pickedLeft = -1;
  }

  check(): void {
    const q = this.question();
    if (q === undefined || this.checked !== UNCHECKED) {
      return;
    }
    switch (q.kind) {
      case 'choice':
        if (this.chosen >= 0) {
          this.finish(q.correct.indexOf(this.chosen) >= 0);
        }
        break;
      case 'true-false':
        if (this.chosen >= 0) {
          this.finish(q.correct.length > 0 && q.correct[0] === this.chosen);
        }
        break;
      case 'match':
        this.finish(q.pairOf.every((j: number, i: number) => this.pairs[i] === j));
        break;
      case 'write':
        this.revealed = true;
        break;
      default: {
        const verdict = checkQuizAnswer(this.typed, q.accepted);
        if (verdict === 'right') {
          this.finish(true);
        } else if (verdict === 'almost') {
          this.almost = true;
        } else {
          this.finish(false);
        }
      }
    }
  }

  /** The verdict, also the user's own one ("Almost right: count it?", a written answer). */
  finish(right: boolean): void {
    const q = this.question();
    if (q === undefined) {
      return;
    }
    this.almost = false;
    this.revealed = false;
    this.checked = right ? RIGHT : WRONG;
    const answers = this.answers.slice();
    answers.push({ question: q.prompt, cards: q.kind === 'match' ? q.cards : [q.id], right: right });
    this.answers = answers;
  }

  next(nowMs: number): void {
    this.index++;
    this.checked = UNCHECKED;
    this.chosen = -1;
    this.typed = '';
    this.resetPairs();
    if (this.index >= this.quiz.questions.length || this.remaining(nowMs) === 0) {
      this.end(nowMs);
    }
  }

  /** Records the quiz with the core; with "Counts as review" a deck quiz rates its cards. */
  end(nowMs: number): void {
    if (this.finished) {
      return;
    }
    this.finished = true;
    this.index = this.quiz.questions.length;
    try {
      this.result = this.study.quizFinish(this.quiz.source, this.answers,
        this.countsAsReview && isDeckQuiz(this.quiz), nowMs);
    } catch (e) {
      this.result = undefined;
    }
  }

  rightCount(): number {
    return this.answers.filter((a: QuizAnswer) => a.right).length;
  }

  wrongAnswers(): QuizAnswer[] {
    return this.answers.filter((a: QuizAnswer) => !a.right);
  }

  /** A new round of the questions answered wrong, without a time limit. */
  practiceMistakes(): void {
    const wrong = this.wrongAnswers().map((a: QuizAnswer) => a.question);
    this.quiz = {
      source: this.quiz.source,
      title: this.quiz.title,
      questions: this.quiz.questions.filter((q: QuizQuestion) => wrong.indexOf(q.prompt) >= 0),
      timeLimit: 0
    };
    this.index = 0;
    this.answers = [];
    this.result = undefined;
    this.checked = UNCHECKED;
    this.chosen = -1;
    this.typed = '';
    this.finished = false;
    this.resetPairs();
  }
}
