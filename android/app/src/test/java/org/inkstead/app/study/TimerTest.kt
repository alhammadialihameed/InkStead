// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.study

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class TimerTest {
    private val minute = 60_000L

    @Test
    fun aFocusBlockEndsIntoABreak() {
        val study = StubStudyLibrary()
        val started = study.timerStart("focus", "Courses/Biology.ink", 0)
        assertTrue(started.running)
        assertEquals(25 * minute, started.endsAtMs)
        assertEquals(1, started.block)
        assertNull(study.timerTick(10 * minute).second)
        assertEquals(15 * minute, study.timer(10 * minute).remainingMs)
        val (after, ended) = study.timerTick(26 * minute)
        assertEquals("focus", ended)
        assertFalse(after.running)
        assertEquals("short-break", after.next)
        assertTrue(after.visible)
        assertEquals(listOf(SubjectTimeInfo("Courses/Biology.ink", 25, 1)), study.timerStats(7, 26 * minute).subjects)
    }

    @Test
    fun pausingKeepsTheTimeLeft() {
        val study = StubStudyLibrary()
        study.timerStart("focus", "", 0)
        assertEquals(20 * minute, study.timerPause(5 * minute).remainingMs)
        val resumed = study.timerResume(30 * minute)
        assertEquals(50 * minute, resumed.endsAtMs)
        assertNull(study.timerTick(40 * minute).second)
    }

    @Test
    fun aStopwatchCountsUpAndShortSessionsDoNotCount() {
        val study = StubStudyLibrary()
        study.timerStart("stopwatch", "Biology", 0)
        assertEquals(3 * minute, study.timer(3 * minute).elapsedMs)
        study.timerPause(3 * minute)
        study.timerResume(10 * minute)
        assertEquals(5 * minute, study.timer(12 * minute).elapsedMs)
        assertEquals(5, study.timerStop(12 * minute)?.minutes)
        study.timerStart("focus", "", 20 * minute)
        assertNull(study.timerStop(20 * minute + 30_000))
        assertFalse(study.timer(21 * minute).visible)
    }

    @Test
    fun focusModeIsRecordedUntilItEnds() {
        val study = StubStudyLibrary()
        assertNull(study.focusStatus())
        study.focusBegin(1, 5)
        assertEquals(FocusRecordInfo(5, 1), study.focusStatus())
        assertEquals(FocusRecordInfo(5, 1), study.focusEnd())
        assertNull(study.focusStatus())
    }

    @Test
    fun theTimeShownRoundsUpAndPausesStill() {
        val running = TimerStateInfo("focus", running = true, endsAtMs = 10 * minute, durationMs = 25 * minute)
        assertEquals(600L, StudyTimer.seconds(running, 0))
        assertEquals(1L, StudyTimer.seconds(running, 10 * minute - 400))
        assertEquals(0L, StudyTimer.seconds(running, 11 * minute))
        val paused = running.copy(paused = true, remainingMs = 90_000)
        assertEquals(90L, StudyTimer.seconds(paused, 5 * minute))
        val stopwatch = TimerStateInfo("stopwatch", running = true, paused = true, elapsedMs = 125_000)
        assertEquals(125L, StudyTimer.seconds(stopwatch, 0))
    }

    @Test
    fun subjectsAreShownByName() {
        assertEquals("Biology", StudyTimer.subjectName("Courses/Biology.ink"))
        assertEquals("Notes", StudyTimer.subjectName("Notes.md"))
        assertEquals("cell", StudyTimer.subjectName("cell"))
        assertEquals("", StudyTimer.subjectName(""))
    }
}
