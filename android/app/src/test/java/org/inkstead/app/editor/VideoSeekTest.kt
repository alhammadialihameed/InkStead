// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import android.media.MediaPlayer
import org.junit.Assert.assertEquals
import org.junit.Test

/** A tap on ink tied to a video plays it from that ink's time (#401, #405, #426). */
class VideoSeekTest {

    private class Recorder : VideoSeek.Player {
        val calls = ArrayList<String>()
        override fun seekTo(ms: Long, mode: Int) {
            calls += "seek $ms mode $mode"
        }
        override fun start() {
            calls += "start"
        }
    }

    @Test
    fun seeksToTheClosestFrameThenPlays() {
        val player = Recorder()
        VideoSeek.playFrom(player, 8_000)
        // The closest frame, not the keyframe before it; and it plays, also when it was paused.
        assertEquals(listOf("seek 8000 mode ${MediaPlayer.SEEK_CLOSEST}", "start"), player.calls)
    }
}
