// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.encryption

import javax.crypto.Cipher

/*
 * Unlock with fingerprint or face (SYN-23, docs/formats/encryption.md, "Biometrics and the
 * system keystore"). The core hands out the library's key while unlocked; the app keeps it
 * encrypted under a Keystore key that needs a strong biometric for every use and stops working
 * when a fingerprint or face is added. This file has no Android imports, so the flow is tested
 * on the JVM; BiometricKeystore.kt holds the Keystore, the prompt and the preferences.
 */

/** What asking for the fingerprint or face came to. */
sealed interface BiometricResult<out T> {
    data class Done<T>(val value: T) : BiometricResult<T>

    /** The person cancelled the prompt or chose the password. */
    data object Cancelled : BiometricResult<Nothing>

    /** A fingerprint or face was added or removed, or the stored key is gone: the password is needed. */
    data object Invalidated : BiometricResult<Nothing>

    /** Anything else, such as too many tries. The stored key stays. */
    data class Failed(val reason: String?) : BiometricResult<Nothing>
}

/** The library keys kept behind biometrics on this device, one per library id. */
interface BiometricVault {
    /** A strong biometric (fingerprint or face) is set up on this device. */
    fun available(): Boolean

    /** A key is kept for [libraryId]. Never shows a prompt. */
    fun isEnabled(libraryId: String): Boolean

    /** Asks for the fingerprint or face and keeps [key] for [libraryId]. */
    suspend fun store(libraryId: String, key: String): BiometricResult<Unit>

    /** Asks for the fingerprint or face and gives back the key kept for [libraryId]. */
    suspend fun read(libraryId: String): BiometricResult<String>

    /** Deletes the key and the Keystore key for [libraryId]. */
    fun remove(libraryId: String)
}

/** The encrypted library key and the IV it was encrypted with. */
class SealedKey(val ciphertext: ByteArray, val iv: ByteArray)

/** Where the sealed keys are kept (private preferences on Android). */
interface SealedKeyStore {
    fun get(libraryId: String): SealedKey?

    fun put(libraryId: String, key: SealedKey)

    fun remove(libraryId: String)
}

/** The Keystore key has been invalidated by a new fingerprint or face, or is missing. */
class KeyInvalidatedException(cause: Throwable? = null) : Exception(cause)

/** The AES key per library in the Keystore. */
interface KeyCiphers {
    /** A cipher to encrypt under the key for [libraryId], making the key first if there is none. */
    fun forEncryption(libraryId: String): Cipher

    /** A cipher to decrypt under the existing key; throws [KeyInvalidatedException] when it is unusable. */
    fun forDecryption(libraryId: String, iv: ByteArray): Cipher

    /** The key for [libraryId] exists; false after a backup was restored on another device. */
    fun exists(libraryId: String): Boolean

    fun delete(libraryId: String)
}

/** Shows the biometric prompt; with [BiometricResult.Done] the cipher may be used once. */
fun interface BiometricPrompter {
    suspend fun authenticate(cipher: Cipher): BiometricResult<Cipher>
}

/**
 * The vault from its parts: a cipher that only works after the prompt, and the sealed key in
 * [store]. A key the Keystore no longer opens is deleted with its sealed copy.
 */
class SealedKeyVault(
    private val store: SealedKeyStore,
    private val ciphers: KeyCiphers,
    private val prompter: BiometricPrompter,
    private val hasBiometrics: () -> Boolean,
) : BiometricVault {
    override fun available(): Boolean = hasBiometrics()

    override fun isEnabled(libraryId: String): Boolean =
        store.get(libraryId) != null && runCatching { ciphers.exists(libraryId) }.getOrDefault(false)

    override suspend fun store(libraryId: String, key: String): BiometricResult<Unit> {
        val cipher = try {
            ciphers.forEncryption(libraryId)
        } catch (e: KeyInvalidatedException) {
            // A key left from before a new fingerprint: start again with a fresh one.
            ciphers.delete(libraryId)
            try {
                ciphers.forEncryption(libraryId)
            } catch (e: Exception) {
                return BiometricResult.Failed(e.message)
            }
        } catch (e: Exception) {
            return BiometricResult.Failed(e.message)
        }
        return when (val r = prompter.authenticate(cipher)) {
            is BiometricResult.Done -> try {
                val sealed = SealedKey(r.value.doFinal(key.toByteArray(Charsets.UTF_8)), r.value.iv)
                store.put(libraryId, sealed)
                BiometricResult.Done(Unit)
            } catch (e: Exception) {
                BiometricResult.Failed(e.message)
            }
            BiometricResult.Cancelled -> BiometricResult.Cancelled
            BiometricResult.Invalidated -> BiometricResult.Failed(null)
            is BiometricResult.Failed -> r
        }
    }

    override suspend fun read(libraryId: String): BiometricResult<String> {
        val sealed = store.get(libraryId) ?: return BiometricResult.Invalidated
        val cipher = try {
            ciphers.forDecryption(libraryId, sealed.iv)
        } catch (e: KeyInvalidatedException) {
            remove(libraryId)
            return BiometricResult.Invalidated
        } catch (e: Exception) {
            return BiometricResult.Failed(e.message)
        }
        return when (val r = prompter.authenticate(cipher)) {
            is BiometricResult.Done -> try {
                BiometricResult.Done(String(r.value.doFinal(sealed.ciphertext), Charsets.UTF_8))
            } catch (e: Exception) {
                // The Keystore refused the authenticated cipher: the key no longer opens it.
                remove(libraryId)
                BiometricResult.Invalidated
            }
            BiometricResult.Cancelled -> BiometricResult.Cancelled
            BiometricResult.Invalidated -> {
                remove(libraryId)
                BiometricResult.Invalidated
            }
            is BiometricResult.Failed -> r
        }
    }

    override fun remove(libraryId: String) {
        store.remove(libraryId)
        runCatching { ciphers.delete(libraryId) }
    }
}

/** The biometric unlock of the open library as the screens see it. */
data class BiometricState(
    /** The device has a strong biometric set up. */
    val available: Boolean,
    /** A key is kept for this library. */
    val enabled: Boolean,
) {
    companion object {
        val NONE = BiometricState(available = false, enabled = false)
    }
}

/** Pure rules for the biometric parts of the screens. */
object BiometricText {
    /** The footer under the toggle. */
    enum class Footer { NewEnrollment, UnlockFirst }

    /** The Settings toggle: [shown] only with biometrics on the device. */
    data class Toggle(val shown: Boolean, val enabled: Boolean, val checked: Boolean, val footer: Footer)

    /** Turning it on needs the library unlocked; turning it off works locked too. */
    fun toggle(state: BiometricState, unlocked: Boolean, busy: Boolean = false): Toggle = Toggle(
        shown = state.available,
        enabled = !busy && (state.enabled || unlocked),
        checked = state.enabled,
        footer = if (!state.enabled && !unlocked) Footer.UnlockFirst else Footer.NewEnrollment,
    )

    /** The lock screen's "Use fingerprint or face" button, and the prompt when it opens. */
    fun offer(state: BiometricState): Boolean = state.available && state.enabled
}
