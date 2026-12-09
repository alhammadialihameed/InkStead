// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import kotlinx.coroutines.runBlocking
import org.inkstead.app.ink.PendingJoin
import org.inkstead.app.ink.StubCore
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class LibrarySwitchTest {
    @get:Rule val folder = TemporaryFolder()

    @Test
    fun finishJoinWaitsForTheLibrarySwitchGateAfterPairing() = runBlocking {
        val original = folder.newFolder("original")
        val joined = folder.newFolder("joined")
        val core = StubCore()
        val handle = core.openLibrary(joined.path, null)
        val events = mutableListOf<String>()
        val repository = InkRepository(
            core, original.path, null, { null }, { it.run() },
            switchGate = { switch ->
                events += "gate"
                switch()
            },
            rememberLibrary = { events += "installed" },
        )
        val pending = object : PendingJoin {
            override val confirmCode = "123456"

            override fun finish() = handle.also { events += "paired" }

            override fun cancel() = Unit
        }

        repository.finishJoin(InkRepository.Joining(pending, joined)) { events += "added" }

        assertEquals(listOf("paired", "added", "gate", "installed"), events)
        assertEquals(joined.path, repository.libraryRoot)
    }

    @Test
    fun openingASharedLibraryReportsAVisitToTheCloudFolder() = runBlocking {
        val original = folder.newFolder("cloud")
        val shared = folder.newFolder("shared")
        val destination = shared.resolve("other").apply { mkdir() }
        val sharedVisits = mutableListOf<Boolean>()
        val repository = InkRepository(
            StubCore(), original.path, null, { null }, { it.run() },
            sharedLibrariesDir = shared,
            cloudFolderOpen = true,
            leftCloudFolder = { sharedVisits += it },
        )

        repository.openExisting(destination.path)

        assertEquals(destination.path, repository.libraryRoot)
        assertEquals(listOf(true), sharedVisits)
    }

}
