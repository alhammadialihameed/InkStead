// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.encryption

import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.runBlocking
import org.inkstead.app.ink.StubCore
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** A vault in memory whose prompt answers with [next]. */
private class FakeVault(var hasBiometrics: Boolean = true) : BiometricVault {
    val keys = HashMap<String, String>()
    var next: BiometricResult<Unit> = BiometricResult.Done(Unit)
    var prompts = 0

    /** The key read back instead of the stored one, as after the library was set up again. */
    var replaced: String? = null

    override fun available() = hasBiometrics

    override fun isEnabled(libraryId: String) = libraryId in keys

    override suspend fun store(libraryId: String, key: String): BiometricResult<Unit> {
        prompts++
        val r = next
        if (r is BiometricResult.Done) keys[libraryId] = key
        return r
    }

    override suspend fun read(libraryId: String): BiometricResult<String> {
        prompts++
        val key = keys[libraryId] ?: return BiometricResult.Invalidated
        return when (val r = next) {
            is BiometricResult.Done -> BiometricResult.Done(replaced ?: key)
            BiometricResult.Cancelled -> BiometricResult.Cancelled
            BiometricResult.Invalidated -> {
                keys.remove(libraryId)
                BiometricResult.Invalidated
            }
            is BiometricResult.Failed -> r
        }
    }

    override fun remove(libraryId: String) {
        keys.remove(libraryId)
    }
}

class BiometricUnlockTest {
    private val support = StubEncryption()
    private val library = StubCore().openLibrary("memory", null)
    private val model = EncryptionModel(support, { support.service(library) }, io = Dispatchers.Unconfined)
    private val vault = FakeVault()
    private val good = "correct horse battery"

    private fun setUp() = runBlocking {
        model.startSetUp()
        assertTrue(model.setUp(good, good, recoveryCode = false))
    }

    private fun enabled() = runBlocking {
        setUp()
        assertTrue(model.setBiometricUnlock(vault, true))
        assertTrue(model.biometric.enabled)
    }

    @Test
    fun theToggleNeedsBiometricsAndAnUnlockToTurnOn() {
        val none = BiometricState(available = false, enabled = false)
        assertFalse(BiometricText.toggle(none, unlocked = true).shown)

        val off = BiometricState(available = true, enabled = false)
        assertEquals(BiometricText.Toggle(shown = true, enabled = true, checked = false, footer = BiometricText.Footer.NewEnrollment), BiometricText.toggle(off, unlocked = true))
        assertEquals(BiometricText.Toggle(shown = true, enabled = false, checked = false, footer = BiometricText.Footer.UnlockFirst), BiometricText.toggle(off, unlocked = false))

        // On, it can be turned off while locked.
        val on = BiometricState(available = true, enabled = true)
        assertEquals(BiometricText.Toggle(shown = true, enabled = true, checked = true, footer = BiometricText.Footer.NewEnrollment), BiometricText.toggle(on, unlocked = false))
        assertFalse(BiometricText.toggle(on, unlocked = true, busy = true).enabled)

        assertTrue(BiometricText.offer(on))
        assertFalse(BiometricText.offer(off))
        assertFalse(BiometricText.offer(on.copy(available = false)))
    }

    @Test
    fun turningOnKeepsTheCoresKeyAndOffDeletesIt() = runBlocking {
        setUp()
        model.refreshBiometrics(vault)
        assertEquals(BiometricState(available = true, enabled = false), model.biometric)
        assertTrue(model.setBiometricUnlock(vault, true))
        assertEquals(1, vault.keys.size)
        assertTrue(vault.keys.values.single().startsWith("AGE-SECRET-KEY-STUB-"))
        assertTrue(model.biometric.enabled)

        assertTrue(model.setBiometricUnlock(vault, false))
        assertTrue(vault.keys.isEmpty())
        assertFalse(model.biometric.enabled)
    }

    @Test
    fun turningOnWhileLockedOrCancelledKeepsItOff() = runBlocking {
        setUp()
        model.lockNow()
        assertFalse(model.setBiometricUnlock(vault, true))
        assertEquals(0, vault.prompts)

        model.startUnlock()
        assertTrue(model.unlock(good))
        vault.next = BiometricResult.Cancelled
        assertFalse(model.setBiometricUnlock(vault, true))
        assertFalse(model.biometric.enabled)
        assertNull(model.takeMessage())

        vault.next = BiometricResult.Failed("Too many attempts")
        assertFalse(model.setBiometricUnlock(vault, true))
        assertEquals(EncryptionMessage.Failed, model.takeMessage())
    }

    @Test
    fun theLockScreenUnlocksWithTheKeptKeyAndGoesOn() = runBlocking {
        enabled()
        val note = library.createNote("", "Diary")
        model.encrypt(note)
        model.takeMessage()
        val encrypted = library.item(note.path)
        model.lockNow()
        assertFalse(model.open(encrypted))
        assertTrue(model.unlockWithBiometrics(vault))
        assertTrue(model.status.unlocked)
        assertNull(model.step)
        assertEquals(encrypted, model.takeOpen())
        assertTrue(model.biometric.enabled)
    }

    @Test
    fun cancellingLeavesThePasswordField() = runBlocking {
        enabled()
        model.lockNow()
        model.startUnlock()
        vault.next = BiometricResult.Cancelled
        assertFalse(model.unlockWithBiometrics(vault))
        assertTrue(model.step is EncryptionStep.Unlock)
        assertFalse(model.biometricInvalidated)
        assertTrue(model.biometric.enabled)
        assertNull(model.problem)
        // The password still works.
        assertTrue(model.unlock(good))
    }

    @Test
    fun aNewFingerprintDeletesTheKeyAndAsksForThePassword() = runBlocking {
        enabled()
        model.lockNow()
        model.startUnlock()
        vault.next = BiometricResult.Invalidated
        assertFalse(model.unlockWithBiometrics(vault))
        assertTrue(model.biometricInvalidated)
        assertTrue(vault.keys.isEmpty())
        assertFalse(BiometricText.offer(model.biometric))
        assertFalse(model.status.unlocked)
        // Off again; Settings shows the toggle off and, while locked, disabled.
        assertEquals(BiometricText.Footer.UnlockFirst, BiometricText.toggle(model.biometric, model.status.unlocked).footer)
        assertTrue(model.unlock(good))
    }

    @Test
    fun aKeyTheCoreRefusesIsDeletedLikeAnInvalidatedOne() = runBlocking {
        enabled()
        model.lockNow()
        model.startUnlock()
        vault.replaced = "AGE-SECRET-KEY-OF-ANOTHER-LIBRARY"
        assertFalse(model.unlockWithBiometrics(vault))
        assertTrue(model.biometricInvalidated)
        assertNull(model.problem)
        assertTrue(vault.keys.isEmpty())
        assertFalse(model.status.unlocked)
    }

    @Test
    fun theNoticeIsForOneLockScreen() = runBlocking {
        enabled()
        model.lockNow()
        model.startUnlock()
        vault.next = BiometricResult.Invalidated
        model.unlockWithBiometrics(vault)
        assertTrue(model.biometricInvalidated)
        model.dismiss()
        model.startUnlock()
        assertFalse(model.biometricInvalidated)
    }

    @Test
    fun withoutALockScreenNothingIsAsked() = runBlocking {
        enabled()
        val before = vault.prompts
        assertFalse(model.unlockWithBiometrics(vault))
        assertEquals(before, vault.prompts)
    }

    @Test
    fun theStubKeyOnlyFitsItsLibrary() {
        val service = support.service(library)!!
        service.setUp(good, recoveryCode = false)
        val key = service.encryptionKey()
        service.changePassword(good, "another long passphrase")
        assertEquals(key, service.encryptionKey())
        service.lock()
        try {
            service.unlockWithKey("AGE-SECRET-KEY-WRONG")
            throw AssertionError("A wrong key unlocked")
        } catch (e: EncryptionException) {
            assertEquals(EncryptionFailure.WrongPassword, e.failure)
        }
        try {
            service.encryptionKey()
            throw AssertionError("The key was handed out while locked")
        } catch (e: EncryptionException) {
            assertEquals(EncryptionFailure.Locked, e.failure)
        }
        service.unlockWithKey(key)
        assertTrue(service.status().unlocked)
    }
}

/** [SealedKeyVault] with a software AES key in place of the Keystore and a prompt that answers [answer]. */
class SealedKeyVaultTest {
    private class MemoryStore : SealedKeyStore {
        val map = HashMap<String, SealedKey>()
        override fun get(libraryId: String) = map[libraryId]
        override fun put(libraryId: String, key: SealedKey) {
            map[libraryId] = key
        }
        override fun remove(libraryId: String) {
            map.remove(libraryId)
        }
    }

    private class SoftwareCiphers : KeyCiphers {
        val keys = HashMap<String, SecretKey>()

        /** As after a new fingerprint: the Keystore refuses the key. */
        var invalidated = false

        override fun forEncryption(libraryId: String): Cipher {
            if (invalidated) throw KeyInvalidatedException()
            val key = keys.getOrPut(libraryId) { KeyGenerator.getInstance("AES").apply { init(256) }.generateKey() }
            return Cipher.getInstance("AES/GCM/NoPadding").apply { init(Cipher.ENCRYPT_MODE, key) }
        }

        override fun forDecryption(libraryId: String, iv: ByteArray): Cipher {
            val key = keys[libraryId]
            if (invalidated || key == null) throw KeyInvalidatedException()
            return Cipher.getInstance("AES/GCM/NoPadding").apply { init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(128, iv)) }
        }

        override fun exists(libraryId: String) = libraryId in keys

        override fun delete(libraryId: String) {
            keys.remove(libraryId)
            invalidated = false
        }
    }

    private val store = MemoryStore()
    private val ciphers = SoftwareCiphers()
    private var answer: (Cipher) -> BiometricResult<Cipher> = { BiometricResult.Done(it) }
    private val vault = SealedKeyVault(store, ciphers, { answer(it) }, hasBiometrics = { true })

    @Test
    fun aKeyIsSealedAndReadBack() = runBlocking {
        assertFalse(vault.isEnabled("lib"))
        assertEquals(BiometricResult.Done(Unit), vault.store("lib", "AGE-SECRET-KEY-1ABC"))
        assertTrue(vault.isEnabled("lib"))
        val sealed = store.map.getValue("lib")
        assertFalse(String(sealed.ciphertext, Charsets.ISO_8859_1).contains("AGE-SECRET-KEY"))
        assertEquals(BiometricResult.Done("AGE-SECRET-KEY-1ABC"), vault.read("lib"))
        assertFalse(vault.isEnabled("other"))
    }

    @Test
    fun cancellingStoresNothingAndKeepsAStoredKey() = runBlocking {
        answer = { BiometricResult.Cancelled }
        assertEquals(BiometricResult.Cancelled, vault.store("lib", "k"))
        assertFalse(vault.isEnabled("lib"))
        answer = { BiometricResult.Done(it) }
        vault.store("lib", "k")
        answer = { BiometricResult.Cancelled }
        assertEquals(BiometricResult.Cancelled, vault.read("lib"))
        assertTrue(vault.isEnabled("lib"))
    }

    @Test
    fun anInvalidatedKeyIsDeletedWithItsSealedCopy() = runBlocking {
        vault.store("lib", "k")
        ciphers.invalidated = true
        assertEquals(BiometricResult.Invalidated, vault.read("lib"))
        assertNull(store.get("lib"))
        assertFalse(vault.isEnabled("lib"))
        // Turning it on again makes a fresh key.
        assertEquals(BiometricResult.Done(Unit), vault.store("lib", "k2"))
        assertEquals(BiometricResult.Done("k2"), vault.read("lib"))
    }

    @Test
    fun aSealedKeyWithoutItsKeystoreKeyIsOff() = runBlocking {
        vault.store("lib", "k")
        // A device backup restored elsewhere brings the preferences but not the Keystore key.
        ciphers.keys.clear()
        assertFalse(vault.isEnabled("lib"))
        assertEquals(BiometricResult.Invalidated, vault.read("lib"))
        assertNull(store.get("lib"))
    }

    @Test
    fun aFailedPromptKeepsTheKey() = runBlocking {
        vault.store("lib", "k")
        answer = { BiometricResult.Failed("Too many attempts") }
        assertEquals(BiometricResult.Failed("Too many attempts"), vault.read("lib"))
        assertTrue(vault.isEnabled("lib"))
        vault.remove("lib")
        assertFalse(vault.isEnabled("lib"))
        assertFalse(ciphers.exists("lib"))
    }
}
