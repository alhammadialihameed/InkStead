// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.capture

import org.inkstead.app.ink.Geometry
import org.inkstead.app.ink.InkPoint
import org.inkstead.app.ink.PenDefaults
import org.inkstead.app.ink.PenTool
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.lang.reflect.Modifier

/**
 * The limited page can reach one page of one note, or its text, and nothing else. These tests fail when someone gives it
 * more, also by accident.
 */
class LimitedCaptureTest {
    private val source = File("src/main/java/org/inkstead/app/capture/LimitedCapture.kt").readText()

    /** The code, without comments. */
    private val code = source.replace(Regex("""/\*.*?\*/""", RegexOption.DOT_MATCHES_ALL), "").lines().joinToString("\n") { it.substringBefore("//") }

    @Test
    fun itUsesOnlyWhatIsOnThisList() {
        val used = Regex("""org\.inkstead\.[A-Za-z0-9_.]+""").findAll(code.lines().filterNot { it.startsWith("package ") }.joinToString("\n"))
            .map { it.value }.toSet()
        val allowed = setOf(
            "org.inkstead.app.R",
            "org.inkstead.app.design.InkTokens.Spacing",
            "org.inkstead.app.design.LocalInkColors",
            "org.inkstead.app.editor.SceneRenderer",
            "org.inkstead.app.ink.Geometry",
            "org.inkstead.app.ink.InkColor",
            "org.inkstead.app.ink.InkPoint",
            "org.inkstead.app.ink.InkRect",
            "org.inkstead.app.ink.PenDefaults",
            "org.inkstead.app.ink.PenTool",
            "org.inkstead.app.ink.StrokeInput",
            "org.inkstead.app.knowledge.KbIconButton",
        )
        assertEquals("The limited page may not reach anything more", allowed, used)
        // The same package needs no import, so its names are checked too.
        val own = File("src/main/java/org/inkstead/app/capture").listFiles().orEmpty()
            .filter { it.extension == "kt" && it.name != "LimitedCapture.kt" }
            .flatMap { Regex("""(?m)^(?:internal |private |public )?(?:data |enum |sealed |open )*(?:class|object|interface|fun) (\w+)""").findAll(it.readText()).map { m -> m.groupValues[1] } }
        assertTrue("QuickCaptureActivity" in own && "LockedCaptures" in own)
        assertEquals(emptyList<String>(), own.distinct().filter { Regex("""\b${it}\b""").containsMatchIn(code) })
    }

    @Test
    fun itOpensNothingAndReadsNoClipboard() {
        val words = listOf(
            "startActivity", "Intent", "Clipboard", "startDrag", "Launcher", "PendingIntent", "ContentResolver", "Dialog", "Popup", "DropdownMenu",
            "Repository", "Library", "Notebook", "Handle", "NoteTarget", "CaptureWriter", "EditorController", "Controller", "Encryption", "Recorder", "Bridge", "Current.", "Local[A-Z]\\w*Repository",
            "applicationContext", "getSharedPreferences", "Class.forName", "URL", "Uri", "WebView",
        )
        assertEquals(emptyList<String>(), words.filter { Regex(it).containsMatchIn(code) })
    }

    @Test
    fun onePageAndOneTextCanDoNothingElse() {
        fun methods(type: Class<*>) = type.methods.filter { Modifier.isAbstract(it.modifiers) }.map { it.name }.toSet()
        assertEquals(setOf("getWidth", "getHeight", "getCanUndo", "strokes", "add", "erase", "undo"), methods(OnePage::class.java))
        assertEquals(setOf("getText", "edit"), methods(OneText::class.java))
        // What they hold: only what was drawn or typed, and where to tell about it. No note, library or editor.
        fun held(type: Class<*>) = type.declaredFields.filterNot { Modifier.isStatic(it.modifiers) }.map { it.type.simpleName }.toSet()
        assertEquals(setOf("float", "Function1", "List", "ArrayList"), held(OwnPage::class.java))
        assertEquals(setOf("String", "Function1"), held(OwnText::class.java))
        assertEquals(setOf("List", "float[]", "InkRect"), held(OwnStroke::class.java))
    }

    private fun points(y: Float) = List(5) { InkPoint(20f + it * 10f, y, 0.5f, Float.NaN, Float.NaN, it * 10) }

    private fun page(onChange: (List<OwnStroke>) -> Unit = {}) =
        OwnPage(595f, 842f, { Geometry.simpleOutline(PenDefaults.defaultStyle(PenTool.Ballpoint), it) }, onChange)

    @Test
    fun theyWriteEraseAndUndo() {
        val told = ArrayList<Int>()
        val page = page { told += it.size }
        assertFalse(page.canUndo)
        page.add(points(50f))
        page.add(points(200f))
        val first = page.strokes().first()
        page.erase(points(50f))
        assertEquals(1, page.strokes().size)
        page.undo()
        assertSame("the same stroke is back", first, page.strokes().first())
        // Nothing changes, so nothing is told.
        page.add(emptyList())
        page.erase(emptyList())
        page.erase(points(700f))
        assertEquals(listOf(1, 2, 1, 2), told)
        repeat(5) { page.undo() }
        assertFalse(page.canUndo)
        assertTrue(page.strokes().isEmpty())
        assertEquals(listOf(1, 2, 1, 2, 1, 0), told)
    }

    @Test
    fun typingOnlyChangesItsOwnText() {
        val told = ArrayList<String>()
        val text = OwnText("# Title\n") { told += it }
        text.edit("# Title\n")
        assertEquals(emptyList<String>(), told)
        text.edit("Written here \uD83D\uDE42")
        assertEquals("Written here \uD83D\uDE42", text.text)
        assertEquals(listOf("Written here \uD83D\uDE42"), told)
    }
}
