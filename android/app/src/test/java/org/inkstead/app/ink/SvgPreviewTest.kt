// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test

class SvgPreviewTest {

    @Test
    fun readsViewBoxAndShapes() {
        val svg = """
            <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 595.28 841.89" width="595.28pt">
              <line x1="0" y1="70" x2="595" y2="70" stroke="#DCE6E8" stroke-width="0.5"/>
              <path d="M1 1L10 10L1 10Z" fill="#1A1A1A" fill-opacity="0.5"/>
              <circle cx="5" cy="5" r="1" fill="#b9c7c9"/>
            </svg>
        """.trimIndent()
        val image = assertNotNull(SvgPreview.parse(svg)).let { SvgPreview.parse(svg)!! }
        assertEquals(595.28f, image.viewWidth, 1e-3f)
        assertEquals(3, image.shapes.size)
        val line = image.shapes[0]
        assertNull(line.fill)
        assertEquals(0xFFDCE6E8.toInt(), line.stroke)
        assertEquals(0x7F1A1A1A, image.shapes[1].fill)
        assertEquals(0xFFB9C7C9.toInt(), image.shapes[2].fill)
    }

    @Test
    fun emptyOrBrokenGivesNull() {
        assertNull(SvgPreview.parse(""))
        assertNull(SvgPreview.parse("<svg><path d=\"M0 0\"/></svg>"))
    }

    @Test
    fun stubPreviewParses() {
        val core = StubCore()
        val lib = core.openLibrary("t", null)
        val nb = lib.openNotebook(lib.createNotebook("A").id)
        val page = nb.openPage(nb.pages()[0].id)
        page.addStroke(StrokeStyle(PenTool.Ballpoint, "#1A1A1AFF", 2f), listOf(InkPoint(1f, 1f, 0.5f, -1f, -1f, 0), InkPoint(50f, 50f, 0.5f, -1f, -1f, 8)))
        val image = SvgPreview.parse(nb.pageSvg(nb.pages()[0].id))!!
        assertEquals(1, image.shapes.size)
    }
}
