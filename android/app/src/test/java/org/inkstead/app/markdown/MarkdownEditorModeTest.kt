// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.markdown

import androidx.compose.ui.graphics.Color
import org.inkstead.app.library.MdSpan
import org.inkstead.app.library.MdSpanKind
import org.inkstead.app.library.TextEdit
import org.inkstead.app.ui.AppSettings
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** #184: which editor a note opens in, the edits of the Simple bar, and the hidden marks. */
class MarkdownEditorModeTest {
    private fun store(lumen: Boolean = false): MarkdownEditorModeStore {
        val map = HashMap<String, String>()
        return MarkdownEditorModeStore({ map[it] }, { key, value -> if (value == null) map.remove(key) else map[key] = value }, { lumen })
    }

    @Test
    fun withLumenOnAFreshDeviceOpensNotesInAdvanced() {
        val s = store(lumen = true)
        assertEquals(EditorMode.Advanced, s.deviceDefault)
        assertEquals(EditorMode.Advanced, s.openMode("a.md"))
    }

    @Test
    fun withLumenOnAChosenSimpleStaysSimple() {
        val s = store(lumen = true)
        s.choose(EditorMode.Simple, "a.md", forEveryNote = false)
        assertEquals(EditorMode.Simple, s.openMode("a.md"))
        assertEquals(EditorMode.Advanced, s.openMode("b.md"))
        s.choose(EditorMode.Simple, "b.md", forEveryNote = true)
        assertEquals(EditorMode.Simple, s.deviceDefault)
        assertEquals(EditorMode.Simple, s.openMode("c.md"))
        s.restoreDefault()
        assertEquals(EditorMode.Advanced, s.deviceDefault)
    }

    @Test
    fun appSettingsFollowLumenMarkdownForTheDefault() {
        val settings = AppSettings(null)
        settings.lumen.set(org.inkstead.app.lumen.LumenArea.Markdown, false)
        assertEquals(EditorMode.Simple, settings.editorModes.openMode("Notes/a.md"))
        settings.lumen.set(org.inkstead.app.lumen.LumenArea.Markdown, true)
        assertEquals(EditorMode.Advanced, settings.editorModes.openMode("Notes/a.md"))
        settings.editorModes.choose(EditorMode.Simple, "Notes/a.md", forEveryNote = true)
        assertEquals(EditorMode.Simple, settings.editorModes.openMode("Notes/a.md"))
    }

    @Test
    fun simpleIsTheDefault() {
        val s = store()
        assertEquals(EditorMode.Simple, s.deviceDefault)
        assertNull(s.override("a.md"))
        assertEquals(EditorMode.Simple, s.openMode("a.md"))
    }

    @Test
    fun forThisNoteOnlySetsAnOverride() {
        val s = store()
        s.choose(EditorMode.Advanced, "a.md", forEveryNote = false)
        assertEquals(EditorMode.Advanced, s.openMode("a.md"))
        assertEquals(EditorMode.Simple, s.openMode("b.md"))
        assertEquals(EditorMode.Simple, s.deviceDefault)
    }

    @Test
    fun forEveryNoteSetsTheDefaultAndClearsTheOverride() {
        val s = store()
        s.choose(EditorMode.Advanced, "a.md", forEveryNote = false)
        s.choose(EditorMode.Simple, "b.md", forEveryNote = false)
        s.choose(EditorMode.Advanced, "b.md", forEveryNote = true)
        assertEquals(EditorMode.Advanced, s.deviceDefault)
        assertNull(s.override("b.md"))
        assertEquals(EditorMode.Advanced, s.openMode("c.md"))
        s.choose(EditorMode.Simple, "c.md", forEveryNote = false)
        assertEquals(EditorMode.Simple, s.openMode("c.md"))
        s.restoreDefault()
        assertEquals(EditorMode.Simple, s.deviceDefault)
        assertEquals(EditorMode.Advanced, s.openMode("a.md"))
    }

    @Test
    fun appSettingsKeepsTheChoices() {
        val settings = AppSettings(null)
        settings.lumen.set(org.inkstead.app.lumen.LumenArea.Markdown, false)
        settings.editorModes.choose(EditorMode.Advanced, "Notes/a.md", forEveryNote = false)
        assertEquals(EditorMode.Advanced, settings.editorModes.openMode("Notes/a.md"))
        assertEquals(EditorMode.Simple, settings.editorModes.openMode("Notes/b.md"))
    }

    private fun styled(style: SimpleTextStyle, text: String, at: Int = 0) = SimpleTextStyle.apply(TextEdit(text, at), style).text

    @Test
    fun textStylesReplaceTheLineMarker() {
        assertEquals("# Hello", styled(SimpleTextStyle.Title, "Hello"))
        assertEquals("## Hello", styled(SimpleTextStyle.Heading, "# Hello"))
        assertEquals("### Hello", styled(SimpleTextStyle.Subheading, "## Hello"))
        assertEquals("Hello", styled(SimpleTextStyle.Body, "### Hello"))
        assertEquals("> Hello", styled(SimpleTextStyle.Quote, "## Hello"))
        assertEquals("# Hello", styled(SimpleTextStyle.Title, "> Hello"))
        assertEquals("one\n## two", styled(SimpleTextStyle.Heading, "one\ntwo", at = 5))
        assertEquals("## one\n## two", SimpleTextStyle.apply(TextEdit("one\n# two", 0, 9), SimpleTextStyle.Heading).text)
        assertEquals(SimpleTextStyle.Heading, SimpleTextStyle.current("a\n## b", 4))
        assertEquals(SimpleTextStyle.Body, SimpleTextStyle.current("#tag", 0))
    }

    @Test
    fun textStyleKeepsTheCursorInTheWords() {
        assertEquals(5, SimpleTextStyle.apply(TextEdit("Hello", 3), SimpleTextStyle.Title).selStart)
        assertEquals(0, SimpleTextStyle.apply(TextEdit("# Hello", 1), SimpleTextStyle.Body).selStart)
    }

    @Test
    fun theBarsOtherButtonsWritePlainMarkdown() {
        assertEquals("a **word**", SimpleBarEdits.bold(TextEdit("a word", 2, 6)).text)
        assertEquals("- milk", SimpleBarEdits.list(TextEdit("milk", 0)).text)
        assertEquals("- [ ] milk", SimpleBarEdits.checklist(TextEdit("- milk", 0)).text)
        assertEquals("[[Plan]]", SimpleBarEdits.link(TextEdit("Plan", 0, 4)).text)
    }

    @Test
    fun simpleHidesTheMarksOnTheCursorLineToo() {
        val text = "**bold**"
        val spans = listOf(MdSpan(0, 2, MdSpanKind.Syntax), MdSpan(0, 8, MdSpanKind.Bold), MdSpan(6, 8, MdSpanKind.Syntax))
        val colors = MarkdownColors(Color.Black, Color.Gray, Color.Blue, Color.Cyan, Color.Blue, Color.LightGray, Color.Yellow)
        val shown = styleMarkdown(text, spans, colors, live = true, selection = 0..0)
        val hidden = styleMarkdown(text, spans, colors, live = true, selection = 0..0, hideMarks = true)
        assertEquals(text, hidden.text)
        val markColor = { s: androidx.compose.ui.text.AnnotatedString ->
            s.spanStyles.filter { it.start == 0 && it.end == 2 }.mapNotNull { it.item.color.takeIf { c -> c != Color.Unspecified } }
        }
        assertEquals(listOf(Color.Gray), markColor(shown))
        assertEquals(listOf(Color.Transparent), markColor(hidden))
    }
}
