// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.markdown

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDirection
import androidx.compose.ui.unit.sp
import org.inkstead.app.design.InkTokens
import org.inkstead.app.library.MdSpan
import org.inkstead.app.library.MdSpanKind
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.markdown.MarkdownColors
import org.inkstead.app.markdown.styleMarkdown
import org.inkstead.app.ui.AppSettings
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The Lumen Markdown editor's text rules (LumenFlags.markdown): off by default and then the classic styling exactly;
 * on, bold headings, Arabic lines on the `ar-*` line heights, each paragraph in the direction of its first strong
 * letter, and no letter spacing. The spans stand in for the core's (comrak), as the other editor tests do.
 */
class LumenMarkdownTest {
    private val colors = MarkdownColors(Color.Black, Color.Gray, Color.Blue, Color.Cyan, Color.Blue, Color.LightGray, Color.Yellow)

    // "# Lab notes\nThe drift is thermal.\n## الملاحظات\nالانجراف حراري."
    private val text = "# Lab notes\nThe drift is thermal.\n## الملاحظات\nالانجراف حراري."
    private val h2 = text.indexOf("## ")
    private val arBody = text.indexOf("الانجراف")
    private val spans = listOf(
        MdSpan(0, 2, MdSpanKind.Syntax),
        MdSpan(0, 11, MdSpanKind.Heading, level = 1),
        MdSpan(h2, h2 + 3, MdSpanKind.Syntax),
        MdSpan(h2, arBody - 1, MdSpanKind.Heading, level = 2),
    )

    private fun style(lumen: Boolean): AnnotatedString = styleMarkdown(text, spans, colors, live = true, selection = 0..0, lumen = lumen)

    private fun lineHeightAt(s: AnnotatedString, start: Int) = s.paragraphStyles.filter { it.start == start }.map { it.item.lineHeight }

    @Test
    fun liveNoteLinksUseTheTagPaletteWithoutChangingSourceOffsets() {
        val link = "[[Thesis]]"
        fun styled(lumen: Boolean, live: Boolean) = styleMarkdown(
            link, listOf(MdSpan(0, link.length, MdSpanKind.Wikilink)), colors, live, 0..0, lumen = lumen,
        )
        val preview = styled(true, true)
        assertEquals(link, preview.text)
        assertEquals(colors.tagBackground, preview.spanStyles.single().item.background)
        assertEquals(styled(false, false), styled(true, false))
    }

    @Test
    fun theFlagIsOnByDefaultAndCanBeSwitchedOff() {
        assertTrue(AppSettings.inMemory().lumen.markdown)
        val settings = AppSettings.inMemory().apply { LumenArea.entries.forEach { lumen.set(it, false) } }
        assertFalse(settings.lumen.markdown)
        settings.lumen.set(LumenArea.Markdown, true)
        assertTrue(settings.lumen.markdown)
    }

    @Test
    fun flagOffKeepsTheClassicStyling() {
        val s = style(lumen = false)
        assertEquals(text, s.text)
        // Semibold headings and only the headings' own line heights: nothing for the Arabic body line.
        val weights = s.spanStyles.filter { it.item.fontSize != androidx.compose.ui.unit.TextUnit.Unspecified }.map { it.item.fontWeight }
        assertEquals(listOf(FontWeight.SemiBold, FontWeight.SemiBold), weights)
        assertEquals(listOf(InkTokens.LineHeight.mdH2), lineHeightAt(s, h2))
        assertTrue(lineHeightAt(s, arBody).isEmpty())
        assertEquals(style(lumen = false), styleMarkdown(text, spans, colors, live = true, selection = 0..0))
    }

    @Test
    fun flagOnGivesBoldHeadingsAndArabicLineHeights() {
        val s = style(lumen = true)
        assertEquals(text, s.text)
        val headings = s.spanStyles.filter { it.item.fontWeight == FontWeight.Bold }
        assertEquals(listOf(0, h2), headings.map { it.start })
        val hidden = s.spanStyles.single { it.item.color == Color.Transparent }
        assertEquals(h2, hidden.start)
        assertEquals("## ", text.substring(hidden.start, hidden.end))
        // The Latin heading keeps its token; the Arabic heading and body get the taller Arabic ones.
        assertEquals(listOf(InkTokens.LineHeight.mdH1), lineHeightAt(s, 0))
        assertEquals(listOf(InkTokens.LineHeight.arHeading), lineHeightAt(s, h2))
        assertEquals(listOf(InkTokens.LineHeight.arBody), lineHeightAt(s, arBody))
        // The English body line has no paragraph style of its own.
        assertTrue(lineHeightAt(s, text.indexOf("The drift")).isEmpty())
    }

    @Test
    fun foldedFrontMatterGetsNoArabicParagraphOnTop() {
        // Simple folds the properties into one paragraph; an Arabic value inside must not split it.
        val note = "---\nعنوان: مختبر\n---\nنص"
        val fm = listOf(MdSpan(0, note.indexOf("نص") - 1, MdSpanKind.FrontMatter))
        val s = styleMarkdown(note, fm, colors, live = true, selection = 0..0, hideMarks = true, lumen = true)
        val starts = s.paragraphStyles.map { it.start to it.end }
        assertEquals(listOf(0 to note.indexOf("نص") - 1, note.indexOf("نص") to note.length), starts)
    }

    @Test
    fun eachParagraphFollowsItsFirstStrongLetter() {
        assertEquals(false, LumenMarkdownText.firstStrongIsRtl("- [ ] Book the trap"))
        assertEquals(true, LumenMarkdownText.firstStrongIsRtl("- [ ] احجز المصيدة"))
        assertEquals(true, LumenMarkdownText.firstStrongIsRtl("## 12. ملاحظات on drift"))
        assertEquals(false, LumenMarkdownText.firstStrongIsRtl("12 Drift الانجراف"))
        assertNull(LumenMarkdownText.firstStrongIsRtl("— 42 —"))
        assertNull(LumenMarkdownText.firstStrongIsRtl(""))
        assertEquals(TextDirection.Content, LumenMarkdownText.direction)
    }

    @Test
    fun theNoteTextHasNoLetterSpacing() {
        val body = LumenMarkdownText.body(TextStyle(fontSize = 19.sp, letterSpacing = 0.5.sp))
        assertEquals(0.sp, body.letterSpacing)
        assertEquals(TextDirection.Content, body.textDirection)
        assertEquals(19.sp, body.fontSize)
    }

    @Test
    fun theReadingStyleChangesOnlyWithTheFlag() {
        val classic = org.inkstead.app.markdown.readingPage("<p>Tide</p>", InkTokens.light, dark = false)
        val css = LumenMarkdownText.readingCss(InkTokens.light)
        val lumen = org.inkstead.app.markdown.readingPage("<p>Tide</p>", InkTokens.light, dark = false, extraCss = css)
        assertFalse(classic.contains(css))
        assertTrue(lumen.contains(css))
        // Checked tasks struck through; no capitals and no letter spacing, which Arabic must not get.
        assertTrue(css.contains("li:has(> input[type=checkbox]:checked)"))
        assertFalse(css.contains("uppercase"))
        assertFalse(Regex("letter-spacing: *[1-9.-]").containsMatchIn(css))
    }

    @Test
    fun aNewNoteCountsAsEmpty() {
        assertTrue(LumenMarkdownText.isEmptyNote(""))
        assertTrue(LumenMarkdownText.isEmptyNote("  \n\n"))
        assertTrue(LumenMarkdownText.isEmptyNote("# Lab notes\n"))
        assertTrue(LumenMarkdownText.isEmptyNote("# ملاحظات المختبر\n\n"))
        assertFalse(LumenMarkdownText.isEmptyNote("# Lab notes\nDrift"))
        assertFalse(LumenMarkdownText.isEmptyNote("Drift"))
        assertFalse(LumenMarkdownText.isEmptyNote("## Lab notes\nmore"))
    }

    @Test
    fun aNewNoteStartsWithCursorAtTheEndAndRequestsFocus() {
        val fresh = "# Untitled note\n"
        assertEquals(fresh.length, org.inkstead.app.markdown.initialNoteCursor(fresh, null))
        assertEquals(0, org.inkstead.app.markdown.initialNoteCursor("# Lab notes\nDrift", null))
        assertTrue(org.inkstead.app.markdown.shouldAutoFocusOnOpen(fresh, null, org.inkstead.app.library.NoteView.Live))
        assertTrue(org.inkstead.app.markdown.shouldAutoFocusOnOpen("", null, org.inkstead.app.library.NoteView.Source))
        assertFalse(org.inkstead.app.markdown.shouldAutoFocusOnOpen(fresh, null, org.inkstead.app.library.NoteView.Reading))
        assertFalse(org.inkstead.app.markdown.shouldAutoFocusOnOpen("# Lab notes\nDrift", null, org.inkstead.app.library.NoteView.Live))
        assertTrue(org.inkstead.app.markdown.shouldAutoFocusOnOpen("# Lab notes\nDrift", 2, org.inkstead.app.library.NoteView.Live))
    }
}
