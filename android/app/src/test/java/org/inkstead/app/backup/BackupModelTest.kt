// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.backup

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.runBlocking
import org.inkstead.app.ink.StubCore
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class BackupModelTest {
    private class MemoryVault : PasswordVault {
        val stored = HashMap<String, String>()

        override fun password(libraryId: String): String? = stored[libraryId]

        override fun setPassword(libraryId: String, password: String?) {
            if (password == null) stored.remove(libraryId) else stored[libraryId] = password
        }
    }

    private var now = 1_700_000_000_000L
    private val support = StubBackup(clock = { now })
    private val vault = MemoryVault()
    private val schedules = mutableListOf<BackupSchedule?>()
    private val library = StubCore().openLibrary("memory", null)
    private val service = support.service(library)
    private val model = BackupModel(service, support, vault, io = Dispatchers.Unconfined, onSchedule = { schedules += it })

    private fun connected() = runBlocking {
        assertTrue(model.connect("cloud.example.org", "ali", "app-pass-1"))
    }

    @Test
    fun startsNotSetUp() = runBlocking {
        model.load()
        assertFalse(model.settings.isSetUp)
        assertNull(model.lastProblem)
    }

    @Test
    fun connectKeepsThePasswordInTheVaultOnly() = runBlocking {
        assertFalse(model.connect("cloud.example.org", "ali", ""))
        assertTrue(vault.stored.isEmpty())
        connected()
        assertTrue(model.settings.isSetUp)
        assertEquals("app-pass-1", vault.stored[service.libraryId])
        assertEquals("cloud.example.org · ali", BackupText.serverLine(model.settings))
        // The core's settings never carry the password.
        assertFalse(model.settings.toString().contains("app-pass-1"))
        assertEquals(listOf<BackupSchedule?>(BackupSchedule.Daily), schedules)
    }

    @Test
    fun aRefusedPasswordShowsTheCoreMessageWithoutItsPrefix() = runBlocking {
        connected()
        model.disconnect()
        val other = BackupModel(support.service(StubCore().openLibrary("memory", null)), support, vault, io = Dispatchers.Unconfined)
        assertFalse(other.connect("cloud.example.org", "ali", "wrong"))
        assertEquals(
            BackupProblem.Message("The server did not accept the user name or app password."),
            other.connectProblem,
        )
        assertFalse(other.settings.isSetUp)
    }

    @Test
    fun backUpNowRecordsTheTimeAndClearsTheError() = runBlocking {
        connected()
        assertEquals(0L, model.settings.lastBackupMs)
        assertTrue(model.backUpNow())
        assertEquals(now, model.settings.lastBackupMs)
        assertFalse(model.backingUp)
        assertNull(model.lastProblem)
    }

    @Test
    fun aFailedBackupShowsTheCoreError() = runBlocking {
        connected()
        vault.stored[service.libraryId] = "changed-on-the-server"
        assertFalse(model.backUpNow())
        assertEquals(BackupProblem.Message("The server did not accept the user name or app password."), model.lastProblem)
        // The core kept it raw; only the screen drops the prefix.
        assertTrue(model.settings.lastError.startsWith("sync: "))
        vault.stored[service.libraryId] = "app-pass-1"
        assertTrue(model.backUpNow())
        assertNull(model.lastProblem)
    }

    @Test
    fun aMissingPasswordIsSaidAsSuch() = runBlocking {
        connected()
        vault.stored.clear()
        assertFalse(model.backUpNow())
        assertEquals(BackupProblem.NoPassword, model.lastProblem)
        model.loadBackups()
        assertEquals(BackupProblem.NoPassword, model.listProblem)
    }

    @Test
    fun theScheduleFollowsThePicker() = runBlocking {
        connected()
        schedules.clear()
        model.setSchedule(BackupSchedule.Weekly)
        assertEquals(BackupSchedule.Weekly, model.settings.schedule)
        assertEquals(BackupSchedule.Weekly, service.settings().schedule)
        model.setSchedule(BackupSchedule.Weekly)
        model.setSchedule(BackupSchedule.Off)
        assertEquals(listOf<BackupSchedule?>(BackupSchedule.Weekly, BackupSchedule.Off), schedules)
    }

    @Test
    fun dueAfterADayOrAWeek() = runBlocking {
        connected()
        assertTrue(service.due())
        model.backUpNow()
        assertFalse(service.due())
        now += 23 * HOUR
        assertTrue(service.due())
        model.setSchedule(BackupSchedule.Weekly)
        assertFalse(service.due())
        now += 6 * 24 * HOUR
        assertTrue(service.due())
        model.setSchedule(BackupSchedule.Off)
        assertFalse(service.due())
    }

    @Test
    fun listsNewestFirst() = runBlocking {
        connected()
        model.backUpNow()
        now += 2 * 24 * HOUR
        model.backUpNow()
        model.loadBackups()
        val backups = model.backups!!
        assertEquals(2, backups.size)
        assertTrue(backups[0].createdMs > backups[1].createdMs)
        // A new backup makes the list stale.
        model.backUpNow()
        assertNull(model.backups)
    }

    @Test
    fun restoreHandsTheUnpackingToTheLibrarySwitch() = runBlocking {
        connected()
        model.backUpNow()
        model.loadBackups()
        val entry = model.backups!!.first()
        var unpackedInto: String? = null
        assertTrue(model.restore(entry) { unpack -> unpack("/tmp/Library-restored").also { unpackedInto = "/tmp/Library-restored" } })
        assertEquals("/tmp/Library-restored", unpackedInto)
        assertNull(model.restoring)
        assertNull(model.restoreProblem)
    }

    @Test
    fun aFailedRestoreSaysWhy() = runBlocking {
        connected()
        val missing = BackupEntry("Inkstead-Gone-2026.zip", "Gone", 1, now)
        assertFalse(model.restore(missing) { unpack -> unpack("/tmp/x") })
        assertEquals(BackupProblem.Message("There is no backup named Inkstead-Gone-2026.zip."), model.restoreProblem)
        assertNull(model.restoring)
    }

    @Test
    fun encryptedBackupsAskForThePasswordBeforeRestoring() = runBlocking {
        connected()
        model.backUpNow()
        assertTrue(model.setEncrypt(true))
        assertTrue(model.settings.encrypt)
        assertTrue(service.settings().encrypt)
        model.backUpNow()
        model.loadBackups()
        val (encrypted, plain) = model.backups!!
        assertTrue(encrypted.encrypted && encrypted.name.endsWith(".zip.age"))
        assertFalse(plain.encrypted)

        // A wrong password is caught before the library is switched.
        assertFalse(model.checkBackupPassword(encrypted, "nope"))
        assertEquals(BackupProblem.WrongPassword, model.passwordProblem)
        model.clearPasswordProblem()
        assertNull(model.passwordProblem)
        assertTrue(model.checkBackupPassword(encrypted, "correct horse battery"))
        assertTrue(model.restore(encrypted, "correct horse battery") { unpack -> unpack("/tmp/r") })
        // Restoring without it fails; an older backup needs none.
        assertFalse(model.restore(encrypted) { unpack -> unpack("/tmp/r") })
        assertTrue(model.restore(plain) { unpack -> unpack("/tmp/r") })
        assertTrue(model.checkBackupPassword(plain, "anything"))

        assertTrue(model.setEncrypt(false))
        model.backUpNow()
        model.loadBackups()
        assertFalse(model.backups!!.first().encrypted)
    }

    @Test
    fun encryptingNeedsThePasswordForEncryptedNotes() = runBlocking {
        val bare = StubBackup(clock = { now }, encryptionPassword = { null })
        val m = BackupModel(bare.service(library), bare, vault, io = Dispatchers.Unconfined)
        assertTrue(m.connect("cloud.example.org", "ali", "app-pass-1"))
        assertFalse(m.setEncrypt(true))
        assertFalse(m.settings.encrypt)
        assertTrue(m.encryptProblem is BackupProblem.Message)
    }

    @Test
    fun disconnectForgetsTheServerAndThePassword() = runBlocking {
        connected()
        model.disconnect()
        assertFalse(model.settings.isSetUp)
        assertNull(vault.password(service.libraryId))
        assertNull(schedules.last())
    }

    @Test
    fun textHelpers() {
        assertTrue(BackupText.canConnect("a", "b", "c"))
        assertFalse(BackupText.canConnect(" ", "b", "c"))
        assertFalse(BackupText.canConnect("a", "", "c"))
        assertEquals("cloud.example.org", BackupText.serverLine(BackupSettings.NONE.copy(url = "https://cloud.example.org/remote.php/dav/files/ali/")))
        assertEquals("Not found.", BackupText.error("sync: Not found."))
        assertNull(BackupText.error(""))
    }

    private companion object {
        const val HOUR = 3_600_000L
    }
}
