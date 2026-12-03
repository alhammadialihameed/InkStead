// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.cloudfolder

import java.io.ByteArrayInputStream
import java.io.File
import java.io.FileNotFoundException
import java.io.IOException
import java.io.InputStream
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

/** A picked folder in memory, like SafFolderTree without DocumentsContract. */
class FakeTree : FolderTree {
    val files = sortedMapOf<String, ByteArray>()
    val folders = sortedSetOf<String>()
    private var clock = 1_000L
    private val modified = HashMap<String, Long>()
    var reachable = true
    val unreadable = HashSet<String>()

    fun put(path: String, text: String) {
        files[path] = text.toByteArray()
        modified[path] = ++clock
        var parent = path.substringBeforeLast('/', "")
        while (parent.isNotEmpty()) {
            folders += parent
            parent = parent.substringBeforeLast('/', "")
        }
    }

    fun text(path: String): String? = files[path]?.decodeToString()

    private fun check() {
        if (!reachable) throw FolderUnreachable("gone")
    }

    override fun list(): List<RemoteFile> {
        check()
        return folders.map { RemoteFile(it, true, 0, 0) } + files.keys.map { stat(it)!! }
    }

    override fun stat(path: String): RemoteFile? {
        check()
        if (path in folders) return RemoteFile(path, true, 0, 0)
        val bytes = files[path] ?: return null
        return RemoteFile(path, false, bytes.size.toLong(), modified.getValue(path))
    }

    override fun read(path: String): InputStream {
        check()
        if (path in unreadable) throw IOException("cannot read $path")
        return ByteArrayInputStream(files[path] ?: throw FileNotFoundException(path))
    }

    override fun write(path: String, from: InputStream) {
        check()
        put(path, from.readBytes().decodeToString())
    }

    override fun makeFolder(path: String) {
        check()
        put("$path/.keep", "")
        files.remove("$path/.keep")
    }

    override fun delete(path: String) {
        check()
        files.keys.removeAll { it == path || it.startsWith("$path/") }
        folders.removeAll { it == path || it.startsWith("$path/") }
    }
}

/** The core's side, scripted: hands out [plan] and records what was reported. */
class ScriptedLibrary(var plan: List<MirrorStep> = emptyList()) : CloudFolderLibrary {
    val done = ArrayList<Pair<MirrorStep, RemoteFile?>>()
    var rescans = 0
    var listed: List<RemoteFile> = emptyList()

    override val isCloudFolder: Boolean = true

    override fun rescan(): CloudFolderStatus {
        rescans++
        return CloudFolderStatus(notLocal = listOf("a.pdf"))
    }

    override fun status(): CloudFolderStatus = CloudFolderStatus.EMPTY

    override fun mirrorPlan(remote: List<RemoteFile>, deviceName: String): List<MirrorStep> {
        listed = remote
        return plan
    }

    override fun mirrorDone(step: MirrorStep, remote: RemoteFile?) {
        done += step to remote
    }
}

class FolderMirrorTest {
    @get:Rule
    val tmp = TemporaryFolder()

    private val tree = FakeTree()
    private val library = ScriptedLibrary()

    private fun root(): File = tmp.root

    private fun local(path: String) = File(root(), path)

    private fun write(path: String, text: String) {
        local(path).apply { parentFile?.mkdirs() }.writeText(text)
    }

    private fun mirror() = FolderMirror(tree, library, root(), "Pixel Tablet")

    @Test
    fun pullsAndPushesFilesAndReportsTheFolderAsItIsNow() {
        tree.put("Notes/From iPad.md", "# iPad")
        write("Notes/From tablet.md", "# tablet")
        library.plan = listOf(
            MirrorStep(MirrorAction.Pull, "Notes/From iPad.md"),
            MirrorStep(MirrorAction.Push, "Notes/From tablet.md"),
        )

        val result = mirror().run()

        assertEquals("# iPad", local("Notes/From iPad.md").readText())
        assertEquals("# tablet", tree.text("Notes/From tablet.md"))
        assertEquals(2, result.steps)
        assertEquals(0, result.failed)
        assertEquals(listOf("a.pdf"), result.status.notLocal)
        assertEquals(1, library.rescans)
        assertEquals(tree.stat("Notes/From iPad.md"), library.done[0].second)
        assertEquals(tree.stat("Notes/From tablet.md"), library.done[1].second)
        // The plan was made from the whole listing, folders included.
        assertTrue(library.listed.any { it.path == "Notes" && it.isDir })
        // No half-written file is left next to the pulled one.
        assertFalse(local("Notes").list()!!.any { it.endsWith(FolderMirror.TMP_SUFFIX) })
    }

    @Test
    fun deletesAndMakesFoldersOnBothSides() {
        tree.put("Old/gone.md", "x")
        write("Stale/old.png", "png")
        library.plan = listOf(
            MirrorStep(MirrorAction.MakeFolderThere, "Projects/2026"),
            MirrorStep(MirrorAction.MakeFolderHere, "Inbox"),
            MirrorStep(MirrorAction.DeleteThere, "Old"),
            MirrorStep(MirrorAction.DeleteHere, "Stale"),
        )

        mirror().run()

        assertTrue("Projects/2026" in tree.folders)
        assertTrue(local("Inbox").isDirectory)
        assertNull(tree.stat("Old/gone.md"))
        assertFalse(local("Stale").exists())
        // Folders and deletes are reported without a remote file.
        assertEquals(4, library.done.size)
        assertTrue(library.done.all { it.second == null })
    }

    @Test
    fun keepBothKeepsThisVersionUnderTheCopyNameAndPullsTheOther() {
        tree.put("Diagram.png", "theirs")
        write("Diagram.png", "mine")
        val copy = "Diagram (conflict Pixel Tablet 2026-10-31 1405).png"
        library.plan = listOf(MirrorStep(MirrorAction.KeepBoth, "Diagram.png", copy))

        mirror().run()

        assertEquals("theirs", local("Diagram.png").readText())
        assertEquals("mine", local(copy).readText())
        assertEquals("theirs", tree.text("Diagram.png"))
        assertEquals("mine", tree.text(copy))
        assertEquals(
            listOf(
                MirrorStep(MirrorAction.KeepBoth, "Diagram.png", copy) to tree.stat("Diagram.png"),
                MirrorStep(MirrorAction.Push, copy) to tree.stat(copy),
            ),
            library.done,
        )
    }

    @Test
    fun aStepThatFailsIsLeftForNextTimeAndTheRunGoesOn() {
        tree.put("broken.pdf", "x")
        tree.put("fine.md", "ok")
        tree.unreadable += "broken.pdf"
        library.plan = listOf(MirrorStep(MirrorAction.Pull, "broken.pdf"), MirrorStep(MirrorAction.Pull, "fine.md"))

        val result = mirror().run()

        assertEquals(1, result.failed)
        assertFalse(local("broken.pdf").exists())
        assertEquals("ok", local("fine.md").readText())
        // Only the step that worked is reported, so the other one is planned again.
        assertEquals(listOf("fine.md"), library.done.map { it.first.path })
        assertEquals(1, library.rescans)
    }

    @Test
    fun aFolderThatCannotBeReachedStopsTheRun() {
        tree.reachable = false
        library.plan = listOf(MirrorStep(MirrorAction.Push, "a.md"))
        try {
            mirror().run()
            fail("expected FolderUnreachable")
        } catch (e: FolderUnreachable) {
            // The Library location screen says it can't reach the folder.
        }
        assertEquals(0, library.rescans)
        assertTrue(library.done.isEmpty())
    }

    @Test
    fun pathsThatLeaveTheWorkingCopyAreRefused() {
        library.plan = listOf(MirrorStep(MirrorAction.DeleteHere, "../outside"))
        val outside = File(root().parentFile, "outside").apply { writeText("keep") }
        try {
            val result = mirror().run()
            assertEquals(1, result.failed)
            assertTrue(outside.exists())
        } finally {
            outside.delete()
        }
    }

    @Test
    fun cloneOnlyFillsAnEmptyFolderAndNeverWritesOverAFile() {
        tree.put("Notes/Plan.md", "# from the cloud")
        write("Notes/Plan.md", "# an edit only on this device")

        try {
            FolderMirror.clone(tree, root())
            fail("it cloned into a working copy")
        } catch (e: java.io.IOException) {
            // Refused before any write.
        }
        assertEquals("# an edit only on this device", local("Notes/Plan.md").readText())
    }

    @Test
    fun planningLeavesBothSidesAsTheyAre() {
        tree.put("Notes/From iPad.md", "# iPad")
        write("Notes/From tablet.md", "# tablet")
        library.plan = listOf(
            MirrorStep(MirrorAction.Pull, "Notes/From iPad.md"),
            MirrorStep(MirrorAction.Push, "Notes/From tablet.md"),
            MirrorStep(MirrorAction.DeleteThere, "Notes/From iPad.md"),
        )

        val planned = mirror().plan()

        assertEquals(3, planned.size)
        assertEquals("# iPad", tree.text("Notes/From iPad.md"))
        assertEquals(null, tree.text("Notes/From tablet.md"))
        assertFalse(local("Notes/From iPad.md").exists())
        assertTrue("no step was done or reported", library.done.isEmpty())
    }

    @Test
    fun aNewWorkingCopyFolderIsAlwaysOneThisCallMade() {
        val libraries = tmp.newFolder("libraries")
        File(libraries, "Inkstead").mkdir()
        File(libraries, "Inkstead/edit.md").writeText("only here")

        val first = CloudFolderText.makeFreeFolder(libraries, "Inkstead")
        val second = CloudFolderText.makeFreeFolder(libraries, "Inkstead")

        assertEquals("Inkstead 2", first.name)
        assertEquals("Inkstead 3", second.name)
        assertTrue(first.isDirectory && first.list()!!.isEmpty())
        assertEquals("only here", File(libraries, "Inkstead/edit.md").readText())
    }

    @Test
    fun cloneCopiesTheFolderButNotWhatStaysOnOneDevice() {
        tree.put(".inkstead/library.json", "{}")
        tree.put(".inkstead/crdt/ipad/0001.log", "log")
        tree.put(".inkstead/local/index/segment", "index")
        tree.put("Notes/Plan.md", "# Plan")
        tree.put("Notes/.Scan.pdf.icloud", "stand-in")
        tree.put("Notes/half.md.inkstead-tmp", "half")

        val copied = FolderMirror.clone(tree, root())

        assertEquals("{}", local(".inkstead/library.json").readText())
        assertEquals("log", local(".inkstead/crdt/ipad/0001.log").readText())
        assertEquals("# Plan", local("Notes/Plan.md").readText())
        assertFalse(local(".inkstead/local").exists())
        assertFalse(local("Notes/.Scan.pdf.icloud").exists())
        assertFalse(local("Notes/half.md.inkstead-tmp").exists())

        FolderMirror.recordClone(library, copied)
        val reported = library.done.associate { it.first.path to it.first.action }
        assertEquals(MirrorAction.Pull, reported["Notes/Plan.md"])
        assertEquals(MirrorAction.MakeFolderHere, reported["Notes"])
        assertFalse(reported.keys.any { it.startsWith(".inkstead/local") })
        assertEquals(tree.stat("Notes/Plan.md"), library.done.first { it.first.path == "Notes/Plan.md" }.second)
    }

    @Test
    fun statusLinesAndNames() {
        assertEquals(FolderState.UpToDate, CloudFolderText.state(CloudFolderStatus.EMPTY, reachable = true))
        assertEquals(FolderState.Waiting(2), CloudFolderText.state(CloudFolderStatus(notLocal = listOf("a", "b"), waiting = listOf("c")), true))
        assertEquals(FolderState.Checking(1), CloudFolderText.state(CloudFolderStatus(waiting = listOf("c")), true))
        assertEquals(FolderState.Unreachable, CloudFolderText.state(CloudFolderStatus(notLocal = listOf("a")), reachable = false))

        assertEquals("Work_Notes", CloudFolderText.safeName("Work/Notes"))
        assertEquals("Inkstead", CloudFolderText.safeName("  ..  "))
        assertEquals("Inkstead", CloudFolderText.freeName("Inkstead") { false })
        assertEquals("Inkstead 3", CloudFolderText.freeName("Inkstead") { it == "Inkstead" || it == "Inkstead 2" })
    }

    /** A folder that can't be made stops at once with an error; it never loops looking for a free name. */
    @Test(timeout = 10_000)
    fun aFolderThatCantBeMadeStopsWithAnError() {
        val root = java.io.File(System.getProperty("java.io.tmpdir"), "inkstead-nofolder-" + System.nanoTime())
        // The parent doesn't exist, so every mkdir fails while nothing is at that name.
        try {
            CloudFolderText.makeFreeFolder(java.io.File(root, "missing"), "Inkstead")
            org.junit.Assert.fail("it made a folder")
        } catch (e: java.io.IOException) {
            // Stopped at once, for this reason, not after trying every name.
            assertTrue(e.message.orEmpty().startsWith("can't make a folder"))
        }
        try {
            CloudFolderText.freeName("Inkstead") { true }
            org.junit.Assert.fail("it found a name")
        } catch (e: java.io.IOException) {
            // Gave up after the limit.
        }
    }
}
