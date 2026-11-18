// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import org.inkstead.app.ink.InkRect
import org.inkstead.app.ink.PenTool
import org.inkstead.app.ink.StrokeStyle
import org.inkstead.app.ink.StrokeView
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** Replay strokes (#278, flow 2 `e2-replay`): written order, short pauses, the dot along the stroke. */
class StrokeReplayTest {
    private fun stroke(id: String, x: Float) = StrokeView(
        id, StrokeStyle(PenTool.Ballpoint, "#000000FF", 2f), InkRect(x, 0f, 100f, 2f),
        floatArrayOf(x, 0f, x + 100f, 0f, x + 100f, 2f, x, 2f), 1f,
    )

    @Test
    fun readsTheTimeOfAULID() {
        assertEquals(1_469_922_850_259L, StrokeReplayTimeline.writtenMs("s-01ARZ3NDEKTSV4RRFFQ69G5FAV"))
        assertNull(StrokeReplayTimeline.writtenMs("s-1"))
    }

    @Test
    fun playsInWrittenOrderWithShortPauses() {
        val first = stroke("s-01ARZ3NDEKTSV4RRFFQ69G5FAV", 0f)
        val later = stroke("s-01ARZ3NQ73TSV4RRFFQ69G5FAV", 200f)
        val t = StrokeReplayTimeline(listOf(later, first))
        assertEquals(listOf(first.id, later.id), t.items.map { it.id })
        assertEquals(StrokeReplayTimeline.LONGEST_PAUSE, t.items[1].start - t.items[0].end, 1e-9)
        assertEquals(setOf(first.id), t.shown(0.0))
        assertEquals(setOf(first.id, later.id), t.shown(t.total))
    }

    @Test
    fun theDotRidesAlongTheStroke() {
        val t = StrokeReplayTimeline(listOf(stroke("s-01ARZ3NDEKTSV4RRFFQ69G5FAV", 0f)))
        val item = t.items.single()
        assertEquals(0f, t.dot(item.start)!!.x)
        assertEquals(100f, t.dot(item.end)!!.x)
        assertNull(StrokeReplayTimeline(emptyList()).dot(1.0))
    }
}
