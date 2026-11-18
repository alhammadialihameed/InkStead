// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import org.junit.Assert.assertEquals
import org.junit.Test

class InkOptionTest {
    @Test
    fun optionsKeepValueAndWords() {
        val options = listOf(InkOption("simple", "Simple"), InkOption("advanced", "Advanced"))
        assertEquals(listOf("Simple", "Advanced"), options.map { it.title })
        assertEquals(InkButtonVariant.entries.size, 3)
        assertEquals(InkSubmit.Next, InkSubmit.valueOf("Next"))
    }
}
