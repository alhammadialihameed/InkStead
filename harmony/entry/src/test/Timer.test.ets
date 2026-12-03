// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { StubLibrary } from '../main/ets/core/StubCore';
import { Study, timerVisible } from '../main/ets/study/StudyCore';
import { clockText, subjectName, timerSeconds, timerShown, timerStartAllowed, TimerPrefs } from '../main/ets/study/StudyTimer';

const NOW = new Date(2027, 2, 15, 10, 0).getTime();
const MIN = 60000;

export default function timerTest() {
  describe('Timer', () => {
    it('runsAFocusBlockAndItsBreak', 0, () => {
      const study = new Study(new StubLibrary());
      expect(timerVisible(study.timer(NOW))).assertFalse();
      const s = study.timerStart('focus', 'Courses/Biology.ink', NOW);
      expect(s.running).assertTrue();
      expect(s.block).assertEqual(1);
      expect(s.durationMs).assertEqual(25 * MIN);
      expect(timerSeconds(s, NOW + 1500, NOW)).assertEqual(25 * 60 - 1);
      const paused = study.timerPause(NOW + 5 * MIN);
      expect(paused.remainingMs).assertEqual(20 * MIN);
      expect(timerSeconds(paused, NOW + 9 * MIN, NOW + 5 * MIN)).assertEqual(20 * 60);
      const resumed = study.timerResume(NOW + 10 * MIN);
      expect(resumed.endsAtMs).assertEqual(NOW + 30 * MIN);
      expect(study.timerTick(NOW + 29 * MIN).ended).assertNull();
      const tick = study.timerTick(NOW + 30 * MIN);
      expect(tick.ended).assertEqual('focus');
      expect(tick.state.running).assertFalse();
      expect(tick.state.next).assertEqual('short-break');
      expect(timerVisible(tick.state)).assertTrue();
      const stats = study.timerStats(7, NOW);
      expect(stats.minutes).assertEqual(25);
      expect(stats.subjects[0].subject).assertEqual('Courses/Biology.ink');
      expect(stats.minutesPerDay.length).assertEqual(7);
    });

    it('stopsSkipsAndCountsUp', 0, () => {
      const study = new Study(new StubLibrary());
      study.timerStart('focus', '', NOW);
      // Less than a minute is not a session.
      expect(study.timerStop(NOW + 30000)).assertNull();
      study.timerStart('focus', 'Words.md', NOW);
      expect(study.timerStop(NOW + 12 * MIN)?.minutes).assertEqual(12);
      expect(study.timerSkip(NOW).next).assertEqual('focus');
      const w = study.timerStart('stopwatch', '', NOW);
      expect(timerSeconds(w, NOW + 65000, NOW)).assertEqual(65);
      expect(study.timerStop(NOW + 3 * MIN)?.kind).assertEqual('stopwatch');
      expect(study.focusStatus()).assertNull();
      study.focusBegin(NOW);
      expect(study.focusStatus()?.sinceMs).assertEqual(NOW);
      expect(study.focusEnd()?.dndBefore).assertNull();
      expect(study.focusStatus()).assertNull();
    });

    it('readsTheSettingsAndNames', 0, () => {
      expect(TimerPrefs.parse(TimerPrefs.AUTO_CONTINUE, 'true')).assertTrue();
      expect(TimerPrefs.parse(TimerPrefs.AUTO_CONTINUE, null)).assertFalse();
      // The end sound is on unless it was turned off.
      expect(TimerPrefs.parse(TimerPrefs.END_SOUND, undefined)).assertTrue();
      expect(TimerPrefs.parse(TimerPrefs.END_SOUND, '"off"')).assertFalse();
      expect(TimerPrefs.json(TimerPrefs.END_SOUND, true)).assertEqual('"on"');
      expect(TimerPrefs.json(TimerPrefs.FOCUS_WITH_TIMER, false)).assertEqual('false');
      expect(clockText(65)).assertEqual('1:05');
      expect(clockText(3725)).assertEqual('1:02:05');
      expect(subjectName('Courses/Biology.ink')).assertEqual('Biology');
      expect(subjectName('Words.md')).assertEqual('Words');
      expect(subjectName('')).assertEqual('');
    });

    it('anotherLibrarysTimerIsNotShown', 0, () => {
      const study = new Study(new StubLibrary());
      const running = study.timerStart('focus', 'Courses/Biology.ink', NOW);
      expect(timerShown(running, 'lib-a', 'lib-a').subject).assertEqual('Courses/Biology.ink');
      // After a switch to library B, A's state isn't shown, also not its subject.
      expect(timerShown(running, 'lib-a', 'lib-b').running).assertFalse();
      expect(timerShown(running, 'lib-a', 'lib-b').subject).assertEqual('');
      // When the library can't be read, nothing is shown.
      expect(timerShown(running, '', '').running).assertFalse();
    });

    it('aStartNeverTakesASubjectFromAnotherLibrary', 0, () => {
      const inB = (path: string): boolean => path === 'Courses/Chemistry.ink';
      // A's subject, shown before the switch: refused in B, also if B has a note at that path.
      expect(timerStartAllowed('Courses/Biology.ink', 'lib-a', 'lib-b', inB)).assertFalse();
      expect(timerStartAllowed('Courses/Chemistry.ink', 'lib-a', 'lib-b', inB)).assertFalse();
      // B's own subject, and no subject, start.
      expect(timerStartAllowed('Courses/Chemistry.ink', 'lib-b', 'lib-b', inB)).assertTrue();
      expect(timerStartAllowed('', 'lib-a', 'lib-b', inB)).assertTrue();
      // A path that isn't an item in the open library.
      expect(timerStartAllowed('Courses/Biology.ink', 'lib-b', 'lib-b', inB)).assertFalse();
    });
  });
}
