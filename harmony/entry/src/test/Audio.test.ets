// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import {
  defaultReplay,
  leadInMs,
  mmss,
  normalizeReplayMode,
  peakOf,
  speedLabel,
  timeLinkLabel
} from '../main/ets/audio/AudioModel';

export default function audioTest() {
  describe('AudioModel', () => {
    it('formatsTimesAsMmss', 0, () => {
      expect(mmss(0)).assertEqual('0:00');
      expect(mmss(999)).assertEqual('0:00');
      expect(mmss(15000)).assertEqual('0:15');
      expect(mmss(754120)).assertEqual('12:34');
      expect(mmss(754000)).assertEqual('12:34');
      expect(mmss(3600000)).assertEqual('1:00:00');
      expect(mmss(3723000)).assertEqual('1:02:03');
      expect(mmss(-500)).assertEqual('0:00');
    });

    it('formatsSpeedSteps', 0, () => {
      expect(speedLabel(1)).assertEqual('1×');
      expect(speedLabel(1.5)).assertEqual('1.5×');
      expect(speedLabel(2)).assertEqual('2×');
    });

    it('normalizesReplayModesAcrossCasings', 0, () => {
      expect(normalizeReplayMode('follow')).assertEqual('follow');
      expect(normalizeReplayMode('dimfuture')).assertEqual('dimfuture');
      expect(normalizeReplayMode('dimFuture')).assertEqual('dimfuture');
      expect(normalizeReplayMode('dim_future')).assertEqual('dimfuture');
      expect(normalizeReplayMode('buildUp')).assertEqual('buildup');
      expect(normalizeReplayMode('Build up')).assertEqual('buildup');
      expect(normalizeReplayMode('off')).assertEqual('off');
      expect(normalizeReplayMode('')).assertEqual('follow');
      expect(normalizeReplayMode('unknown')).assertEqual('follow');
    });

    it('givesTheDocumentedReplayDefaults', 0, () => {
      const r = defaultReplay();
      expect(r.mode).assertEqual('follow');
      expect(r.followPage).assertTrue();
      expect(r.futureOpacity).assertEqual(0.2);
      expect(r.highlightMs).assertEqual(3000);
      expect(r.showUntimestamped).assertTrue();
    });

    it('convertsTheTapLeadIn', 0, () => {
      expect(leadInMs(2)).assertEqual(2000);
      expect(leadInMs(0)).assertEqual(0);
      expect(leadInMs(10)).assertEqual(10000);
      expect(leadInMs(-3)).assertEqual(0);
    });

    it('labelsTimeLinksLikeTheTimeline', 0, () => {
      expect(timeLinkLabel(754120)).assertEqual('12:34');
      expect(timeLinkLabel(3723000)).assertEqual('1:02:03');
    });

    it('measuresThePeakOfPcmSamples', 0, () => {
      expect(peakOf(new Int16Array([0, 0, 0]))).assertEqual(0);
      expect(peakOf(new Int16Array([32767]))).assertEqual(32767 / 32768);
      expect(peakOf(new Int16Array([-32768, 16000]))).assertEqual(1);
      expect(peakOf(new Int16Array([8192, -8192]))).assertEqual(0.25);
    });
  });
}
