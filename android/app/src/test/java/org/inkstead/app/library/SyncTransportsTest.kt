// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.library

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class SyncTransportsTest {
    private fun status(server: String?, vararg transports: Transport, state: SyncState = SyncState.Online) =
        SyncStatus(state, server, pending = 0, lastSyncedMs = 1, deviceCount = 2, message = null, transports = transports.toList())

    @Test
    fun oldStatusesHaveNoTransports() {
        val s = SyncStatus(SyncState.Online, "https://a.example", 0, 1, 1, null)
        assertEquals(emptyList<Transport>(), s.transports)
        assertEquals(0, s.lanPeers)
        assertEquals(emptyList<Transport>(), TransportText.active(SyncStatus.Off))
    }

    @Test
    fun activeTransportsAreOrderedAndUnique() {
        val s = status("https://a.example", Transport.Dropbox, Transport.Lan, Transport.Server, Transport.Lan)
        assertEquals(listOf(Transport.Server, Transport.Lan, Transport.Dropbox), TransportText.active(s))
        assertTrue(TransportText.usesCloud(s, CloudProvider.Dropbox))
        assertFalse(TransportText.usesCloud(s, CloudProvider.GoogleDrive))
        // Sync off hides whatever the core still reports.
        assertEquals(emptyList<Transport>(), TransportText.active(s.copy(state = SyncState.Off)))
    }

    @Test
    fun chosenWaysStayListedWhileNoneIsConnected() {
        // Same Wi-Fi only with no other device nearby, after a restart: nothing connected, the way still chosen.
        val lan = status(TransportText.LAN_ONLY_SERVER).copy(configured = listOf(Transport.Lan))
        assertEquals(emptyList<Transport>(), TransportText.active(lan))
        assertEquals(listOf(Transport.Lan), TransportText.ways(lan))
        assertEquals(SyncMethod.Wifi, SyncWays.methodOf(lan))
        assertNull(AddDeviceWay.cloud(lan))
        // A cloud before its first round after a launch.
        val cloud = status(null, state = SyncState.Offline).copy(configured = listOf(Transport.Dropbox))
        assertTrue(TransportText.usesCloud(cloud, CloudProvider.Dropbox))
        assertFalse(TransportText.usesCloud(cloud, CloudProvider.GoogleDrive))
        assertEquals(CloudProvider.Dropbox, SyncWays.cloudOf(cloud))
        assertEquals(SyncMethod.Cloud, SyncWays.methodOf(cloud))
        assertEquals(Transport.Dropbox, AddDeviceWay.cloud(cloud))
        // Set up and connected ways together, in order and once; nothing with sync off.
        val both = status("https://a.example", Transport.Lan, Transport.Server).copy(configured = listOf(Transport.WebDav, Transport.Server))
        assertEquals(listOf(Transport.Server, Transport.Lan, Transport.WebDav), TransportText.ways(both))
        assertEquals(emptyList<Transport>(), TransportText.ways(both.copy(state = SyncState.Off)))
    }

    @Test
    fun theRecoveryCodeIsOfferedOnlyWithAServer() {
        // Same Wi-Fi only, connected or not: no server keeps a recovery copy.
        val lan = status(TransportText.LAN_ONLY_SERVER).copy(configured = listOf(Transport.Lan))
        assertFalse(TransportText.offersRecoveryCode(lan))
        assertFalse(TransportText.offersRecoveryCode(status(TransportText.LAN_ONLY_SERVER, Transport.Lan)))
        // Cloud folders keep none either.
        assertFalse(TransportText.offersRecoveryCode(status(null, Transport.Dropbox)))
        assertFalse(TransportText.offersRecoveryCode(lan.copy(configured = listOf(Transport.Lan, Transport.WebDav))))
        // A server, alone or next to the others, does.
        assertTrue(TransportText.offersRecoveryCode(status("https://a.example", Transport.Lan, Transport.Server)))
        assertTrue(TransportText.offersRecoveryCode(status("https://a.example", Transport.Server, Transport.GoogleDrive)))
        // Sync off offers nothing.
        assertFalse(TransportText.offersRecoveryCode(status("https://a.example", Transport.Server).copy(state = SyncState.Off)))
        // Keys not readable yet (before the first unlock): the code cannot be read either.
        assertFalse(TransportText.offersRecoveryCode(status("https://a.example", state = SyncState.Offline).copy(secretsUnavailable = true)))
    }

    @Test
    fun addDeviceNeedsReadableKeys() {
        assertTrue(TransportText.canAddDevice(status("https://a.example", Transport.Server)))
        assertTrue(TransportText.canAddDevice(status(TransportText.LAN_ONLY_SERVER, Transport.Lan)))
        assertFalse(TransportText.canAddDevice(status(null, state = SyncState.Off)))
        assertFalse(TransportText.canAddDevice(status(null, state = SyncState.Error).copy(secretsMissing = true)))
        assertFalse(TransportText.canAddDevice(status("https://a.example", state = SyncState.Offline).copy(secretsUnavailable = true)))
    }

    @Test
    fun lanOnlyHasNoServer() {
        assertNull(TransportText.serverOf(status(TransportText.LAN_ONLY_SERVER, Transport.Lan)))
        assertNull(TransportText.serverOf(status("LAN")))
        assertNull(TransportText.serverOf(status(null, Transport.GoogleDrive)))
        assertNull(TransportText.serverOf(status("  ")))
        assertEquals("https://a.example", TransportText.serverOf(status("https://a.example")))
    }

    @Test
    fun providersMapToTransports() {
        CloudProvider.entries.forEach { p -> assertEquals(p, TransportText.providerOf(TransportText.transportOf(p))) }
        assertNull(TransportText.providerOf(Transport.Server))
        assertNull(TransportText.providerOf(Transport.Lan))
        // iCloud is Apple's (M8): shown in a status, never offered as a choice here.
        assertNull(TransportText.providerOf(Transport.ICloud))
        assertEquals("Google Drive", TransportText.providerName(CloudProvider.GoogleDrive))
        assertEquals("Dropbox", TransportText.providerName(CloudProvider.Dropbox))
        assertEquals("OneDrive", TransportText.providerName(CloudProvider.OneDrive))
        assertEquals(Transport.OneDrive, TransportText.transportOf(CloudProvider.OneDrive))
    }

    @Test
    fun oneDriveSitsBetweenGoogleDriveAndDropbox() {
        assertEquals(listOf(CloudProvider.GoogleDrive, CloudProvider.OneDrive, CloudProvider.Dropbox), CloudProvider.entries)
        val s = status(null, Transport.Dropbox, Transport.OneDrive, Transport.Lan, Transport.GoogleDrive)
        assertEquals(listOf(Transport.Lan, Transport.GoogleDrive, Transport.OneDrive, Transport.Dropbox), TransportText.active(s))
        assertTrue(TransportText.usesCloud(s, CloudProvider.OneDrive))
        assertFalse(TransportText.usesCloud(status(null, Transport.Dropbox), CloudProvider.OneDrive))
    }

    @Test
    fun recognisesTheOAuthRedirect() {
        assertTrue(TransportText.isOAuthRedirect("org.inkstead.app:/oauth?code=abc&state=xyz"))
        assertTrue(TransportText.isOAuthRedirect("org.inkstead.app:///oauth/?code=abc"))
        assertTrue(TransportText.isOAuthRedirect(TransportText.OAUTH_REDIRECT_URI))
        assertFalse(TransportText.isOAuthRedirect("org.inkstead.app:/other?code=abc"))
        assertFalse(TransportText.isOAuthRedirect("https://evil.example/oauth?code=abc"))
        assertFalse(TransportText.isOAuthRedirect("inkstead://pair?v=1"))
        assertFalse(TransportText.isOAuthRedirect(null))
    }

    @Test
    fun microsoftGetsTheSchemeSlashSlashRedirect() {
        // Entra refuses org.inkstead.app:/oauth, so OneDrive signs in with org.inkstead.app://oauth.
        assertEquals("org.inkstead.app://oauth", TransportText.redirectUri(CloudProvider.OneDrive))
        assertEquals(TransportText.OAUTH_REDIRECT_URI, TransportText.redirectUri(CloudProvider.GoogleDrive))
        assertEquals(TransportText.OAUTH_REDIRECT_URI, TransportText.redirectUri(CloudProvider.Dropbox))
        assertTrue(TransportText.isOAuthRedirect("org.inkstead.app://oauth?code=abc&state=xyz"))
        assertTrue(TransportText.isOAuthRedirect(TransportText.MICROSOFT_REDIRECT_URI))
        assertFalse(TransportText.isOAuthRedirect("org.inkstead.app://onenote?code=abc"))
    }

    @Test
    fun readsQueryParameters() {
        val url = "org.inkstead.app:/oauth?code=4%2F0Ab&state=s1&scope=a+b"
        assertEquals("4/0Ab", TransportText.queryParam(url, "code"))
        assertEquals("s1", TransportText.queryParam(url, "state"))
        assertEquals("a b", TransportText.queryParam(url, "scope"))
        assertNull(TransportText.queryParam(url, "error"))
        assertNull(TransportText.queryParam("org.inkstead.app:/oauth", "code"))
        assertEquals("t", TransportText.queryParam("org.inkstead.app:/oauth?x=1#state=t", "state"))
    }

    @Test
    fun cancelledSignInIsAnError() {
        assertTrue(TransportText.isOAuthError("org.inkstead.app:/oauth?error=access_denied&state=s1"))
        assertFalse(TransportText.isOAuthError("org.inkstead.app:/oauth?code=c&state=s1"))
    }

    @Test
    fun clientIdsCountWhenSet() {
        assertFalse(TransportText.isConfigured(""))
        assertFalse(TransportText.isConfigured("   "))
        assertFalse(TransportText.isConfigured(null))
        assertTrue(TransportText.isConfigured("123.apps.googleusercontent.com"))
    }

    @Test
    fun serviceTypesAndTxt() {
        assertTrue(TransportText.isInksteadServiceType("_inkstead._tcp."))
        assertTrue(TransportText.isInksteadServiceType("._inkstead._tcp"))
        assertTrue(TransportText.isInksteadServiceType("_inkstead._tcp.local."))
        assertFalse(TransportText.isInksteadServiceType("_http._tcp."))
        assertFalse(TransportText.isInksteadServiceType(null))
        val txt = TransportText.txtStrings(mapOf("v" to "1".toByteArray(), "h" to "a1b2".toByteArray(), "flag" to null))
        assertEquals(mapOf("v" to "1", "h" to "a1b2", "flag" to ""), txt)
    }

    private fun device(id: String, name: String, me: Boolean = false) =
        DeviceInfo(id, name, platform = "ios", lastSeenMs = 1, thisDevice = me)

    @Test
    fun nearbyPeersAreConnectedRosterDevicesOnly() {
        val roster = listOf(device("me", "Android Tablet M3", me = true), device("ipad", "iPad"), device("phone", "iPhone 16"))
        val peers = listOf(
            LanPeer("ipad", "iPad (old name)", connected = true),
            LanPeer("phone", "iPhone 16", connected = false), // in the roster but not on this network
            LanPeer("old", "Android Tablet", connected = true), // left the library
            LanPeer("me", "Android Tablet M3", connected = true),
            LanPeer("ipad", "iPad", connected = true),
        )
        val nearby = TransportText.peersNearby(peers, roster)
        assertEquals(listOf(LanPeer("ipad", "iPad", connected = true)), nearby)
        // Nothing connected: the list is empty, so "No devices found" is right.
        assertTrue(TransportText.peersNearby(peers.map { it.copy(connected = false) }, roster).isEmpty())
        // Roster unknown: only the connected check applies.
        assertEquals(listOf("ipad", "old", "me"), TransportText.peersNearby(peers, null).map { it.deviceId })
    }
}
