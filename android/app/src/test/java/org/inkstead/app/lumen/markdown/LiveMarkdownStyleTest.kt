// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.markdown

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.unit.sp
import org.inkstead.app.design.ReadingFont
import org.inkstead.app.encryption.EncryptionStatus
import org.inkstead.app.ink.StubCore
import org.inkstead.app.ink.SaveScheduler
import org.inkstead.app.library.NoteSession
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.LinkRef
import org.inkstead.app.library.MdSpan
import org.inkstead.app.library.MdSpanKind
import org.inkstead.app.markdown.LiveDocument
import org.inkstead.app.markdown.LiveMarkdownStyler
import org.inkstead.app.markdown.MarkdownColors
import org.inkstead.app.markdown.MarkdownTransformation
import org.inkstead.app.markdown.visibleSources
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class LiveMarkdownStyleTest {
    private val colors = MarkdownColors(Color.Black, Color.Gray, Color.Blue, Color.Cyan, Color.Blue, Color.LightGray, Color.Yellow)
    private val styler = LiveMarkdownStyler(colors, wide = false)
    private val core = StubCore()
    private fun document(text: String) = LiveDocument(text, core.markdownSpans(text))
    private fun AnnotatedString.hidden() = spanStyles.filter { it.item.color == Color.Transparent }.map { text.substring(it.start, it.end) }

    @Test
    fun onlyTheCursorOrSelectedLinesRevealMarksAndEveryOffsetRoundTrips() {
        val text = "# Title\n**bold** and 🌊\nend"
        val lines = document(text).lines
        val body = text.indexOf("bold")
        assertEquals(listOf("**", "**"), styler.style(lines, 0..0).hidden())
        val styled = styler.style(lines, body..body)
        assertEquals(listOf("# "), styled.hidden())
        val result = MarkdownTransformation(styled).filter(AnnotatedString(text))
        assertEquals(text, result.text.text)
        for (i in 0..text.length) {
            assertEquals(i, result.offsetMapping.originalToTransformed(i))
            assertEquals(i, result.offsetMapping.transformedToOriginal(i))
        }
        assertTrue(styler.style(lines, 0..body).hidden().isEmpty())
        assertEquals(listOf("# ", "**", "**"), styler.style(lines, text.length..text.length).hidden())
    }

    @Test
    fun openingMovingTheCaretAndClosingNeverScheduleAnEdit() {
        val library = core.openLibrary("markdown-live", null)
        val path = library.createNote("", "Seminar").path
        val text = "# Seminar\n\n**Today** in [[الجامعة]] 🌿\n"
        library.openNote(path).apply { setText(text); save() }
        val saver = object : SaveScheduler {
            override fun schedule(key: String, delayMs: Long, task: () -> Unit) = error("Unexpected edit")
            override fun flush() = Unit
            override fun shutdown() = Unit
        }
        val session = NoteSession(library.openNote(path), saver)
        val lines = document(session.text).lines
        for (cursor in 0..text.length) {
            val shown = styler.style(lines, cursor..cursor)
            assertEquals(text, shown.text)
            assertTrue(!session.edit(shown.text))
        }
        session.flush()
        saver.shutdown()
        assertEquals(text, library.openNote(path).text())
    }

    @Test
    fun typingInTwoThousandLinesOnlyStylesTheEditedLine() {
        val source = (1..2000).joinToString("\n") { "**Row $it**" }
        val parsed = document(source)
        val at = source.indexOf("Row 1000") + 4
        styler.style(parsed.lines, at..at)
        assertEquals(2000, styler.styledLines)
        val edited = source.replaceRange(at, at, "new ")
        assertEquals(edited, styler.style(parsed.forText(edited), at..at).text)
        assertEquals(1, styler.styledLines)
        assertEquals(edited, styler.style(document(edited).lines, at..at).text)
        assertTrue(styler.styledLines <= 1)
        styler.style(document(edited).lines, 0..0)
        assertEquals(2, styler.styledLines)
    }

    @Test
    fun pendingParserNeverHidesReplacementTextOrChangesLineBreaks() {
        val text = "# Title\r\n**bold**\nend\n"
        val parsed = document(text)
        for (now in listOf("", "new\n$text", text.dropLast(1), text.replace("**bold**", "new\ntext"), text + "آخر")) {
            val result = styler.style(parsed.forText(now), 0..0)
            assertEquals(now, result.text)
            assertTrue(result.hidden().none { it.any(Char::isLetter) })
        }
    }

    @Test
    fun tableDelimiterStaysReadableUntilCellOffsetsAreAvailable() {
        val text = "| A | B |\n|---|---|\n| 1 | 2 |"
        val lines = LiveDocument(text, listOf(MdSpan(0, text.length, MdSpanKind.Table), MdSpan(10, 19, MdSpanKind.Syntax))).lines
        assertTrue(styler.style(lines, 0..0).hidden().isEmpty())
    }

    @Test
    fun latinUsesTheBoardSizesAndArabicKeepsTheBundledFace() {
        val default = TextStyle(fontFamily = ReadingFont)
        assertEquals(FontFamily.SansSerif, LumenMarkdownText.liveBody(default, false).fontFamily)
        assertEquals(16.sp, LumenMarkdownText.liveBody(default, false).fontSize)
        assertEquals(17.sp, LumenMarkdownText.liveBody(default, true).fontSize)
        assertEquals(FontFamily.Monospace, LumenMarkdownText.liveBody(TextStyle(fontFamily = FontFamily.Monospace), true).fontFamily)
        val arabic = styler.style(document("نص عربي").lines, 0..0)
        assertTrue(arabic.spanStyles.any { it.item.fontFamily == ReadingFont })
    }

    @Test
    fun lockedHiddenAndMissingSourcesNeverReachEitherGroup() {
        val status = EncryptionStatus.NONE.copy(lockedNotebooks = listOf("Locked.ink"), encryptedFolders = listOf("Private"))
        val refs = listOf("Visible.md", "Locked.ink", "Locked.ink/sub.md", "Private/sub.md", "Hidden.ink", "Gone.md")
            .map { LinkRef(it, it, 0, "Excerpt") }
        val result = visibleSources(refs, refs, status) { path ->
            check(path != "Gone.md")
            LibraryItem(path, path, ItemKind.Note, path.substringBeforeLast('/', ""), 0, 0, 0, titleHidden = path == "Hidden.ink")
        }
        assertEquals(listOf(refs.first()), result.linked)
        assertEquals(result.linked, result.unlinked)
        assertEquals(setOf("Visible.md"), result.icons.keys)
    }
}
