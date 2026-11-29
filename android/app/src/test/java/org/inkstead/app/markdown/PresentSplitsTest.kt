// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.markdown

import org.inkstead.app.knowledge.StubSlides
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Owner-kept rows, flow 3: Present splits a note without slide breaks at its headings. */
class PresentSplitsTest {
    private val note = "# Waves\nIntro\n\n## Speed\nFast\n\n```\n# not a heading\n```\n\n# Tides\nThe moon\n"

    @Test
    fun aNoteWithoutBreaksIsAsked() {
        assertFalse(PresentSplits.hasBreaks(note))
        assertEquals(2, PresentSplits.headings(note, 1))
        assertEquals(3, PresentSplits.headings(note, 2))
        assertTrue(PresentSplits.hasBreaks("One\n\n---\n\nTwo"))
    }

    @Test
    fun splitAtMainHeadings() {
        val split = PresentSplits.apply(note, PresentSplit.H1)
        // Waves (with Speed and the code), then Tides: the heading in the code block is not a break.
        assertEquals(2, StubSlides.ranges(split).size)
        assertTrue(split.startsWith("# Waves\n"))
    }

    @Test
    fun splitAtEveryHeadingOrNotAtAll() {
        assertEquals(3, StubSlides.ranges(PresentSplits.apply(note, PresentSplit.H2)).size)
        assertEquals(note, PresentSplits.apply(note, PresentSplit.One))
    }

    @Test
    fun frontMatterStaysAndIsNotASlide() {
        val withProps = "---\ntheme: dark\n---\n# One\nA\n# Two\nB"
        val split = PresentSplits.apply(withProps, PresentSplit.H1)
        assertTrue(split.startsWith("---\ntheme: dark\n---\n# One"))
        assertEquals(2, StubSlides.ranges(split).size)
    }
}
