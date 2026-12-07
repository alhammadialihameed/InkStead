// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.sync

import org.inkstead.app.encryption.AppLockGuards
import org.inkstead.app.ink.StubCore
import org.inkstead.app.ink.StubSync
import org.inkstead.app.library.DeviceFingerprintFormat
import org.inkstead.app.library.MoveSyncServerValidation
import org.inkstead.app.library.SyncNotice
import org.inkstead.app.library.SyncNoticeFormatting
import org.inkstead.app.library.SyncNoticeLevel
import org.inkstead.app.ui.sync.diagnosticsText
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

class SyncFlow7Test {

    @Test
    fun moveServerValidationAndAppLockGuard() {
        assertFalse(AppLockGuards.canMoveSyncServer(appLocked = true))
        assertTrue(AppLockGuards.canMoveSyncServer(appLocked = false))

        assertTrue(MoveSyncServerValidation.isSameServer("sync.example.org/", "https://sync.example.org"))
        assertFalse(MoveSyncServerValidation.canMove("https://sync.example.org", "https://sync.example.org", isMoving = false, appLocked = false))
        assertFalse(MoveSyncServerValidation.canMove("https://new.example.org", "https://sync.example.org", isMoving = true, appLocked = false))
        assertFalse(MoveSyncServerValidation.canMove("https://new.example.org", "https://sync.example.org", isMoving = false, appLocked = true))
        assertFalse(MoveSyncServerValidation.canMove("   ", "https://sync.example.org", isMoving = false, appLocked = false))
        assertTrue(MoveSyncServerValidation.canMove("new.example.org", "https://sync.example.org", isMoving = false, appLocked = false))
    }

    @Test
    fun moveSyncServerSuccessUnmovableAndRetryOldDelete() {
        var now = 1_700_000_000_000L
        val sync = StubSync(clock = { now })
        sync.enableSync("https://old.example.org", "Pixel Tablet", "android")
        sync.stubUnmovableFiles = listOf("Archive/Large.pdf")
        sync.failOldServerDeleteMessage = "Old server unreachable"

        now += 1000L
        val result = sync.moveSyncServer("https://new.example.org", inviteToken = "INVITE-1", deleteFromOldServer = true)
        assertEquals("https://old.example.org", result.previousServer)
        assertEquals("https://new.example.org", result.newServer)
        assertEquals(listOf("Archive/Large.pdf"), result.unmovableFiles)
        assertFalse(result.oldServerDeleted)
        assertEquals("Old server unreachable", result.oldServerDeleteError)
        assertEquals("https://new.example.org", sync.syncStatus().server)

        // Retry still fails while old server is unreachable
        assertThrows(IllegalStateException::class.java) {
            sync.deleteOldSyncServer("https://old.example.org")
        }

        // Cannot delete active server
        assertThrows(IllegalArgumentException::class.java) {
            sync.deleteOldSyncServer("https://new.example.org")
        }

        // Once reachable, retry succeeds and records notice
        sync.failOldServerDeleteMessage = null
        now += 1000L
        sync.deleteOldSyncServer("https://old.example.org")
        assertEquals("old_server_deleted", sync.syncNotices().first().code)
    }

    @Test
    fun moveSyncServerRejectsInsecurePublicHttp() {
        val sync = StubSync()
        sync.enableSync("https://old.example.org", "Pixel Tablet", "android")
        assertThrows(IllegalArgumentException::class.java) {
            sync.moveSyncServer("http://public.example.org", inviteToken = null, deleteFromOldServer = false)
        }
        assertEquals("https://old.example.org", sync.syncStatus().server)
        val notices = sync.syncNotices()
        assertTrue(notices.isNotEmpty())
        assertEquals("move_failed", notices.first().code)
        assertEquals(SyncNoticeLevel.Error, notices.first().level)
    }

    @Test
    fun deviceFingerprintAndDeviceDetails() {
        val core = StubCore()
        val fp1 = core.deviceFingerprint("d-device-1")
        val fp2 = core.deviceFingerprint("d-device-1")
        assertEquals(fp1, fp2)
        val groups = DeviceFingerprintFormat.groups(fp1)
        assertEquals(6, groups.size)
        assertTrue(groups.all { it.length == 4 && it.all { c -> c in '0'..'9' || c in 'A'..'F' } })

        val joinedAt = 1_700_000_000_000L
        val sync = StubSync(clock = { joinedAt })
        sync.enableSync("https://sync.example.org", "Study Tablet", "android")

        val devices = sync.devices()
        val me = devices.first { it.thisDevice }
        assertEquals(joinedAt, me.joinedMs)
        assertEquals(6, DeviceFingerprintFormat.groups(me.fingerprint).size)

        val details = sync.deviceDetails(me.id)
        assertNotNull(details)
        assertEquals(me.fingerprint, details!!.fingerprint)
        assertEquals(joinedAt, details.joinedMs)
        assertTrue(details.thisDevice)
        assertTrue(details.online)
        assertTrue(details.transports.isNotEmpty())
        assertNull(sync.deviceDetails("unknown-device"))
    }

    @Test
    fun recentNoticesOrderingClearAndDiagnosticsExport() {
        var now = 1_700_000_000_000L
        val sync = StubSync(clock = { now })
        sync.enableSync("https://sync.example.org", "Study Tablet", "android")
        assertTrue(sync.syncNotices().isEmpty())

        sync.addStubNotice(SyncNoticeLevel.Info, "connected", "Connected to sync server.")
        now += 5000L
        sync.addStubNotice(SyncNoticeLevel.Warning, "retry_backoff", "Temporary timeout.", "HTTP 503")

        val notices = sync.syncNotices()
        assertEquals(2, notices.size)
        assertEquals("retry_backoff", notices[0].code)
        assertEquals("connected", notices[1].code)

        val plain = SyncNoticeFormatting.plainText(notices)
        assertTrue(plain.contains("[WARNING]"))
        assertTrue(plain.contains("retry_backoff"))
        assertTrue(plain.contains("HTTP 503"))

        val exported = diagnosticsText(sync.syncStatus(), "0.1.0", now, notices)
        assertTrue(exported.contains("recent notices:"))
        assertTrue(exported.contains("retry_backoff"))

        sync.clearSyncNotices()
        assertTrue(sync.syncNotices().isEmpty())
        assertEquals("none", SyncNoticeFormatting.plainText(emptyList()))
    }
}
