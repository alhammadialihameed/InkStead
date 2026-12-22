// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.library

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class SyncTypesTest {

    @Test
    fun remoteEditsKeepTheCursorOnTheSameText() {
        // "Hello world", cursor before "world".
        val r = RemoteEdits.apply("Hello world", 6, 6, listOf(RemoteTextEdit(0, 0, "Oh, ")))
        assertEquals("Oh, Hello world", r.text)
        assertEquals(10, r.selStart)
        assertEquals("world", r.text.substring(r.selStart))
    }

    @Test
    fun remoteEditsAfterTheCursorLeaveItAlone() {
        val r = RemoteEdits.apply("abc def", 2, 2, listOf(RemoteTextEdit(4, 3, "xyz!")))
        assertEquals("abc xyz!", r.text)
        assertEquals(2, r.selStart)
    }

    @Test
    fun remoteEditsAppliedInOrder() {
        val edits = listOf(RemoteTextEdit(0, 1, "A"), RemoteTextEdit(1, 0, "--"), RemoteTextEdit(5, 10, ""))
        val r = RemoteEdits.apply("abcdefgh", 8, 8, edits)
        assertEquals("A--bc", r.text)
        assertEquals(5, r.selStart)
    }

    @Test
    fun cursorInsideAReplacedRangeEndsAfterTheNewText() {
        val r = RemoteEdits.apply("one two three", 5, 6, listOf(RemoteTextEdit(4, 3, "2")))
        assertEquals("one 2 three", r.text)
        assertEquals(5, r.selStart)
        assertEquals(5, r.selEnd)
    }

    @Test
    fun insertionAtTheCursorStaysAfterIt() {
        val r = RemoteEdits.apply("ab", 1, 1, listOf(RemoteTextEdit(1, 0, "X")))
        assertEquals("aXb", r.text)
        assertEquals(1, r.selStart)
    }

    @Test
    fun hundredEditsAboveTheCursorKeepTheWord() {
        var text = "intro\nthe target word"
        var cursor = text.indexOf("target")
        repeat(100) { i ->
            val r = RemoteEdits.apply(text, cursor, cursor, listOf(RemoteTextEdit(i % 5, 0, "x")))
            text = r.text
            cursor = r.selStart
        }
        assertTrue(text.startsWith("target", cursor))
    }

    @Test
    fun jsonStringsRoundTrip() {
        listOf("dark", "", "a \"quoted\" \\ value", "line\nbreak", "\u0001").forEach {
            assertEquals(it, SyncedSettings.parseString(SyncedSettings.jsonString(it)))
        }
        assertEquals("\"dark\"", SyncedSettings.jsonString("dark"))
        assertNull(SyncedSettings.parseString("true"))
        assertNull(SyncedSettings.parseString(null))
        assertEquals("é", SyncedSettings.parseString("\"\\u00e9\""))
    }

    @Test
    fun serverAddresses() {
        assertEquals("https://sync.example.org", SyncText.normalizeServer(" sync.example.org/ "))
        assertEquals("http://192.168.1.4:8080", SyncText.normalizeServer("http://192.168.1.4:8080"))
        assertNull(SyncText.normalizeServer(""))
        assertNull(SyncText.normalizeServer("ftp://x"))
        assertNull(SyncText.normalizeServer("a b"))
        assertNull(SyncText.normalizeServer("https://"))
    }

    @Test
    fun sixWordsAreSplitTypedAndJoined() {
        assertEquals(listOf("bacon", "cider", "yo-yo"), SyncText.splitWords("1. Bacon, 2. cider\n3 yo-yo  "))
        assertEquals(emptyList<String>(), SyncText.splitWords("  "))
        assertEquals("bacon cider quiet", SyncText.joinedWords(listOf(" Bacon", "cider ", "QUIET")))
        val empty = List(6) { "" }
        // One word replaces the field; a pasted list fills it and the next ones.
        assertEquals(listOf("", "Bacon", "", "", "", ""), SyncText.typeWord(empty, 1, "Bacon "))
        assertEquals(
            listOf("", "", "", "", "bacon", "cider"),
            SyncText.typeWord(empty, 4, "bacon cider quiet"),
        )
        assertEquals(listOf("bacon", "cider", "quiet", "lunar", "seven", "oasis"), SyncText.typeWord(empty, 0, "bacon cider quiet lunar seven oasis"))
        assertTrue(SyncText.looksLikePairingWord("Bacon"))
        assertFalse(SyncText.looksLikePairingWord("inkstead"))
        assertFalse(SyncText.looksLikePairingWord("x1"))
        assertEquals(SyncErrors.Kind.WrongWords, SyncErrors.kind("sync: These words do not match. Check them on your other device and try again."))
        assertEquals(SyncErrors.Kind.NoSuchWords, SyncErrors.kind("No device shows these words. Check the first two words, or show a new code on your other device."))
    }

    @Test
    fun pairingCodes() {
        assertEquals("K7QX-3MPA-AB12", SyncText.normalizeCode(" k7qx 3mpa-ab12 "))
        val qr = "inkstead://pair?v=1&s=https%3A%2F%2Fsync.example.org&p=abc&k=def&f=gh"
        assertEquals(qr, SyncText.normalizeCode(qr))
        assertTrue(SyncText.isQrPayload(qr))
        assertFalse(SyncText.isQrPayload("K7QX-3MPA"))
        assertEquals("https://sync.example.org", SyncText.serverOf(qr))
        assertNull(SyncText.serverOf("inkstead://pair?v=1&s=lan&p=1"))
        assertEquals(listOf("K7QX", "3MPA"), SyncText.groups("K7QX-3MPA"))
    }

    @Test
    fun countdownAndHandoff() {
        assertEquals(300, SyncText.secondsLeft(expiresMs = 300_000, nowMs = 0))
        assertEquals(1, SyncText.secondsLeft(expiresMs = 1_500, nowMs = 1_000))
        assertEquals(0, SyncText.secondsLeft(expiresMs = 0, nowMs = 1_000))
        assertEquals("4:05", SyncText.countdown(245))
        val h = Handoff("Biology.md", null, "iPad", atMs = 10_000)
        assertTrue(SyncText.showHandoff(h, nowMs = 20_000, dismissedAtMs = 0))
        assertFalse(SyncText.showHandoff(h, nowMs = 20_000, dismissedAtMs = 10_000))
        assertFalse(SyncText.showHandoff(h, nowMs = 10_000 + SyncText.HANDOFF_WINDOW_MS + 1, dismissedAtMs = 0))
        assertFalse(SyncText.showHandoff(null, nowMs = 0, dismissedAtMs = 0))
    }

    @Test
    fun statusLines() {
        val on = SyncStatus(SyncState.Online, "https://s", 0, 1, 2, null)
        assertEquals(SyncText.Line.Off, SyncText.line(SyncStatus.Off))
        assertEquals(SyncText.Line.UpToDate, SyncText.line(on))
        assertEquals(SyncText.Line.Syncing, SyncText.line(on.copy(pending = 3)))
        assertEquals(SyncText.Line.Offline, SyncText.line(on.copy(state = SyncState.Offline)))
        assertEquals(SyncText.Line.OfflineWaiting, SyncText.line(on.copy(state = SyncState.Offline, pending = 14)))
        assertEquals(SyncText.Line.Attention, SyncText.line(on.copy(state = SyncState.Error)))
    }

    @Test
    fun confirmCodesReadInTwoGroups() {
        assertEquals("123 456", SyncText.confirmGroups("123456"))
        assertEquals("123 456", SyncText.confirmGroups(" 123 456 "))
        assertEquals("12345", SyncText.confirmGroups("12345"))
    }

    @Test
    fun theSystemDeviceNameComesFirst() {
        assertEquals("Ali's tablet", DeviceNames.friendly(" Ali's tablet ", "samsung", "SM-X710"))
    }

    @Test
    fun otherwiseManufacturerAndModel() {
        assertEquals("Samsung SM-X710", DeviceNames.friendly(null, "samsung", "SM-X710"))
        assertEquals("Google Pixel Tablet", DeviceNames.friendly("", "Google", "Pixel Tablet"))
        assertEquals("Google sdk_gphone64_arm64", DeviceNames.friendly("  ", "Google", "sdk_gphone64_arm64"))
    }

    @Test
    fun theManufacturerIsNotRepeated() {
        assertEquals("Lenovo TB-X606F", DeviceNames.friendly(null, "LENOVO", "Lenovo TB-X606F"))
        assertEquals("HUAWEI MatePad", DeviceNames.friendly(null, "huawei", "HUAWEI MatePad"))
    }

    @Test
    fun missingPartsFallBack() {
        assertEquals("SM-X710", DeviceNames.friendly(null, null, "SM-X710"))
        assertEquals("Samsung", DeviceNames.friendly(null, "samsung", " "))
        assertEquals("Android", DeviceNames.friendly(null, null, null))
    }

    @Test
    fun sameWifiAloneIsNoDeviceNearbyNotOffline() {
        // Same Wi-Fi only, no other device on the network: the core says offline, or connecting right after a launch.
        val alone = SyncStatus(SyncState.Offline, TransportText.LAN_ONLY_SERVER, 10, 0, 1, null, configured = listOf(Transport.Lan))
        assertEquals(SyncText.Line.NoDeviceNearby, SyncText.line(alone))
        assertEquals(SyncText.Line.NoDeviceNearby, SyncText.line(alone.copy(state = SyncState.Connecting)))
        // A device shows up, a cloud has not answered yet, or the keys wait for the unlock: the usual lines.
        assertEquals(SyncText.Line.OfflineWaiting, SyncText.line(alone.copy(lanPeers = 1)))
        assertEquals(SyncText.Line.OfflineWaiting, SyncText.line(alone.copy(configured = listOf(Transport.Lan, Transport.Dropbox))))
        assertEquals(SyncText.Line.OfflineWaiting, SyncText.line(alone.copy(secretsUnavailable = true)))
        assertEquals(SyncText.Line.Attention, SyncText.line(alone.copy(state = SyncState.Error)))
    }

    @Test
    fun firstConnectionSaysConnectingNotOffline() {
        val offline = SyncStatus.Off.copy(state = SyncState.Offline)
        // Just started: the core has not reached the server yet.
        assertEquals(SyncState.Connecting, SyncText.shown(offline, 1_000, 2_000, networkDown = false).state)
        assertEquals(SyncText.Line.Connecting, SyncText.line(SyncText.shown(offline, 1_000, 2_000, networkDown = false)))
        // No network at all: that is offline.
        assertEquals(SyncState.Offline, SyncText.shown(offline, 1_000, 2_000, networkDown = true).state)
        // The window is over, or the server was reached once: offline is offline.
        assertEquals(SyncState.Offline, SyncText.shown(offline, 1_000, 1_000 + SyncText.CONNECT_WINDOW_MS, networkDown = false).state)
        assertEquals(SyncState.Offline, SyncText.shown(offline, null, 2_000, networkDown = false).state)
        // Other states are shown as they are.
        val online = offline.copy(state = SyncState.Online)
        assertEquals(online, SyncText.shown(online, 1_000, 2_000, networkDown = false))
        assertTrue(SyncText.connected(online))
        assertTrue(SyncText.connected(offline.copy(state = SyncState.Error)))
        assertFalse(SyncText.connected(offline))
    }
}
