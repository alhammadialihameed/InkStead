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

    /** Seals by xor with the name's length, and fails on cue. */
    private class FakeSeal : Seal {
        var failOpen: Exception? = null
        var failSeal = false

        override fun seal(name: String, value: ByteArray): ByteArray {
            if (failSeal) throw IllegalStateException("keystore refused")
            return value.map { (it.toInt() xor name.length).toByte() }.toByteArray()
        }

        override fun open(name: String, sealed: ByteArray): ByteArray {
            failOpen?.let { throw it }
            return sealed.map { (it.toInt() xor name.length).toByte() }.toByteArray()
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
