// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.markdown

import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.font.FontWeight
import org.inkstead.app.library.MdSpan
import org.inkstead.app.library.MdSpanKind
import org.junit.Assert.assertEquals
import org.junit.Test

class InlineMathTest {
    private val text = "# Math\n\nEuler: \$e^{i\\pi}+1=0\$ and \$x^2\$ inline.\n\nCursor line."
    private val first = text.indexOf("\$e")
    private val firstEnd = text.indexOf("0\$") + 2
    private val second = text.indexOf("\$x")
    private val secondEnd = second + 5
    private val spans = listOf(
        MdSpan(first, firstEnd, MdSpanKind.Math),
        MdSpan(second, secondEnd, MdSpanKind.Math),
        MdSpan(0, 1, MdSpanKind.Syntax),
    )

    @Test
    fun formulasOffTheCursorLineOnly() {
        val cursorElsewhere = text.length..text.length
        assertEquals(listOf(first until firstEnd, second until secondEnd), InlineMath.ranges(text, spans, cursorElsewhere))
        // On the cursor's line the source shows.
        assertEquals(emptyList<IntRange>(), InlineMath.ranges(text, spans, first + 3..first + 3))
        // Stale spans that no longer cover `$…$` are left alone.
        assertEquals(emptyList<IntRange>(), InlineMath.ranges(text, listOf(MdSpan(first + 1, firstEnd, MdSpanKind.Math)), cursorElsewhere))
        assertEquals("e^{i\\pi}+1=0", InlineMath.source(text, first, firstEnd))
        assertEquals("x", InlineMath.source("\$\$x\$\$", 0, 5))
    }

    @Test
    fun placeholdersKeepEditsOneToOne() {
        val bold = SpanStyle(fontWeight = FontWeight.Bold)
        val styled = AnnotatedString.Builder(text).apply { addStyle(bold, 0, text.length) }.toAnnotatedString()
        val slots = listOf(InlineMath.Slot(first, firstEnd, SpanStyle()), InlineMath.Slot(second, secondEnd, SpanStyle()))
        val t = InlineMath.transform(styled, slots)
        val shown = t.text.text
        assertEquals(text.length - (firstEnd - first - 1) - (secondEnd - second - 1), shown.length)
        assertEquals(listOf(first, second - (firstEnd - first - 1)), InlineMath.placeholders(slots))
        InlineMath.placeholders(slots).forEach { assertEquals(InlineMath.PLACEHOLDER, shown[it]) }
        assertEquals(" inline.", shown.substring(shown.indexOf(" inline."), shown.indexOf(" inline.") + 8))
        // Styles carry over across the removed source.
        assertEquals(0, t.text.spanStyles.first().start)
        assertEquals(shown.length, t.text.spanStyles.first().end)

        val m = t.offsetMapping
        for (o in 0..first) assertEquals(o, m.originalToTransformed(o))
        assertEquals(first, m.transformedToOriginal(first))
        assertEquals(firstEnd, m.transformedToOriginal(first + 1))
        assertEquals(first + 1, m.originalToTransformed(firstEnd))
        assertEquals(text.length, m.transformedToOriginal(shown.length))
        assertEquals(shown.length, m.originalToTransformed(text.length))
        // Every offset maps inside the other text.
        for (o in 0..text.length) assertEquals(true, m.originalToTransformed(o) in 0..shown.length)
        for (o in 0..shown.length) assertEquals(true, m.transformedToOriginal(o) in 0..text.length)
    }
}
