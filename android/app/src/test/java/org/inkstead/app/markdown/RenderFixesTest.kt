// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.markdown

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class RenderFixesTest {
    @Test
    fun mathJaxRequireIsDropped() {
        assertEquals("x^2", MathSource.prepare("\\require{cancel}x^2"))
    }

    @Test
    fun svgIdsAreMadeUnique() {
        val svg = """<svg id="ink2" class="a"><style>#ink2 .node{fill:red}</style><marker id="ink2_flowchart-end"/><g id="ink23"/></svg>"""
        val out = ReadingRender.uniqueSvgIds(svg, "r1")
        assertTrue(out.contains("id=\"ink2-r1\""))
        assertTrue(out.contains("#ink2-r1 .node"))
        assertTrue(out.contains("ink2-r1_flowchart-end"))
        assertTrue(out.contains("id=\"ink23\""))
        assertFalse(out.contains("\"ink2\""))
    }

    @Test
    fun cachedDiagramsGetTheirOwnIds() {
        val one = """<div class="mermaid rendered" data-key="a" dir="ltr"><svg id="ink1"><style>#ink1{}</style></svg></div>"""
        val out = ReadingRender.uniqueDiagramIds(one + one)
        assertTrue(out.contains("id=\"ink1-c0\""))
        assertTrue(out.contains("id=\"ink1-c1\""))
        assertTrue(out.contains("#ink1-c1{}"))
    }
}
