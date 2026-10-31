// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.core

import org.inkstead.app.encryption.EncryptionException
import org.inkstead.app.encryption.EncryptionFailure
import org.inkstead.app.encryption.EncryptionService
import org.inkstead.app.encryption.EncryptionStatus
import org.inkstead.app.encryption.EncryptionSupport
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.SyncErrors
import org.inkstead.core.InkLibrary
import org.inkstead.core.InksteadException
import org.inkstead.core.passwordStrength as ffiPasswordStrength
import org.inkstead.core.EncryptionStatus as FfiEncryptionStatus
import org.inkstead.core.LibraryItem as FfiLibraryItem

/**
 * The M8 encryption API of the bindings (SYN-23) adapted to [EncryptionSupport]. Compiled only
 * when the bindings have it; EncryptionBridge loads it by name.
 */
object NativeEncryption : EncryptionSupport {
    override fun passwordStrength(password: String): Int = ffiPasswordStrength(password).toInt()

    override fun service(library: InkLibraryHandle): EncryptionService? =
        (library as? NativeLibrary)?.lib?.let { NativeEncryptionService(it) }
}

/** The core's flag on a library item; NativeCore maps items with it. */
internal fun FfiLibraryItem.isEncryptedItem(): Boolean = encrypted

private class NativeEncryptionService(private val lib: InkLibrary) : EncryptionService {
    override fun status(): EncryptionStatus = mapped { lib.encryptionStatus().toApp() }

    override fun setUp(password: String, recoveryCode: Boolean): String? = mapped { lib.setUpEncryption(password, recoveryCode) }

    override fun unlock(password: String) = mapped { lib.unlockEncryption(password) }

    override fun recover(code: String, newPassword: String) = mapped { lib.recoverEncryption(code, newPassword) }

    override fun changePassword(oldPassword: String, newPassword: String) =
        mapped { lib.changeEncryptionPassword(oldPassword, newPassword) }

    override fun newRecoveryCode(): String = mapped { lib.newEncryptionRecoveryCode() }

    override fun removeRecoveryCode() = mapped { lib.removeEncryptionRecoveryCode() }

    override fun setAutoLock(minutes: Int) = mapped { lib.setEncryptionAutoLock(minutes.coerceAtLeast(0).toUInt()) }

    override fun lock() = mapped { lib.lockEncryption() }

    override fun lockIfIdle(inBackground: Boolean): Boolean = mapped { lib.lockEncryptionIfIdle(inBackground) }

    override fun encrypt(path: String): LibraryItem = mapped { lib.encryptItem(path).toApp() }

    override fun decrypt(path: String): LibraryItem = mapped { lib.decryptItem(path).toApp() }

    override fun libraryId(): String = mapped { lib.id() }

    override fun encryptionKey(): String = mapped { lib.encryptionKey() }

    override fun unlockWithKey(key: String) = mapped { lib.unlockEncryptionWithKey(key) }
}

/** The three errors the screens word themselves; the rest keep the core's sentence. */
private inline fun <T> mapped(block: () -> T): T =
    try {
        block()
    } catch (e: InksteadException) {
        throw when (e) {
            is InksteadException.Locked -> EncryptionException(EncryptionFailure.Locked, e.detail)
            is InksteadException.WrongPassword -> EncryptionException(EncryptionFailure.WrongPassword, e.detail)
            is InksteadException.WeakPassword -> EncryptionException(EncryptionFailure.WeakPassword, e.detail)
            else -> IllegalStateException(SyncErrors.clean(e.message), e)
        }
    }

private fun FfiEncryptionStatus.toApp() = EncryptionStatus(
    setUp = setUp,
    unlocked = unlocked,
    hasRecoveryCode = hasRecoveryCode,
    autoLockMinutes = autoLockMinutes.toInt(),
    encryptedNotes = encryptedNotes,
    encryptedFolders = encryptedFolders,
)
