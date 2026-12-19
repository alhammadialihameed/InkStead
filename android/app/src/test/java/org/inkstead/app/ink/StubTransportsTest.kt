// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

import org.inkstead.app.library.ChangeKind
import org.inkstead.app.library.CloudProvider
import org.inkstead.app.library.LanAdapter
import org.inkstead.app.library.LibraryChange
import org.inkstead.app.library.SyncState
import org.inkstead.app.library.Transport
import org.inkstead.app.library.TransportText
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test

class StubTransportsTest {
    private val redirect = TransportText.OAUTH_REDIRECT_URI

    @Test
    fun serverSyncAlsoRunsOverLanWithOneFakePeer() {
        val sync = StubSync()
        assertTrue(sync.lanPeers().isEmpty())
        val status = sync.enableSync("https://sync.example.org", "Tab", "android")
        assertEquals(listOf(Transport.Server, Transport.Lan), status.transports)
        assertEquals(1, status.lanPeers)
        val peers = sync.lanPeers()
        assertEquals(1, peers.size)
        assertTrue(peers.single().connected)
        // The core only finds devices of the library, so the peer is in the device list too.
        assertEquals(peers.single().deviceId, sync.devices().single { !it.thisDevice }.id)
        assertEquals(2, sync.syncStatus().deviceCount)
        sync.setLanEnabled(false)
        assertEquals(1, sync.devices().size)
        assertEquals(1, sync.syncStatus().deviceCount)
    }

    @Test
    fun lanOnlyHasNoServerTransportAndKeepsSyncingOffline() {
        val sync = StubSync()
        sync.enableSync(TransportText.LAN_ONLY_SERVER, "Tab", "android")
        assertEquals(listOf(Transport.Lan), sync.syncStatus().transports)
        sync.setOnline(false)
        assertEquals(SyncState.Offline, sync.syncStatus().state)
        assertEquals(listOf(Transport.Lan), sync.syncStatus().transports)
    }

    @Test
    fun aCloudStaysSetUpWhileOffline() {
        val sync = StubSync()
        val request = sync.cloudAuthStart(CloudProvider.Dropbox, "client", redirect)
        sync.cloudAuthFinish("$redirect?code=c&state=${request.state}", "Tab", "android")
        sync.setOnline(false)
        val status = sync.syncStatus()
        assertFalse(Transport.Dropbox in status.transports)
        assertEquals(listOf(Transport.Lan, Transport.Dropbox), status.configured)
        assertTrue(TransportText.usesCloud(status, CloudProvider.Dropbox))
    }

    @Test
    fun turningLanOffDropsThePeerAndTellsTheObserver() {
        val sync = StubSync()
        val changes = mutableListOf<LibraryChange>()
        sync.setObserver { changes += it }
        sync.enableSync("https://sync.example.org", "Tab", "android")
        changes.clear()
        sync.setLanEnabled(false)
        assertEquals(listOf(Transport.Server), sync.syncStatus().transports)
        assertEquals(0, sync.syncStatus().lanPeers)
        assertTrue(sync.lanPeers().isEmpty())
        assertEquals(ChangeKind.Status, changes.single().kind)
        sync.setLanEnabled(false)
        assertEquals(1, changes.size)
    }

    @Test
    fun keepsTheAdapterButNeverAdvertises() {
        val calls = mutableListOf<String>()
        val adapter = object : LanAdapter {
            override fun startAdvertising(serviceName: String, port: Int, txt: Map<String, String>) {
                calls += "advertise"
            }
            override fun stopAdvertising() { calls += "stop" }
            override fun startBrowsing() { calls += "browse" }
            override fun stopBrowsing() { calls += "stopBrowse" }
        }
        val sync = StubSync()
        sync.setLanAdapter(adapter)
        sync.enableSync("https://sync.example.org", "Tab", "android")
        assertSame(adapter, sync.lanAdapter())
        assertTrue(calls.isEmpty())
    }

    @Test
    fun cloudSignInTurnsSyncOnThroughTheCloud() {
        val sync = StubSync()
        val request = sync.cloudAuthStart(CloudProvider.Dropbox, "client", redirect)
        assertTrue(request.url.startsWith("https://"))
        val status = sync.cloudAuthFinish("$redirect?code=c&state=${request.state}", "Tab", "android")
        assertTrue(status.isOn)
        assertEquals(listOf(Transport.Lan, Transport.Dropbox), status.transports)
        assertNotNull(sync.recoveryCode())
        // The same state cannot be used twice.
        try {
            sync.cloudAuthFinish("$redirect?code=c&state=${request.state}", "Tab", "android")
            fail("a used state was accepted")
        } catch (e: IllegalStateException) {
            // expected
        }
        sync.disableCloudSync(CloudProvider.Dropbox)
        assertFalse(Transport.Dropbox in sync.syncStatus().transports)
    }

    @Test
    fun oneDriveSignInSyncsThroughOneDrive() {
        val sync = StubSync()
        val request = sync.cloudAuthStart(CloudProvider.OneDrive, "client", redirect)
        assertTrue(request.url.contains("OneDrive"))
        val status = sync.cloudAuthFinish("$redirect?code=c&state=${request.state}", "Tab", "android")
        assertEquals(listOf(Transport.Lan, Transport.OneDrive), status.transports)
        // A second cloud next to it; the order is the app's, not the order of signing in.
        val drive = sync.cloudAuthStart(CloudProvider.GoogleDrive, "client", redirect)
        sync.cloudAuthFinish("$redirect?code=c&state=${drive.state}", "Tab", "android")
        assertEquals(listOf(Transport.Lan, Transport.GoogleDrive, Transport.OneDrive), TransportText.active(sync.syncStatus()))
        sync.disableCloudSync(CloudProvider.OneDrive)
        assertEquals(listOf(Transport.Lan, Transport.GoogleDrive), sync.syncStatus().transports)
    }

    @Test
    fun joinThroughOneDrive() {
        val core = StubCore(joinDelayMs = 0)
        val request = core.cloudAuthStartForJoin(CloudProvider.OneDrive, "client", redirect)
        val join = core.startJoinFromCloud(
            CloudProvider.OneDrive, "client", "$redirect?code=c&state=${request.state}", "/tmp/x", "/tmp/keys", "Tab", "android",
        )
        assertTrue(Transport.OneDrive in join.finish().syncStatus().transports)
    }

    @Test
    fun cloudNextToAServer() {
        val sync = StubSync()
        sync.enableSync("https://sync.example.org", "Tab", "android")
        val request = sync.cloudAuthStart(CloudProvider.GoogleDrive, "client", redirect)
        sync.cloudAuthFinish("$redirect?code=c&state=${request.state}", "Tab", "android")
        assertEquals(listOf(Transport.Server, Transport.Lan, Transport.GoogleDrive), sync.syncStatus().transports)
        assertEquals("https://sync.example.org", sync.syncStatus().server)
    }

    @Test
    fun cancelledOrUnconfiguredSignInFails() {
        val sync = StubSync()
        try {
            sync.cloudAuthStart(CloudProvider.GoogleDrive, "", redirect)
            fail("an empty client id was accepted")
        } catch (e: IllegalArgumentException) {
            // expected
        }
        val request = sync.cloudAuthStart(CloudProvider.GoogleDrive, "client", redirect)
        try {
            sync.cloudAuthFinish("$redirect?error=access_denied&state=${request.state}", "Tab", "android")
            fail("a cancelled sign-in was accepted")
        } catch (e: IllegalStateException) {
            // expected
        }
        assertFalse(sync.syncStatus().isOn)
    }

    @Test
    fun joinThroughTheCloudGivesASyncingLibrary() {
        val core = StubCore(joinDelayMs = 0)
        val request = core.cloudAuthStartForJoin(CloudProvider.Dropbox, "client", redirect)
        val join = core.startJoinFromCloud(
            CloudProvider.Dropbox, "client", "$redirect?code=c&state=${request.state}", "/tmp/x", "/tmp/keys", "Tab", "android",
        )
        assertEquals(6, join.confirmCode.length)
        val library = join.finish()
        assertTrue(library.syncStatus().isOn)
        assertTrue(Transport.Dropbox in library.syncStatus().transports)
        assertEquals(1, library.lanPeers().size)
        library.setLanEnabled(false)
        assertTrue(library.lanPeers().isEmpty())
    }
}
