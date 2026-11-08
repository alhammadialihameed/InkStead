// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.recognize

import org.junit.Assert.assertEquals
import org.junit.Test

class InkLineBoxesTest {
    private fun stroke(x0: Float, y0: Float, x1: Float, y1: Float) = listOf(TracePoint(x0, y0, 0), TracePoint(x1, y1, 10))

    @Test
    fun wordsShareTheirLinesBox() {
        val lines = InkLines.group(listOf(stroke(10f, 100f, 10f, 130f), stroke(10f, 10f, 10f, 40f), stroke(60f, 112f, 80f, 112f)))
        assertEquals(2, lines.size)
        val box = InkLineBoxes.of(lines[1])
        assertEquals(70f, box[2])
        val boxes = InkLineBoxes.share(box, listOf("p", "=7"))
        assertEquals(10f, boxes[0][0])
        assertEquals(70f / 5f * 2f, boxes[0][2], 0.01f)
        assertEquals(10f + 70f / 5f * 2f, boxes[1][0], 0.01f)
        // Arabic words run right to left.
        val ar = InkLineBoxes.share(box, listOf("س", "ص"))
        assertEquals(80f - 35f, ar[0][0], 0.01f)
    }
}
