// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.core

import org.inkstead.app.encryption.AppLockRules
import org.inkstead.app.encryption.AppLockSettings
import org.inkstead.app.encryption.AppLockSupport
import org.inkstead.app.encryption.EncryptionException
import org.inkstead.app.encryption.EncryptionFailure
import org.inkstead.app.encryption.LockedNotebookService
import org.inkstead.app.encryption.NotebookAccess
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.SyncErrors
import org.inkstead.core.AppLock as FfiAppLock
import org.inkstead.core.InkLibrary
import org.inkstead.core.InksteadException
import org.inkstead.core.NotebookAccess as FfiNotebookAccess
import org.inkstead.core.appLockCapturesWhileLocked
import org.inkstead.core.appLockHidesInAppSwitcher
import org.inkstead.core.appLockJson
import org.inkstead.core.appLockLocksOnReturn
import org.inkstead.core.appLockParse

/**
 * The M9 app lock rules and locked notebooks of the bindings (UI-26, PAG-25) adapted to
 * [AppLockSupport]. Compiled only when the bindings have them; AppLockBridge loads it by name.
 */
object NativeAppLock : AppLockSupport {
    override val rules: AppLockRules = NativeAppLockRules

    override fun locks(library: InkLibraryHandle): LockedNotebookService? =
        (library as? NativeLibrary)?.lib?.let { NativeLocks(it) }
}

private object NativeAppLockRules : AppLockRules {
    private fun AppLockSettings.ffi() = FfiAppLock(on, afterMinutes.coerceAtLeast(0).toUInt(), quickCapture)

    private fun FfiAppLock.app() = AppLockSettings(on, afterMinutes.toInt(), quickCapture)

    override fun parse(json: String?): AppLockSettings = appLockParse(json).app()

    override fun json(settings: AppLockSettings): String = appLockJson(settings.ffi())

    override fun locksOnReturn(settings: AppLockSettings, leftAtMs: Long?, nowMs: Long): Boolean =
        appLockLocksOnReturn(settings.ffi(), leftAtMs, nowMs)

    override fun capturesWhileLocked(settings: AppLockSettings): Boolean = appLockCapturesWhileLocked(settings.ffi())

    override fun hidesInAppSwitcher(settings: AppLockSettings, lockedNotebookOpen: Boolean): Boolean =
        appLockHidesInAppSwitcher(settings.ffi(), lockedNotebookOpen)
}

private class NativeLocks(private val lib: InkLibrary) : LockedNotebookService {
    override fun lockedPaths(): List<String> = mapped { lib.encryptionStatus().lockedNotebooks }

    override fun access(path: String): NotebookAccess = mapped {
        when (lib.notebookAccess(path)) {
            FfiNotebookAccess.OPEN -> NotebookAccess.Open
            FfiNotebookAccess.AUTHENTICATE -> NotebookAccess.Authenticate
            FfiNotebookAccess.UNLOCK -> NotebookAccess.Unlock
        }
    }

    override fun grant(path: String) = mapped { lib.grantNotebook(path) }

    override fun lock(path: String): LibraryItem = mapped { lib.lockNotebook(path).toApp() }

    override fun removeLock(path: String): LibraryItem = mapped { lib.removeNotebookLock(path).toApp() }

    override fun lockAll() = mapped { lib.lockNotebooks() }

    override fun showsTitles(): Boolean = mapped { lib.lockedTitlesShown() }

    override fun setShowTitles(show: Boolean) = mapped { lib.showLockedTitles(show) }
}

private inline fun <T> mapped(block: () -> T): T =
    try {
        block()
    } catch (e: InksteadException) {
        throw when (e) {
            is InksteadException.Locked -> EncryptionException(EncryptionFailure.Locked, e.detail)
            is InksteadException.WrongPassword -> EncryptionException(EncryptionFailure.WrongPassword, e.detail)
            else -> IllegalStateException(SyncErrors.clean(e.message), e)
        }
    }
