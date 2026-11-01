// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { QuizQuestion } from 'libinkstead_ohos.so';
import { StubLibrary } from '../main/ets/core/StubCore';
import { answerText, isDeckQuiz, QUIZ_KINDS, QuizModel, RIGHT, UNCHECKED, WRONG } from '../main/ets/study/QuizModel';
import { checkQuizAnswer, defaultQuizOptions, Study } from '../main/ets/study/StudyCore';

const NOW = new Date(2027, 2, 15, 10, 0).getTime();

function question(kind: string): QuizQuestion {
  return {
    id: 'q', kind: kind, prompt: 'P', options: ['a', 'b', 'c'], correct: [1], statement: null, accepted: ['ATP'],
    left: ['x', 'y'], right: ['Y', 'X'], pairOf: [1, 0], cards: ['c_1', 'c_2'], imageAnswer: false
  };
}

export default function quizTest() {
  describe('Quiz', () => {
    it('checksTypedAnswers', 0, () => {
      expect(checkQuizAnswer('  atp ', ['ATP'])).assertEqual('right');
      expect(checkQuizAnswer('nucleos', ['nucleus'])).assertEqual('almost');
      expect(checkQuizAnswer('nucleuss', ['nucleus'])).assertEqual('almost');
      expect(checkQuizAnswer('cell', ['nucleus'])).assertEqual('wrong');
      expect(checkQuizAnswer('', ['x'])).assertEqual('wrong');
      // Short answers must be exact.
      expect(checkQuizAnswer('atq', ['ATP'])).assertEqual('wrong');
      expect(defaultQuizOptions().count).assertEqual(10);
      expect(QUIZ_KINDS.indexOf('write')).assertEqual(-1);
    });

    it('answersADeckQuizAndCountsItAsReview', 0, () => {
      const study = new Study(new StubLibrary());
      const o = defaultQuizOptions();
      o.kinds = ['type'];
      const quiz = study.quizFromDeck('biology', o, NOW);
      expect(isDeckQuiz(quiz)).assertTrue();
      expect(quiz.questions.length).assertEqual(2);
      const m = new QuizModel(study, quiz, true, NOW);
      expect(m.remaining(NOW)).assertEqual(-1);
      m.typed = 'atp';
      m.check();
      expect(m.checked).assertEqual(RIGHT);
      m.next(NOW);
      expect(m.checked).assertEqual(UNCHECKED);
      m.typed = 'In the nucleos';
      m.check();
      expect(m.almost).assertTrue();
      m.finish(false);
      expect(m.checked).assertEqual(WRONG);
      m.next(NOW);
      expect(m.finished).assertTrue();
      expect(m.result?.score).assertEqual(1);
      expect(m.result?.of).assertEqual(2);
      // Both cards were rated, so they left today's queue.
      expect(study.queue('biology', 0, NOW).cards.length).assertEqual(1);
      m.practiceMistakes();
      expect(m.quiz.questions.length).assertEqual(1);
      expect(m.finished).assertFalse();
      expect(m.answers.length).assertEqual(0);
    });

    it('choiceTrueFalseAndMatch', 0, () => {
      const study = new Study(new StubLibrary());
      const m = new QuizModel(study, {
        source: 'Quizzes/Bio.md', title: 'Bio', timeLimit: 60,
        questions: [question('choice'), question('true-false'), question('match')]
      }, true, NOW);
      expect(m.remaining(NOW + 15000)).assertEqual(45);
      m.choose(1);
      expect(m.checked).assertEqual(RIGHT);
      m.choose(2);
      expect(m.chosen).assertEqual(1);
      m.next(NOW);
      m.choose(0);
      expect(m.checked).assertEqual(WRONG);
      m.next(NOW);
      expect(m.pairs.join(',')).assertEqual('-1,-1');
      m.pickedLeft = 0;
      m.pairWith(1);
      m.pickedLeft = 1;
      m.pairWith(1);
      // A right item goes with one left item at a time.
      expect(m.pairs.join(',')).assertEqual('-1,1');
      m.pickedLeft = 0;
      m.pairWith(0);
      expect(m.pairs.join(',')).assertEqual('0,1');
      m.check();
      expect(m.checked).assertEqual(WRONG);
      expect(m.answers[2].cards.join(',')).assertEqual('c_1,c_2');
      m.next(NOW + 61000);
      expect(m.finished).assertTrue();
      // A quiz file does not rate cards.
      expect(study.queue('', 0, NOW).cards.length).assertEqual(4);
    });

    it('describesTheRightAnswers', 0, () => {
      expect(answerText(question('choice'), 'True', 'False')).assertEqual('b');
      expect(answerText(question('true-false'), 'True', 'False')).assertEqual('False');
      expect(answerText(question('match'), 'True', 'False')).assertEqual('x → X\ny → Y');
      expect(answerText(question('type'), 'True', 'False')).assertEqual('ATP');
    });
  });
}
