// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

import org.inkstead.app.library.ChangeKind
import org.inkstead.app.library.LibraryChange
import org.inkstead.app.library.SyncState
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

class StubSyncTest {

    @Test
    fun enableMakesASingleOnlineDevice() {
        val lib = StubCore().openLibrary("s", null)
        val changes = ArrayList<LibraryChange>()
        lib.setObserver { changes += it }
        assertFalse(lib.syncStatus().isOn)
        // Without the made-up device nearby (see StubTransportsTest).
        lib.setLanEnabled(false)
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
        val sync = StubSync(clock = { now }, schedule = { _, _ -> })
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

    /** A StubSync whose scheduled blocks run only when the test says so. */
    private class Manual {
        val tasks = ArrayList<() -> Unit>()
        val sync = StubSync(schedule = { _, block -> tasks += block })

        fun runAll() {
            val now = tasks.toList()
            tasks.clear()
            now.forEach { it() }
        }
    }

    @Test
    fun anOfferIsAnsweredAndTheDeviceAdded() {
        val m = Manual()
        val changes = ArrayList<LibraryChange>()
        m.sync.setLanEnabled(false)
        m.sync.enableSync("https://s", "Tab", "android")
        m.sync.setObserver { changes += it }
        m.sync.pairingOffer()
        assertNull(m.sync.pairingRequest())
        m.runAll()
        val request = m.sync.pairingRequest()!!
        assertEquals(StubSync.STUB_NEW_DEVICE, request.deviceName)
        assertTrue(request.confirmCode.matches(Regex("[0-9]{6}")))
        assertTrue(changes.any { it.kind == ChangeKind.Status })

        changes.clear()
        m.sync.answerPairing(request.id, true)
        assertNull(m.sync.pairingRequest())
        assertEquals(2, m.sync.syncStatus().deviceCount)
        assertEquals(listOf("Tab", StubSync.STUB_NEW_DEVICE), m.sync.devices().map { it.name })
        assertTrue(changes.any { it.kind == ChangeKind.Status })

        val added = m.sync.devices().single { !it.thisDevice }
        m.sync.revokeDevice(added.id)
        assertEquals(1, m.sync.syncStatus().deviceCount)
        assertEquals(1, m.sync.devices().size)
    }

    @Test
    fun aTurnedAwayDeviceIsNotAdded() {
        val m = Manual()
        m.sync.setLanEnabled(false)
        m.sync.enableSync("https://s", "Tab", "android")
        m.sync.pairingOffer()
        m.runAll()
        val request = m.sync.pairingRequest()!!
        m.sync.answerPairing(request.id, false)
        assertNull(m.sync.pairingRequest())
        assertEquals(1, m.sync.syncStatus().deviceCount)
        assertEquals(1, m.sync.devices().size)
    }

    @Test(expected = IllegalArgumentException::class)
    fun noAnswerWithoutAWaitingDevice() {
        val m = Manual()
        m.sync.enableSync("https://s", "Tab", "android")
        m.sync.pairingOffer()
        m.sync.answerPairing("unknown-request", true)
    }

    @Test
    fun aNewOfferReplacesTheOldOne() {
        val m = Manual()
        m.sync.enableSync("https://s", "Tab", "android")
        m.sync.pairingOffer()
        val first = m.tasks.single()
        m.tasks.clear()
        m.sync.pairingOffer()
        first()
        assertNull(m.sync.pairingRequest())
        m.runAll()
        assertNotNull(m.sync.pairingRequest())
    }

    @Test
    fun turningSyncOffDropsAWaitingDevice() {
        val m = Manual()
        m.sync.enableSync("https://s", "Tab", "android")
        m.sync.pairingOffer()
        m.runAll()
        m.sync.disableSync()
        assertNull(m.sync.pairingRequest())
    }

    @Test(expected = IllegalStateException::class)
    fun thisDeviceCannotBeRevoked() {
        val m = Manual()
        m.sync.enableSync("https://s", "Tab", "android")
        m.sync.revokeDevice(StubSync.THIS_DEVICE)
    }

    @Test
    fun joinShowsACodeThenGivesASyncingLibrary() {
        val core = StubCore(joinDelayMs = 0)
        val pending = core.startJoin("inkstead://pair?v=1&s=https%3A%2F%2Fa.example&p=1", null, "j", "keys", " Pixel ", "android")
        assertTrue(pending.confirmCode.matches(Regex("[0-9]{6}")))
        val joined = pending.finish()
        assertTrue(joined.syncStatus().isOn)
        assertEquals("https://a.example", joined.syncStatus().server)
        // With LAN sync on, the made-up device nearby is in the list too.
        assertEquals(listOf("Pixel", StubSync.LAN_PEER_NAME), joined.devices().map { it.name })
        assertTrue(joined.listFolder("", org.inkstead.app.library.SortOrder.Default).isEmpty())
    }

    @Test
    fun aJoinFinishesOnce() {
        val pending = StubCore(joinDelayMs = 0).startJoin("CODE", "https://a", "j", "keys", "Pixel", "android")
        pending.finish()
        assertThrows(IllegalStateException::class.java) { pending.finish() }
        pending.cancel()
    }

    @Test
    fun cancelStopsAJoinThatWaits() {
        val pending = StubCore(joinDelayMs = 60_000).startJoin("CODE", "https://a", "j", "keys", "Pixel", "android")
        var failure: Throwable? = null
        val waiter = Thread { failure = runCatching { pending.finish() }.exceptionOrNull() }
        waiter.start()
        Thread.sleep(50)
        pending.cancel()
        waiter.join(5_000)
        assertFalse(waiter.isAlive)
        assertTrue(failure is IllegalStateException)
    }

    @Test(expected = IllegalStateException::class)
    fun aCancelledJoinDoesNotFinish() {
        val pending = StubCore(joinDelayMs = 0).startJoin("CODE", "https://a", "j", "keys", "Pixel", "android")
        pending.cancel()
        pending.finish()
    }

    @Test
    fun anOfferWithAServerHasSixWords() {
        val sync = StubSync(schedule = { _, _ -> })
        sync.enableSync("https://sync.example.org", "d", "android")
        val offer = sync.pairingOffer()
        assertEquals(6, offer.words.size)
        assertTrue(offer.words.all { org.inkstead.app.library.SyncText.looksLikePairingWord(it) })
        assertEquals(offer.words, StubSync.lastOfferWords)
    }

    @Test
    fun theStubRefusesOtherWords() {
        val before = StubSync.lastOfferWords
        try {
            StubSync.lastOfferWords = listOf("bacon", "cider", "quiet", "lunar", "seven", "oasis")
            val core = StubCore(joinDelayMs = 60_000)
            val wrong = assertThrows(IllegalArgumentException::class.java) {
                core.startJoin("bacon cider quiet lunar seven oval", "https://a", "j", "keys", "Pixel", "android")
            }
            assertEquals(org.inkstead.app.library.SyncErrors.Kind.WrongWords, org.inkstead.app.library.SyncErrors.kind(wrong.message))
            val pending = core.startJoin("1. Bacon 2. cider 3. quiet 4. lunar 5. seven 6. oasis", "https://a", "j", "keys", "Pixel", "android")
            assertTrue(pending.confirmCode.matches(Regex("[0-9]{6}")))
            pending.cancel()
        } finally {
            StubSync.lastOfferWords = before
        }
    }

    @Test(expected = IllegalArgumentException::class)
    fun joinRefusesAnEmptyCode() {
        StubCore().startJoin(" ", "https://a", "j", "keys", "Pixel", "android")
    }

    @Test(expected = IllegalArgumentException::class)
    fun joinRefusesAnEmptyName() {
        StubCore().startJoin("CODE", "https://a", "j", "keys", " ", "android")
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
