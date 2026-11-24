// SPDX-License-Identifier: GPL-3.0-or-later

import {
  AskCardTokens,
  AssistantMessagesTokens,
  AudioPlayerTokens,
  NoteViewsPanelTokens,
  RecognitionResultTokens,
  RecordingBarTokens,
  TranscriptTokens
} from '../ElementTokens';
import { ThemeColors } from '../Tokens';

// Group 8, Recording and assistant: the colors of each element, straight from its element tokens. The
// components pick from these.

/** The colors of Recording bar (design/elements/recording-bar.json), one per element token. Pure, for the tests. */
export class InkRecordingBarLook {
  capsule: string = '';
  capsuleEdge: string = '';
  dot: string = '';
  time: string = '';
  paused: string = '';
  pausedEdge: string = '';
  pausedIcon: string = '';
  card: string = '';
  cardEdge: string = '';
  title: string = '';
  label: string = '';
  track: string = '';
  recorded: string = '';
  mark: string = '';
  markNumber: string = '';
  button: string = '';
  buttonLabel: string = '';
  stop: string = '';
  stopIcon: string = '';
  live: string = '';
  tentative: string = '';
  disabled: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkRecordingBarLook {
    const look = new InkRecordingBarLook();
    look.capsule = RecordingBarTokens.capsule(c);
    look.capsuleEdge = RecordingBarTokens.capsuleEdge(c);
    look.dot = RecordingBarTokens.dot(c);
    look.time = RecordingBarTokens.time(c);
    look.paused = RecordingBarTokens.paused(c);
    look.pausedEdge = RecordingBarTokens.pausedEdge(c);
    look.pausedIcon = RecordingBarTokens.pausedIcon(c);
    look.card = RecordingBarTokens.card(c);
    look.cardEdge = RecordingBarTokens.cardEdge(c);
    look.title = RecordingBarTokens.title(c);
    look.label = RecordingBarTokens.label(c);
    look.track = RecordingBarTokens.track(c);
    look.recorded = RecordingBarTokens.recorded(c);
    look.mark = RecordingBarTokens.mark(c);
    look.markNumber = RecordingBarTokens.markNumber(c);
    look.button = RecordingBarTokens.button(c);
    look.buttonLabel = RecordingBarTokens.buttonLabel(c);
    look.stop = RecordingBarTokens.stop(c);
    look.stopIcon = RecordingBarTokens.stopIcon(c);
    look.live = RecordingBarTokens.live(c);
    look.tentative = RecordingBarTokens.tentative(c);
    look.disabled = RecordingBarTokens.disabled(c);
    look.focus = RecordingBarTokens.focus(c);
    return look;
  }
}

/** The colors of Audio player (design/elements/audio-player.json), one per element token. Pure, for the tests. */
export class InkAudioPlayerLook {
  bar: string = '';
  edge: string = '';
  title: string = '';
  icon: string = '';
  play: string = '';
  playIcon: string = '';
  played: string = '';
  wave: string = '';
  head: string = '';
  mark: string = '';
  markNumber: string = '';
  time: string = '';
  speedEdge: string = '';
  progress: string = '';
  progressTrack: string = '';
  line: string = '';
  lineMark: string = '';
  lineText: string = '';
  otherLine: string = '';
  highlight: string = '';
  disabled: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkAudioPlayerLook {
    const look = new InkAudioPlayerLook();
    look.bar = AudioPlayerTokens.bar(c);
    look.edge = AudioPlayerTokens.edge(c);
    look.title = AudioPlayerTokens.title(c);
    look.icon = AudioPlayerTokens.icon(c);
    look.play = AudioPlayerTokens.play(c);
    look.playIcon = AudioPlayerTokens.playIcon(c);
    look.played = AudioPlayerTokens.played(c);
    look.wave = AudioPlayerTokens.wave(c);
    look.head = AudioPlayerTokens.head(c);
    look.mark = AudioPlayerTokens.mark(c);
    look.markNumber = AudioPlayerTokens.markNumber(c);
    look.time = AudioPlayerTokens.time(c);
    look.speedEdge = AudioPlayerTokens.speedEdge(c);
    look.progress = AudioPlayerTokens.progress(c);
    look.progressTrack = AudioPlayerTokens.progressTrack(c);
    look.line = AudioPlayerTokens.line(c);
    look.lineMark = AudioPlayerTokens.lineMark(c);
    look.lineText = AudioPlayerTokens.lineText(c);
    look.otherLine = AudioPlayerTokens.otherLine(c);
    look.highlight = AudioPlayerTokens.highlight(c);
    look.disabled = AudioPlayerTokens.disabled(c);
    look.focus = AudioPlayerTokens.focus(c);
    return look;
  }
}

/** The colors of Transcript (design/elements/transcript.json), one per element token. Pure, for the tests. */
export class InkTranscriptLook {
  speaker: string = '';
  time: string = '';
  text: string = '';
  mark: string = '';
  markNumber: string = '';
  current: string = '';
  currentEdge: string = '';
  currentText: string = '';
  word: string = '';
  wordText: string = '';
  match: string = '';
  matchLine: string = '';
  matchRing: string = '';
  card: string = '';
  cardText: string = '';
  cardDetail: string = '';
  progress: string = '';
  cardAction: string = '';
  field: string = '';
  fieldEdge: string = '';
  save: string = '';
  saveLabel: string = '';
  cancel: string = '';
  highlight: string = '';
  disabledFill: string = '';
  disabled: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkTranscriptLook {
    const look = new InkTranscriptLook();
    look.speaker = TranscriptTokens.speaker(c);
    look.time = TranscriptTokens.time(c);
    look.text = TranscriptTokens.text(c);
    look.mark = TranscriptTokens.mark(c);
    look.markNumber = TranscriptTokens.markNumber(c);
    look.current = TranscriptTokens.current(c);
    look.currentEdge = TranscriptTokens.currentEdge(c);
    look.currentText = TranscriptTokens.currentText(c);
    look.word = TranscriptTokens.word(c);
    look.wordText = TranscriptTokens.wordText(c);
    look.match = TranscriptTokens.match(c);
    look.matchLine = TranscriptTokens.matchLine(c);
    look.matchRing = TranscriptTokens.matchRing(c);
    look.card = TranscriptTokens.card(c);
    look.cardText = TranscriptTokens.cardText(c);
    look.cardDetail = TranscriptTokens.cardDetail(c);
    look.progress = TranscriptTokens.progress(c);
    look.cardAction = TranscriptTokens.cardAction(c);
    look.field = TranscriptTokens.field(c);
    look.fieldEdge = TranscriptTokens.fieldEdge(c);
    look.save = TranscriptTokens.save(c);
    look.saveLabel = TranscriptTokens.saveLabel(c);
    look.cancel = TranscriptTokens.cancel(c);
    look.highlight = TranscriptTokens.highlight(c);
    look.disabledFill = TranscriptTokens.disabledFill(c);
    look.disabled = TranscriptTokens.disabled(c);
    look.focus = TranscriptTokens.focus(c);
    return look;
  }
}

/** The colors of Assistant messages (design/elements/assistant-messages.json), one per element token. Pure, for the tests. */
export class InkAssistantMessagesLook {
  mine: string = '';
  mineText: string = '';
  answer: string = '';
  answerEdge: string = '';
  text: string = '';
  meta: string = '';
  source: string = '';
  sourceFill: string = '';
  play: string = '';
  playIcon: string = '';
  wave: string = '';
  played: string = '';
  photoEdge: string = '';
  badge: string = '';
  badgeFill: string = '';
  action: string = '';
  highlight: string = '';
  disabled: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkAssistantMessagesLook {
    const look = new InkAssistantMessagesLook();
    look.mine = AssistantMessagesTokens.mine(c);
    look.mineText = AssistantMessagesTokens.mineText(c);
    look.answer = AssistantMessagesTokens.answer(c);
    look.answerEdge = AssistantMessagesTokens.answerEdge(c);
    look.text = AssistantMessagesTokens.text(c);
    look.meta = AssistantMessagesTokens.meta(c);
    look.source = AssistantMessagesTokens.source(c);
    look.sourceFill = AssistantMessagesTokens.sourceFill(c);
    look.play = AssistantMessagesTokens.play(c);
    look.playIcon = AssistantMessagesTokens.playIcon(c);
    look.wave = AssistantMessagesTokens.wave(c);
    look.played = AssistantMessagesTokens.played(c);
    look.photoEdge = AssistantMessagesTokens.photoEdge(c);
    look.badge = AssistantMessagesTokens.badge(c);
    look.badgeFill = AssistantMessagesTokens.badgeFill(c);
    look.action = AssistantMessagesTokens.action(c);
    look.highlight = AssistantMessagesTokens.highlight(c);
    look.disabled = AssistantMessagesTokens.disabled(c);
    look.focus = AssistantMessagesTokens.focus(c);
    return look;
  }
}

/** The colors of Recognition result (design/elements/recognition-result.json), one per element token. Pure, for the tests. */
export class InkRecognitionResultLook {
  card: string = '';
  edge: string = '';
  title: string = '';
  text: string = '';
  unsure: string = '';
  hint: string = '';
  altEdge: string = '';
  altLabel: string = '';
  picked: string = '';
  pickedEdge: string = '';
  pickedLabel: string = '';
  insert: string = '';
  insertLabel: string = '';
  action: string = '';
  highlight: string = '';
  disabledFill: string = '';
  disabled: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkRecognitionResultLook {
    const look = new InkRecognitionResultLook();
    look.card = RecognitionResultTokens.card(c);
    look.edge = RecognitionResultTokens.edge(c);
    look.title = RecognitionResultTokens.title(c);
    look.text = RecognitionResultTokens.text(c);
    look.unsure = RecognitionResultTokens.unsure(c);
    look.hint = RecognitionResultTokens.hint(c);
    look.altEdge = RecognitionResultTokens.altEdge(c);
    look.altLabel = RecognitionResultTokens.altLabel(c);
    look.picked = RecognitionResultTokens.picked(c);
    look.pickedEdge = RecognitionResultTokens.pickedEdge(c);
    look.pickedLabel = RecognitionResultTokens.pickedLabel(c);
    look.insert = RecognitionResultTokens.insert(c);
    look.insertLabel = RecognitionResultTokens.insertLabel(c);
    look.action = RecognitionResultTokens.action(c);
    look.highlight = RecognitionResultTokens.highlight(c);
    look.disabledFill = RecognitionResultTokens.disabledFill(c);
    look.disabled = RecognitionResultTokens.disabled(c);
    look.focus = RecognitionResultTokens.focus(c);
    return look;
  }
}

/** The colors of Ask card (design/elements/ask-card.json), one per element token. Pure, for the tests. */
export class InkAskCardLook {
  card: string = '';
  edge: string = '';
  title: string = '';
  chipEdge: string = '';
  chipLabel: string = '';
  field: string = '';
  fieldEdge: string = '';
  placeholder: string = '';
  value: string = '';
  send: string = '';
  sendIcon: string = '';
  meta: string = '';
  answer: string = '';
  caret: string = '';
  source: string = '';
  primary: string = '';
  primaryLabel: string = '';
  action: string = '';
  highlight: string = '';
  sendDisabled: string = '';
  sendDisabledIcon: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkAskCardLook {
    const look = new InkAskCardLook();
    look.card = AskCardTokens.card(c);
    look.edge = AskCardTokens.edge(c);
    look.title = AskCardTokens.title(c);
    look.chipEdge = AskCardTokens.chipEdge(c);
    look.chipLabel = AskCardTokens.chipLabel(c);
    look.field = AskCardTokens.field(c);
    look.fieldEdge = AskCardTokens.fieldEdge(c);
    look.placeholder = AskCardTokens.placeholder(c);
    look.value = AskCardTokens.value(c);
    look.send = AskCardTokens.send(c);
    look.sendIcon = AskCardTokens.sendIcon(c);
    look.meta = AskCardTokens.meta(c);
    look.answer = AskCardTokens.answer(c);
    look.caret = AskCardTokens.caret(c);
    look.source = AskCardTokens.source(c);
    look.primary = AskCardTokens.primary(c);
    look.primaryLabel = AskCardTokens.primaryLabel(c);
    look.action = AskCardTokens.action(c);
    look.highlight = AskCardTokens.highlight(c);
    look.sendDisabled = AskCardTokens.sendDisabled(c);
    look.sendDisabledIcon = AskCardTokens.sendDisabledIcon(c);
    look.focus = AskCardTokens.focus(c);
    return look;
  }
}

/** The colors of Note views panel (design/elements/note-views-panel.json), one per element token. Pure, for the tests. */
export class InkNoteViewsPanelLook {
  pane: string = '';
  edge: string = '';
  title: string = '';
  tab: string = '';
  tabSelected: string = '';
  tabMark: string = '';
  tabSelectedLabel: string = '';
  text: string = '';
  meta: string = '';
  source: string = '';
  sourceFill: string = '';
  checkEdge: string = '';
  check: string = '';
  checkIcon: string = '';
  rule: string = '';
  node: string = '';
  nodeEdge: string = '';
  link: string = '';
  stale: string = '';
  staleIcon: string = '';
  staleText: string = '';
  chosen: string = '';
  field: string = '';
  fieldEdge: string = '';
  placeholder: string = '';
  primary: string = '';
  primaryLabel: string = '';
  action: string = '';
  highlight: string = '';
  disabled: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkNoteViewsPanelLook {
    const look = new InkNoteViewsPanelLook();
    look.pane = NoteViewsPanelTokens.pane(c);
    look.edge = NoteViewsPanelTokens.edge(c);
    look.title = NoteViewsPanelTokens.title(c);
    look.tab = NoteViewsPanelTokens.tab(c);
    look.tabSelected = NoteViewsPanelTokens.tabSelected(c);
    look.tabMark = NoteViewsPanelTokens.tabMark(c);
    look.tabSelectedLabel = NoteViewsPanelTokens.tabSelectedLabel(c);
    look.text = NoteViewsPanelTokens.text(c);
    look.meta = NoteViewsPanelTokens.meta(c);
    look.source = NoteViewsPanelTokens.source(c);
    look.sourceFill = NoteViewsPanelTokens.sourceFill(c);
    look.checkEdge = NoteViewsPanelTokens.checkEdge(c);
    look.check = NoteViewsPanelTokens.check(c);
    look.checkIcon = NoteViewsPanelTokens.checkIcon(c);
    look.rule = NoteViewsPanelTokens.rule(c);
    look.node = NoteViewsPanelTokens.node(c);
    look.nodeEdge = NoteViewsPanelTokens.nodeEdge(c);
    look.link = NoteViewsPanelTokens.link(c);
    look.stale = NoteViewsPanelTokens.stale(c);
    look.staleIcon = NoteViewsPanelTokens.staleIcon(c);
    look.staleText = NoteViewsPanelTokens.staleText(c);
    look.chosen = NoteViewsPanelTokens.chosen(c);
    look.field = NoteViewsPanelTokens.field(c);
    look.fieldEdge = NoteViewsPanelTokens.fieldEdge(c);
    look.placeholder = NoteViewsPanelTokens.placeholder(c);
    look.primary = NoteViewsPanelTokens.primary(c);
    look.primaryLabel = NoteViewsPanelTokens.primaryLabel(c);
    look.action = NoteViewsPanelTokens.action(c);
    look.highlight = NoteViewsPanelTokens.highlight(c);
    look.disabled = NoteViewsPanelTokens.disabled(c);
    look.focus = NoteViewsPanelTokens.focus(c);
    return look;
  }
}
