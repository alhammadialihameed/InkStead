// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.exchange

import org.inkstead.app.exchange.WaitingExports.Removal
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File
import java.io.IOException
import java.util.concurrent.CountDownLatch
import kotlin.concurrent.thread

/** Exports wait in private storage until they are opened or removed, also after a restart. */
class WaitingExportsTest {
    @get:Rule
    val temp = TemporaryFolder()

    private val root by lazy { File(temp.root, "private") }
    private val shared by lazy { File(temp.root, "cache/export") }

    /** What the app knows while it runs. [restart] forgets it. */
    private var session = WaitingExports.Session()

    private fun restart() {
        session = WaitingExports.Session()
    }

    /** Another window each time, in the same app. */
    private fun exports(disk: WaitingExports.Disk = WaitingExports.Disk()) = WaitingExports(root, shared, session, disk)

    private fun make(vararg names: String = arrayOf("Library.zip")): String = exports().make { dir ->
        names.map { name -> File(dir, name).apply { parentFile!!.mkdirs(); writeText("in $name") } }
    }.also { exports().letGo(it) }

    /** Whether [id] is removed now. */
    private fun remove(id: String, disk: WaitingExports.Disk = WaitingExports.Disk()) = exports(disk).remove(id) == Removal.Removed

    /** A disk that can't read [file], or tell its size, the first [times] times. */
    private fun cantRead(file: File, times: Int) = object : WaitingExports.Disk() {
        private var left = times
        private fun failFor(read: File) {
            if (read == file && left-- > 0) throw IOException("can't be read now")
        }
        override fun read(file: File): String = super.read(file.also(::failFor))
        override fun length(file: File): Long? = super.length(file.also(::failFor))
    }

    /** Takes export [id] as it opens. */
    private fun open(id: String): List<File>? = exports().take(id)?.also { exports().opened(id) }

    private fun filesIn(folder: File) = folder.walkTopDown().filter { it.isFile }.map { it.name }.toList()

    @Test
    fun aFinishedExportWaitsInPrivateStorageAlsoAfterARestart() {
        val id = make("Page 1.png", "More/Page 2.png")
        assertTrue("nothing may be in the shared folder yet", filesIn(shared).isEmpty())
        assertEquals(WaitingExports.Waiting(listOf(id)), exports().waiting())
        restart()
        assertEquals(WaitingExports.Waiting(listOf(id)), exports().waiting())

        val files = open(id)!!
        assertEquals(listOf("in Page 1.png", "in More/Page 2.png"), files.map { it.readText() })
        assertTrue(files.all { it.canonicalPath.startsWith(shared.canonicalPath + File.separator) })
        assertTrue("nothing may be left in private storage", filesIn(root).isEmpty())
        assertEquals(WaitingExports.Waiting(), exports().waiting())
    }

    @Test
    fun onlyOneWindowGetsAnExport() {
        val id = make()
        assertEquals(1, exports().take(id)!!.size)
        assertNull("it is being opened", exports().take(id))
        assertEquals(WaitingExports.Waiting(), exports().waiting())
        assertTrue(remove(id))
        assertTrue("another window leaves it alone", File(shared, "$id/Library.zip").isFile)
        exports().opened(id)
        assertNull(exports().take(id))
        assertTrue("the app that reads it still can", File(shared, "$id/Library.zip").isFile)
        restart()
        assertEquals(WaitingExports.Waiting(), exports().waiting())
    }

    @Test
    fun theOldestIsAskedAboutFirstAndOnlyTheChosenOneGoes() {
        val first = make()
        val second = make()
        assertNotEquals(first, second)
        assertEquals(listOf(first, second), exports().waiting().ready)
        assertTrue(remove(first))
        assertEquals(listOf(second), exports().waiting().ready)
        assertEquals(1, open(second)!!.size)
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
            val failed = exports().waiting()
            assertEquals(WaitingExports.Waiting(unfinished = listOf(failed.unfinished.single())), failed)
            restart()
            assertEquals(failed, exports().waiting())
            assertTrue(remove(failed.unfinished.single()))
            assertEquals(WaitingExports.Waiting(), exports().waiting())
        }
        assertTrue("a file outside its folder is left alone", File(temp.root, "elsewhere.zip").exists())
    }

    @Test
    fun oneWithoutEvenAFolderIsReportedToo() {
        // A file is in the way, so no folder can be made.
        root.parentFile!!.mkdirs()
        root.writeText("in the way")
        val started = 1_700_000_000_000L
        val pinned = WaitingExports(root, shared, session, clock = { started })
        assertTrue(runCatching { pinned.make { listOf(File(it, "Library.zip")) } }.isFailure)
        val id = exports().waiting().unfinished.single()
        assertEquals("it says when it started", started, WaitingExports.startedMs(id))
        assertTrue(remove(id))
        assertEquals(WaitingExports.Waiting(), exports().waiting())
    }

    /** The system ended the app halfway: the files are there, but not the list. */
    @Test
    fun oneTheSystemEndedIsNeverOpened() {
        val half = File(root, "123/files").apply { mkdirs() }
        File(half, "Library.zip").writeText("half")
        File(root, "123/ready.new").writeText("Library.zip")
        val other = make()
        assertEquals(WaitingExports.Waiting(listOf(other), listOf("123")), exports().waiting())
        assertNull(exports().take("123"))
        assertTrue(remove("123"))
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
        assertTrue(remove(root.list()!!.single()))
        assertEquals("it is still being made", 1, root.list()!!.size)
        goOn.countDown()
        making.join()
        // Held: whoever made it goes first, and nobody is asked yet.
        assertEquals(WaitingExports.Waiting(), exports().waiting())
        val before = exports().changes.value
        exports().letGo(id)
        assertNotEquals(before, exports().changes.value)
        assertEquals(WaitingExports.Waiting(listOf(id)), exports().waiting())
        assertEquals("whole", open(id)!!.single().readText())
    }

    @Test
    fun whoMadeItCanOpenItBeforeAnyoneIsAsked() {
        val id = exports().make { dir -> listOf(File(dir, "Library.zip").apply { writeText("whole") }) }
        assertEquals("whole", open(id)!!.single().readText())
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
            remove(id)
            assertNull(id, exports().take(id))
        }
        assertEquals(WaitingExports.Waiting(), exports().waiting())
        assertEquals(listOf("keep.txt"), filesIn(File(root, "notes")))
        assertEquals(listOf("keep.txt"), filesIn(outside))
    }

    /** The share sheet threw: the export goes back to private storage, waits, and can be tried again. */
    @Test
    fun oneThatCouldNotBeOpenedGoesBackAndWaits() {
        val id = make("Page 1.png", "More/Page 2.png")
        exports().take(id)!!
        exports().putBack(id, failed = true)
        assertTrue("it may not stay in the shared folder", filesIn(shared).isEmpty())
        assertEquals(WaitingExports.Waiting(listOf(id), notOpened = setOf(id)), exports().waiting())
        assertEquals(2, open(id)!!.size)
        assertEquals(WaitingExports.Waiting(), exports().waiting())
    }

    /** The app ended after the files moved, and before they opened. */
    @Test
    fun oneThatWasMovedButNeverOpenedIsAskedAboutAfterARestart() {
        val id = make()
        exports().take(id)!!
        restart()
        assertEquals(WaitingExports.Waiting(listOf(id)), exports().waiting())
        assertTrue("it is in private storage again", filesIn(shared).isEmpty())
        assertEquals("in Library.zip", open(id)!!.single().readText())
    }

    @Test
    fun oneWithAMissingOrShorterFileIsNeverOffered() {
        for (damage in listOf<(File) -> Unit>({ it.delete() }, { it.writeText("in") }, { it.delete(); it.mkdirs() })) {
            val id = make("Page 1.png", "Page 2.png")
            damage(File(root, "$id/files/Page 2.png"))
            for (again in 1..2) {
                assertEquals(WaitingExports.Waiting(unfinished = listOf(id)), exports().waiting())
                assertNull(exports().take(id))
                restart()
            }
            assertTrue(remove(id))
            assertEquals(WaitingExports.Waiting(), exports().waiting())
        }
    }

    /** EX-6: for a moment, its list or one of its files can't be read. That doesn't say anything is wrong with it. */
    @Test
    fun oneThatCantBeReadForAMomentIsKeptAndOfferedAgain() {
        for (which in listOf("ready", "files/Page 2.png")) {
            val id = make("Page 1.png", "Page 2.png")
            val disk = cantRead(File(root, "$id/$which"), times = 1)
            assertEquals(which, WaitingExports.Waiting(unreadable = listOf(id)), exports(disk).waiting())
            assertEquals("$which: it can be read again", WaitingExports.Waiting(listOf(id)), exports(disk).waiting())
            assertNull(which, exports(cantRead(File(root, "$id/$which"), times = 1)).take(id))
            assertEquals(which, 2, open(id)!!.size)
        }
    }

    /** EX-6: it was reported as not whole, and someone chooses Done. It's checked again first. */
    @Test
    fun onlyOneThatIsStillNotWholeIsRemovedAfterAReport() {
        val id = make("Page 1.png", "Page 2.png")
        assertEquals("it's whole", Removal.Kept, exports().remove(id, onlyNotWhole = true))
        val cantBeRead = cantRead(File(root, "$id/ready"), times = 1)
        assertEquals("it can't be read", Removal.Kept, exports(cantBeRead).remove(id, onlyNotWhole = true))
        assertEquals(WaitingExports.Waiting(listOf(id)), exports().waiting())

        File(root, "$id/files/Page 2.png").writeText("in")
        val sizeUnknown = cantRead(File(root, "$id/files/Page 1.png"), times = 1)
        assertEquals("one file can't be checked", Removal.Kept, exports(sizeUnknown).remove(id, onlyNotWhole = true))
        assertTrue(File(root, "$id/files/Page 1.png").isFile)
        assertEquals("now it's certain", Removal.Removed, exports().remove(id, onlyNotWhole = true))
        assertEquals(WaitingExports.Waiting(), exports().waiting())
    }

    /** When it can't be told whether its files were taken, they stay where they are, and nothing is removed. */
    @Test
    fun filesOfAListThatCantBeReadStayWhereTheyAre() {
        val id = make()
        exports().take(id)!!
        restart()
        val disk = cantRead(File(root, "$id/ready"), times = 2)
        assertEquals(WaitingExports.Waiting(unreadable = listOf(id)), exports(disk).waiting())
        assertTrue(File(shared, "$id/Library.zip").isFile)
        assertEquals(Removal.Failed, exports(cantRead(File(root, "$id/ready"), times = 1)).remove(id))
        assertEquals(WaitingExports.Waiting(listOf(id)), exports(disk).waiting())
        assertEquals("in Library.zip", open(id)!!.single().readText())
    }

    /** "It's still here" may only be said of one that was whole at that moment. */
    @Test
    fun oneThatCouldNotBeOpenedIsOnlyCalledStillHereWhenItIsWhole() {
        val id = make()
        exports().take(id)!!
        exports().putBack(id, failed = true)
        assertEquals(setOf(id), exports().waiting().notOpened)
        assertEquals(WaitingExports.Waiting(unreadable = listOf(id)), exports(cantRead(File(root, "$id/ready"), times = 2)).waiting())
        File(root, "$id/files/Library.zip").delete()
        assertEquals(WaitingExports.Waiting(unfinished = listOf(id)), exports().waiting())
    }

    /**
     * EX-8: a damaged list can have any name in it, also one that can't be a path. Only that export isn't whole. A good
     * one, older or newer, is still offered, nothing outside its folder counts or goes, and nothing throws.
     */
    @Test
    fun aBadNameInAListOnlyAffectsItsOwnExport() {
        val outside = File(temp.root, "outside.txt").apply { writeText("outside") }
        for (list in listOf(
            "2 Page\u0000.png",
            "13 Page 1.png\n2 Page\u0000.png",
            // Each of these would be there in its full size, if it counted.
            "11 ../ready",
            "16 x/../../ready",
            "7 ../../../outside.txt",
            "7 ${outside.path}",
            "0 .",
            "0 ",
            "0 Page 1.png/",
            "0 x//Page 1.png",
        )) {
            val older = make("Older.zip")
            val bad = make("Page 1.png")
            val newer = make("Newer.zip")
            File(root, "$bad/ready").writeText(list)
            assertEquals(list, WaitingExports.Waiting(listOf(older, newer), listOf(bad)), exports().waiting())
            assertNull(list, exports().take(bad))
            assertEquals(list, WaitingExports.Waiting(listOf(older, newer), listOf(bad)), exports().waiting())
            assertEquals(list, "in Older.zip", open(older)!!.single().readText())
            assertEquals(list, Removal.Removed, exports().remove(bad, onlyNotWhole = true))
            assertEquals(list, "in Newer.zip", open(newer)!!.single().readText())
            assertEquals(list, WaitingExports.Waiting(), exports().waiting())
            assertEquals(list, "outside", outside.readText())
        }
    }

    /** EX-8: any other error with one export only makes that one unreadable. It's kept, and nothing throws. */
    @Test
    fun anUnexpectedErrorOnlyAffectsItsOwnExport() {
        for (error in listOf(IllegalStateException("unexpected"), SecurityException("not allowed"), java.nio.file.InvalidPathException("x", "bad"))) {
            val older = make("Older.zip")
            val bad = make("Page 1.png")
            val newer = make("Newer.zip")
            val disk = object : WaitingExports.Disk() {
                private fun failFor(file: File) {
                    if (bad in file.path.split(File.separatorChar)) throw error
                }
                override fun read(file: File): String = super.read(file.also(::failFor))
                override fun length(file: File): Long? = super.length(file.also(::failFor))
                override fun rename(from: File, to: File): Boolean = super.rename(from.also(::failFor), to)
                override fun delete(file: File): Boolean = super.delete(file.also(::failFor))
            }
            assertEquals("$error", WaitingExports.Waiting(listOf(older, newer), unreadable = listOf(bad)), exports(disk).waiting())
            assertNull("$error", exports(disk).take(bad))
            assertEquals("$error", Removal.Kept, exports(disk).remove(bad, onlyNotWhole = true))
            assertEquals("$error", Removal.Failed, exports(disk).remove(bad))
            assertEquals("$error: all of it is still there", WaitingExports.Waiting(listOf(older, bad, newer)), exports().waiting())
            // Also while it's being opened.
            exports().take(bad)!!
            exports(disk).putBack(bad, failed = true)
            assertEquals("$error", WaitingExports.Waiting(listOf(older, bad, newer), notOpened = setOf(bad)), exports().waiting())
            exports().take(bad)!!
            exports(disk).opened(bad)
            restart()
            assertEquals("$error: asked again after a restart", WaitingExports.Waiting(listOf(older, bad, newer)), exports().waiting())
            for (id in listOf(older, bad, newer)) assertTrue("$error", remove(id))
        }
    }

    /** A folder that can't be made, or that throws, is the same as one that isn't there: the export waits. */
    @Test
    fun aSharedFolderThatCantBeMadeThrowsNothing() {
        val id = make()
        val disk = object : WaitingExports.Disk() {
            override fun makeFolder(folder: File): Boolean = throw SecurityException("not allowed")
        }
        assertNull(exports(disk).take(id))
        assertEquals(WaitingExports.Waiting(listOf(id), notOpened = setOf(id)), exports().waiting())
        assertEquals(1, open(id)!!.size)
    }

    /** Removing stopped halfway: whatever is left isn't an export, and goes at the next look. */
    @Test
    fun halfRemovedIsNeverOffered() {
        val id = make("Page 1.png", "Page 2.png")
        var deleted = 0
        // Only one page can be deleted. Counting any first delete would depend on the order the folder is listed in,
        // which differs between file systems: when its list comes first, both pages would stay.
        val stops = object : WaitingExports.Disk() {
            override fun delete(file: File): Boolean = file.name.endsWith(".png") && deleted++ < 1 && super.delete(file)
        }
        assertTrue(remove(id, stops))
        assertEquals("one file is left", 1, filesIn(root).count { it.endsWith(".png") })
        for (again in 1..2) {
            assertNull(exports().take(id))
            assertEquals("it says that something is left", WaitingExports.Waiting(leftovers = true), exports(stops).waiting())
            restart()
        }
        assertEquals(WaitingExports.Waiting(), exports().waiting())
        assertEquals(emptyList<String>(), root.list()!!.toList())
    }

    /** The clock went back, so an export could get the number of an older one that another app may still be reading. */
    @Test
    fun aNewExportNeverUsesAnOldNumber() {
        // A clock that stays at the start of the used numbers, so the export always has to step past all of them.
        val now = 1_700_000_000_000L
        for (number in now..now + 2_000) {
            when (number % 3) {
                0L -> File(shared, "$number").mkdirs()
                1L -> File(root, "$number").mkdirs()
                else -> File(root, "$number.gone").mkdirs()
            }
        }
        val pinned = WaitingExports(root, shared, session, clock = { now })
        val id = pinned.make { dir -> listOf(File(dir, "Library.zip").apply { writeText("in Library.zip") }) }
        pinned.letGo(id)
        assertEquals(now + 2_001, WaitingExports.startedMs(id))
        assertEquals(1, open(id)!!.size)
    }

    /**
     * Two exports at the same time, as when a screen is made again. Their files and their messages must stay apart, in
     * either order, also when one of them fails.
     */
    @Test
    fun twoExportsAtOnceStayApart() {
        for (secondEndsFirst in listOf(false, true)) for (failing in listOf(null, "first", "second")) {
            val says = "second ends first: $secondEndsFirst, fails: $failing"
            fun start(name: String, goOn: CountDownLatch): Pair<Thread, () -> String?> {
                val started = CountDownLatch(1)
                var id: String? = null
                val making = thread {
                    id = runCatching {
                        exports().make { dir ->
                            started.countDown()
                            goOn.await()
                            if (failing == name) throw IllegalStateException("disk full")
                            listOf(File(dir, "Library.zip").apply { writeText(name) })
                        }
                    }.getOrNull()?.also { exports().letGo(it) }
                }
                started.await()
                return making to { id }
            }
            val goOn = listOf(CountDownLatch(1), CountDownLatch(1))
            val first = start("first", goOn[0])
            val firstNumber = root.list()!!.single()
            val second = start("second", goOn[1])
            val secondNumber = root.list()!!.single { it != firstNumber }
            assertTrue(says, WaitingExports.startedMs(firstNumber) < WaitingExports.startedMs(secondNumber))
            for (next in if (secondEndsFirst) listOf(1, 0) else listOf(0, 1)) {
                goOn[next].countDown()
                listOf(first, second)[next].first.join()
            }
            val numbers = mapOf("first" to firstNumber, "second" to secondNumber)
            val whole = numbers.filterKeys { it != failing }
            assertEquals(says, WaitingExports.Waiting(whole.values.toList(), listOfNotNull(numbers[failing])), exports().waiting())
            assertEquals(says, whole["first"], first.second())
            assertEquals(says, whole["second"], second.second())
            whole.forEach { (name, id) -> assertEquals(says, name, open(id)!!.single().readText()) }
            numbers[failing]?.let { assertTrue(says, remove(it)) }
            assertEquals(says, WaitingExports.Waiting(), exports().waiting())
        }
    }

    /** Makes step [failsAt] fail, or end the app there. Counts every write, rename, delete and new folder. */
    private class FailingDisk(private val failsAt: Int, private val endsTheApp: Boolean, private val after: Boolean) : WaitingExports.Disk() {
        class Ended : Error("the app ended here")

        var steps = 0
            private set
        private var ended = false

        private fun <T> step(failed: () -> T, real: () -> T): T {
            // After the app ended, nothing more happens on disk.
            if (ended) throw Ended()
            if (steps++ != failsAt) return real()
            if (!endsTheApp) return failed()
            if (after) real()
            ended = true
            throw Ended()
        }

        override fun makeFolder(folder: File) = step({ false }) { super.makeFolder(folder) }
        override fun write(file: File, text: String) = step({ throw IOException("disk full") }) { super.write(file, text) }
        override fun read(file: File) = step({ throw IOException("can't be read now") }) { super.read(file) }
        override fun length(file: File) = step({ throw IOException("can't be read now") }) { super.length(file) }
        override fun rename(from: File, to: File) = step({ false }) { super.rename(from, to) }
        override fun delete(file: File) = step({ false }) { super.delete(file) }
    }

    /** What the person sees an export do, in the order it happens. */
    private enum class Way { Opens, FailsToOpenThenOpens, Removed }

    /**
     * Each step on disk fails once, or the app ends right before or after it. Whatever happens, after a restart an export
     * is whole and offered, or reported, or it went where the person sent it. A damaged one is never offered.
     */
    @Test
    fun whateverFailsNothingIsLostWithoutAWord() {
        for (way in Way.entries) for ((endsTheApp, after) in listOf(false to false, true to false, true to true)) {
            var failsAt = 0
            while (true) {
                assertTrue("too many steps", failsAt < 100)
                val says = "$way, step $failsAt, ends the app: $endsTheApp, after it: $after"
                val disk = FailingDisk(failsAt, endsTheApp, after)
                restart()
                var made = false
                var opened = 0
                var removed = false
                var ended = false
                var number: String? = null
                fun open(id: String) {
                    val files = exports(disk).take(id) ?: return
                    assertEquals(says, listOf("one", "two"), files.map { it.readText() })
                    opened++
                    exports(disk).opened(id)
                }
                try {
                    val id = exports(disk).make { dir ->
                        number = dir.parentFile!!.name
                        listOf("one", "two").map { File(dir, it).apply { writeText(it) } }
                    }
                    made = true
                    exports(disk).letGo(id)
                    when (way) {
                        Way.Opens -> open(id)
                        Way.FailsToOpenThenOpens -> {
                            exports(disk).take(id)?.let { exports(disk).putBack(id, failed = true) }
                            open(id)
                        }
                        Way.Removed -> removed = remove(id, disk)
                    }
                } catch (e: FailingDisk.Ended) {
                    ended = true
                } catch (e: IOException) {
                    assertFalse(says, made)
                }
                val reached = disk.steps > failsAt
                if (!ended && !made) assertEquals("$says: it must be reported at once", 1, exports().waiting().unfinished.size)
                val known = exports().waiting().unfinished.size
                restart()
                val left = exports().waiting()
                assertTrue("$says: at most once: $left", left.ready.size + left.unfinished.size <= 1)
                assertFalse("$says: everything can be deleted now", left.leftovers)
                // Only an export that never had a folder is forgotten by a restart. While the app ran, it was reported.
                val neverHadAFolder = !made && (number == null)
                if (!neverHadAFolder) {
                    // Removing may stop right after its first step: then it's gone, as the person asked.
                    val asked = opened > 0 || removed || (way == Way.Removed && made && ended)
                    if (!asked) assertEquals("$says: $left", 1, left.ready.size + left.unfinished.size)
                } else if (!ended) {
                    assertEquals(says, 1, known)
                }
                if (made && opened == 0 && !removed && left.unfinished.isNotEmpty()) throw AssertionError("$says: a whole export is called unfinished")
                if (removed) assertEquals("$says: removed for good", WaitingExports.Waiting(), left)
                for (id in left.ready) {
                    assertEquals(says, listOf("one", "two"), this.open(id)!!.map { it.readText() })
                }
                left.unfinished.forEach { id ->
                    assertNull(says, exports().take(id))
                    assertTrue(says, remove(id))
                }
                assertEquals(says, WaitingExports.Waiting(), exports().waiting())
                assertEquals(says, emptyList<String>(), root.list().orEmpty().toList())
                if (!reached) {
                    assertTrue("$way has more steps than this", failsAt > 3)
                    break
                }
                failsAt++
            }
        }
    }
}
