// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.sync

import android.security.keystore.KeyInfo
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import java.io.File
import java.security.KeyStore
import javax.crypto.SecretKey
import javax.crypto.SecretKeyFactory
import org.junit.After
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith

/**
 * ADR 0002 on a device: items sealed with a Keystore key that needs no authentication (background
 * sync), kept in no-backup storage, bound to their names, and lost (not "unavailable") when the
 * key is gone.
 */
@RunWith(AndroidJUnit4::class)
class DeviceSecretsKeystoreTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val alias = "org.inkstead.test.secrets.${System.nanoTime()}"
    private val dir = File(context.noBackupFilesDir, "device-secrets-test-${System.nanoTime()}")

    @After
    fun tearDown() {
        KeyStore.getInstance(KeystoreSeal.KEYSTORE).apply { load(null) }.deleteEntry(alias)
        dir.deleteRecursively()
        dir.parentFile?.listFiles { f -> f.name.startsWith(dir.name + "-orphaned-") }?.forEach { it.deleteRecursively() }
    }

    @Test
    fun anItemRoundTripsThroughTheKeystore() {
        val store = SealedFiles(dir, KeystoreSeal(alias))
        assertEquals(SecretRead.NotFound, store.get("sync/lib"))
        assertTrue(store.set("sync/lib", byteArrayOf(1, 2, 3)))
        assertArrayEquals(byteArrayOf(1, 2, 3), (store.get("sync/lib") as SecretRead.Found).value)
        val onDisk = store.fileOf("sync/lib").readBytes()
        assertFalse("stored in the clear", onDisk.toList().windowed(3).any { it == listOf<Byte>(1, 2, 3) })
        store.remove("sync/lib")
        assertEquals(SecretRead.NotFound, store.get("sync/lib"))
    }

    @Test
    fun theKeyNeedsNoAuthenticationAndStaysInTheKeystore() {
        val store = SealedFiles(dir, KeystoreSeal(alias))
        assertTrue(store.set("sync/lib", byteArrayOf(7)))
        val key = KeyStore.getInstance(KeystoreSeal.KEYSTORE).apply { load(null) }.getKey(alias, null) as SecretKey
        val info = SecretKeyFactory.getInstance(key.algorithm, KeystoreSeal.KEYSTORE).getKeySpec(key, KeyInfo::class.java) as KeyInfo
        assertFalse("background sync would stop at the lock screen", info.isUserAuthenticationRequired)
        assertEquals(256, info.keySize)
        assertEquals(null, key.encoded)
    }

    @Test
    fun itemsCannotBeSwappedAndAResetKeystoreLosesThem() {
        val store = SealedFiles(dir, KeystoreSeal(alias))
        assertTrue(store.set("sync/a", byteArrayOf(1)))
        assertTrue(store.set("sync/b", byteArrayOf(2)))
        store.fileOf("sync/a").copyTo(store.fileOf("sync/b"), overwrite = true)
        assertEquals("one library's keys read as another's", SecretRead.NotFound, store.get("sync/b"))
        KeyStore.getInstance(KeystoreSeal.KEYSTORE).apply { load(null) }.deleteEntry(alias)
        assertEquals("a reset Keystore must read as lost keys", SecretRead.NotFound, store.get("sync/a"))
        assertTrue("a new key for new writes", store.set("sync/c", byteArrayOf(3)))
        assertEquals("the old item opened with the new key", SecretRead.NotFound, store.get("sync/a"))
        val aside = dir.parentFile!!.listFiles { f -> f.name.startsWith(dir.name + "-orphaned-") }!!.single()
        assertEquals("the old items were moved aside, not deleted", 2, aside.list()!!.size)
        assertArrayEquals(byteArrayOf(3), (store.get("sync/c") as SecretRead.Found).value)
    }

    @Test
    fun aLaterVersionsItemIsUnavailable() {
        val store = SealedFiles(dir, KeystoreSeal(alias))
        assertTrue(store.set("sync/lib", byteArrayOf(1)))
        val file = store.fileOf("sync/lib")
        file.writeBytes(byteArrayOf(2) + file.readBytes().drop(1))
        assertEquals(SecretRead.Unavailable, store.get("sync/lib"))
    }
}
