// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

import androidx.test.ext.junit.runners.AndroidJUnit4
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith

/**
 * Reading a page's SVG preview must cost time in its length, not in its length times its shapes
 * (#183). Kotlin's Regex.findAll hands the whole text to ICU again for each match on Android, so
 * the performance notebook's thumbnails took 0.5 to 1 s of CPU after each open. The JVM's regex
 * engine does not copy, so only a device or an emulator shows it.
 */
@RunWith(AndroidJUnit4::class)
class SvgPreviewCostTest {

    /** A page of [strokes] ink paths of about 200 characters each, like the core's previews. */
    private fun page(strokes: Int): String = buildString {
        append("""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 595 842">""")
        append("""<g fill="#1A1A1A">""")
        for (i in 0 until strokes) {
            val y = 40 + (i % 700)
            append("""<path d="M10 $y""")
            for (k in 1..24) append(" L${10 + k * 4}.5 ${y + k % 3}.25")
            append("""" opacity="1"/>""")
        }
        append("</g></svg>")
    }

    private fun medianMs(svg: String, read: (String) -> Unit): Double {
        repeat(2) { read(svg) }
        val times = (1..5).map {
            val start = System.nanoTime()
            read(svg)
            (System.nanoTime() - start) / 1e6
        }
        return times.sorted()[2]
    }

    /** Four times the paths may take up to eight times as long; linear is four. */
    private fun assertLinear(name: String, read: (String) -> Unit) {
        val small = medianMs(page(800), read)
        val large = medianMs(page(3200), read)
        assertTrue("$name: ${"%.1f".format(small)} ms for 800 paths, ${"%.1f".format(large)} ms for 3200", large < 8 * small + 5)
    }

    @Test
    fun aPreviewIsReadInTimeLinearInItsLength() {
        assertEquals(800, SvgPreview.parse(page(800))?.shapes?.size)
        assertLinear("SvgPreview.parse") { SvgPreview.parse(it) }
    }
}
