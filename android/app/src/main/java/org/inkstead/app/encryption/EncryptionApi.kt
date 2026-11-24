// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.encryption

import java.util.WeakHashMap
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.ink.StubLibrary
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.LibraryPaths

/*
 * Encrypted notes, notebooks and folders (M8, SYN-23), as in docs/formats/encryption.md. The app's copy of
 * the core's types: NativeEncryption maps them to the bindings. No Android imports, so the logic
 * is tested on the JVM.
 */

/** The encryption state of one library. */
data class EncryptionStatus(
    /** A password has been chosen for this library. */
    val setUp: Boolean,
    val unlocked: Boolean,
    val hasRecoveryCode: Boolean,
    /** 1, 5, 15 or 60, or 0 for "when you leave Inkstead". */
    val autoLockMinutes: Int,
    val encryptedNotes: List<String>,
    val encryptedFolders: List<String>,
    /** M9: the locked notebooks (PAG-25), from [LockedNotebookService.lockedPaths]. */
    val lockedNotebooks: List<String> = emptyList(),
    /** M9: titles of locked notebooks show while they may not open (synced; off by default). */
    val showLockedTitles: Boolean = false,
) {
    companion object {
        val NONE = EncryptionStatus(
            setUp = false,
            unlocked = false,
            hasRecoveryCode = false,
            autoLockMinutes = 5,
            encryptedNotes = emptyList(),
            encryptedFolders = emptyList(),
        )

        /** The choices of "Lock after", in minutes. */
        val AUTO_LOCK_CHOICES = listOf(0, 1, 5, 15, 60)
    }
}

/** Why an encryption call failed, from the core's error. */
enum class EncryptionFailure {
    /** The library is locked; unlock first. */
    Locked,

    /** The password or recovery code is wrong. */
    WrongPassword,

    /** A new password is too easy to guess. */
    WeakPassword,
}

/** An encryption call the core refused for one of the [EncryptionFailure] reasons. */
class EncryptionException(val failure: EncryptionFailure, message: String? = null) : Exception(message ?: failure.name)

/**
 * The encryption calls on one open library. Unlocking, setting up, recovering, changing the
 * password, encrypting and decrypting run scrypt (about a second): call them off the main
 * thread. Failures the screens word themselves come as [EncryptionException].
 */
interface EncryptionService {
    fun status(): EncryptionStatus

    /** Chooses the password and unlocks. Returns the recovery code when asked for one. */
    fun setUp(password: String, recoveryCode: Boolean): String?

    fun unlock(password: String)

    /** Unlocks with the recovery code and sets a new password. */
    fun recover(code: String, newPassword: String)

    fun changePassword(oldPassword: String, newPassword: String)

    /** A new recovery code; the old one stops working. Needs the library unlocked. */
    fun newRecoveryCode(): String

    fun removeRecoveryCode()

    fun setAutoLock(minutes: Int)

    /** Saves and closes open encrypted notes, then drops the keys. */
    fun lock()

    /** Locks when the library has not been used for its auto-lock time. True when it locked. */
    fun lockIfIdle(inBackground: Boolean): Boolean

    /**
     * Encrypts a Markdown note, a notebook, or the notes and notebooks of a folder and those
     * made in it later.
     */
    fun encrypt(path: String): LibraryItem

    /** Removes the encryption from a note or notebook, or from a folder and what is in it. */
    fun decrypt(path: String): LibraryItem

    /** The library's id, which the key kept behind biometrics is filed under. */
    fun libraryId(): String

    /** The key to keep behind biometrics. Needs the library unlocked. */
    fun encryptionKey(): String

    /** Unlocks with a key from [encryptionKey]; a key that does not fit fails as WrongPassword. */
    fun unlockWithKey(key: String)
}

/** The encryption side of the core. */
interface EncryptionSupport {
    /** 0 (very weak) to 4 (strong). New passwords need [EncryptionText.MIN_STRENGTH]. */
    fun passwordStrength(password: String): Int

    /** The calls for [library], or null when it is not a library of this core. */
    fun service(library: InkLibraryHandle): EncryptionService?
}

/**
 * Picks the encryption side of the core like BackupBridge does: the adapter in
 * src/nativeencryption when it was compiled and the library loads, the in-memory stub with the
 * stub core, and none when the native core is older than M8 (the app then offers no encryption).
 */
object EncryptionBridge {
    internal const val NATIVE_ENCRYPTION_CLASS = "org.inkstead.app.core.NativeEncryption"

    val support: EncryptionSupport? by lazy {
        load(NATIVE_ENCRYPTION_CLASS) ?: if (CoreBridge.core.isNative) null else StubEncryption()
    }

    internal fun load(className: String): EncryptionSupport? =
        try {
            Class.forName(className).getField("INSTANCE").get(null) as EncryptionSupport
        } catch (e: ReflectiveOperationException) {
            null
        } catch (e: LinkageError) {
            null
        } catch (e: RuntimeException) {
            null
        }
}

/** What the item menu offers for encryption. */
enum class EncryptionMenuEntry { Encrypt, RemoveEncryption }

/** The strength bar's label, from the core's score. */
enum class StrengthLabel { VeryWeak, Weak, Fair, Good, Strong }

/** Pure helpers for the encryption screens. */
object EncryptionText {
    /** The lowest score the core takes for a new password ("Fair"). */
    const val MIN_STRENGTH = 2

    fun strengthLabel(score: Int): StrengthLabel = when {
        score <= 0 -> StrengthLabel.VeryWeak
        score == 1 -> StrengthLabel.Weak
        score == 2 -> StrengthLabel.Fair
        score == 3 -> StrengthLabel.Good
        else -> StrengthLabel.Strong
    }

    /** How much of the strength bar is filled, 0 to 1. An empty field shows an empty bar. */
    fun strengthFraction(password: String, score: Int): Float =
        if (password.isEmpty()) 0f else (score.coerceIn(0, 4) + 1) / 5f

    /**
     * The entry for [item]: Markdown notes, notebooks and folders, never PDFs, EPUBs or other
     * files. Null when encryption is not available in this build.
     */
    fun menuEntry(item: LibraryItem, available: Boolean): EncryptionMenuEntry? = when {
        !available -> null
        !canEncrypt(item.kind) -> null
        item.encrypted -> EncryptionMenuEntry.RemoveEncryption
        else -> EncryptionMenuEntry.Encrypt
    }

    /**
     * Where a new password stands: the button needs a password of at least Fair that matches
     * its repeat. The mismatch only shows once something is typed in the repeat field, and the
     * hint once something is typed in the first.
     */
    data class NewPassword(val canSave: Boolean, val showWeakHint: Boolean, val showMismatch: Boolean)

    fun newPassword(password: String, repeat: String, score: Int): NewPassword {
        val strongEnough = score >= MIN_STRENGTH
        val matches = password == repeat
        return NewPassword(
            canSave = password.isNotEmpty() && strongEnough && matches,
            showWeakHint = password.isNotEmpty() && !strongEnough,
            showMismatch = repeat.isNotEmpty() && !matches,
        )
    }

    /** Kinds of item that can be encrypted on their own or that need the password to open. */
    fun canEncrypt(kind: ItemKind): Boolean = kind == ItemKind.Note || kind == ItemKind.Notebook || kind == ItemKind.Folder

    /** True when opening [item] needs the library unlocked: an encrypted note or notebook. */
    fun needsUnlockToOpen(item: LibraryItem): Boolean =
        item.encrypted && (item.kind == ItemKind.Note || item.kind == ItemKind.Notebook)

    /** A recovery code as typed: spaces and line breaks dropped, the rest left to the core. */
    fun cleanCode(code: String): String = code.filterNot { it.isWhitespace() }

    /** The encrypted folders by name, in the order the core gives them. */
    fun folderNames(status: EncryptionStatus): List<String> =
        status.encryptedFolders.map { LibraryPaths.fileName(it) }

    /** True when an open note at [path] is one of the library's encrypted notes. */
    fun isEncryptedNote(status: EncryptionStatus, path: String): Boolean =
        path.endsWith(ENCRYPTED_SUFFIX) || path in status.encryptedNotes

    /**
     * True when text from [item] must not leave the device without asking: the item is encrypted, or it sits in an
     * encrypted folder or a locked notebook, at any depth. The PDF reader leaves Look up (a web search) out there.
     */
    fun keepsTextOnDevice(status: EncryptionStatus, item: LibraryItem): Boolean {
        if (item.encrypted) return true
        val above = LibraryPaths.ancestry(item.parent)
        return above.any { it in status.encryptedFolders || it in status.lockedNotebooks }
    }

    /** The file ending of an encrypted note: `Diary.md.age`. */
    const val ENCRYPTED_SUFFIX = ".md.age"
}

/**
 * The stub core's encryption: a password, an identity and an optional recovery code in memory,
 * and a flag on the stub tree's nodes, so the screens can be tried and tested without a native core. The
 * strength score is a rough guess from the length and the kinds of characters; the core uses
 * zxcvbn.
 */
class StubEncryption(private val clock: () -> Long = System::currentTimeMillis) : EncryptionSupport {
    private val services = WeakHashMap<InkLibraryHandle, StubService>()

    override fun passwordStrength(password: String): Int {
        if (password.isEmpty()) return 0
        val kinds = listOf(
            password.any { it.isLowerCase() },
            password.any { it.isUpperCase() },
            password.any { it.isDigit() },
            password.any { !it.isLetterOrDigit() },
        ).count { it }
        val distinct = password.toSet().size
        val base = when {
            password.length < 6 || distinct < 4 -> 0
            password.length < 8 -> 1
            password.length < 12 -> 2
            password.length < 16 -> 3
            else -> 4
        }
        return (base + if (kinds >= 3 && base in 1..3) 1 else 0).coerceIn(0, 4)
    }

    override fun service(library: InkLibraryHandle): EncryptionService? {
        val stub = library as? StubLibrary ?: return null
        return synchronized(this) { services.getOrPut(library) { StubService(stub) } }
    }

    private inner class StubService(private val library: StubLibrary) : EncryptionService {
        private var password: String? = null
        private var recoveryCode: String? = null
        private var unlocked = false
        private var autoLock = 5
        private var lastUse = clock()
        private var codes = 0
        private var identity: String? = null
        private val id = "stub-" + Integer.toHexString(System.identityHashCode(library))

        private fun used() {
            lastUse = clock()
        }

        private fun requireUnlocked() {
            if (!unlocked) throw EncryptionException(EncryptionFailure.Locked)
        }

        private fun requireStrong(newPassword: String) {
            if (passwordStrength(newPassword) < EncryptionText.MIN_STRENGTH) throw EncryptionException(EncryptionFailure.WeakPassword)
        }

        private fun makeCode(): String {
            codes++
            val raw = "%024d".format(clock() % 1_000_000_000_000L * 1000 + codes).takeLast(24)
            return raw.chunked(4).joinToString("-")
        }

        override fun status(): EncryptionStatus = synchronized(library) {
            EncryptionStatus(
                setUp = password != null,
                unlocked = unlocked,
                hasRecoveryCode = recoveryCode != null,
                autoLockMinutes = autoLock,
                encryptedNotes = library.encryptedPaths(ItemKind.Note),
                encryptedFolders = library.encryptedPaths(ItemKind.Folder),
            )
        }

        override fun setUp(password: String, recoveryCode: Boolean): String? = synchronized(library) {
            check(this.password == null) { "Encryption is already set up." }
            requireStrong(password)
            this.password = password
            this.recoveryCode = if (recoveryCode) makeCode() else null
            identity = "AGE-SECRET-KEY-STUB-" + makeCode()
            unlocked = true
            used()
            this.recoveryCode
        }

        override fun unlock(password: String) = synchronized(library) {
            if (this.password == null || this.password != password) throw EncryptionException(EncryptionFailure.WrongPassword)
            unlocked = true
            used()
        }

        override fun recover(code: String, newPassword: String) = synchronized(library) {
            val expected = recoveryCode?.replace("-", "")
            if (expected == null || EncryptionText.cleanCode(code).replace("-", "").uppercase() != expected) {
                throw EncryptionException(EncryptionFailure.WrongPassword)
            }
            requireStrong(newPassword)
            password = newPassword
            unlocked = true
            used()
        }

        override fun changePassword(oldPassword: String, newPassword: String) = synchronized(library) {
            if (password != oldPassword) throw EncryptionException(EncryptionFailure.WrongPassword)
            requireStrong(newPassword)
            password = newPassword
            used()
        }

        override fun newRecoveryCode(): String = synchronized(library) {
            requireUnlocked()
            makeCode().also {
                recoveryCode = it
                used()
            }
        }

        override fun removeRecoveryCode() = synchronized(library) { recoveryCode = null }

        override fun setAutoLock(minutes: Int) = synchronized(library) {
            require(minutes in EncryptionStatus.AUTO_LOCK_CHOICES) { "Lock after $minutes minutes is not a choice." }
            autoLock = minutes
        }

        override fun lock() = synchronized(library) { unlocked = false }

        override fun lockIfIdle(inBackground: Boolean): Boolean = synchronized(library) {
            if (!unlocked) return@synchronized false
            val idle = if (autoLock == 0) inBackground else clock() - lastUse >= autoLock * 60_000L
            if (idle) unlocked = false
            idle
        }

        override fun encrypt(path: String): LibraryItem = synchronized(library) {
            if (password == null) throw IllegalStateException("Choose a password first.")
            requireUnlocked()
            used()
            library.setEncrypted(path, true)
        }

        override fun decrypt(path: String): LibraryItem = synchronized(library) {
            requireUnlocked()
            used()
            library.setEncrypted(path, false)
        }

        override fun libraryId(): String = id

        override fun encryptionKey(): String = synchronized(library) {
            requireUnlocked()
            identity ?: throw EncryptionException(EncryptionFailure.Locked)
        }

        override fun unlockWithKey(key: String) = synchronized(library) {
            if (identity == null || identity != key) throw EncryptionException(EncryptionFailure.WrongPassword)
            unlocked = true
            used()
        }
    }
}
