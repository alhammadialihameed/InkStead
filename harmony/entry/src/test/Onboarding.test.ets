// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import {
  canSkip,
  panelAtEnd,
  panelOnRight,
  parseHand,
  parseSeen,
  popoverSide,
  stepCount,
  stepNumber,
  TipSession,
  Tips,
  TipStore
} from '../main/ets/common/Onboarding';

class MemoryTips implements TipStore {
  on: boolean = true;
  seen: string = '';

  readOn(): boolean {
    return this.on;
  }

  writeOn(on: boolean): void {
    this.on = on;
  }

  readSeen(): string {
    return this.seen;
  }

  writeSeen(seen: string): void {
    this.seen = seen;
  }

  seenAt: string = '';

  readSeenAt(): string {
    return this.seenAt;
  }

  writeSeenAt(seenAt: string): void {
    this.seenAt = seenAt;
  }
}

/** Flow 11: the writing hand, the first run's steps and the contextual tips. */
export default function onboardingTest() {
  describe('Onboarding', () => {
    it('writingHandNotSetKeepsTheOldLayout', 0, () => {
      expect(parseHand('left')).assertEqual('left');
      expect(parseHand('')).assertEqual('');
      expect(parseHand('up')).assertEqual('');
      expect(panelOnRight('', false)).assertFalse();
      expect(panelOnRight('', true)).assertTrue();
      expect(panelAtEnd('', false)).assertFalse();
      expect(panelAtEnd('', true)).assertFalse();
      expect(popoverSide('')).assertEqual('center');
    });

    it('whatOpensBesideThePageMovesAwayFromTheHand', 0, () => {
      expect(panelOnRight('right', true)).assertFalse();
      expect(panelAtEnd('right', true)).assertTrue();
      expect(popoverSide('right')).assertEqual('left');
      expect(panelOnRight('left', false)).assertTrue();
      expect(panelAtEnd('left', false)).assertTrue();
      expect(panelAtEnd('left', true)).assertFalse();
      expect(popoverSide('left')).assertEqual('right');
    });

    it('stepLabelsAndSkips', 0, () => {
      expect(stepNumber('welcome')).assertEqual(1);
      expect(stepNumber('library')).assertEqual(1);
      expect(stepNumber('hand')).assertEqual(2);
      expect(stepNumber('sync')).assertEqual(3);
      expect(stepCount(true)).assertEqual(3);
      expect(stepCount(false)).assertEqual(2);
      expect(canSkip('library')).assertFalse();
      expect(canSkip('hand')).assertTrue();
      expect(canSkip('sync')).assertTrue();
    });

    it('atMostOneTipEachTimeTheAppOpens', 0, () => {
      const session = new TipSession();
      const tips = new Tips(new MemoryTips(), session);
      expect(tips.offer('twoFingerUndo')).assertTrue();
      tips.dismiss();
      expect(tips.offer('lassoDrag')).assertFalse();
      session.newOpen();
      expect(tips.offer('lassoDrag')).assertTrue();
    });

    it('aSeenTipNeverComesBackUntilReset', 0, () => {
      const store = new MemoryTips();
      const session = new TipSession();
      const tips = new Tips(store, session);
      expect(tips.offer('lassoDrag')).assertTrue();
      tips.dismiss();
      session.newOpen();
      expect(tips.offer('lassoDrag')).assertFalse();
      expect(parseSeen(store.seen).length).assertEqual(1);
      tips.reset();
      expect(tips.seen().length).assertEqual(0);
      expect(tips.offer('lassoDrag')).assertTrue();
    });

    it('tipsOffShowNothing', 0, () => {
      const store = new MemoryTips();
      const tips = new Tips(store, new TipSession());
      tips.setOn(false);
      expect(tips.offer('twoFingerUndo')).assertFalse();
      expect(store.on).assertFalse();
      tips.setOn(true);
      expect(tips.offer('twoFingerUndo')).assertTrue();
    });
  });
}
