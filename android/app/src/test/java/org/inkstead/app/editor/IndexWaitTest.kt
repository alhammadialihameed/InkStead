// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import kotlinx.coroutines.runBlocking
import org.inkstead.app.ink.InkCore
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.ink.StubCore
import org.inkstead.app.library.IndexStatus
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

/**
 * A read made while the core still fills its index (graph, mentions, tags, databases) must be
 * read again once the index is ready, without polling and without reading again for ever.
 */
class IndexWaitTest {
    @get:Rule val folder = TemporaryFolder()

    /** A library whose index is still filling until a reindex has run, like the core's first use. */
    private class Filling(inner: InkLibraryHandle, private val fails: Boolean) : InkLibraryHandle by inner {
        @Volatile var ready = false
        var reindexes = 0

        override fun indexStatus(): IndexStatus = IndexStatus(1, 3, ready)

        override fun reindex(): IndexStatus {
            reindexes++
            if (fails) error("disk full")
            ready = true
            return IndexStatus(3, 3, ready = true)
        }
    }

    private fun repository(fails: Boolean = false): Pair<InkRepository, () -> Filling> {
        val stub = StubCore()
        var opened: Filling? = null
        val core = object : InkCore by stub {
            override fun openLibrary(path: String, deviceId: String?): InkLibraryHandle =
                Filling(stub.openLibrary(path, deviceId), fails).also { opened = it }
        }
        val repository = InkRepository(core, folder.newFolder().path, null, { null }, { it.run() })
        return repository to { requireNotNull(opened) }
    }

    @Test
    fun aReadDuringFillingIsReadAgainOnceTheIndexIsReady() = runBlocking {
        val (repository, library) = repository()
        assertTrue(repository.indexFilling())
        val before = repository.indexRevision
        repository.awaitIndex()
        assertEquals(before + 1, repository.indexRevision)
        assertFalse(repository.indexWaiting)
        assertFalse(repository.indexFilling())
        assertEquals(true, repository.indexStatus?.ready)
        assertEquals(1, library().reindexes)
    }

    @Test
    fun aFailingIndexStopsTheWaiting() = runBlocking {
        val (repository, library) = repository(fails = true)
        assertTrue(repository.indexFilling())
        repository.awaitIndex()
        // Screens read once more, then stop: no loop of reads against a broken index.
        assertFalse(repository.indexFilling())
        assertFalse(repository.indexWaiting)
        assertEquals(1, library().reindexes)
    }

    @Test
    fun aCoreThatCannotTellNeverWaits() = runBlocking {
        val repository = InkRepository(StubCore(), folder.newFolder().path, null, { null }, { it.run() })
        assertFalse(repository.indexFilling())
    }
}
