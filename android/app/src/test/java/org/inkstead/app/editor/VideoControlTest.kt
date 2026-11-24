// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import android.media.MediaPlayer
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** What a tap, the app leaving the screen and a playback error do to a page video (#426). */
class VideoControlTest {

    /** Records what was asked of the player; a real MediaPlayer fails start() before it is prepared. */
    private class FakePlayer : VideoControl.Player {
        val calls = ArrayList<String>()
        override var isPlaying = false
        override fun start() {
            calls += "start"
            isPlaying = true
        }
        override fun pause() {
            calls += "pause"
            isPlaying = false
        }
        override fun seekTo(ms: Long, mode: Int) {
            calls += "seek $ms ${if (mode == MediaPlayer.SEEK_CLOSEST) "closest" else mode.toString()}"
        }
    }

    private val player = FakePlayer()
    private var errors = 0
    private val control = VideoControl(player, startAt = null) { errors++ }

    @Test
    fun aTapBeforeThePlayerIsPreparedStartsNothing() {
        control.tap()
        assertEquals(emptyList<String>(), player.calls)
        control.prepared()
        assertEquals(listOf("start"), player.calls)
    }

    @Test
    fun aTapPausesAndPlaysAgainOncePrepared() {
        control.prepared()
        control.tap()
        control.tap()
        assertEquals(listOf("start", "pause", "start"), player.calls)
    }

    @Test
    fun playingFromATimeBeforeItIsPreparedStartsThereOnPrepare() {
        control.playFrom(8_000)
        assertEquals(emptyList<String>(), player.calls)
        control.prepared()
        assertEquals(listOf("seek 8000 closest", "start"), player.calls)
    }

    @Test
    fun itStartsFromItsStartTime() {
        val c = VideoControl(player, startAt = 3_000) {}
        c.prepared()
        assertEquals(listOf("seek 3000 closest", "start"), player.calls)
    }

    @Test
    fun leavingTheScreenPausesIt() {
        control.prepared()
        control.stop()
        assertFalse(player.isPlaying)
        assertEquals(listOf("start", "pause"), player.calls)
    }

    @Test
    fun anErrorIsReportedOnceAndTheVideoIsLeftAlone() {
        control.prepared()
        control.failed()
        control.failed()
        control.tap()
        control.playFrom(1_000)
        assertEquals(1, errors)
        assertTrue(control.hasFailed)
        assertEquals(listOf("start"), player.calls)
    }
}
