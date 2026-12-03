// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { StubLibrary } from '../main/ets/core/StubCore';
import { LibrarySwitch } from '../main/ets/core/LibrarySwitch';
import { focusOff } from '../main/ets/study/FocusMode';
import { Study, timerVisible } from '../main/ets/study/StudyCore';
import { TimerState } from 'libinkstead_ohos.so';
import { emptyTimer } from '../main/ets/study/StubStudy';
import {
  clockText, librarySwitchFallback, subjectName, timerFocusStep, timerSeconds, timerShown, timerStartAllowed,
  TimerPrefs
} from '../main/ets/study/StudyTimer';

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

    it('focusModeBeginsOnlyOnceTheFocusBlockReallyRuns', 0, () => {
      const study = new Study(new StubLibrary());
      const running = study.timerStart('focus', '', NOW);
      expect(timerFocusStep(false, true, running)).assertEqual('begin');
      // The start failed, or didn't start a focus block.
      expect(timerFocusStep(false, true, undefined)).assertEqual('keep');
      expect(timerFocusStep(false, true, emptyTimer())).assertEqual('keep');
      // Without "focus with timer", or already the timer's.
      expect(timerFocusStep(false, false, running)).assertEqual('keep');
      expect(timerFocusStep(true, true, running)).assertEqual('keep');
    });

    it('focusModeThatTheTimerTurnedOnEndsWithIt', 0, () => {
      const study = new Study(new StubLibrary());
      const running = study.timerStart('focus', '', NOW);
      expect(timerFocusStep(true, false, study.timerPause(NOW + MIN))).assertEqual('keep');
      expect(timerFocusStep(true, false, undefined)).assertEqual('end');
      expect(timerFocusStep(true, false, emptyTimer())).assertEqual('end');
      // Skipped: the focus block no longer runs.
      const skipped: TimerState = study.timerSkip(NOW + 2 * MIN);
      expect(skipped.running).assertFalse();
      expect(timerFocusStep(true, false, skipped)).assertEqual('end');
      const onBreak: TimerState = study.timerStart('short-break', '', NOW + 3 * MIN);
      expect(timerFocusStep(true, false, onBreak)).assertEqual('end');
      // Focus mode that the person turned on alone stays.
      expect(timerFocusStep(false, false, undefined)).assertEqual('keep');
      expect(timerFocusStep(false, false, onBreak)).assertEqual('keep');
      expect(timerFocusStep(true, false, running)).assertEqual('keep');
    });

    it('anotherLibrarysTimerIsNotShown', 0, () => {
      const study = new Study(new StubLibrary());
      const running = study.timerStart('focus', 'Courses/Biology.ink', NOW);
      expect(timerShown(running, 'lib-a', 'lib-a').subject).assertEqual('Courses/Biology.ink');
      // After a switch to library B, A's state isn't shown, also not its subject.
      expect(timerShown(running, 'lib-a', 'lib-b').running).assertFalse();
      expect(timerShown(running, 'lib-a', 'lib-b').subject).assertEqual('');
      // When the open library's id can't be read, it's shown without its subject, so it can still be stopped.
      expect(timerShown(running, '', '').running).assertTrue();
      expect(timerShown(running, 'lib-a', '').running).assertTrue();
      expect(timerShown(running, 'lib-a', '').subject).assertEqual('');
      // A state read while the id couldn't be read isn't shown for a library whose id is known.
      expect(timerShown(running, '', 'lib-b').running).assertFalse();
    });

    it('theTimersFocusEndsInTheOldLibraryBeforeASwitch', 0, () => {
      // What the app's library is, as the hook sees it.
      let current = 'lib-a';
      const endedIn: string[] = [];
      LibrarySwitch.setBefore(() => {
        endedIn.push(current);
      });
      LibrarySwitch.run(true, () => {
        current = 'lib-b';
      });
      expect(endedIn.join()).assertEqual('lib-a');
      expect(current).assertEqual('lib-b');
      // The same library again: nothing ends.
      LibrarySwitch.run(false, () => {
      });
      expect(endedIn.join()).assertEqual('lib-a');
      // A failing hook never stops the switch.
      LibrarySwitch.setBefore(() => {
        throw new Error('CANARY-TEXT');
      });
      LibrarySwitch.run(true, () => {
        current = 'lib-c';
      });
      expect(current).assertEqual('lib-c');
      // Only the timer's own focus mode ends; focus the person turned on alone stays (REM-18).
      expect(timerFocusStep(true, false, undefined)).assertEqual('end');
      expect(timerFocusStep(false, false, undefined)).assertEqual('keep');
      LibrarySwitch.setBefore(() => {
      });
    });

    it('turningFocusOffAlwaysLetsTheRemindersGo', 0, () => {
      let released = 0;
      // The old library's focus record can't be ended: the reminders still go.
      expect(focusOff(() => {
        throw new Error('CANARY-TEXT focusEnd failed');
      }, () => {
        released++;
      })).assertFalse();
      expect(released).assertEqual(1);
      // As usual: ended, and released.
      expect(focusOff(() => {
      }, () => {
        released++;
      })).assertTrue();
      expect(released).assertEqual(2);
      // A hook that didn't finish: libraryChanged ends the timer's focus mode itself.
      expect(librarySwitchFallback(false)).assertTrue();
      expect(librarySwitchFallback(true)).assertFalse();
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
