// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class TemplatesTest {

    private val w = PenDefaults.A4_WIDTH
    private val h = PenDefaults.A4_HEIGHT

    @Test
    fun linedUsesSevenPointOneMillimetres() {
        val rules = Templates.pattern("lined", w, h).lines.filter { it.kind == Templates.LineKind.Rule }
        assertTrue(rules.size > 20)
        assertEquals(60.38f, rules[0].y1, 1e-3f)
        assertEquals(20.13f, rules[1].y1 - rules[0].y1, 1e-3f)
        val margin = Templates.pattern("lined", w, h).lines.single { it.kind == Templates.LineKind.Margin }
        assertEquals(70.87f, margin.x1, 1e-3f)
        assertTrue(rules.all { it.y1 < h })
    }

    @Test(timeout = 1_000)
    fun whiteboardBoundsNeverAllocateAPaperPattern() {
        for (name in listOf("lined", "grid", "dotted")) {
            assertTrue(Templates.pattern(name, 1_000_000f, h).isEmpty)
            assertTrue(Templates.pattern(name, w, 1_000_001f).isEmpty)
            assertTrue(Templates.pattern(name, 1_000_000f, 1_000_000f).isEmpty)
        }
    }

    @Test
    fun builtinPatterns() {
        assertTrue(Templates.pattern("blank", w, h).isEmpty)
        assertTrue(Templates.pattern("dotted", w, h).dots.isNotEmpty())
        assertTrue(Templates.pattern("grid", w, h).lines.isNotEmpty())
        assertTrue(Templates.pattern("something-new", w, h).isEmpty)
        // Not in the format's table: drawn blank.
        assertTrue(Templates.pattern("dots", w, h).isEmpty)
        val dots = Templates.pattern("dotted", w, h).dots
        assertEquals(14.17f, dots.minOf { it.first }, 1e-3f)
        assertTrue(dots.all { it.first < w && it.second < h })
    }

    @Test
    fun pickerListKeepsCoreOrderForUnknownNames() {
        val list = Templates.pickerList(listOf("grid", "music", "blank", "lined", "dotted"))
        assertEquals(listOf("blank", "lined", "dotted", "grid", "music"), list)
    }
}
