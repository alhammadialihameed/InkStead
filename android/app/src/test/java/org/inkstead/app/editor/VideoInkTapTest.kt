// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import org.inkstead.app.canvas.CanvasController
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.InkPoint
import org.inkstead.app.ink.PageVideo
import org.inkstead.app.ink.SaveScheduler
import org.inkstead.app.ink.StubCanvas
import org.inkstead.app.ink.StubCore
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

/**
 * #401 (docs/spec/tools/videos.md T3): ink written while a video plays is tied to its time, and a finger
 * tap on that ink plays the video from there. The touch model only treats a finger as a tap where
 * [canvasTapTarget] says something is there (#193); with finger drawing on, anything else draws.
 */
class VideoInkTapTest {

    private object NoSaver : SaveScheduler {
        override fun schedule(key: String, delayMs: Long, task: () -> Unit) = task()
        override fun flush() {}
        override fun shutdown() {}
    }

    private lateinit var editor: EditorController
    private lateinit var canvas: CanvasController
    private lateinit var screen: CanvasScreenState

    @Before
    fun setUp() {
        val core = StubCore()
        val lib = core.openLibrary("t", null)
        val nb = lib.openNotebook(lib.createNotebook("Lab 4").id)
        editor = EditorController(core, lib, nb, NoSaver, { it.run() }, canvas = StubCanvas)
        canvas = CanvasController(editor)
        canvas.refreshLayers()
        screen = CanvasScreenState(canvas)
    }

    private fun line(y: Float) = (0..20).map { InkPoint(300f + it * 5f, y, 0.5f, Float.NaN, Float.NaN, it * 8) }

    @Test
    fun aTapOnInkWrittenWhileAVideoPlayedPlaysItFromThere() {
        val video = canvas.addVideo(ByteArray(8), "mp4", null, PageVideo.frameSize(1920, 1080), 30.0, "Clip", 200f, 200f)!!
        // The video plays (the overlay reports its time) while a line is written.
        canvas.toggleVideo(video.id)
        canvas.videoTime(video.id, 2_000, playing = true)
        assertNotNull(editor.commitStroke(line(500f)))
        // Paused: ink written now is not tied to it.
        canvas.videoTime(video.id, 2_500, playing = false)
        assertNotNull(editor.commitStroke(line(560f)))
        canvas.stopVideo()

        assertTrue("a finger on tied ink is a tap target", canvasTapTarget(screen, 340f, 500f))
        assertFalse("untied ink is not", canvasTapTarget(screen, 340f, 560f))
        assertTrue("the tap plays the video", canvasTap(screen, 340f, 500f, pen = false))
        assertEquals(video.id, canvas.state.playingVideo)
        assertEquals(2_000L, canvas.state.playFromMs)
    }
}
