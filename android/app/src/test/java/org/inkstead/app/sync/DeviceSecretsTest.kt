// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.sync

import org.inkstead.app.ink.StubCore
import org.inkstead.app.library.SyncState
import org.inkstead.app.library.SyncStatus
import org.inkstead.app.library.SyncText
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

/**
 * ADR 0002: the store under the core's SecretStore. The move from the files, its idempotency, a
 * refusing keystore, a reset one (SecretsMissing) and a restore are the core's tests
 * (sync/config.rs); the Keystore key itself is DeviceSecretsKeystoreTest on a device.
 */
class DeviceSecretsTest {
    @get:Rule
    val tmp = TemporaryFolder()

    /**
     * Seals by xor with the name's length plus the key's number, and fails on cue. [key] is the Keystore key: null
     * when it is gone; [createKey] makes the next one.
     */
    private class FakeSeal : Seal {
        var failOpen: Exception? = null
        var failSeal = false
        var key: Int? = null
        var made = 0

        override fun keyExists(): Boolean = key != null

        override fun createKey() {
            if (key == null) key = ++made
        }

        override fun seal(name: String, value: ByteArray): ByteArray {
            if (failSeal) throw IllegalStateException("keystore refused")
            val k = key ?: throw IllegalStateException("no key")
            return byteArrayOf(k.toByte()) + value.map { (it.toInt() xor name.length).toByte() }.toByteArray()
        }

        override fun open(name: String, sealed: ByteArray): ByteArray {
            failOpen?.let { throw it }
            if (key == null || sealed[0].toInt() != key) throw KeyGone("another key")
            return sealed.drop(1).map { (it.toInt() xor name.length).toByte() }.toByteArray()
        }
    }

    private fun found(read: SecretRead): ByteArray = (read as SecretRead.Found).value

    @Test
    fun anItemRoundTripsIsReplacedAndGoes() {
        val store = SealedFiles(tmp.root, FakeSeal())
        assertEquals(SecretRead.NotFound, store.get("sync/lib-1"))
        assertTrue(store.set("sync/lib-1", byteArrayOf(1, 2, 3)))
        assertArrayEquals(byteArrayOf(1, 2, 3), found(store.get("sync/lib-1")))
        assertTrue("replacing failed", store.set("sync/lib-1", byteArrayOf(4)))
        assertArrayEquals(byteArrayOf(4), found(store.get("sync/lib-1")))
        assertEquals("another library's item", SecretRead.NotFound, store.get("sync/lib-2"))
        store.remove("sync/lib-1")
        assertEquals(SecretRead.NotFound, store.get("sync/lib-1"))
        store.remove("sync/lib-1")
    }

    @Test
    fun anUnreadableKeystoreIsNeverMissingKeys() {
        val seal = FakeSeal()
        val store = SealedFiles(tmp.root, seal)
        assertTrue(store.set("cloud/lib-1", byteArrayOf(9)))
        seal.failOpen = IllegalStateException("Keystore busy")
        assertEquals("a busy Keystore was taken for lost keys", SecretRead.Unavailable, store.get("cloud/lib-1"))
        seal.failOpen = java.security.ProviderException("not unlocked")
        assertEquals(SecretRead.Unavailable, store.get("cloud/lib-1"))
        seal.failOpen = KeyGone("reset")
        assertEquals("a reset Keystore lost the item", SecretRead.NotFound, store.get("cloud/lib-1"))
        seal.failOpen = null
        assertArrayEquals(byteArrayOf(9), found(store.get("cloud/lib-1")))
    }

    @Test
    fun aRefusedWriteSaysSoAndKeepsTheOldItem() {
        val seal = FakeSeal()
        val store = SealedFiles(tmp.root, seal)
        assertTrue(store.set("sync/lib-1", byteArrayOf(1)))
        seal.failSeal = true
        assertFalse(store.set("sync/lib-1", byteArrayOf(2)))
        assertArrayEquals(byteArrayOf(1), found(store.get("sync/lib-1")))
        assertTrue("a half-written file stayed", tmp.root.listFiles()!!.none { it.name.endsWith(".new") })
    }

    @Test
    fun namesStayInsideTheFolder() {
        val store = SealedFiles(tmp.root, FakeSeal())
        val file = store.fileOf("sync/../../escape")
        assertEquals(tmp.root, file.parentFile)
        assertFalse(file.name.contains('/'))
        assertTrue(store.set("sync/../../escape", byteArrayOf(5)))
        assertEquals(listOf(file.name), tmp.root.list()!!.toList())
    }

    @Test
    fun aLostKeysItemsAreMovedAsideNeverDeletedAndTheNewItemOpens() {
        val dir = java.io.File(tmp.root, "device-secrets")
        val seal = FakeSeal()
        val store = SealedFiles(dir, seal) { 1_700_000_000_000 }
        assertTrue(store.set("sync/a", byteArrayOf(1)))
        assertTrue(store.set("cloud/a", byteArrayOf(2)))
        assertEquals(1, seal.made)
        seal.key = null
        assertEquals("a reset Keystore lost the item", SecretRead.NotFound, store.get("sync/a"))
        assertTrue(store.set("sync/b", byteArrayOf(3)))
        assertEquals("one new key, made after the old items moved", 2, seal.made)
        val aside = java.io.File(tmp.root, "device-secrets-orphaned-1700000000000")
        assertEquals(
            listOf(SealedFiles.fileName("cloud/a"), SealedFiles.fileName("sync/a")).sorted(),
            aside.list()!!.sorted(),
        )
        assertEquals(listOf(SealedFiles.fileName("sync/b")), dir.list()!!.toList())
        assertArrayEquals(byteArrayOf(3), found(store.get("sync/b")))
        // The key exists now: the next write moves nothing and makes no key.
        assertTrue(store.set("sync/c", byteArrayOf(4)))
        assertEquals(2, seal.made)
        assertEquals(2, aside.list()!!.size)
    }

    @Test
    fun anExistingKeyIsNeverReplaced() {
        val seal = FakeSeal()
        val store = SealedFiles(tmp.root, seal)
        assertTrue(store.set("sync/a", byteArrayOf(1)))
        seal.createKey()
        assertEquals(1, seal.made)
        assertArrayEquals(byteArrayOf(1), found(store.get("sync/a")))
    }

    @Test
    fun aLaterVersionsItemIsUnreadableNotLost() {
        val seal = FakeSeal()
        val store = SealedFiles(tmp.root, seal)
        assertTrue(store.set("sync/a", byteArrayOf(1)))
        seal.failOpen = UnknownFormat("sealed item version 2")
        assertEquals(SecretRead.Unavailable, store.get("sync/a"))
    }

    @Test
    fun theStubKeepsItsFiles() {
        // Nothing to register without the native core; the call is harmless.
        StubCore().setSecretStore(SealedFiles(tmp.root, FakeSeal()))
    }

    @Test
    fun keysWaitingForUnlockAreNotConnecting() {
        assertFalse(SyncStatus.Off.secretsMissing)
        assertFalse(SyncStatus.Off.secretsUnavailable)
        val waiting = SyncStatus.Off.copy(state = SyncState.Offline, secretsUnavailable = true)
        assertEquals("shown as Connecting while it waits for the unlock", SyncState.Offline, SyncText.shown(waiting, connectingSince = 0, nowMs = 1, networkDown = false).state)
        val offline = waiting.copy(secretsUnavailable = false)
        assertEquals(SyncState.Connecting, SyncText.shown(offline, connectingSince = 0, nowMs = 1, networkDown = false).state)
    }
}
