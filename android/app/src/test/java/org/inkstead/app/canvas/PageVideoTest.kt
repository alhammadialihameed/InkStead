// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.canvas

import org.inkstead.app.a11y.PageObjectA11y
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.ObjectKind
import org.inkstead.app.ink.PageVideo
import org.inkstead.app.ink.SaveScheduler
import org.inkstead.app.ink.StubCanvas
import org.inkstead.app.ink.StubCore
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

/**
 * Videos on Android (docs/spec/tools/videos.md): a frame takes the video's shape and shows its length
 * (T1), a tap plays it in place and a tap stops it (T2), and TalkBack reads its length (T5).
 */
class PageVideoTest {

    private object NoSaver : SaveScheduler {
        override fun schedule(key: String, delayMs: Long, task: () -> Unit) = task()
        override fun flush() {}
        override fun shutdown() {}
    }

    private lateinit var editor: EditorController
    private lateinit var canvas: CanvasController

    @Before
    fun setUp() {
        val core = StubCore()
        val lib = core.openLibrary("t", null)
        val nb = lib.openNotebook(lib.createNotebook("Physics lab").id)
        editor = EditorController(core, lib, nb, NoSaver, { it.run() }, canvas = StubCanvas)
        canvas = CanvasController(editor)
        canvas.refreshLayers()
    }

    private fun addFrame() = canvas.addVideo(
        ByteArray(16), "mp4", null, PageVideo.frameSize(1920, 1080), 734.24, "Lecture 4", 300f, 300f,
    )!!

    @Test
    fun aFrameTakesTheVideosShapeAndLength() {
        assertEquals(320f to 180f, PageVideo.frameSize(1920, 1080))
        assertEquals(320f to 180f, PageVideo.frameSize(0, 0))
        assertEquals(320f * 1920 / 1080, PageVideo.frameSize(1080, 1920).second, 0.01f)
        assertEquals("0:07", PageVideo.label(7.2))
        assertEquals("12:14", PageVideo.label(734.2))
        assertEquals("1:02:03", PageVideo.label(3723.0))
        val o = addFrame()
        val v = PageVideo.of(o)!!
        assertEquals(734.2, v.duration, 0.001)
        assertEquals(320f, o.w, 0.01f)
        assertTrue(v.src.isNotEmpty())
        assertNull("videos never play by themselves", canvas.state.playingVideo)
    }

    @Test
    fun aTapPlaysAndATapPauses() {
        val o = addFrame()
        canvas.toggleVideo(o.id)
        assertEquals(o.id, canvas.state.playingVideo)
        canvas.toggleVideo(o.id)
        assertNull(canvas.state.playingVideo)
        canvas.toggleVideo(o.id)
        canvas.stopVideo()
        assertNull(canvas.state.playingVideo)
        // The stub keeps no video time: a tap on ink there finds none.
        assertEquals(false, canvas.videoTimeTap(10f, 10f, 6f))
    }

    @Test
    fun talkBackReadsTheLength() {
        val o = addFrame()
        val item = PageObjectA11y.of(ObjectKind.Unknown, editor.scene.objectOf(o.id)!!.json)!!
        assertTrue(item.isVideo)
        assertEquals("12:14", item.text)
        assertEquals("Lecture 4", item.title)
    }
}
