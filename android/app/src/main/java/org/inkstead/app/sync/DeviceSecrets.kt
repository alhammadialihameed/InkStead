// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.sync

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import java.io.File
import java.io.IOException
import java.security.KeyStore
import java.util.concurrent.atomic.AtomicBoolean
import javax.crypto.AEADBadTagException
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
import org.inkstead.app.ink.InkCore

/**
 * The device's sync keys and cloud accounts in the Android Keystore (ADR 0002, spec 08 privacy
 * point 6, SYN-03). The core asks for them by name (`sync/<library id>`, `cloud/<library id>`)
 * through the store the app registers before any library opens ([register]), and moves the ones
 * an earlier version kept in files (read back before the file loses them).
 *
 * Each item is sealed with an AES-GCM key that never leaves the Keystore (no user authentication,
 * so background sync works) and kept in [Context.getNoBackupFilesDir]: never in a backup, never on
 * another device. A device whose Keystore lost the key does not get new keys: the core reports
 * SecretsMissing and Sync settings offers the recovery code. A Keystore that cannot be used now
 * answers [SecretRead.Unavailable], never [SecretRead.NotFound].
 */
object DeviceSecrets {
    /** The Keystore key the items are sealed with. */
    const val ALIAS = "org.inkstead.sync.secrets"

    /** The folder in no-backup storage that holds the sealed items. */
    const val DIR = "device-secrets"

    private val registered = AtomicBoolean(false)

    /** Registers the Keystore with the core, once, before a library opens (InkRepository.forApp). */
    fun register(context: Context, core: InkCore) {
        if (!core.isNative || !registered.compareAndSet(false, true)) return
        val dir = File(context.applicationContext.noBackupFilesDir, DIR)
        core.setSecretStore(SealedFiles(dir, KeystoreSeal(ALIAS)))
    }
}

/** What the store answered for an item (the core's `SecretRead`). */
sealed interface SecretRead {
    class Found(val value: ByteArray) : SecretRead

    /** There is no such item, or the key that sealed it is gone (the Keystore was reset). */
    data object NotFound : SecretRead

    /** The Keystore or the file cannot be read now. Never taken for lost keys: sync tries again. */
    data object Unavailable : SecretRead
}

/**
 * The app's keystore as the core sees it (the core's `SecretStore`). Called on core threads,
 * sometimes while the core holds a lock: each call is short, never calls into Inkstead, and never
 * waits on the main thread.
 */
interface DeviceSecretStore {
    fun get(name: String): SecretRead

    /** Writes (or replaces) the item; false when the Keystore or the disk refused. */
    fun set(name: String, value: ByteArray): Boolean

    /** Removes the item; nothing when there is none. */
    fun remove(name: String)
}

/** Seals and opens an item's bytes; the item's name is bound to it, so items cannot be swapped. */
interface Seal {
    /** Throws when the key cannot be made or used now. */
    fun seal(name: String, value: ByteArray): ByteArray

    /** Throws [KeyGone] when the key that sealed [sealed] no longer exists or no longer opens it. */
    fun open(name: String, sealed: ByteArray): ByteArray
}

/** The key that sealed an item is gone: the item is lost, not just unreadable now. */
class KeyGone(message: String) : Exception(message)

/** Items as sealed files in [dir], one per name, each replaced in one step. */
class SealedFiles(private val dir: File, private val seal: Seal) : DeviceSecretStore {
    @Synchronized
    override fun get(name: String): SecretRead {
        val file = fileOf(name)
        if (!file.exists()) return SecretRead.NotFound
        val sealed = try {
            file.readBytes()
        } catch (e: IOException) {
            return SecretRead.Unavailable
        }
        return try {
            SecretRead.Found(seal.open(name, sealed))
        } catch (e: KeyGone) {
            SecretRead.NotFound
        } catch (e: Exception) {
            // The Keystore is busy, locked or failing: not lost keys.
            SecretRead.Unavailable
        }
    }

    @Synchronized
    override fun set(name: String, value: ByteArray): Boolean = try {
        val sealed = seal.seal(name, value)
        dir.mkdirs()
        val file = fileOf(name)
        val temp = File(dir, file.name + ".new")
        temp.writeBytes(sealed)
        temp.renameTo(file) || run {
            temp.delete()
            false
        }
    } catch (e: Exception) {
        false
    }

    @Synchronized
    override fun remove(name: String) {
        fileOf(name).delete()
    }

    /** The file for [name] (`sync/…` holds a slash): its UTF-8 in URL-safe Base64. */
    internal fun fileOf(name: String): File = File(dir, fileName(name))

    companion object {
        fun fileName(name: String): String =
            java.util.Base64.getUrlEncoder().withoutPadding().encodeToString(name.toByteArray(Charsets.UTF_8)) + ".sealed"
    }
}

/**
 * AES-256-GCM with a key in the Android Keystore under [alias]: made on the first write, never
 * with user authentication (sync runs in the background), never exported. The item's name is the
 * associated data. Layout: version byte, 12-byte IV, ciphertext with its tag.
 */
class KeystoreSeal(private val alias: String) : Seal {
    override fun seal(name: String, value: ByteArray): ByteArray {
        val cipher = Cipher.getInstance(TRANSFORMATION)
        cipher.init(Cipher.ENCRYPT_MODE, key(create = true))
        cipher.updateAAD(name.toByteArray(Charsets.UTF_8))
        val iv = cipher.iv
        check(iv.size == IV_BYTES)
        return byteArrayOf(VERSION) + iv + cipher.doFinal(value)
    }

    override fun open(name: String, sealed: ByteArray): ByteArray {
        if (sealed.size < 1 + IV_BYTES || sealed[0] != VERSION) throw KeyGone("not a sealed item")
        val key = key(create = false) ?: throw KeyGone("the Keystore key is gone")
        val cipher = Cipher.getInstance(TRANSFORMATION)
        cipher.init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(TAG_BITS, sealed, 1, IV_BYTES))
        cipher.updateAAD(name.toByteArray(Charsets.UTF_8))
        return try {
            cipher.doFinal(sealed, 1 + IV_BYTES, sealed.size - 1 - IV_BYTES)
        } catch (e: AEADBadTagException) {
            // Another key (the Keystore was reset and a key made again) or a damaged file.
            throw KeyGone("the item does not open with this key")
        }
    }

    /** The key, or null when there is none and [create] is false. Throws when the Keystore fails. */
    private fun key(create: Boolean): SecretKey? {
        val store = KeyStore.getInstance(KEYSTORE).apply { load(null) }
        (store.getKey(alias, null) as? SecretKey)?.let { return it }
        if (!create) return null
        val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, KEYSTORE)
        generator.init(spec(alias))
        return generator.generateKey()
    }

    companion object {
        const val KEYSTORE = "AndroidKeyStore"
        const val TRANSFORMATION = "AES/GCM/NoPadding"
        const val VERSION: Byte = 1
        const val IV_BYTES = 12
        const val TAG_BITS = 128

        /** The key: AES-256 for GCM, usable without the person authenticating, never exported. */
        fun spec(alias: String): KeyGenParameterSpec =
            KeyGenParameterSpec.Builder(alias, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .setRandomizedEncryptionRequired(true)
                .setUserAuthenticationRequired(false)
                .build()
    }
}
