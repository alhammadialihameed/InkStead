// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.library

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** "Last change from Galaxy Tab, 2 min ago" on the sync status card (flow 7, Status A2). */
class LastChangeTest {
    private val on = SyncStatus(SyncState.Online, server = null, pending = 0, lastSyncedMs = 1_000, deviceCount = 2, message = null)
    private val devices = listOf(
        DeviceInfo(id = "me", name = "Pixel Tablet", platform = "android", lastSeenMs = 5_000, thisDevice = true),
        DeviceInfo(id = "tab", name = "Galaxy Tab", platform = "android", lastSeenMs = 4_000, thisDevice = false),
        DeviceInfo(id = "blank", name = "  ", platform = "ipados", lastSeenMs = 4_000, thisDevice = false),
    )

    @Test
    fun namesTheOtherDeviceWhoseChangeArrivedLast() {
        val status = on.copy(lastChangeDevice = "tab", lastChangeMs = 4_000)
        assertEquals("Galaxy Tab", SyncWays.lastChangeFrom(status, devices)?.name)
    }

    @Test
    fun keepsLastSyncWhenThereIsNoChangeToName() {
        // None arrived yet.
        assertNull(SyncWays.lastChangeFrom(on, devices))
        assertNull(SyncWays.lastChangeFrom(on.copy(lastChangeDevice = "tab", lastChangeMs = 0), devices))
        // This device, a removed device and one without a name.
        assertNull(SyncWays.lastChangeFrom(on.copy(lastChangeDevice = "me", lastChangeMs = 4_000), devices))
        assertNull(SyncWays.lastChangeFrom(on.copy(lastChangeDevice = "gone", lastChangeMs = 4_000), devices))
        assertNull(SyncWays.lastChangeFrom(on.copy(lastChangeDevice = "blank", lastChangeMs = 4_000), devices))
        // Sync off.
        assertNull(SyncWays.lastChangeFrom(SyncStatus.Off.copy(lastChangeDevice = "tab", lastChangeMs = 4_000), devices))
    }
}
