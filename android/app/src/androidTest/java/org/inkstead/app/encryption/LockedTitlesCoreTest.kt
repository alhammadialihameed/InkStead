// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.encryption

import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.graph.GraphBridge
import org.inkstead.app.graph.GraphOptions
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

/**
 * The hidden titles of locked notebooks with the real core (ROADMAP, app lock; PAG-25): a closed
 * locked notebook is "Locked notebook" in the library, Recent, the quick switcher, search and the
 * graph, until it is opened. Skipped in a build with the stub core, which has its own tests.
 */
@RunWith(AndroidJUnit4::class)
class LockedTitlesCoreTest {
    @Test
    fun aClosedLockedNotebookHidesItsTitleEverywhere() {
        val core = CoreBridge.core
        assumeTrue("needs the native core", core.isNative)
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val base = File(context.cacheDir, "locked-titles-${System.nanoTime()}")
        try {
            val root = File(base, "lib").apply { mkdirs() }
            val data = File(base, "data").apply { mkdirs() }
            val cache = File(base, "cache").apply { mkdirs() }
            val lib = core.openLibraryWith(root.path, data.path, core.newDeviceId())
            lib.attachIndex(cache.path)
            lib.createFolder("", "Private")
            val book = lib.createNotebookIn("Private", "Lab")
            val index = lib.createNote("", "Index")
            lib.openNote(index.path).apply {
                setText("See [[${book.path}]].\n")
                save()
            }
            val encryption = requireNotNull(EncryptionBridge.support?.service(lib)) { "no encryption in the native core" }
            encryption.setUp("correct horse battery staple", recoveryCode = false)
            val locks = requireNotNull(AppLockBridge.support?.locks(lib)) { "no locked notebooks in the native core" }
            locks.lock(book.path)
            lib.markOpened(book.path)
            locks.lockAll()
            lib.reindex()

            assertTrue(lib.item(book.path).titleHidden)
            assertTrue(lib.recent(10).first { it.path == book.path }.titleHidden)
            assertFalse(lib.quickSwitch("Lab", 10).any { it.path == book.path })
            assertTrue(lib.search("Lab", 10).all { it.path == index.path })
            val node = GraphBridge.of(lib).localGraph(index.path, GraphOptions()).nodes.first { it.path == book.path }
            assertTrue(node.titleHidden)
            assertEquals(listOf(book.path), locks.lockedPaths())

            locks.grant(book.path)
            assertFalse(lib.item(book.path).titleHidden)
            assertEquals(listOf(book.path), lib.quickSwitch("Lab", 10).map { it.path })
            locks.lockAll()
            locks.setShowTitles(true)
            assertFalse(lib.item(book.path).titleHidden)
            assertFalse(GraphBridge.of(lib).localGraph(index.path, GraphOptions()).nodes.first { it.path == book.path }.titleHidden)
        } finally {
            base.deleteRecursively()
        }
    }
}
