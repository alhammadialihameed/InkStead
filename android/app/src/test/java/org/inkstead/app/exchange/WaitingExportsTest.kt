// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.exchange

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File
import java.util.concurrent.CountDownLatch
import kotlin.concurrent.thread

/** Exports wait in private storage until they are opened or removed, also after a restart. */
class WaitingExportsTest {
    @get:Rule
    val temp = TemporaryFolder()

    private val root by lazy { File(temp.root, "private") }
    private val shared by lazy { File(temp.root, "cache/export") }

    /** A new one each time: nothing is remembered, as after a restart. */
    private fun exports() = WaitingExports(root, shared)

    private fun make(vararg names: String = arrayOf("Library.zip")): String = exports().make { dir ->
        names.map { name -> File(dir, name).apply { parentFile!!.mkdirs(); writeText("in $name") } }
    }.also { exports().letGo(it) }

    private fun filesIn(folder: File) = folder.walkTopDown().filter { it.isFile }.map { it.name }.toList()

    @Test
    fun aFinishedExportWaitsInPrivateStorageAlsoAfterARestart() {
        val id = make("Page 1.png", "More/Page 2.png")
        assertTrue("nothing may be in the shared folder yet", filesIn(shared).isEmpty())
        assertEquals(WaitingExports.Waiting(listOf(id), unfinished = false), exports().waiting())
        assertFalse(exports().takeUnfinished())

        val files = exports().release(id)!!
        assertEquals(listOf("in Page 1.png", "in More/Page 2.png"), files.map { it.readText() })
        assertTrue(files.all { it.canonicalPath.startsWith(shared.canonicalPath + File.separator) })
        assertTrue("nothing may be left in private storage", filesIn(root).isEmpty())
        assertEquals(WaitingExports.Waiting(), exports().waiting())
    }

    @Test
    fun onlyOneWindowGetsAnExport() {
        val id = make()
        assertEquals(1, exports().release(id)!!.size)
        assertNull(exports().release(id))
    }

    @Test
    fun theOldestIsAskedAboutFirstAndOnlyTheChosenOneGoes() {
        val first = make()
        val second = make()
        assertNotEquals(first, second)
        assertEquals(listOf(first, second), exports().waiting().ready)
        exports().remove(first)
        assertEquals(listOf(second), exports().waiting().ready)
        assertEquals(1, exports().release(second)!!.size)
    }

    @Test
    fun aFailedExportLeavesNoFilesAndIsReportedOnce() {
        for (fails in listOf<(File) -> List<File>>(
            { dir -> File(dir, "half.zip").writeText("half"); throw IllegalStateException("disk full") },
            { emptyList() },
            // Outside its folder.
            { _ -> listOf(File(temp.root, "elsewhere.zip").apply { writeText("x") }) },
        )) {
            assertTrue(runCatching { exports().make(fails) }.isFailure)
            assertTrue(filesIn(root).isEmpty())
            assertEquals(WaitingExports.Waiting(unfinished = true), exports().waiting())
            assertTrue(exports().takeUnfinished())
            assertFalse(exports().takeUnfinished())
            assertEquals(WaitingExports.Waiting(), exports().waiting())
        }
        assertTrue("a file outside its folder is left alone", File(temp.root, "elsewhere.zip").exists())
    }

    @Test
    fun oneWithoutEvenAFolderIsReportedToo() {
        // A file is in the way, so no folder can be made.
        root.parentFile!!.mkdirs()
        root.writeText("in the way")
        assertTrue(runCatching { exports().make { listOf(File(it, "Library.zip")) } }.isFailure)
        assertEquals(WaitingExports.Waiting(unfinished = true), exports().waiting())
        assertTrue(exports().takeUnfinished())
        assertEquals(WaitingExports.Waiting(), exports().waiting())
    }

    /** The system ended the app halfway: the files are there, but not the list. */
    @Test
    fun oneTheSystemEndedIsNeverOpened() {
        val half = File(root, "123/files").apply { mkdirs() }
        File(half, "Library.zip").writeText("half")
        File(root, "123/ready.new").writeText("Library.zip")
        val other = make()
        assertEquals(WaitingExports.Waiting(listOf(other), unfinished = true), exports().waiting())
        assertNull(exports().release("123"))
        assertTrue(exports().takeUnfinished())
        assertEquals(WaitingExports.Waiting(listOf(other)), exports().waiting())
    }

    @Test
    fun anExportBeingMadeIsNeitherUnfinishedNorTakenAway() {
        val started = CountDownLatch(1)
        val goOn = CountDownLatch(1)
        var id = ""
        val making = thread {
            id = exports().make { dir ->
                started.countDown()
                goOn.await()
                listOf(File(dir, "Library.zip").apply { writeText("whole") })
            }
        }
        started.await()
        // Another window looks.
        assertEquals(WaitingExports.Waiting(), exports().waiting())
        assertFalse(exports().takeUnfinished())
        goOn.countDown()
        making.join()
        // Held: whoever made it goes first, and nobody is asked yet.
        assertEquals(WaitingExports.Waiting(), exports().waiting())
        assertFalse(exports().takeUnfinished())
        val before = WaitingExports.changes.value
        exports().letGo(id)
        assertNotEquals(before, WaitingExports.changes.value)
        assertEquals(WaitingExports.Waiting(listOf(id)), exports().waiting())
        assertEquals("whole", exports().release(id)!!.single().readText())
    }

    @Test
    fun whoMadeItCanOpenItBeforeAnyoneIsAsked() {
        val id = exports().make { dir -> listOf(File(dir, "Library.zip").apply { writeText("whole") }) }
        assertEquals("whole", exports().release(id)!!.single().readText())
        exports().letGo(id)
        assertEquals(WaitingExports.Waiting(), exports().waiting())
    }

    @Test
    fun onlyItsOwnFoldersCount() {
        File(root, "notes").mkdirs()
        File(root, "notes/keep.txt").writeText("keep")
        val outside = File(temp.root, "outside").apply { mkdirs() }
        File(outside, "keep.txt").writeText("keep")
        for (id in listOf("", "..", "../outside", "notes", "1/../../outside", "404")) {
            exports().remove(id)
            assertNull(id, exports().release(id))
        }
        assertFalse(exports().takeUnfinished())
        assertEquals(WaitingExports.Waiting(), exports().waiting())
        assertEquals(listOf("keep.txt"), filesIn(File(root, "notes")))
        assertEquals(listOf("keep.txt"), filesIn(outside))
    }
}
