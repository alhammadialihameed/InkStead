// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.encryption

import org.inkstead.app.core.CoreBridge
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem

/*
 * The app lock (UI-26) and locked notebooks (PAG-25) of M9, as in docs/formats/app-lock.md. The
 * app's copy of the core's types: NativeAppLock maps them to the bindings, and PlainAppLockRules
 * stands in without them. No Android imports, so the logic is tested on the JVM.
 */

/** The app lock setting of this device. Never synced: locking a tablet doesn't lock a phone. */
data class AppLockSettings(
    val on: Boolean = false,
    /** 0, 1, 5 or 15; 0 locks as soon as Inkstead leaves the screen. */
    val afterMinutes: Int = 0,
    /** A widget or shortcut opens a blank note without unlocking. */
    val quickCapture: Boolean = true,
) {
    companion object {
        /** The key in this device's preferences. */
        const val KEY = "privacy.appLock"

        /** The choices of "Lock after", in minutes. */
        val AFTER_CHOICES = listOf(0, 1, 5, 15)
    }
}

/** The core's rules for the app lock: the stored JSON and when the lock screen shows. */
interface AppLockRules {
    fun parse(json: String?): AppLockSettings

    fun json(settings: AppLockSettings): String

    /** Whether the lock shows when the app comes back; [leftAtMs] is null when it is starting. */
    fun locksOnReturn(settings: AppLockSettings, leftAtMs: Long?, nowMs: Long): Boolean

    fun capturesWhileLocked(settings: AppLockSettings): Boolean

    fun hidesInAppSwitcher(settings: AppLockSettings, lockedNotebookOpen: Boolean): Boolean
}

/** The same rules without the core (the stub build, and older bindings). */
object PlainAppLockRules : AppLockRules {
    override fun parse(json: String?): AppLockSettings {
        val text = json?.trim() ?: return AppLockSettings()
        if (!text.startsWith("{")) return AppLockSettings()
        fun raw(key: String): String? =
            Regex("\"$key\"\\s*:\\s*(true|false|-?\\d+)").find(text)?.groupValues?.get(1)
        val after = raw("after")?.toIntOrNull()?.let { m -> AppLockSettings.AFTER_CHOICES.lastOrNull { it <= m } ?: 0 } ?: 0
        return AppLockSettings(
            on = raw("on") == "true",
            afterMinutes = after,
            quickCapture = raw("quickCapture") != "false",
        )
    }

    override fun json(settings: AppLockSettings): String {
        val after = settings.afterMinutes.takeIf { it in AppLockSettings.AFTER_CHOICES } ?: 0
        return "{\"after\":$after,\"on\":${settings.on},\"quickCapture\":${settings.quickCapture}}"
    }

    override fun locksOnReturn(settings: AppLockSettings, leftAtMs: Long?, nowMs: Long): Boolean = when {
        !settings.on -> false
        leftAtMs == null -> true
        settings.afterMinutes == 0 || nowMs < leftAtMs -> true
        else -> nowMs - leftAtMs >= settings.afterMinutes * 60_000L
    }

    override fun capturesWhileLocked(settings: AppLockSettings): Boolean = !settings.on || settings.quickCapture

    override fun hidesInAppSwitcher(settings: AppLockSettings, lockedNotebookOpen: Boolean): Boolean =
        settings.on || lockedNotebookOpen
}

/**
 * Pure guards for UI flows affected by the app lock (M9, UI-26):
 * - Requests to add a device or join a library wait for unlock and re-check the lock before answering.
 * - External displays stay disconnected while locked.
 */
object AppLockGuards {
    fun canShowPairingRequest(appLocked: Boolean, hasRequest: Boolean, addDeviceOpen: Boolean): Boolean =
        !appLocked && hasRequest && !addDeviceOpen

    fun canAnswerRequest(appLocked: Boolean): Boolean = !appLocked

    fun canShowExternalDisplay(externalEnabled: Boolean, appLocked: Boolean): Boolean =
        externalEnabled && !appLocked

    fun canExportEncrypted(appLocked: Boolean): Boolean = !appLocked

    fun canMoveSyncServer(appLocked: Boolean): Boolean = !appLocked
}

/** What has to happen before a notebook (or an encrypted note) opens. */
/**
 * True under a cover ([OpenNotebookCheck.Cover]): Android views in the content hide themselves with [coverView]. Every
 * Android view that can sit in a notebook or a note must be a [CoverableAndroidView]; CoverableViewsTest checks it.
 */
val LocalCovered = androidx.compose.runtime.compositionLocalOf { false }

/**
 * Keeps an Android view in covered content from taking focus or keys, and marks its nodes hidden as a second layer;
 * in a covered notebook TalkBack is kept out by LockCover's cleared semantics. Puts back what the view had when the
 * cover goes.
 */
fun android.view.View.coverView(covered: Boolean) {
    val kept = getTag(org.inkstead.app.R.id.cover_kept) as? IntArray
    if (covered) {
        val group = this as? android.view.ViewGroup
        if (kept == null) {
            setTag(
                org.inkstead.app.R.id.cover_kept,
                intArrayOf(importantForAccessibility, if (isFocusable) 1 else 0, if (isFocusableInTouchMode) 1 else 0, group?.descendantFocusability ?: 0),
            )
        }
        importantForAccessibility = android.view.View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS
        clearFocus()
        isFocusable = false
        isFocusableInTouchMode = false
        group?.descendantFocusability = android.view.ViewGroup.FOCUS_BLOCK_DESCENDANTS
    } else if (kept != null) {
        importantForAccessibility = kept[0]
        isFocusable = kept[1] == 1
        isFocusableInTouchMode = kept[2] == 1
        (this as? android.view.ViewGroup)?.descendantFocusability = kept[3]
        setTag(org.inkstead.app.R.id.cover_kept, null)
    }
}

/** What an open notebook needs after its lock was read again. */
enum class OpenNotebookCheck {
    /** Not locked, or already open to the person: it stays as it is. */
    Keep,

    /** Locked: it closes. */
    Close,

    /** Its lock can't be read: it stays open in memory, with its content covered, until Try again can read it. */
    Cover,
}

enum class NotebookAccess {
    Open,

    /** A locked notebook: ask for the fingerprint, face or screen lock, then [LockedNotebookService.grant]. */
    Authenticate,

    /** The library is locked: the lock screen for encrypted notes first. */
    Unlock,

    /** The lock couldn't be read. Never treated as Open: nothing gets a grant, and no lock is changed. */
    Unknown,
}

/**
 * Locked notebooks of one open library. Locking and removing a lock encrypt or decrypt, so they
 * are slow: call them off the main thread. Failures come as [EncryptionException].
 */
interface LockedNotebookService {
    /** Item paths of the locked notebooks. */
    fun lockedPaths(): List<String>

    fun access(path: String): NotebookAccess

    /** Lets a locked notebook open until it locks again. Needs the library unlocked. */
    fun grant(path: String)

    /** Encrypts the notebook if needed and locks it. Needs the library unlocked. */
    fun lock(path: String): LibraryItem

    /** Removes the lock and the encryption; the notebook must have been granted. */
    fun removeLock(path: String): LibraryItem

    /** "Lock now": closes every open locked notebook. */
    fun lockAll()

    /** Whether titles of locked notebooks show while they may not open (synced; off by default). */
    fun showsTitles(): Boolean

    fun setShowTitles(show: Boolean)
}

/** The app lock side of the core. */
interface AppLockSupport {
    val rules: AppLockRules

    /** The locked notebooks of [library], or null when it is not a library of this core. */
    fun locks(library: InkLibraryHandle): LockedNotebookService?
}

/**
 * Picks the app lock side of the core like EncryptionBridge does: the adapter in
 * src/nativeapplock when it was compiled, the stub's with the stub core, and none when the
 * native core is older than M9 (the app then has the app lock with [PlainAppLockRules], and no
 * locked notebooks).
 */
object AppLockBridge {
    internal const val NATIVE_APP_LOCK_CLASS = "org.inkstead.app.core.NativeAppLock"

    val support: AppLockSupport? by lazy {
        loadNative() ?: if (CoreBridge.core.isNative) null else StubAppLock
    }

    private fun loadNative(): AppLockSupport? =
        try {
            Class.forName(NATIVE_APP_LOCK_CLASS).getField("INSTANCE").get(null) as AppLockSupport
        } catch (e: ReflectiveOperationException) {
            null
        } catch (e: LinkageError) {
            null
        } catch (e: RuntimeException) {
            null
        }

    val rules: AppLockRules get() = support?.rules ?: PlainAppLockRules
}

/** What the item menu offers for the lock of a notebook. */
enum class LockMenuEntry { Lock, RemoveLock }

/** Pure helpers for locked notebooks. */
object LockedNotebookText {
    fun isLocked(item: LibraryItem, status: EncryptionStatus): Boolean =
        item.kind == ItemKind.Notebook && item.path in status.lockedNotebooks

    /** "Lock notebook" or "Remove lock" on notebooks; null without locked notebooks in this build. */
    fun menuEntry(item: LibraryItem, status: EncryptionStatus, available: Boolean): LockMenuEntry? = when {
        !available || item.kind != ItemKind.Notebook -> null
        isLocked(item, status) -> LockMenuEntry.RemoveLock
        else -> LockMenuEntry.Lock
    }
}

/**
 * The stub core's locked notebooks: a set of paths and the granted ones, on top of the stub's
 * encryption. Enough to try the screens and test the flows without a native core.
 */
object StubAppLock : AppLockSupport {
    override val rules: AppLockRules = PlainAppLockRules

    private val services = java.util.WeakHashMap<InkLibraryHandle, StubLocks>()

    override fun locks(library: InkLibraryHandle): LockedNotebookService? {
        val encryption = EncryptionBridge.support?.service(library) ?: return null
        return synchronized(this) { services.getOrPut(library) { StubLocks(encryption) } }
    }

    /** Locks over [encryption]; a library that locks drops every grant. */
    class StubLocks(private val encryption: EncryptionService) : LockedNotebookService {
        private val locked = linkedSetOf<String>()
        private val granted = mutableSetOf<String>()
        private var showTitles = false

        /** The paths whose titles the stub's items hide, read without a lock by the stub tree. */
        @Volatile private var hidden: Set<String> = emptySet()

        init {
            org.inkstead.app.library.StubLockedTitles.hidden = { path -> path in hidden }
        }

        private fun changed() {
            hidden = if (showTitles) emptySet() else locked - granted
        }

        private fun unlocked(): Boolean = encryption.status().unlocked.also {
            if (!it) {
                granted.clear()
                changed()
            }
        }

        override fun lockedPaths(): List<String> = synchronized(this) { locked.sorted() }

        override fun access(path: String): NotebookAccess = synchronized(this) {
            when {
                path !in locked -> NotebookAccess.Open
                !unlocked() -> NotebookAccess.Unlock
                path in granted -> NotebookAccess.Open
                else -> NotebookAccess.Authenticate
            }
        }

        override fun grant(path: String) = synchronized(this) {
            if (path !in locked) return@synchronized
            if (!unlocked()) throw EncryptionException(EncryptionFailure.Locked)
            granted += path
            changed()
        }

        override fun lock(path: String): LibraryItem = synchronized(this) {
            if (!unlocked()) throw EncryptionException(EncryptionFailure.Locked)
            val item = encryption.encrypt(path)
            locked += path
            granted += path
            changed()
            item
        }

        override fun removeLock(path: String): LibraryItem = synchronized(this) {
            if (path in locked && (!unlocked() || path !in granted)) throw EncryptionException(EncryptionFailure.Locked)
            locked -= path
            granted -= path
            changed()
            encryption.decrypt(path)
        }

        override fun lockAll() = synchronized(this) {
            granted.clear()
            changed()
        }

        override fun showsTitles(): Boolean = synchronized(this) { showTitles }

        override fun setShowTitles(show: Boolean) = synchronized(this) {
            showTitles = show
            changed()
        }
    }
}
