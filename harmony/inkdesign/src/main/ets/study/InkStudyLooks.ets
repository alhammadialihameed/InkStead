// SPDX-License-Identifier: GPL-3.0-or-later

import {
  CardMarkTokens,
  DeckTileTokens,
  FlashcardTokens,
  QuizTokens,
  ReviewButtonsTokens,
  StreakTokens,
  StudyStatisticsTokens,
  StudyTimerTokens,
  TaskRowTokens,
  WritingPadTokens
} from '../ElementTokens';
import { ThemeColors } from '../Tokens';

// Group 7, Study and tasks: the colors of each element, straight from its element tokens. The components
// pick from these.

/** The colors of Flashcard (design/elements/flashcard.json), one per element token. Pure, for the tests. */
export class InkFlashcardLook {
  face: string = '';
  edge: string = '';
  label: string = '';
  text: string = '';
  ink: string = '';
  rule: string = '';
  gapEdge: string = '';
  gapFill: string = '';
  gapText: string = '';
  segment: string = '';
  segmentDone: string = '';
  count: string = '';
  field: string = '';
  fieldEdge: string = '';
  fieldLabel: string = '';
  placeholder: string = '';
  side: string = '';
  addFill: string = '';
  addLabel: string = '';
  disabledFill: string = '';
  disabledLabel: string = '';
  typeFill: string = '';
  typeEdge: string = '';
  typeTitle: string = '';
  typeLine: string = '';
  typeChosenFill: string = '';
  typeChosenEdge: string = '';
  typeChosenText: string = '';
  checkFill: string = '';
  check: string = '';
  tickEdge: string = '';
  edit: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkFlashcardLook {
    const look = new InkFlashcardLook();
    look.face = FlashcardTokens.face(c);
    look.edge = FlashcardTokens.edge(c);
    look.label = FlashcardTokens.label(c);
    look.text = FlashcardTokens.text(c);
    look.ink = FlashcardTokens.ink(c);
    look.rule = FlashcardTokens.rule(c);
    look.gapEdge = FlashcardTokens.gapEdge(c);
    look.gapFill = FlashcardTokens.gapFill(c);
    look.gapText = FlashcardTokens.gapText(c);
    look.segment = FlashcardTokens.segment(c);
    look.segmentDone = FlashcardTokens.segmentDone(c);
    look.count = FlashcardTokens.count(c);
    look.field = FlashcardTokens.field(c);
    look.fieldEdge = FlashcardTokens.fieldEdge(c);
    look.fieldLabel = FlashcardTokens.fieldLabel(c);
    look.placeholder = FlashcardTokens.placeholder(c);
    look.side = FlashcardTokens.side(c);
    look.addFill = FlashcardTokens.addFill(c);
    look.addLabel = FlashcardTokens.addLabel(c);
    look.disabledFill = FlashcardTokens.disabledFill(c);
    look.disabledLabel = FlashcardTokens.disabledLabel(c);
    look.typeFill = FlashcardTokens.typeFill(c);
    look.typeEdge = FlashcardTokens.typeEdge(c);
    look.typeTitle = FlashcardTokens.typeTitle(c);
    look.typeLine = FlashcardTokens.typeLine(c);
    look.typeChosenFill = FlashcardTokens.typeChosenFill(c);
    look.typeChosenEdge = FlashcardTokens.typeChosenEdge(c);
    look.typeChosenText = FlashcardTokens.typeChosenText(c);
    look.checkFill = FlashcardTokens.checkFill(c);
    look.check = FlashcardTokens.check(c);
    look.tickEdge = FlashcardTokens.tickEdge(c);
    look.edit = FlashcardTokens.edit(c);
    look.focus = FlashcardTokens.focus(c);
    return look;
  }
}

/** The colors of Review buttons (design/elements/review-buttons.json), one per element token. Pure, for the tests. */
export class InkReviewButtonsLook {
  fill: string = '';
  edge: string = '';
  label: string = '';
  interval: string = '';
  mainFill: string = '';
  mainLabel: string = '';
  disabledFill: string = '';
  disabledEdge: string = '';
  disabledLabel: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkReviewButtonsLook {
    const look = new InkReviewButtonsLook();
    look.fill = ReviewButtonsTokens.fill(c);
    look.edge = ReviewButtonsTokens.edge(c);
    look.label = ReviewButtonsTokens.label(c);
    look.interval = ReviewButtonsTokens.interval(c);
    look.mainFill = ReviewButtonsTokens.mainFill(c);
    look.mainLabel = ReviewButtonsTokens.mainLabel(c);
    look.disabledFill = ReviewButtonsTokens.disabledFill(c);
    look.disabledEdge = ReviewButtonsTokens.disabledEdge(c);
    look.disabledLabel = ReviewButtonsTokens.disabledLabel(c);
    look.focus = ReviewButtonsTokens.focus(c);
    return look;
  }
}

/** The colors of Study statistics (design/elements/study-statistics.json), one per element token. Pure, for the tests. */
export class InkStudyStatisticsLook {
  card: string = '';
  cardEdge: string = '';
  title: string = '';
  summary: string = '';
  legend: string = '';
  grid: string = '';
  axisLabel: string = '';
  right: string = '';
  again: string = '';
  hard: string = '';
  good: string = '';
  easy: string = '';
  todayBand: string = '';
  todayMark: string = '';
  target: string = '';
  dayNone: string = '';
  dayStudied: string = '';
  empty: string = '';

  static of(c: ThemeColors): InkStudyStatisticsLook {
    const look = new InkStudyStatisticsLook();
    look.card = StudyStatisticsTokens.card(c);
    look.cardEdge = StudyStatisticsTokens.cardEdge(c);
    look.title = StudyStatisticsTokens.title(c);
    look.summary = StudyStatisticsTokens.summary(c);
    look.legend = StudyStatisticsTokens.legend(c);
    look.grid = StudyStatisticsTokens.grid(c);
    look.axisLabel = StudyStatisticsTokens.axisLabel(c);
    look.right = StudyStatisticsTokens.right(c);
    look.again = StudyStatisticsTokens.again(c);
    look.hard = StudyStatisticsTokens.hard(c);
    look.good = StudyStatisticsTokens.good(c);
    look.easy = StudyStatisticsTokens.easy(c);
    look.todayBand = StudyStatisticsTokens.todayBand(c);
    look.todayMark = StudyStatisticsTokens.todayMark(c);
    look.target = StudyStatisticsTokens.target(c);
    look.dayNone = StudyStatisticsTokens.dayNone(c);
    look.dayStudied = StudyStatisticsTokens.dayStudied(c);
    look.empty = StudyStatisticsTokens.empty(c);
    return look;
  }
}

/** The colors of Streak (design/elements/streak.json), one per element token. Pure, for the tests. */
export class InkStreakLook {
  count: string = '';
  note: string = '';
  dayEdge: string = '';
  dayFill: string = '';
  check: string = '';
  todayRing: string = '';
  dayLetter: string = '';
  todayLetter: string = '';
  pillFill: string = '';
  pillText: string = '';

  static of(c: ThemeColors): InkStreakLook {
    const look = new InkStreakLook();
    look.count = StreakTokens.count(c);
    look.note = StreakTokens.note(c);
    look.dayEdge = StreakTokens.dayEdge(c);
    look.dayFill = StreakTokens.dayFill(c);
    look.check = StreakTokens.check(c);
    look.todayRing = StreakTokens.todayRing(c);
    look.dayLetter = StreakTokens.dayLetter(c);
    look.todayLetter = StreakTokens.todayLetter(c);
    look.pillFill = StreakTokens.pillFill(c);
    look.pillText = StreakTokens.pillText(c);
    return look;
  }
}

/** The colors of Study timer (design/elements/study-timer.json), one per element token. Pure, for the tests. */
export class InkStudyTimerLook {
  track: string = '';
  progress: string = '';
  breakColor: string = '';
  time: string = '';
  label: string = '';
  chipEdge: string = '';
  chipText: string = '';
  chosenFill: string = '';
  chosenEdge: string = '';
  chosenText: string = '';
  action: string = '';
  stop: string = '';
  disabled: string = '';
  pillFill: string = '';
  pillEdge: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkStudyTimerLook {
    const look = new InkStudyTimerLook();
    look.track = StudyTimerTokens.track(c);
    look.progress = StudyTimerTokens.progress(c);
    look.breakColor = StudyTimerTokens.breakColor(c);
    look.time = StudyTimerTokens.time(c);
    look.label = StudyTimerTokens.label(c);
    look.chipEdge = StudyTimerTokens.chipEdge(c);
    look.chipText = StudyTimerTokens.chipText(c);
    look.chosenFill = StudyTimerTokens.chosenFill(c);
    look.chosenEdge = StudyTimerTokens.chosenEdge(c);
    look.chosenText = StudyTimerTokens.chosenText(c);
    look.action = StudyTimerTokens.action(c);
    look.stop = StudyTimerTokens.stop(c);
    look.disabled = StudyTimerTokens.disabled(c);
    look.pillFill = StudyTimerTokens.pillFill(c);
    look.pillEdge = StudyTimerTokens.pillEdge(c);
    look.focus = StudyTimerTokens.focus(c);
    return look;
  }
}

/** The colors of Deck tile (design/elements/deck-tile.json), one per element token. Pure, for the tests. */
export class InkDeckTileLook {
  card: string = '';
  cardBack: string = '';
  edge: string = '';
  nameColor: string = '';
  meta: string = '';
  newColor: string = '';
  learning: string = '';
  due: string = '';
  addEdge: string = '';
  add: string = '';
  disabled: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkDeckTileLook {
    const look = new InkDeckTileLook();
    look.card = DeckTileTokens.card(c);
    look.cardBack = DeckTileTokens.cardBack(c);
    look.edge = DeckTileTokens.edge(c);
    look.nameColor = DeckTileTokens.nameColor(c);
    look.meta = DeckTileTokens.meta(c);
    look.newColor = DeckTileTokens.newColor(c);
    look.learning = DeckTileTokens.learning(c);
    look.due = DeckTileTokens.due(c);
    look.addEdge = DeckTileTokens.addEdge(c);
    look.add = DeckTileTokens.add(c);
    look.disabled = DeckTileTokens.disabled(c);
    look.focus = DeckTileTokens.focus(c);
    return look;
  }
}

/** The colors of Quiz (design/elements/quiz.json), one per element token. Pure, for the tests. */
export class InkQuizLook {
  segment: string = '';
  segmentDone: string = '';
  count: string = '';
  question: string = '';
  optionFill: string = '';
  optionEdge: string = '';
  optionText: string = '';
  optionKey: string = '';
  rightFill: string = '';
  rightEdge: string = '';
  rightMark: string = '';
  wrongFill: string = '';
  wrongEdge: string = '';
  wrongMark: string = '';
  reason: string = '';
  nextFill: string = '';
  nextLabel: string = '';
  almostFill: string = '';
  almostText: string = '';
  almostMark: string = '';
  action: string = '';
  scoreTrack: string = '';
  scoreRing: string = '';
  scoreText: string = '';
  disabled: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkQuizLook {
    const look = new InkQuizLook();
    look.segment = QuizTokens.segment(c);
    look.segmentDone = QuizTokens.segmentDone(c);
    look.count = QuizTokens.count(c);
    look.question = QuizTokens.question(c);
    look.optionFill = QuizTokens.optionFill(c);
    look.optionEdge = QuizTokens.optionEdge(c);
    look.optionText = QuizTokens.optionText(c);
    look.optionKey = QuizTokens.optionKey(c);
    look.rightFill = QuizTokens.rightFill(c);
    look.rightEdge = QuizTokens.rightEdge(c);
    look.rightMark = QuizTokens.rightMark(c);
    look.wrongFill = QuizTokens.wrongFill(c);
    look.wrongEdge = QuizTokens.wrongEdge(c);
    look.wrongMark = QuizTokens.wrongMark(c);
    look.reason = QuizTokens.reason(c);
    look.nextFill = QuizTokens.nextFill(c);
    look.nextLabel = QuizTokens.nextLabel(c);
    look.almostFill = QuizTokens.almostFill(c);
    look.almostText = QuizTokens.almostText(c);
    look.almostMark = QuizTokens.almostMark(c);
    look.action = QuizTokens.action(c);
    look.scoreTrack = QuizTokens.scoreTrack(c);
    look.scoreRing = QuizTokens.scoreRing(c);
    look.scoreText = QuizTokens.scoreText(c);
    look.disabled = QuizTokens.disabled(c);
    look.focus = QuizTokens.focus(c);
    return look;
  }
}

/** The colors of Card mark (design/elements/card-mark.json), one per element token. Pure, for the tests. */
export class InkCardMarkLook {
  fill: string = '';
  icon: string = '';
  fillUntinted: string = '';
  iconUntinted: string = '';
  ring: string = '';
  ringUntinted: string = '';
  focus: string = '';
  focusUntinted: string = '';
  panel: string = '';
  panelEdge: string = '';
  title: string = '';
  text: string = '';
  action: string = '';
  actionDisabled: string = '';

  static of(c: ThemeColors): InkCardMarkLook {
    const look = new InkCardMarkLook();
    look.fill = CardMarkTokens.fill(c);
    look.icon = CardMarkTokens.icon(c);
    look.fillUntinted = CardMarkTokens.fillUntinted(c);
    look.iconUntinted = CardMarkTokens.iconUntinted(c);
    look.ring = CardMarkTokens.ring(c);
    look.ringUntinted = CardMarkTokens.ringUntinted(c);
    look.focus = CardMarkTokens.focus(c);
    look.focusUntinted = CardMarkTokens.focusUntinted(c);
    look.panel = CardMarkTokens.panel(c);
    look.panelEdge = CardMarkTokens.panelEdge(c);
    look.title = CardMarkTokens.title(c);
    look.text = CardMarkTokens.text(c);
    look.action = CardMarkTokens.action(c);
    look.actionDisabled = CardMarkTokens.actionDisabled(c);
    return look;
  }
}

/** The colors of Writing pad (design/elements/writing-pad.json), one per element token. Pure, for the tests. */
export class InkWritingPadLook {
  paper: string = '';
  edge: string = '';
  line: string = '';
  ink: string = '';
  placeholder: string = '';
  title: string = '';
  note: string = '';
  clear: string = '';
  disabled: string = '';
  focus: string = '';
  meter: string = '';
  meterTrack: string = '';

  static of(c: ThemeColors): InkWritingPadLook {
    const look = new InkWritingPadLook();
    look.paper = WritingPadTokens.paper(c);
    look.edge = WritingPadTokens.edge(c);
    look.line = WritingPadTokens.line(c);
    look.ink = WritingPadTokens.ink(c);
    look.placeholder = WritingPadTokens.placeholder(c);
    look.title = WritingPadTokens.title(c);
    look.note = WritingPadTokens.note(c);
    look.clear = WritingPadTokens.clear(c);
    look.disabled = WritingPadTokens.disabled(c);
    look.focus = WritingPadTokens.focus(c);
    look.meter = WritingPadTokens.meter(c);
    look.meterTrack = WritingPadTokens.meterTrack(c);
    return look;
  }
}

/** The colors of Task row (design/elements/task-row.json), one per element token. Pure, for the tests. */
export class InkTaskRowLook {
  boxEdge: string = '';
  boxOn: string = '';
  check: string = '';
  title: string = '';
  titleDone: string = '';
  meta: string = '';
  overdue: string = '';
  priority: string = '';
  tag: string = '';
  inkPaper: string = '';
  ink: string = '';
  lineFill: string = '';
  handle: string = '';
  divider: string = '';
  disabled: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkTaskRowLook {
    const look = new InkTaskRowLook();
    look.boxEdge = TaskRowTokens.boxEdge(c);
    look.boxOn = TaskRowTokens.boxOn(c);
    look.check = TaskRowTokens.check(c);
    look.title = TaskRowTokens.title(c);
    look.titleDone = TaskRowTokens.titleDone(c);
    look.meta = TaskRowTokens.meta(c);
    look.overdue = TaskRowTokens.overdue(c);
    look.priority = TaskRowTokens.priority(c);
    look.tag = TaskRowTokens.tag(c);
    look.inkPaper = TaskRowTokens.inkPaper(c);
    look.ink = TaskRowTokens.ink(c);
    look.lineFill = TaskRowTokens.lineFill(c);
    look.handle = TaskRowTokens.handle(c);
    look.divider = TaskRowTokens.divider(c);
    look.disabled = TaskRowTokens.disabled(c);
    look.focus = TaskRowTokens.focus(c);
    return look;
  }
}
