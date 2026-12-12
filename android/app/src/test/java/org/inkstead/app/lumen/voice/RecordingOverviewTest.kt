// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.voice

import java.nio.ByteBuffer
import org.inkstead.app.speech.RecordingList
import org.inkstead.app.speech.RecordingPage
import org.inkstead.app.speech.RecordingSummary
import org.inkstead.app.speech.monoWindow
import org.junit.Assert.*
import org.junit.Test

class RecordingOverviewTest {
    private val row = RecordingSummary("one.m4a", "Talk.md", "one", "Lab", 0, 100, false, false, null)

    @Test fun pagesCountSourcesOnceAndKeepRemoteRows() {
        val first = RecordingList().append(RecordingPage(listOf(row), 2, 4, 3))
        assertEquals(1L, first.offset)
        assertFalse(first.rows.single().local)
        val all = first.append(RecordingPage(listOf(row.copy(owner = "Book.ink")), 2, 4, 3))
        assertEquals(2, all.rows.size)
        assertEquals(all.total, all.offset)
        assertEquals(4, all.locked)
        assertEquals(3, all.unreadable)
        assertTrue(first.append(RecordingPage(emptyList(), 2, 0, 0)).failed)
    }

    @Test fun pcm16SkipsFramesAndBoundsMonoOutput() {
        val pcm = ByteBuffer.allocate(4 * 3000)
        pcm.putShort(0).putShort(0)
        repeat(2999) { pcm.putShort(Short.MIN_VALUE).putShort(0) }
        pcm.flip()
        assertEquals(List(2048) { -0.5f }, monoWindow(pcm, 2, false, 1))
    }

    @Test fun floatStereoClampsAfterMixing() {
        val pcm = ByteBuffer.allocate(16)
        pcm.putFloat(1f).putFloat(-1f).putFloat(2f).putFloat(1f).flip()
        assertEquals(listOf(0f, 1f), monoWindow(pcm, 2, true, 0))
    }
}
