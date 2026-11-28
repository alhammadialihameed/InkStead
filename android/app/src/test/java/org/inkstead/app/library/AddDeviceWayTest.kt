// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.library

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Add a device through your own cloud, Only this phone so far (Ali's beta remark; as HarmonyOS SyncDevices). */
class AddDeviceWayTest {
    private fun device(id: String, thisDevice: Boolean) = DeviceInfo(id, id, "android", 0, thisDevice)

    @Test
    fun aCloudAloneAddsThroughThatCloud() {
        assertEquals(Transport.GoogleDrive, AddDeviceWay.cloud(listOf(Transport.GoogleDrive)))
        assertEquals(Transport.OneDrive, AddDeviceWay.cloud(listOf(Transport.Dropbox, Transport.OneDrive)))
        assertEquals(Transport.Dropbox, AddDeviceWay.cloud(listOf(Transport.Dropbox)))
        // The join page has "Continue with WebDAV or Nextcloud" too.
        assertEquals(Transport.WebDav, AddDeviceWay.cloud(listOf(Transport.WebDav)))
        assertEquals(Transport.Dropbox, AddDeviceWay.cloud(listOf(Transport.WebDav, Transport.Dropbox)))
    }

    @Test
    fun aServerOrTheSameWiFiShowsTheCode() {
        assertNull(AddDeviceWay.cloud(listOf(Transport.Server)))
        assertNull(AddDeviceWay.cloud(listOf(Transport.Lan)))
        assertNull(AddDeviceWay.cloud(listOf(Transport.GoogleDrive, Transport.Lan)))
        assertNull(AddDeviceWay.cloud(emptyList()))
        assertNull(AddDeviceWay.cloud(listOf(Transport.ICloud)))
    }

    @Test
    fun syncOffShowsTheCode() {
        assertNull(AddDeviceWay.cloud(SyncStatus.Off.copy(transports = listOf(Transport.GoogleDrive))))
        val on = SyncStatus.Off.copy(state = SyncState.Online, transports = listOf(Transport.OneDrive))
        assertEquals(Transport.OneDrive, AddDeviceWay.cloud(on))
    }

    @Test
    fun devicesSaysWhenThisDeviceIsAlone() {
        assertTrue(AddDeviceWay.onlyThisDevice(listOf(device("a", true))))
        assertFalse(AddDeviceWay.onlyThisDevice(listOf(device("a", true), device("b", false))))
        assertFalse(AddDeviceWay.onlyThisDevice(emptyList()))
    }

    @Test
    fun formFollowsTheDevice() {
        assertEquals(AddDeviceWay.Form.Phone, AddDeviceWay.form(411, computer = false))
        assertEquals(AddDeviceWay.Form.Tablet, AddDeviceWay.form(800, computer = false))
        assertEquals(AddDeviceWay.Form.Computer, AddDeviceWay.form(411, computer = true))
    }
}
