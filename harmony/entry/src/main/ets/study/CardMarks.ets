// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { CardMark } from 'libinkstead_ohos.so';
import { errorText } from '../core/CoreBridge';
import { deckTitle } from './StudyFormat';
import { plural, str, strArgs } from './StudyText';

// The card blocks of a note for the Markdown editor (LRN-03): which lines became cards, and the
// ones with a warning (no answer, or twice in the deck).

/** The note's card blocks; empty when the note has none or the core cannot read it. */
export function noteCardMarks(load: () => CardMark[]): CardMark[] {
  try {
    return load();
  } catch (e) {
    hilog.warn(0x0000, 'Inkstead', 'card marks failed: %{public}s', errorText(e));
    return [];
  }
}

/** The first line of a card block, trimmed, for the list. */
export function cardMarkLine(text: string, line: number): string {
  const lines = text.split('\n');
  const s = line >= 0 && line < lines.length ? lines[line].trim() : '';
  return s.length > 60 ? `${s.substring(0, 59)}…` : s;
}

export function hasWarning(marks: CardMark[]): boolean {
  return marks.some((m: CardMark) => m.warning !== null);
}

/** "Deck: biology / cell · 2 cards", or the warning. */
export function cardMarkInfo(context: common.Context, m: CardMark): string {
  if (m.warning === 'no-answer') {
    return str(context, $r('app.string.study_no_answer'));
  }
  if (m.warning === 'duplicate') {
    return str(context, $r('app.string.study_duplicate'));
  }
  const deck = strArgs(context, $r('app.string.study_deck_of'), [deckTitle(m.deck)]);
  return `${deck} · ${plural(context, $r('app.plural.study_card_count'), m.sides)}`;
}
