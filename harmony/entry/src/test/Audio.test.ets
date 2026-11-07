// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { RecordingEvent } from 'libinkstead_ohos.so';
import {
  defaultReplay,
  leadInMs,
  markNumbersBetween,
  markTimes,
  mmss,
  normalizeReplayMode,
  peakOf,
  shrinkBars,
  silentSpans,
  skipSilenceTarget,
  speedLabel,
  timeLinkLabel,
  TimeSpan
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

    it('findsSilentStretchesInTheWaveform', 0, () => {
      // 20 bars over 20 s: loud, 4 s quiet, loud, 0.5 s quiet (kept), loud.
      const bars: number[] = [0.8, 0.9, 0.01, 0.02, 0.01, 0.0, 0.7, 0.6, 0.02, 0.9, 0.5, 0.6, 0.7, 0.8, 0.9, 0.5, 0.6, 0.7,
        0.8, 0.9];
      const spans: TimeSpan[] = silentSpans(bars, 20000);
      expect(spans.length).assertEqual(1);
      expect(spans[0].fromMs).assertEqual(2250);
      expect(spans[0].toMs).assertEqual(5750);
      expect(skipSilenceTarget(spans, 3000)).assertEqual(5750);
      expect(skipSilenceTarget(spans, 1000)).assertEqual(-1);
      expect(skipSilenceTarget(spans, 5700)).assertEqual(-1);
      expect(silentSpans([], 1000).length).assertEqual(0);
      expect(silentSpans([0, 0, 0], 3000).length).assertEqual(0);
    });

    it('shrinksWaveformsToTheLoudestOfEachShare', 0, () => {
      expect(shrinkBars([0.1, 0.5, 0.2, 0.9], 2).join(',')).assertEqual('0.5,0.9');
      expect(shrinkBars([0.1, 0.5], 4).join(',')).assertEqual('0.1,0.5');
    });

    it('numbersMarksInTheOrderTheyHappened', 0, () => {
      const late: RecordingEvent = { atMs: 40000, kind: 'marker', detail: 'Exam' };
      const page: RecordingEvent = { atMs: 20000, kind: 'page', detail: 'p-1' };
      const early: RecordingEvent = { atMs: 10000, kind: 'marker', detail: '' };
      const events: RecordingEvent[] = [late, page, early];
      const times = markTimes(events);
      expect(times.join(',')).assertEqual('10000,40000');
      expect(markNumbersBetween(times, 0, 20000).join(',')).assertEqual('1');
      expect(markNumbersBetween(times, 20000, 99999999).join(',')).assertEqual('2');
      expect(markNumbersBetween(times, 41000, 50000).length).assertEqual(0);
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
