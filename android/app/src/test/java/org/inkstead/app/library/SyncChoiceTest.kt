// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.library

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class SyncChoiceTest {
    private val none = SyncOffer(inkstead = false, providers = emptyList())
    private val clouds = SyncOffer(inkstead = false, providers = listOf(CloudProvider.GoogleDrive, CloudProvider.Dropbox))

    @Test
    fun waysThisBuildCannotOfferAreDimmedWithTheirReason() {
        assertEquals(SyncChoice.Dimmed.NotAvailableYet, SyncChoice.dimmed(SyncMethod.Inkstead, clouds))
        assertEquals(SyncChoice.Dimmed.NotConfigured, SyncChoice.dimmed(SyncMethod.Cloud, none))
        assertNull(SyncChoice.dimmed(SyncMethod.Cloud, clouds))
        assertNull(SyncChoice.dimmed(SyncMethod.Server, none))
        assertNull(SyncChoice.dimmed(SyncMethod.Wifi, none))
        assertNull(SyncChoice.dimmed(SyncMethod.Inkstead, SyncOffer(inkstead = true, providers = emptyList())))
    }

    @Test
    fun theStepStartsOnTheFirstCloudElseTheServer() {
        assertEquals(SyncPick(SyncMethod.Cloud, CloudProvider.GoogleDrive), SyncChoice.first(clouds))
        assertEquals(SyncPick(SyncMethod.Server), SyncChoice.first(none))
    }

    @Test
    fun aDimmedWayOrProviderCannotBePicked() {
        val start = SyncChoice.first(none)
        assertEquals(start, SyncChoice.pick(start, SyncMethod.Inkstead, none))
        assertEquals(start, SyncChoice.pick(start, SyncMethod.Cloud, none))
        assertEquals(SyncPick(SyncMethod.Wifi), SyncChoice.pick(start, SyncMethod.Wifi, none))
        val cloud = SyncChoice.first(clouds)
        assertEquals(cloud, SyncChoice.pickProvider(cloud, CloudProvider.OneDrive, clouds))
        assertEquals(SyncPick(SyncMethod.Cloud, CloudProvider.Dropbox), SyncChoice.pickProvider(SyncPick(SyncMethod.Server), CloudProvider.Dropbox, clouds))
        // Back to the cloud: the provider picked before stays.
        assertEquals(SyncPick(SyncMethod.Cloud, CloudProvider.Dropbox), SyncChoice.pick(SyncPick(SyncMethod.Server, CloudProvider.Dropbox), SyncMethod.Cloud, clouds))
    }

    @Test
    fun theButtonNamesTheChoice() {
        assertEquals(SyncChoice.Action.ContinueWithCloud, SyncChoice.action(SyncPick(SyncMethod.Cloud, CloudProvider.OneDrive)))
        assertEquals(SyncChoice.Action.ConnectServer, SyncChoice.action(SyncPick(SyncMethod.Server)))
        assertEquals(SyncChoice.Action.UseWifi, SyncChoice.action(SyncPick(SyncMethod.Wifi)))
        assertEquals(SyncChoice.Action.StartTrial, SyncChoice.action(SyncPick(SyncMethod.Inkstead)))
    }

    @Test
    fun aPickTravelsToTheSettingsPageAsACode() {
        val picks = listOf(SyncPick(SyncMethod.Cloud, CloudProvider.Dropbox), SyncPick(SyncMethod.Server), SyncPick(SyncMethod.Wifi))
        picks.forEach { assertEquals(it, SyncChoice.decode(SyncChoice.encode(it))) }
        assertNull(SyncChoice.decode("Main"))
        assertNull(SyncChoice.decode("add"))
        assertNull(SyncChoice.decode("way:Cloud"))
        assertNull(SyncChoice.decode(null))
    }

    private fun status(state: SyncState, server: String? = null, pending: Int = 0, last: Long = 0, transports: List<Transport> = emptyList()) =
        SyncStatus(state, server, pending, last, deviceCount = 2, message = null, transports = transports)

    @Test
    fun thePopoverNamesTheWayInUseAndLeavesOutStorage() {
        assertEquals(SyncMethod.Server, SyncWays.methodOf(status(SyncState.Online, server = "https://sync.example.org")))
        assertEquals(SyncMethod.Wifi, SyncWays.methodOf(status(SyncState.Online, server = TransportText.LAN_ONLY_SERVER, transports = listOf(Transport.Lan))))
        assertEquals(SyncMethod.Cloud, SyncWays.methodOf(status(SyncState.Online, server = TransportText.LAN_ONLY_SERVER, transports = listOf(Transport.Dropbox))))
        assertEquals(CloudProvider.Dropbox, SyncWays.cloudOf(status(SyncState.Online, transports = listOf(Transport.Lan, Transport.Dropbox))))
        assertNull(SyncWays.methodOf(SyncStatus.Off))
        val on = status(SyncState.Online, server = "https://sync.example.org")
        assertEquals(listOf(SyncWays.Row.Sync, SyncWays.Row.Connection, SyncWays.Row.Waiting), SyncWays.rows(on))
        assertEquals(SyncWays.Row.Storage, SyncWays.rows(on, storageKnown = true).last())
        assertTrue(SyncWays.rows(SyncStatus.Off).isEmpty())
    }

    @Test
    fun devicesComeThisOneFirstAndPlatformsOnce() {
        val devices = listOf(
            DeviceInfo("a", "Galaxy Tab", "android", lastSeenMs = 10, thisDevice = false),
            DeviceInfo("b", "MatePad", "harmonyos", lastSeenMs = 30, thisDevice = false),
            DeviceInfo("c", "Pixel", "android", lastSeenMs = 20, thisDevice = false),
            DeviceInfo("d", "iPad", "ipados", lastSeenMs = 5, thisDevice = true),
        )
        assertEquals(listOf("d", "b", "c", "a"), SyncWays.ordered(devices).map { it.id })
        assertEquals(listOf("ipados", "android", "harmonyos"), SyncWays.platforms(devices))
    }

    @Test
    fun theRingEmptiesOverFiveMinutes() {
        assertEquals(1f, SyncTiming.ring(300), 0f)
        assertEquals(0.5f, SyncTiming.ring(150), 0.0001f)
        assertEquals(0f, SyncTiming.ring(0), 0f)
        assertEquals(1f, SyncTiming.ring(400), 0f)
    }

    @Test
    fun syncHasStoppedAfterADayOfflineWithChangesWaiting() {
        val day = SyncTiming.STALLED_AFTER_MS
        val now = 10 * day
        assertTrue(SyncTiming.stalled(status(SyncState.Offline, pending = 3, last = now - day), now))
        assertFalse(SyncTiming.stalled(status(SyncState.Offline, pending = 3, last = now - day + 1), now))
        assertFalse(SyncTiming.stalled(status(SyncState.Offline, pending = 0, last = now - 2 * day), now))
        assertFalse(SyncTiming.stalled(status(SyncState.Online, pending = 3, last = now - 2 * day), now))
        assertFalse(SyncTiming.stalled(status(SyncState.Offline, pending = 3, last = 0), now))
        assertFalse(SyncTiming.stalled(SyncStatus.Off.copy(pending = 3, lastSyncedMs = 1), now))
    }

    @Test
    fun sameWifiPickedOnTheFirstRunTurnsSyncOnAtOnce() {
        // The first run hands the pick to Sync and devices as a page code; Same Wi-Fi then needs
        // nothing more and turns sync on. A server still needs its address.
        val code = SyncChoice.encode(SyncPick(SyncMethod.Wifi))
        val pick = SyncChoice.decode(code)
        assertEquals(SyncPick(SyncMethod.Wifi), pick)
        assertTrue(SyncChoice.startsAtOnce(pick!!))
        assertTrue(SyncChoice.startsAtOnce(SyncPick(SyncMethod.Cloud, CloudProvider.Dropbox)))
        assertFalse(SyncChoice.startsAtOnce(SyncPick(SyncMethod.Server)))
        assertFalse(SyncChoice.startsAtOnce(SyncPick(SyncMethod.Inkstead)))
    }
}
