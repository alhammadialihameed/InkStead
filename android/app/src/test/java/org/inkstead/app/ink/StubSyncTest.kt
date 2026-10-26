// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

import org.inkstead.app.library.ChangeKind
import org.inkstead.app.library.LibraryChange
import org.inkstead.app.library.SyncState
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class StubSyncTest {

    @Test
    fun enableMakesASingleOnlineDevice() {
        val lib = StubCore().openLibrary("s", null)
        val changes = ArrayList<LibraryChange>()
        lib.setObserver { changes += it }
        assertFalse(lib.syncStatus().isOn)
        val status = lib.enableSync("https://sync.example.org", "Galaxy Tab", "android")
        assertEquals(SyncState.Online, status.state)
        assertEquals(1, status.deviceCount)
        assertEquals(listOf("Galaxy Tab"), lib.devices().map { it.name })
        assertTrue(lib.devices().single().thisDevice)
        assertEquals(12, lib.recoveryCode().split('-').size)
        assertTrue(changes.any { it.kind == ChangeKind.Status })
        assertNull(lib.handoff())
    }

    @Test
    fun offlineAndBack() {
        val lib = StubCore().openLibrary("s", null)
        lib.enableSync("https://s", "d", "android")
        lib.setOnline(false)
        assertEquals(SyncState.Offline, lib.syncStatus().state)
        lib.setOnline(true)
        assertEquals(SyncState.Online, lib.syncStatus().state)
        lib.disableSync()
        assertEquals(SyncState.Off, lib.syncStatus().state)
    }

    @Test
    fun pairingOfferCarriesTheServer() {
        var now = 1_000L
        val sync = StubSync { now }
        sync.enableSync("https://sync.example.org", "d", "android")
        val offer = sync.pairingOffer()
        assertTrue(offer.qrPayload.startsWith("inkstead://pair?v=1&s=https%3A%2F%2Fsync.example.org&"))
        assertEquals(8, offer.code.split('-').size)
        assertEquals(now + StubSync.PAIRING_LIFETIME_MS, offer.expiresMs)
    }

    @Test(expected = IllegalStateException::class)
    fun noOfferWithSyncOff() {
        StubSync().pairingOffer()
    }

    @Test
    fun settingsAreKept() {
        val lib = StubCore().openLibrary("s", null)
        assertNull(lib.setting("theme"))
        lib.setSetting("theme", "\"dark\"")
        assertEquals("\"dark\"", lib.setting("theme"))
    }

    @Test
    fun joinGivesASyncingLibrary() {
        val core = StubCore()
        val joined = core.joinLibrary("inkstead://pair?v=1&s=https%3A%2F%2Fa.example&p=1", null, "j", "keys", "Pixel", "android")
        assertTrue(joined.syncStatus().isOn)
        assertEquals("https://a.example", joined.syncStatus().server)
        assertTrue(joined.listFolder("", org.inkstead.app.library.SortOrder.Default).isEmpty())
    }

    @Test(expected = IllegalArgumentException::class)
    fun joinRefusesAnEmptyCode() {
        StubCore().joinLibrary(" ", "https://a", "j", "keys", "Pixel", "android")
    }

    @Test
    fun nothingArrivesFromOtherDevices() {
        val lib = StubCore().openLibrary("s", null)
        val nb = lib.createNotebook("N")
        val page = lib.openNotebook(nb.id).let { it.openPage(it.pages().first().id) }
        assertTrue(page.takeRemoteChange().isEmpty)
        val note = lib.createNote("", "A")
        assertTrue(lib.openNote(note.path).takeRemoteEdits().isEmpty())
    }
}
