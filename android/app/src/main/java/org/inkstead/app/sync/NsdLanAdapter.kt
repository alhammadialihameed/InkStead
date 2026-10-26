// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.sync

import android.content.Context
import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo
import android.net.wifi.WifiManager
import android.os.Build
import androidx.annotation.RequiresApi
import org.inkstead.app.library.LanDiscovery
import org.inkstead.app.library.LanServiceSink
import org.inkstead.app.library.TransportText
import java.net.Inet4Address
import java.net.InetAddress
import java.util.concurrent.Executors

/**
 * LAN discovery for the core (SYN-09) with NsdManager: advertises this device's `_inkstead._tcp`
 * service, browses for the others, resolves them to an address and a port, and reports them to
 * [sink], the open library. The core decides when each of these runs and does everything else
 * (recognising its own devices from the TXT record, Noise, the sync itself).
 *
 * Resolving uses `registerServiceInfoCallback` on Android 14 and newer, which keeps following
 * address changes, and `resolveService`, one at a time, below that. A multicast lock is held
 * while browsing, because many Wi-Fi drivers drop mDNS answers without it.
 *
 * All NsdManager calls run on one thread of their own, in order.
 */
class NsdLanAdapter(context: Context) : LanDiscovery {
    private val app = context.applicationContext
    private val nsd: NsdManager? = app.getSystemService(NsdManager::class.java)
    private val wifi: WifiManager? = app.getSystemService(WifiManager::class.java)
    private val executor = Executors.newSingleThreadExecutor { r -> Thread(r, "inkstead-lan").apply { isDaemon = true } }

    @Volatile
    override var sink: LanServiceSink? = null

    private var registration: NsdManager.RegistrationListener? = null

    /** The name NsdManager registered this device under; it may add " (2)" on a clash. */
    @Volatile
    private var ownName: String? = null

    private var discovery: NsdManager.DiscoveryListener? = null
    private var multicastLock: WifiManager.MulticastLock? = null

    /** Android 14+: one callback per service being followed, by service name. */
    private val following = HashMap<String, NsdManager.ServiceInfoCallback>()

    /** Below Android 14: services waiting for `resolveService`, which takes one at a time. */
    private val toResolve = ArrayDeque<NsdServiceInfo>()
    private var resolving = false

    override fun startAdvertising(serviceName: String, port: Int, txt: Map<String, String>) = onLan {
        val nsd = nsd ?: return@onLan
        unregister()
        val info = NsdServiceInfo().apply {
            this.serviceName = serviceName
            serviceType = TransportText.SERVICE_TYPE
            this.port = port
            txt.forEach { (key, value) -> setAttribute(key, value) }
        }
        val listener = object : NsdManager.RegistrationListener {
            override fun onServiceRegistered(info: NsdServiceInfo) {
                ownName = info.serviceName
            }

            override fun onRegistrationFailed(info: NsdServiceInfo, errorCode: Int) {
                onLan { if (registration === this) registration = null }
            }

            override fun onServiceUnregistered(info: NsdServiceInfo) = Unit

            override fun onUnregistrationFailed(info: NsdServiceInfo, errorCode: Int) = Unit
        }
        ownName = serviceName
        registration = listener
        try {
            nsd.registerService(info, NsdManager.PROTOCOL_DNS_SD, listener)
        } catch (e: RuntimeException) {
            registration = null
        }
    }

    override fun stopAdvertising() = onLan { unregister() }

    override fun startBrowsing() = onLan {
        val nsd = nsd ?: return@onLan
        if (discovery != null) return@onLan
        acquireMulticastLock()
        val listener = object : NsdManager.DiscoveryListener {
            override fun onDiscoveryStarted(serviceType: String) = Unit

            override fun onDiscoveryStopped(serviceType: String) = Unit

            override fun onStartDiscoveryFailed(serviceType: String, errorCode: Int) {
                onLan {
                    if (discovery === this) {
                        discovery = null
                        releaseMulticastLock()
                    }
                }
            }

            override fun onStopDiscoveryFailed(serviceType: String, errorCode: Int) = Unit

            override fun onServiceFound(info: NsdServiceInfo) {
                onLan { if (discovery === this) found(info) }
            }

            override fun onServiceLost(info: NsdServiceInfo) {
                onLan { if (discovery === this) lost(info.serviceName) }
            }
        }
        discovery = listener
        try {
            nsd.discoverServices(TransportText.SERVICE_TYPE, NsdManager.PROTOCOL_DNS_SD, listener)
        } catch (e: RuntimeException) {
            discovery = null
            releaseMulticastLock()
        }
    }

    override fun stopBrowsing() = onLan {
        val listener = discovery ?: return@onLan
        discovery = null
        try {
            nsd?.stopServiceDiscovery(listener)
        } catch (e: RuntimeException) {
            // Already stopped, or never started.
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) following.values.forEach(::unfollow)
        following.clear()
        toResolve.clear()
        releaseMulticastLock()
    }

    // Everything below runs on [executor].

    private fun onLan(block: () -> Unit) {
        executor.execute {
            try {
                block()
            } catch (e: RuntimeException) {
                // NsdManager throws for listeners in the wrong state; LAN sync simply waits for
                // the core's next start or stop.
            }
        }
    }

    private fun unregister() {
        val listener = registration ?: return
        registration = null
        try {
            nsd?.unregisterService(listener)
        } catch (e: RuntimeException) {
            // Registration had failed or was already undone.
        }
    }

    private fun found(info: NsdServiceInfo) {
        if (!TransportText.isInksteadServiceType(info.serviceType)) return
        val name = info.serviceName ?: return
        if (name == ownName) return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            if (name !in following) follow(info)
        } else {
            if (toResolve.none { it.serviceName == name }) toResolve.addLast(info)
            resolveNext()
        }
    }

    private fun lost(name: String?) {
        name ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) following.remove(name)?.let(::unfollow)
        toResolve.removeAll { it.serviceName == name }
        sink?.lanServiceLost(name)
    }

    private fun report(info: NsdServiceInfo, addresses: List<InetAddress>) {
        val name = info.serviceName ?: return
        val address = addresses.firstOrNull { it is Inet4Address } ?: addresses.firstOrNull() ?: return
        val host = address.hostAddress ?: return
        if (info.port <= 0) return
        val txt = TransportText.txtStrings(info.attributes ?: emptyMap())
        sink?.lanServiceFound(name, host, info.port, txt)
    }

    @RequiresApi(Build.VERSION_CODES.UPSIDE_DOWN_CAKE)
    private fun follow(info: NsdServiceInfo) {
        val nsd = nsd ?: return
        val name = info.serviceName
        val callback = object : NsdManager.ServiceInfoCallback {
            override fun onServiceInfoCallbackRegistrationFailed(errorCode: Int) {
                onLan {
                    following.remove(name)
                    // Fall back to a one-off resolve.
                    if (toResolve.none { it.serviceName == name }) toResolve.addLast(info)
                    resolveNext()
                }
            }

            override fun onServiceUpdated(updated: NsdServiceInfo) {
                onLan { if (following[name] === this) report(updated, updated.hostAddresses) }
            }

            override fun onServiceLost() {
                onLan { if (following[name] === this) lost(name) }
            }

            override fun onServiceInfoCallbackUnregistered() = Unit
        }
        following[name] = callback
        try {
            nsd.registerServiceInfoCallback(info, executor, callback)
        } catch (e: RuntimeException) {
            following.remove(name)
        }
    }

    @RequiresApi(Build.VERSION_CODES.UPSIDE_DOWN_CAKE)
    private fun unfollow(callback: NsdManager.ServiceInfoCallback) {
        try {
            nsd?.unregisterServiceInfoCallback(callback)
        } catch (e: RuntimeException) {
            // Not registered any more.
        }
    }

    @Suppress("DEPRECATION")
    private fun resolveNext() {
        val nsd = nsd ?: return
        if (resolving || discovery == null) return
        val info = toResolve.removeFirstOrNull() ?: return
        resolving = true
        val listener = object : NsdManager.ResolveListener {
            override fun onServiceResolved(resolved: NsdServiceInfo) {
                onLan {
                    resolving = false
                    if (discovery != null) resolved.host?.let { report(resolved, listOf(it)) }
                    resolveNext()
                }
            }

            override fun onResolveFailed(failed: NsdServiceInfo, errorCode: Int) {
                onLan {
                    resolving = false
                    resolveNext()
                }
            }
        }
        try {
            nsd.resolveService(info, listener)
        } catch (e: RuntimeException) {
            resolving = false
        }
    }

    private fun acquireMulticastLock() {
        if (multicastLock?.isHeld == true) return
        multicastLock = try {
            wifi?.createMulticastLock("inkstead-lan")?.apply {
                setReferenceCounted(false)
                acquire()
            }
        } catch (e: SecurityException) {
            null
        }
    }

    private fun releaseMulticastLock() {
        try {
            multicastLock?.takeIf { it.isHeld }?.release()
        } catch (e: RuntimeException) {
            // Released already.
        }
        multicastLock = null
    }
}
