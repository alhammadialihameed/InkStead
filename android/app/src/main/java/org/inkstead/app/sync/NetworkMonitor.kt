// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.sync

import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities

/**
 * Tells the core when the device has a network (SYN-04, SYN-05). The core decides on its own
 * whether the server is reachable; this only spares it from retrying while there is no network
 * at all. A LAN-only server counts, so validation by the system is not required.
 */
class NetworkMonitor(context: Context, private val onChange: (Boolean) -> Unit) {
    private val connectivity = context.applicationContext.getSystemService(ConnectivityManager::class.java)

    private val callback = object : ConnectivityManager.NetworkCallback() {
        override fun onCapabilitiesChanged(network: Network, capabilities: NetworkCapabilities) {
            onChange(capabilities.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET))
        }

        override fun onLost(network: Network) {
            onChange(false)
        }
    }

    private var started = false

    fun start() {
        val cm = connectivity ?: return
        if (started) return
        started = true
        val caps = cm.activeNetwork?.let { cm.getNetworkCapabilities(it) }
        onChange(caps?.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) == true)
        runCatching { cm.registerDefaultNetworkCallback(callback) }
    }

    fun stop() {
        if (!started) return
        started = false
        runCatching { connectivity?.unregisterNetworkCallback(callback) }
    }
}
