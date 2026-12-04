// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.backup

import java.io.File
import java.nio.file.Files
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.runBlocking
import org.inkstead.app.ink.StubCore
import org.inkstead.app.ink.StubSync
import org.inkstead.app.library.Transport
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test

/**
 * SYN-19 on Android: backups to a document tree (copied by the app), the
 * Nextcloud Login Flow v2 steps, and folder sync over WebDAV in the stub.
 */
class BackupFolderSyncTest {
    /** A document tree in memory. */
    private class MemoryTree : TreeStore {
        val files = LinkedHashMap<String, ByteArray>()
        var failCopy = false
        var failWriteFor: String? = null
        var failList = false
        var writes = 0
        val created = mutableListOf<String>()

        override fun list(tree: String): List<String> {
            check(!failList) { "The folder listing is unavailable." }
            return files.keys.toList()
        }

        override fun docs(tree: String): TreeDocs = object : TreeDocs {
            override fun children(): Map<String, String> = files.keys.associateWith { it }

            override fun create(name: String): Pair<String, String?>? {
                created += name
                files[name] = ByteArray(0)
                return name to name
            }

            override fun write(id: String, file: File) {
                if (failCopy || id == failWriteFor) throw IllegalStateException("The folder is full.")
                writes++
                files[id] = file.readBytes()
            }

            override fun delete(id: String): Boolean = files.remove(id) != null

            override fun rename(id: String, name: String): Boolean = false
        }

        override fun copyOut(tree: String, name: String, dest: File): Boolean {
            val bytes = files[name] ?: return false
            dest.writeBytes(bytes)
            return true
        }
    }

    private class MemoryVault : PasswordVault {
        val stored = HashMap<String, String>()

        override fun password(libraryId: String): String? = stored[libraryId]

        override fun setPassword(libraryId: String, password: String?) {
            if (password == null) stored.remove(libraryId) else stored[libraryId] = password
        }
    }

    private var now = 1_762_570_800_000L // 2025-11-08 03:00 UTC
    private val support = StubBackup(clock = { now })
    private val library = StubCore().openLibrary("memory", null)
    private val service = support.service(library)
    private val tree = MemoryTree()
    private val staging: File = Files.createTempDirectory("inkstead-backup").toFile()
    private val vault = MemoryVault()
    private val schedules = mutableListOf<BackupSchedule?>()
    private val model = BackupModel(
        service, support, vault, io = Dispatchers.Unconfined, onSchedule = { schedules += it },
        store = tree, staging = staging,
    )

    @Test
    fun readsBackupNames() {
        val e = BackupNames.parse("Inkstead-My notes-2026-10-25T0300.zip", 12)!!
        assertEquals("My notes", e.library)
        assertEquals(12L, e.size)
        assertFalse(e.encrypted)
        assertEquals(java.time.Instant.parse("2026-10-25T03:00:00Z").toEpochMilli(), e.createdMs)
        assertTrue(BackupNames.parse("Inkstead-A-b-2026-01-02T0405.zip.age")!!.encrypted)
        assertEquals("A-b", BackupNames.parse("Inkstead-A-b-2026-01-02T0405.zip.age")!!.library)
        assertNull(BackupNames.parse("Inkstead-A-2026-01-02T0405.identity.age"))
        assertNull(BackupNames.parse("notes.zip"))
        assertEquals(
            listOf("Inkstead-A-2026-01-02T0405.identity.age", "Inkstead-A-2026-01-02T0405.recovery.age"),
            BackupNames.keyFiles("Inkstead-A-2026-01-02T0405.zip.age"),
        )
        assertTrue(BackupNames.keyFiles("Inkstead-A-2026-01-02T0405.zip").isEmpty())
    }

    @Test
    fun choosingAFolderForgetsTheServerPassword() = runBlocking {
        assertTrue(model.connect("cloud.example.org", "ali", "app-pass-1"))
        assertEquals("app-pass-1", vault.stored[service.libraryId])
        assertTrue(model.chooseFolder("content://tree/primary%3ABackups", "Backups"))
        assertTrue(model.settings.isFolder)
        assertEquals("Backups", model.settings.folderLabel)
        assertTrue(vault.stored.isEmpty())
        assertEquals(BackupSchedule.Daily, schedules.last())
    }

    /** A backup adds its own files and deletes nothing in the folder, whatever the core lists as old. */
    @Test
    fun backsUpIntoTheTreeAndDeletesNothing() = runBlocking {
        assertTrue(model.chooseFolder("content://tree/primary%3ABackups", "Backups"))
        // Old backups of this library, another library's, and a file of the person's.
        for (d in 1..20) tree.files["Inkstead-Library-2025-09-%02dT0300.zip".format(d)] = ByteArray(1)
        tree.files["Inkstead-Other-2025-09-01T0300.zip"] = ByteArray(1)
        tree.files["notes.txt"] = ByteArray(1)
        val before = tree.files.keys.toSet()
        assertTrue(service.due())
        // No app password is needed for a folder.
        assertTrue(model.backUpNow())
        assertNull(model.lastProblem)
        assertTrue(model.settings.lastBackupMs > 0)
        assertFalse(service.due())
        assertTrue("every file stays", tree.files.keys.containsAll(before))
        assertTrue("Inkstead-Library-2025-11-08T0300.zip" in tree.files)
        // The staging folder is cleaned up.
        assertFalse(File(staging, "make").exists())
        model.loadBackups()
        assertEquals("Inkstead-Library-2025-11-08T0300.zip", model.backups!!.first().name)
    }

    @Test
    fun aFailedCopyIsKeptAndNothingIsDeleted() = runBlocking {
        assertTrue(model.chooseFolder("content://tree/primary%3ABackups", "Backups"))
        tree.files["Inkstead-Library-2025-09-01T0300.zip"] = ByteArray(1)
        tree.failCopy = true
        assertFalse(model.backUpNow())
        assertEquals(BackupProblem.Message("The folder is full."), model.lastProblem)
        assertEquals(setOf("Inkstead-Library-2025-09-01T0300.zip"), tree.files.keys)
        assertEquals(0L, model.settings.lastBackupMs)
    }

    /** A second backup in the same minute finds its name taken: nothing in the folder is written or replaced. */
    @Test
    fun aSecondBackupInTheSameMinuteReplacesNothing() = runBlocking {
        assertTrue(model.chooseFolder("content://tree/primary%3ABackups", "Backups"))
        assertTrue(model.backUpNow())
        val before = tree.files.mapValues { it.value.toList() }
        val written = tree.writes
        assertFalse(model.backUpNow())
        assertEquals(written, tree.writes)
        assertEquals(before, tree.files.mapValues { it.value.toList() })
    }

    private val encryptedName = "Inkstead-Library-2025-11-08T0300.zip.age"
    private val encryptedFiles = BackupNames.keyFiles(encryptedName) + encryptedName

    private fun encryptedService(onFinish: (String, List<String>) -> List<String> = { _, _ -> emptyList() }) =
        object : BackupService by service {
            override fun makeBackupIn(dir: String): BackupMade {
                val folder = File(dir).apply { mkdirs() }
                for (name in encryptedFiles) File(folder, name).writeText(name)
                return BackupMade(BackupNames.parse(encryptedName)!!, encryptedFiles)
            }

            override fun finishBackup(newest: String, error: String, present: List<String>): List<String> {
                assertEquals(encryptedName, newest)
                return onFinish(error, present)
            }
        }

    @Test
    fun aTakenZipNameIsCheckedBeforeCreatingAnyEncryptedBackupFiles() {
        tree.files[encryptedName] = byteArrayOf(9)
        val error = assertThrows(IllegalStateException::class.java) {
            FolderBackup.backUp(encryptedService(), tree, "tree", File(staging, "make"))
        }
        assertTrue(error.cause is AlreadyThere)
        assertTrue(tree.created.isEmpty())
        assertEquals(setOf(encryptedName), tree.files.keys)
        assertArrayEquals(byteArrayOf(9), tree.files[encryptedName])
    }

    @Test
    fun aFailedEncryptedZipCopyRollsBackBothWrittenKeyFiles() {
        val oldName = "Inkstead-Library-2025-09-01T0300.zip.age"
        tree.files[oldName] = byteArrayOf(7)
        tree.failWriteFor = encryptedName
        val error = assertThrows(IllegalStateException::class.java) {
            FolderBackup.backUp(encryptedService(), tree, "tree", File(staging, "make"))
        }
        assertEquals("sync: The folder is full.", error.message)
        assertEquals(encryptedFiles, tree.created)
        assertEquals(2, tree.writes)
        assertEquals(setOf(oldName), tree.files.keys)
        assertArrayEquals(byteArrayOf(7), tree.files[oldName])
    }

    @Test
    fun aCompletedCopyNeedsNoNewListingAndIgnoresReturnedPruneTargets() {
        val oldName = "Inkstead-Library-2025-09-01T0300.zip.age"
        tree.files[oldName] = byteArrayOf(7)
        tree.failList = true
        val finishes = mutableListOf<String>()
        val backup = encryptedService { error, present ->
            assertTrue(present.isEmpty())
            finishes += error
            listOf(oldName)
        }

        assertEquals(encryptedName, FolderBackup.backUp(backup, tree, "tree", File(staging, "make")).name)
        assertEquals(listOf(""), finishes)
        assertEquals((encryptedFiles + oldName).toSet(), tree.files.keys)
        assertArrayEquals(byteArrayOf(7), tree.files[oldName])
    }

    @Test
    fun restoresFromTheTree() = runBlocking {
        assertTrue(model.chooseFolder("content://tree/primary%3ABackups", "Backups"))
        assertTrue(model.backUpNow())
        model.loadBackups()
        val entry = model.backups!!.first()
        var restoredInto: String? = null
        assertTrue(model.restore(entry) { unpack -> unpack("/target").also { restoredInto = "/target" } })
        assertEquals("/target", restoredInto)
        assertNull(model.restoreProblem)
        // The local copy is gone again.
        assertFalse(File(staging, "restore").exists())
        // A backup that left the folder fails clearly.
        tree.files.clear()
        assertFalse(model.restore(entry) { unpack -> unpack("/target") })
        assertNotNull(model.restoreProblem)
    }

    @Test
    fun nextcloudPollsUntilAccessIsGranted() = runBlocking {
        var clock = 0L
        var polls = 0
        val opened = mutableListOf<String>()
        val flow = NextcloudSignIn(
            begin = { NextcloudStep("https://x.org/login/v2/flow/abc", "https://x.org/login/v2/poll", "tok") },
            poll = { if (++polls >= 2) WebDavCredentials("https://x.org/remote.php/dav/files/ali/", "ali", "app") else null },
            open = { opened += it; true },
            clock = { clock },
        )
        assertTrue(NextcloudSignIn.canStart("cloud.example.org"))
        assertFalse(NextcloudSignIn.canStart("nas"))
        flow.start(" cloud.example.org ")
        assertEquals(NextcloudSignIn.Phase.Browser, flow.phase)
        assertEquals(listOf("https://x.org/login/v2/flow/abc"), opened)
        assertFalse(flow.tick())
        assertTrue(flow.tick())
        assertEquals("app", flow.take()!!.password)
        assertNull(flow.take())
        assertEquals(NextcloudSignIn.Phase.Idle, flow.phase)

        // Twenty minutes without an answer.
        val slow = NextcloudSignIn(begin = { NextcloudStep("u", "e", "t") }, poll = { null }, open = { true }, clock = { clock })
        slow.start("cloud.example.org")
        clock += NextcloudSignIn.TIMEOUT_MS
        assertFalse(slow.tick())
        assertEquals(NextcloudSignIn.Phase.Failed(null, timedOut = true), slow.phase)

        // Cancel drops a late answer; a closed browser fails.
        val gone = NextcloudSignIn(begin = { NextcloudStep("u", "e", "t") }, poll = { WebDavCredentials("u", "a", "p") }, open = { true }, clock = { clock })
        gone.start("cloud.example.org")
        gone.cancel()
        assertFalse(gone.tick())
        assertNull(gone.take())
        val noBrowser = NextcloudSignIn(begin = { NextcloudStep("u", "e", "t") }, poll = { null }, open = { false }, clock = { clock })
        noBrowser.start("cloud.example.org")
        assertTrue(noBrowser.phase is NextcloudSignIn.Phase.Failed)
    }

    @Test
    fun stubNextcloudGrantsOnTheSecondPoll() {
        val step = support.nextcloudStart("https://cloud.example.org/")
        assertNull(support.nextcloudPoll(step))
        assertEquals("https://cloud.example.org/remote.php/dav/files/ali/", support.nextcloudPoll(step)!!.url)
        try {
            support.nextcloudStart("nas")
            fail("an address without a dot is no server")
        } catch (e: IllegalStateException) {
            assertTrue(e.message!!.contains("could not be reached"))
        }
    }

    @Test
    fun stubSyncsThroughWebDav() {
        val sync = StubSync()
        sync.setLanEnabled(false)
        try {
            sync.enableWebDavSync("https://x.org/", "ali", "wrong", "Tab", "android")
            fail("a wrong password is refused")
        } catch (e: IllegalStateException) {
            assertTrue(e.message!!.contains("refused"))
        }
        val status = sync.enableWebDavSync("https://x.org/dav/", "ali", "app", "Tab", "android")
        assertTrue(Transport.WebDav in status.transports)
        assertEquals("https://x.org/dav/" to "ali", sync.webDavSyncAccount())
        sync.disableWebDavSync()
        assertNull(sync.webDavSyncAccount())
        assertFalse(Transport.WebDav in sync.syncStatus().transports)
    }
}
