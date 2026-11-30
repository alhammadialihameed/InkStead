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
            "org.inkstead.app.ink.Geometry",
            "org.inkstead.app.ink.InkColor",
            "org.inkstead.app.ink.InkPageHandle",
            "org.inkstead.app.ink.InkPoint",
            "org.inkstead.app.ink.PageChange",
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
        fun held(type: Class<*>) = type.declaredFields.filterNot { Modifier.isStatic(it.modifiers) }.map { it.type.simpleName }.toSet()
        assertEquals(
            setOf("InkPageHandle", "NumberedSaves", "Function1", "StrokeStyle", "LinkedHashMap", "HashSet", "int", "float"),
            held(HandlePage::class.java),
        )
        assertEquals(setOf("SaveScheduler", "Function0", "Function1", "int"), held(NumberedSaves::class.java))
        assertEquals(setOf("NoteHandle", "NoteSession", "NumberedSaves", "Function1"), held(CapturedText::class.java))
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
        val told = ArrayList<List<String>>()
        val saved = ArrayList<Boolean>()
        val page = HandlePage(handle, emptyList(), Saver(), { it() }, { told += it.map { s -> s.id } }, { saved += it })
        assertFalse(page.canUndo)
        page.add(points(50f))
        page.add(points(200f))
        assertEquals(2, handle.strokes().size)
        assertEquals(handle.strokes().map { it.id }.toSet(), told.last().toSet())
        page.erase(points(50f))
        assertEquals(1, page.strokes().size)
        assertEquals(1, handle.strokes().size)
        page.undo()
        assertEquals(2, page.strokes().size)
        page.add(emptyList())
        page.erase(emptyList())
        page.erase(points(700f))
        assertEquals(2, handle.strokes().size)
        repeat(5) { page.undo() }
        assertFalse(page.canUndo)
        assertEquals(emptyList<String>(), told.last())
        page.close()
        assertEquals("saved, and nothing is left", listOf(true), saved)
    }

    /** As when sync adds ink to the page while it is open. */
    @Test
    fun inkFromElsewhereNeverShowsAndIsNeverErasedOrUndone() {
        val handle = newPage()
        val page = HandlePage(handle, emptyList(), Saver(), { it() }, {}, {})
        page.add(points(50f))
        val other = handle.addStroke(org.inkstead.app.ink.PenDefaults.defaultStyle(org.inkstead.app.ink.PenTool.Ballpoint), points(50f))
        assertEquals("the page itself has both", 2, handle.strokes().size)
        assertEquals(1, page.strokes().size)
        page.add(points(200f))
        assertFalse(page.strokes().any { it.id == other.id })
        page.erase(points(50f))
        assertEquals(1, page.strokes().size)
        assertTrue("it is still on the page", handle.strokes().any { it.id == other.id })
    }

    /** A page that opens again starts with what its caller gives it, and can't undo what came before. */
    @Test
    fun aPageThatOpensAgainShowsOnlyWhatItIsGiven() {
        val handle = newPage()
        val first = HandlePage(handle, emptyList(), Saver(), { it() }, {}, {})
        first.add(points(50f))
        val given = first.strokes()
        first.add(points(200f))
        val again = HandlePage(handle, given, Saver(), { it() }, {}, {})
        assertEquals(given.map { it.id }, again.strokes().map { it.id })
        assertFalse(again.canUndo)
        again.undo()
        assertEquals(2, handle.strokes().size)
    }

    /** Runs each save when the test says so, and the test can act while it runs. */
    private class Disk {
        var saves = 0
        var fails = false
        var during: () -> Unit = {}
        fun write() {
            saves++
            val failed = fails
            val now = during
            during = {}
            now()
            check(!failed) { "disk full" }
        }
    }

    @Test
    fun aFailedSaveIsTriedAgainAndTheMessageGoes() {
        val disk = Disk()
        val told = ArrayList<Boolean>()
        val saves = NumberedSaves(Saver(), disk::write, { it() }, { told += it })
        saves.save()
        assertEquals("nothing changed yet", 0, disk.saves)
        disk.fails = true
        saves.changed()
        saves.save()
        assertEquals(1, disk.saves)
        disk.fails = false
        saves.save()
        assertEquals(2, disk.saves)
        assertEquals(listOf(false, true), told)
        // Saved now, so closing has nothing left to save.
        saves.close()
        assertEquals(2, disk.saves)
    }

    /** The first save works while the second change is made, and the save of that change fails. */
    @Test
    fun anOlderSaveThatWorksDoesNotCountForALaterChange() {
        val disk = Disk()
        val told = ArrayList<Boolean>()
        val saves = NumberedSaves(Saver(), disk::write, { it() }, { told += it })
        saves.changed()
        disk.during = { saves.changed() }
        saves.save()
        assertEquals(1, disk.saves)
        assertEquals("the second change isn't saved", listOf(false), told)
        disk.fails = true
        saves.save()
        assertEquals(2, disk.saves)
        disk.fails = false
        saves.close()
        assertEquals("closing tries again", 3, disk.saves)
        assertEquals(listOf(false, false, true), told)
    }

    /** The same through a page: what is written stays, and the failed save is tried again. */
    @Test
    fun aPageKeepsItsInkWhenSavingFails() {
        val real = newPage()
        val disk = Disk().apply { fails = true }
        val handle = Proxy.newProxyInstance(javaClass.classLoader, arrayOf(InkPageHandle::class.java)) { _, method, args ->
            if (method.name == "save") disk.write() else method.invoke(real, *(args ?: emptyArray()))
        } as InkPageHandle
        val told = ArrayList<Boolean>()
        val page = HandlePage(handle, emptyList(), Saver(), { it() }, {}, { told += it })
        page.add(points(50f))
        page.save()
        assertEquals(listOf(false), told)
        assertEquals("the ink is still there", 1, page.strokes().size)
        disk.fails = false
        page.close()
        assertEquals(2, disk.saves)
        assertEquals(listOf(false, true), told)
    }

    @Test
    fun typedTextIsSavedAndNothingFromElsewhereShows() {
        val library = StubCore().openLibrary("memory", null)
        val item = library.createNote("", "Captured")
        val told = ArrayList<String>()
        val saved = ArrayList<Boolean>()
        val text = CapturedText(library.openNote(item.path), Saver(), { it() }, { told += it }, { saved += it })
        val start = text.text
        text.edit(start)
        assertEquals("nothing changed", emptyList<String>(), told)
        text.edit("Written here")
        assertEquals(listOf("Written here"), told)
        library.openNote(item.path).apply {
            setText("CANARY-TEXT")
            save()
        }
        assertEquals("Written here", text.text)
        text.close()
        assertEquals(listOf(true), saved)
    }
}
