// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.library

/**
 * How Add a device adds one (Ali's beta: "I can't add another device or see that it was added"). Without a server the
 * core offers the code over the same Wi-Fi only, so a library that syncs only through a cloud folder adds a device
 * through that folder: the new device asks from "Join a library from another device" (SYN-29) and this one says yes.
 * As on the iPad and HarmonyOS (design/sync.md, Through your own cloud). Pure: tested on the JVM.
 */
object AddDeviceWay {
    /**
     * The clouds in the order Add a device names them when several are on: the ones the join page offers (its
     * providers, then "Continue with WebDAV or Nextcloud").
     */
    val CLOUD_ORDER: List<Transport> = listOf(Transport.GoogleDrive, Transport.OneDrive, Transport.Dropbox, Transport.WebDav)

    /** Null for the code (a server, the same Wi-Fi, or nothing), else the cloud a device joins through. */
    fun cloud(transports: List<Transport>): Transport? {
        if (Transport.Server in transports || Transport.Lan in transports) return null
        return CLOUD_ORDER.firstOrNull { it in transports }
    }

    fun cloud(status: SyncStatus): Transport? = cloud(TransportText.active(status))

    /** Whether this device is the only one so far ("Only this phone so far…"); not while the list is empty. */
    fun onlyThisDevice(devices: List<DeviceInfo>): Boolean = devices.size == 1 && devices[0].thisDevice

    /** What "Only this … so far" calls this device. */
    enum class Form { Phone, Tablet, Computer }

    /** A Chromebook or a desktop window is a computer; from 600 dp on its shorter side a tablet; else a phone. */
    fun form(smallestWidthDp: Int, computer: Boolean): Form = when {
        computer -> Form.Computer
        smallestWidthDp >= 600 -> Form.Tablet
        else -> Form.Phone
    }
}
