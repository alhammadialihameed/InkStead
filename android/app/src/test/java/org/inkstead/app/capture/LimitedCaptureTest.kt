// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.capture

import org.inkstead.app.ink.InkPageHandle
import org.inkstead.app.ink.InkPoint
import org.inkstead.app.ink.SaveScheduler
import org.inkstead.app.ink.StubCore
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.lang.reflect.Modifier
import java.lang.reflect.Proxy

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
            "org.inkstead.app.ink.InkColor",
            "org.inkstead.app.ink.InkPageHandle",
            "org.inkstead.app.ink.InkPoint",
            "org.inkstead.app.ink.PenDefaults",
            "org.inkstead.app.ink.PenTool",
            "org.inkstead.app.ink.SaveScheduler",
            "org.inkstead.app.ink.StrokeInput",
            "org.inkstead.app.ink.StrokeView",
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
            "Repository", "Library", "Notebook", "EditorController", "Controller", "Encryption", "Recorder", "Bridge", "Current.", "Local[A-Z]\\w*Repository",
            "applicationContext", "getSharedPreferences", "Class.forName", "URL", "Uri", "WebView",
        )
        assertEquals(emptyList<String>(), words.filter { Regex(it).containsMatchIn(code) })
    }

    @Test
    fun onePageAndOneTextCanDoNothingElse() {
        fun methods(type: Class<*>) = type.methods.filter { Modifier.isAbstract(it.modifiers) }.map { it.name }.toSet()
        assertEquals(setOf("getWidth", "getHeight", "getCanUndo", "strokes", "add", "erase", "undo"), methods(OnePage::class.java))
        assertEquals(setOf("getText", "edit"), methods(OneText::class.java))
        // What it holds: one page, its saving, and where results go. No notebook, library or editor.
        val held = HandlePage::class.java.declaredFields.filterNot { Modifier.isStatic(it.modifiers) }.map { it.type.simpleName }.toSet()
        assertEquals(setOf("InkPageHandle", "SaveScheduler", "Function0", "Function1", "StrokeStyle", "boolean", "float"), held)
    }

    /** Runs saves when the test says so. */
    private class Saver : SaveScheduler {
        var task: (() -> Unit)? = null
        override fun schedule(key: String, delayMs: Long, task: () -> Unit) {
            this.task = task
        }
        override fun flush() {
            val now = task
            task = null
            now?.invoke()
        }
        override fun shutdown() = flush()
    }

    private fun points(y: Float) = List(5) { InkPoint(20f + it * 10f, y, 0.5f, Float.NaN, Float.NaN, it * 10) }

    private fun newPage(): InkPageHandle {
        val library = StubCore().openLibrary("memory", null)
        val notebook = library.openNotebook(library.createNotebook("Captured").id)
        return notebook.openPage(notebook.pages().first().id)
    }

    @Test
    fun theyWriteEraseAndUndoOnThatPage() {
        val handle = newPage()
        val saver = Saver()
        var failed = 0
        val page = HandlePage(handle, saver, { it() }) { failed++ }
        assertFalse(page.canUndo)
        page.add(points(50f))
        page.add(points(200f))
        assertEquals(2, handle.strokes().size)
        page.erase(points(50f))
        assertEquals(1, page.strokes().size)
        page.undo()
        assertEquals(2, page.strokes().size)
        page.add(emptyList())
        page.erase(emptyList())
        assertEquals(2, handle.strokes().size)
        page.close()
        assertEquals(0, failed)
    }

    @Test
    fun aFailedSaveKeepsTheInkSaysSoAndIsTriedAgain() {
        val real = newPage()
        var saves = 0
        var fails = true
        val handle = Proxy.newProxyInstance(javaClass.classLoader, arrayOf(InkPageHandle::class.java)) { _, method, args ->
            if (method.name == "save") {
                saves++
                if (fails) throw IllegalStateException("disk full")
                null
            } else {
                method.invoke(real, *(args ?: emptyArray()))
            }
        } as InkPageHandle
        val saver = Saver()
        var failed = 0
        val page = HandlePage(handle, saver, { it() }) { failed++ }
        page.add(points(50f))
        page.save()
        assertEquals(1, saves)
        assertEquals(1, failed)
        assertEquals("the ink is still there", 1, page.strokes().size)
        fails = false
        page.save()
        assertEquals(2, saves)
        // Saved now, so closing has nothing left to save.
        page.close()
        assertEquals(2, saves)
        assertEquals(1, failed)
    }
}
