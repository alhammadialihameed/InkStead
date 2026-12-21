// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.library

/*
 * The logic behind the flow 7 screens that is not drawing: which way to sync can be picked in
 * this build, what the button under "Choose how to sync" says, the rows of the status popover,
 * the pairing countdown ring, and when to say that sync stopped. No Android imports: tested on
 * the JVM.
 */

/** The ways to turn sync on, in the order of the design. */
enum class SyncMethod { Inkstead, Cloud, Server, Wifi }

/** What this build can offer: the hosted service's address, and the clouds with a client id. */
data class SyncOffer(val inkstead: Boolean, val providers: List<CloudProvider>)

/** A way picked on "Choose how to sync"; [provider] only for the own cloud. */
data class SyncPick(val method: SyncMethod, val provider: CloudProvider? = null)

object SyncChoice {
    /** Why a way is dimmed, or null when it can be picked. */
    enum class Dimmed { NotAvailableYet, NotConfigured }

    fun dimmed(method: SyncMethod, offer: SyncOffer): Dimmed? = when (method) {
        SyncMethod.Inkstead -> if (offer.inkstead) null else Dimmed.NotAvailableYet
        SyncMethod.Cloud -> if (offer.providers.isNotEmpty()) null else Dimmed.NotConfigured
        SyncMethod.Server, SyncMethod.Wifi -> null
    }

    /**
     * What is picked when the step opens: the prototype starts on Your own cloud with its first
     * provider; without a cloud in this build, Your own server.
     */
    fun first(offer: SyncOffer): SyncPick =
        offer.providers.firstOrNull()?.let { SyncPick(SyncMethod.Cloud, it) } ?: SyncPick(SyncMethod.Server)

    /** Picking [method]; a dimmed one leaves [current] as it was. */
    fun pick(current: SyncPick, method: SyncMethod, offer: SyncOffer): SyncPick = when {
        dimmed(method, offer) != null -> current
        method == SyncMethod.Cloud -> SyncPick(method, current.provider?.takeIf { it in offer.providers } ?: offer.providers.first())
        else -> SyncPick(method)
    }

    /** Picking a provider chip picks the own cloud with it; one without a client id cannot be picked. */
    fun pickProvider(current: SyncPick, provider: CloudProvider, offer: SyncOffer): SyncPick =
        if (provider in offer.providers) SyncPick(SyncMethod.Cloud, provider) else current

    /** The one button under the ways: it names the choice. */
    enum class Action { StartTrial, ContinueWithCloud, ConnectServer, UseWifi }

    fun action(pick: SyncPick): Action = when (pick.method) {
        SyncMethod.Inkstead -> Action.StartTrial
        SyncMethod.Cloud -> Action.ContinueWithCloud
        SyncMethod.Server -> Action.ConnectServer
        SyncMethod.Wifi -> Action.UseWifi
    }

    /**
     * Whether the way picked on the first run gets going as soon as Sync and devices opens: Same
     * Wi-Fi needs nothing more and turns sync on, and the own cloud starts its sign-in (the
     * sign-in page is the next step). A server needs its address and the hosted service
     * starts a trial, so those open ready to finish and wait for their button.
     */
    fun startsAtOnce(pick: SyncPick): Boolean = when (pick.method) {
        SyncMethod.Wifi, SyncMethod.Cloud -> true
        SyncMethod.Server, SyncMethod.Inkstead -> false
    }

    private const val PREFIX = "way:"

    /** The page code that opens Sync and devices with [pick] chosen ("way:Cloud:GoogleDrive"). */
    fun encode(pick: SyncPick): String = PREFIX + pick.method.name + (pick.provider?.let { ":" + it.name } ?: "")

    fun decode(code: String?): SyncPick? {
        if (code == null || !code.startsWith(PREFIX)) return null
        val parts = code.removePrefix(PREFIX).split(':')
        val method = SyncMethod.entries.firstOrNull { it.name == parts[0] } ?: return null
        val provider = parts.getOrNull(1)?.let { p -> CloudProvider.entries.firstOrNull { it.name == p } }
        if (method == SyncMethod.Cloud && provider == null) return null
        return SyncPick(method, provider)
    }
}

/** How a library that syncs is reached, for the status popover and the status card. */
object SyncWays {
    /** The way in use: a server, the own cloud, or the same Wi-Fi only. Null with sync off. */
    fun methodOf(status: SyncStatus): SyncMethod? {
        if (!status.isOn) return null
        if (TransportText.serverOf(status) != null) return SyncMethod.Server
        if (cloudOf(status) != null) return SyncMethod.Cloud
        return SyncMethod.Wifi
    }

    /** The cloud this library is set up to sync through, if any, also before it answers after a launch. */
    fun cloudOf(status: SyncStatus): CloudProvider? =
        TransportText.ways(status).firstNotNullOfOrNull { TransportText.providerOf(it) }

    /** The rows of the popover, in the design's order. Storage only when the app knows it, which it does not yet. */
    enum class Row { Sync, Connection, Waiting, Storage }

    fun rows(status: SyncStatus, storageKnown: Boolean = false): List<Row> =
        if (!status.isOn) emptyList() else listOfNotNull(Row.Sync, Row.Connection, Row.Waiting, Row.Storage.takeIf { storageKnown })

    /**
     * The platforms for the devices diagram: one tile per platform, this device's first, in the
     * order the devices come. Empty when the list is not known yet.
     */
    fun platforms(devices: List<DeviceInfo>): List<String> =
        devices.sortedByDescending { it.thisDevice }.map { it.platform.lowercase() }.distinct()

    /**
     * "Last change from Galaxy Tab, 2 min ago" (flow 7, Status A2): the other device whose change
     * arrived last, found in the device list by its id. Null with sync off, until a change arrived,
     * for this device, for a device the list does not know (a removed one) and for one without a
     * name; the card then keeps "Last sync".
     */
    fun lastChangeFrom(status: SyncStatus, devices: List<DeviceInfo>): DeviceInfo? {
        if (!status.isOn || status.lastChangeMs <= 0) return null
        val id = status.lastChangeDevice ?: return null
        return devices.firstOrNull { it.id == id && !it.thisDevice && it.name.isNotBlank() }
    }

    /** Devices to list: this device first, then the others, most recently seen first. */
    fun ordered(devices: List<DeviceInfo>): List<DeviceInfo> =
        devices.sortedWith(compareByDescending<DeviceInfo> { it.thisDevice }.thenByDescending { it.lastSeenMs })
}

/** The countdown of "Add a device" and the warning when sync stops. */
object SyncTiming {
    /** A pairing offer works for five minutes (SYN-06). */
    const val OFFER_SECONDS = 300L

    /** How much of the ring is left: 1 when the code is new, 0 when it ran out. */
    fun ring(secondsLeft: Long, totalSeconds: Long = OFFER_SECONDS): Float =
        if (totalSeconds <= 0) 0f else (secondsLeft.toFloat() / totalSeconds).coerceIn(0f, 1f)

    /** "Tell me when sync stops": after a day offline with unsent changes. */
    const val STALLED_AFTER_MS = 24L * 60 * 60 * 1000

    /**
     * True when sync is on, changes wait to be sent, and the last sync (or, for a device that
     * never synced, the time sync was seen first) lies a day or more back.
     */
    fun stalled(status: SyncStatus, nowMs: Long, sinceMs: Long = status.lastSyncedMs): Boolean =
        status.isOn && status.pending > 0 && status.state != SyncState.Online && sinceMs > 0 && nowMs - sinceMs >= STALLED_AFTER_MS
}
