// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.capture

import android.app.KeyguardManager
import android.content.Context
import androidx.compose.runtime.mutableStateListOf
import org.inkstead.app.encryption.AppLockController
import org.inkstead.app.knowledge.KnowledgeSettings
import org.inkstead.app.library.LibraryItem

/** What quick capture may show. */
internal enum class CaptureAccess {
    /** Nothing is locked or about to lock: the usual editor. */
    Full,

    /** The device, Inkstead or both are locked, and the settings allow a quick note: only that new note. */
    Limited,

    /** The settings don't allow it, or a lock can't be read: nothing shows and nothing is made. */
    Refused,
}

/**
 * Both locks at one moment. Null means it couldn't be read. [appLocked] counts a lock that is due, before the lock
 * screen shows. [unlocks] counts how often Inkstead was unlocked since it started.
 */
internal data class CaptureLocks(
    val deviceLocked: Boolean?,
    val appLocked: Boolean?,
    val allowedOverDevice: Boolean = false,
    val allowedByApp: Boolean = false,
    val unlocks: Int = 0,
) {
    val access: CaptureAccess
        get() = when {
            deviceLocked == null || appLocked == null || !allowedByApp -> CaptureAccess.Refused
            deviceLocked && !allowedOverDevice -> CaptureAccess.Refused
            deviceLocked || appLocked -> CaptureAccess.Limited
            else -> CaptureAccess.Full
        }

    companion object {
        val UNREADABLE = CaptureLocks(deviceLocked = null, appLocked = null)

        fun read(context: Context): CaptureLocks = runCatching {
            val keyguard = requireNotNull(context.getSystemService(KeyguardManager::class.java))
            val appLock = AppLockController.of(context)
            CaptureLocks(
                deviceLocked = keyguard.isKeyguardLocked || keyguard.isDeviceLocked,
                appLocked = appLock.isLockedNow(),
                allowedOverDevice = KnowledgeSettings.forApp(context).bool(KnowledgeSettings.CAPTURE_LOCK_SCREEN),
                allowedByApp = appLock.capturesWhileLocked,
                unlocks = appLock.unlocks,
            )
        }.getOrDefault(UNREADABLE)
    }
}

/**
 * The captures made during this one lock. Only these show while something is locked. The list is empty after any
 * unlock, when the device locks, when something locks after nothing was, and after a restart (it is only in memory).
 * Inkstead's lock coming on while the device stays locked is still the same lock. Main thread.
 */
object LockedCaptures {
    val items = mutableStateListOf<LibraryItem>()

    /** Changes when the list is emptied for another lock. A capture that started before that isn't added. */
    internal var session = 0
        private set

    private var last: CaptureLocks? = null

    /** Told when the device is unlocked, with the last capture made while it was locked. */
    internal val onDeviceUnlocked = LinkedHashSet<(LibraryItem?) -> Unit>()

    private fun startOver() {
        items.clear()
        session++
    }

    /** Called with the locks at each check: an unlock or a new lock since the last one empties the list. */
    internal fun check(now: CaptureLocks) {
        val before = last
        last = now
        val same = now.access == CaptureAccess.Limited && before?.access == CaptureAccess.Limited &&
            before.deviceLocked == now.deviceLocked && before.unlocks == now.unlocks &&
            !(before.appLocked == true && now.appLocked == false)
        if (!same) startOver()
    }

    /** Adds a capture that started in [from], when that is still this lock. False when it isn't. */
    internal fun add(item: LibraryItem, from: Int): Boolean {
        if (from != session || last?.access != CaptureAccess.Limited) return false
        items.add(item)
        return true
    }

    /** The device was unlocked. Checks may miss a short unlock, so this doesn't wait for one. */
    internal fun deviceUnlocked() {
        val latest = items.lastOrNull()
        last = null
        startOver()
        onDeviceUnlocked.toList().forEach { it(latest) }
    }
}
