// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ai

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** Flow 14: a view's lines are numbered as the core numbers them, and its source links become numbers. */
class ViewLinesTest {
    private val view = """
        ---
        view: key-points
        sources: []
        ---
        # Key points

        - The period depends on the length [[Pendulum lab#^p2|1]]
        - Mass does not change it [[Pendulum lab#^p2|1]] [[Voice note#t=12|2]]
        Plain line
    """.trimIndent()

    @Test
    fun bodyStartsAfterTheProperties() {
        assertEquals("# Key points", viewBody(view).lines().first())
        assertEquals("no properties", viewBody("no properties"))
    }

    @Test
    fun linesKeepTheCoresNumbers() {
        val lines = viewLines(view)
        assertEquals(ViewLine.Heading("Key points", 0), lines[0])
        assertEquals(ViewLine.Point("The period depends on the length", 2), lines[1])
        assertEquals(ViewLine.Point("Mass does not change it", 3), lines[2])
        assertEquals(ViewLine.Para("Plain line", 4), lines[3])
    }

    @Test
    fun hostLeavesOutWww() {
        assertEquals("en.wikipedia.org", hostOf("https://en.wikipedia.org/wiki/Pendulum"))
        assertEquals("example.org", hostOf("https://www.example.org/a"))
        assertNull(hostOf(null))
    }
}
