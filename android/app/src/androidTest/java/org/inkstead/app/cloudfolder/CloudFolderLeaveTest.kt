// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.cloudfolder

import android.content.ContentResolver
import android.content.Context
import android.content.ContextWrapper
import android.content.Intent
import android.content.SharedPreferences
import android.net.Uri
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.junit4.StateRestorationTester
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import java.io.File
import java.io.IOException
import java.nio.file.Files
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeout
import org.inkstead.app.lumen.LumenTestTheme
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.ink.ExecutorSaveScheduler
import org.inkstead.app.ink.StubCore
import org.inkstead.app.sync.AppSync
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class CloudFolderLeaveTest {
    @get:Rule val compose = createComposeRule()

    private val target = InstrumentationRegistry.getInstrumentation().targetContext
    private lateinit var directory: File
    private lateinit var preferences: TestPreferences
    private lateinit var locations: LibraryLocations
    private lateinit var repository: InkRepository
    private lateinit var location: LibraryLocation
    private lateinit var live: InkRepository
    private val permissionReleases = mutableListOf<Pair<Uri, Int>>()

    @Before
    fun openFixture() = runBlocking {
        directory = Files.createTempDirectory(target.cacheDir.toPath(), "library-location-").toFile()
        preferences = TestPreferences(target.getSharedPreferences(directory.name, Context.MODE_PRIVATE))
        locations = LibraryLocations(preferences)
        val workingCopy = File(directory, "copy").apply { mkdir() }
        location = LibraryLocation("content://inkstead.test/tree/fixture", "", workingCopy.path, "Fixture", null)
        locations.current = location
        val core = StubCore()
        repository = InkRepository(
            core, workingCopy.path, null, { null }, { it.run() },
            sharedLibrariesDir = File(directory, "shared"),
            cloudFolderWorkingCopy = { locations.current?.workingCopy?.let(::File) },
            cloudFolder = { StubCloudFolder { path -> core.openLibrary(path, null) } },
            cloudFolderOpen = true,
            deviceLibraryDir = { File(directory, "device") },
            leftCloudFolder = { shared -> CloudFolderSync.leaveForOtherLibrary(locations, shared) },
            resumedCloudFolder = { CloudFolderSync.resumeOwnCloudFolder() },
            switchGate = { switch -> CloudFolderSync.whileNoRun(switch) },
            // This fixture owns no editors. Full suites also run editors for other repositories.
            flushEditorSaves = {},
            hasUnsavedEditorWork = { false },
        )
        val resolver = object : ContentResolver(target) {
            override fun releasePersistableUriPermission(uri: Uri, modeFlags: Int) {
                permissionReleases += uri to modeFlags
            }
        }
        val context = object : ContextWrapper(target) {
            override fun getApplicationContext(): Context = this
            override fun getSharedPreferences(name: String, mode: Int): SharedPreferences = preferences
            override fun getContentResolver(): ContentResolver = resolver
        }
        live = InkRepository.shared(target)
        withContext(Dispatchers.Main) {
            AppSync.attach(target, live)
            CloudFolderSync.attach(context, repository)
        }
    }

    @After
    fun closeFixture() = runBlocking {
        withContext(Dispatchers.Main) {
            CloudFolderSync.attach(target, live)
        }
        target.deleteSharedPreferences(directory.name)
        directory.deleteRecursively()
        Unit
    }

    @Test
    fun cancelDuringTheLeaveCheckLeavesTheCopyOpenWithoutAConfirmation() = runBlocking {
        val entered = CompletableDeferred<Unit>()
        val release = CompletableDeferred<Unit>()
        val holder = launch(Dispatchers.Main) {
            CloudFolderSync.whileNoRun {
                entered.complete(Unit)
                release.await()
            }
        }
        entered.await()
        try {
            compose.setContent { LumenTestTheme { LibraryLocationScreen({}, {}) } }
            compose.onNodeWithTag("locationUseDevice").performScrollTo().performClick()
            compose.waitUntil(3_000) { CloudFolderSync.waitingForRun }
            compose.onNodeWithTag("locationCancelWait").performScrollTo().performClick()
            compose.waitUntil(3_000) { !CloudFolderSync.waitingForRun }
            compose.onNodeWithTag("locationUseDevice").assertIsEnabled()
            compose.onNodeWithTag("locationLeave").assertDoesNotExist()
            assertEquals(location, locations.current)
            assertEquals(location.workingCopy, repository.libraryRoot)
        } finally {
            release.complete(Unit)
            holder.join()
        }
    }

    @Test
    fun aLeaveCheckTimesOutWithoutChangingTheLibrary() = runBlocking {
        val entered = CompletableDeferred<Unit>()
        val release = CompletableDeferred<Unit>()
        val holder = launch(Dispatchers.Main) {
            CloudFolderSync.whileNoRun {
                entered.complete(Unit)
                release.await()
            }
        }
        entered.await()
        val otherEditor = ExecutorSaveScheduler().apply { saved("another-library", ok = false) }
        try {
            val failure = withTimeout(3_000) {
                runCatching { CloudFolderSync.leaveCheck(100) }.exceptionOrNull()
            }
            assertTrue(failure is MirrorBusy)
            assertFalse(CloudFolderSync.waitingForRun)
            assertEquals(location, locations.current)
            assertEquals(location.workingCopy, repository.libraryRoot)
        } finally {
            otherEditor.saved("another-library", ok = true)
            otherEditor.shutdown()
            release.complete(Unit)
            holder.join()
        }
    }

    @Test
    fun aKeptCopyFromAnExternalSwitchIsNoLongerShownAsCurrent() = runBlocking {
        withContext(Dispatchers.Main) {
            locations.leave(proven = false)
            CloudFolderSync.refreshKept()

            assertNull(CloudFolderSync.location)
            assertEquals(CloudFolderStatus.EMPTY, CloudFolderSync.status)
            assertTrue(CloudFolderSync.reachable)
            assertEquals(listOf(location), CloudFolderSync.kept.map { it.location })
        }
    }

    @Test
    fun givingUpAccessAfterAKeptWriteFailureLeavesTheEntryAndDoesNotThrow() = runBlocking {
        withContext(Dispatchers.Main) {
            locations.keep(location.copy(treeUri = "content://inkstead.test/tree/older", workingCopy = File(directory, "older").path))
            CloudFolderSync.refreshKept()
            preferences.rejectCommit = true
            val result = runCatching { CloudFolderSync.giveUpAccess(CloudFolderSync.kept.single()) }

            assertNull("the screen must be able to report the write failure", result.exceptionOrNull())
            assertEquals(false, result.getOrThrow())
            assertTrue(locations.kept.single().permissionKept)
            assertTrue(CloudFolderSync.kept.single().permissionKept)
            assertTrue(permissionReleases.isEmpty())
        }
    }

    @Test
    fun aSharedVisitClearsTheCloudLocationBeforeTheLibraryIsReplaced() = runBlocking {
        withContext(Dispatchers.Main) {
            assertEquals(location, CloudFolderSync.location)

            CloudFolderSync.leaveForOtherLibrary(locations, forSharedLibrary = true)

            // The repository still points at the working copy, so a later mirror run cannot clear it for us.
            assertTrue(repository.inCloudFolder)
            assertNull(CloudFolderSync.location)
            assertEquals(location, locations.current)
            assertTrue(locations.kept.isEmpty())
        }
    }

    @Test
    fun openingASharedLibraryShowsNoKeptDuplicateOrGiveUpAction() = runBlocking {
        withContext(Dispatchers.Main) {
            openSharedLibrary()
            assertNull(CloudFolderSync.location)
            assertEquals(location, locations.current)
            assertEquals(location.workingCopy, repository.ownLibraryPath)
        }
        compose.setContent { LumenTestTheme { LibraryLocationScreen({}, {}) } }
        compose.onNodeWithTag("locationKept").assertDoesNotExist()
        compose.onNodeWithTag("locationGiveUp").assertDoesNotExist()
        assertTrue("visiting a shared library must not store the own copy as kept", locations.kept.isEmpty())
    }

    @Test
    fun currentWorkingCopyCannotGiveUpAccessEvenIfAStaleRowExists() = runBlocking {
        withContext(Dispatchers.Main) {
            openSharedLibrary()
            locations.keep(location)
            CloudFolderSync.refreshKept()
        }
        compose.setContent { LumenTestTheme { LibraryLocationScreen({}, {}) } }
        compose.onNodeWithTag("locationGiveUp").assertDoesNotExist()
        withContext(Dispatchers.Main) {
            assertFalse(CloudFolderSync.giveUpAccess(locations.kept.single()))
            assertTrue(locations.kept.single().permissionKept)
            assertEquals(location, locations.current)
            assertTrue(permissionReleases.isEmpty())
        }
    }

    @Test
    fun leavingDuringASharedVisitKeepsThePausedCopyAndItsGrant() = runBlocking {
        withContext(Dispatchers.Main) {
            openSharedLibrary()
            assertNull(CloudFolderSync.location)
            assertEquals(location, locations.current)
            assertTrue(locations.kept.isEmpty())

            assertFalse(CloudFolderSync.leaveCheck())
            assertTrue(CloudFolderSync.useDeviceLibrary(keepCopy = false))

            assertNull(locations.current)
            val kept = locations.kept.single()
            assertEquals(location, kept.location)
            assertTrue(kept.permissionKept)
            assertTrue(permissionReleases.isEmpty())
        }
    }

    @Test
    fun returningFromASharedLibraryAndLeavingCleanlyReleasesItsGrant() = runBlocking {
        withContext(Dispatchers.Main) {
            openSharedLibrary()
            repository.openOwnLibrary()
            assertEquals(location.workingCopy, repository.libraryRoot)
            assertTrue(repository.inCloudFolder)
            assertEquals(location, CloudFolderSync.location)

            assertFalse(CloudFolderSync.useDeviceLibrary(keepCopy = false) { true })

            assertEquals(listOf(Uri.parse(location.treeUri) to READ_WRITE), permissionReleases)
            assertNull(locations.current)
            assertNull(CloudFolderSync.location)
            assertTrue(locations.kept.isEmpty())
            assertTrue(File(location.workingCopy).isDirectory)
        }
    }

    @Test
    fun givingUpAccessToAnAbandonedCopyReleasesItsGrantAfterUpdatingKeptState() = runBlocking {
        withContext(Dispatchers.Main) {
            locations.leave(proven = false)
            CloudFolderSync.refreshKept()

            assertTrue(CloudFolderSync.giveUpAccess(CloudFolderSync.kept.single()))

            assertFalse(locations.kept.single().permissionKept)
            assertEquals(listOf(Uri.parse(location.treeUri) to READ_WRITE), permissionReleases)
        }
    }

    @Test
    fun aKeptWriteFailurePreventsSwitchingToTheDeviceLibrary() = runBlocking {
        withContext(Dispatchers.Main) {
            preferences.rejectCommit = true
            val failure = runCatching { CloudFolderSync.useDeviceLibrary(keepCopy = true) }.exceptionOrNull()

            assertTrue("the failed write must be reported", failure is IOException)
            assertEquals(location.workingCopy, repository.libraryRoot)
            assertEquals(location, locations.current)
            assertEquals(location, CloudFolderSync.location)
            assertTrue(repository.inCloudFolder)
        }
    }

    @Test
    fun leaveActionsStackAtLargeTextInANarrowWindow() {
        compose.setContent {
            val density = LocalDensity.current
            CompositionLocalProvider(LocalDensity provides Density(density.density, 2f)) {
                LumenTestTheme {
                    Box(Modifier.width(200.dp)) { LibraryLeaveActions({}, {}, {}) }
                }
            }
        }

        val leave = compose.onNodeWithTag("locationLeave").fetchSemanticsNode().boundsInRoot
        val retry = compose.onNodeWithTag("locationLeaveRetry").fetchSemanticsNode().boundsInRoot
        val stay = compose.onNodeWithTag("locationStay").fetchSemanticsNode().boundsInRoot
        assertTrue("retry and stay need separate lines at large text sizes", retry.bottom <= stay.top)
        assertTrue("all three actions are separate", leave.bottom <= retry.top)
    }

    @Test
    fun restoringWhileWaitingDoesNotRestoreTheBusyState() = runBlocking {
        val entered = CompletableDeferred<Unit>()
        val release = CompletableDeferred<Unit>()
        val holder = launch(Dispatchers.Main) {
            CloudFolderSync.whileNoRun {
                entered.complete(Unit)
                release.await()
            }
        }
        entered.await()
        try {
            val restoration = StateRestorationTester(compose)
            restoration.setContent { LumenTestTheme { LibraryLocationScreen({}, {}) } }
            compose.onNodeWithTag("locationUseDevice").performScrollTo().performClick()
            compose.onNodeWithTag("locationUseDevice").assertIsNotEnabled()

            restoration.emulateSavedInstanceStateRestore()

            compose.onNodeWithTag("locationUseDevice").assertIsEnabled()
            compose.onNodeWithTag("locationLeave").assertDoesNotExist()
            assertEquals(location, locations.current)
        } finally {
            release.complete(Unit)
            holder.join()
        }
    }

    @Test
    fun unreadableKeptTextIsReportedAndRetainedBeforeTheNextWrite() {
        val badText = "{broken"
        preferences.edit().putString("cloudFolderKept", badText).commit()

        assertFalse(locations.keptReadable)
        locations.keep(location)

        assertFalse(locations.keptReadable)
        assertTrue(preferences.all.any { (key, value) -> key.startsWith("cloudFolderKeptUnread.") && value == badText })
        assertEquals(listOf(location), locations.kept.map { it.location })
    }

    @Test
    fun anUnreadableKeptListPreventsReleasingAnOtherwiseUnusedGrant() {
        locations.current = null
        preferences.edit().putString("cloudFolderKept", "{broken").commit()
        val tree = "content://inkstead.test/tree/unlisted"
        val released = mutableListOf<String>()

        locations.releaseUnusedTree(tree) { released += tree }
        locations.keep(location)
        locations.releaseUnusedTree(tree) { released += tree }

        assertTrue(released.isEmpty())
    }

    @Test
    fun aFailedKeptWriteRollsBackTheListAndItsUnreadableBackup() {
        val badText = "{broken"
        preferences.edit().putString("cloudFolderKept", badText).commit()
        preferences.rejectCommit = true

        val failure = runCatching { locations.keep(location) }.exceptionOrNull()

        assertTrue(failure is IOException)
        assertEquals(badText, preferences.getString("cloudFolderKept", null))
        assertTrue(preferences.all.keys.none { it.startsWith("cloudFolderKeptUnread.") })
        assertFalse(locations.keptReadable)
        assertEquals(location, locations.current)
    }

    @Test
    fun leavingAProvenCopyClearsTheLocationWithoutListingIt() {
        locations.leave(proven = true)

        assertNull(locations.current)
        assertTrue(locations.kept.isEmpty())
        assertTrue(File(location.workingCopy).isDirectory)
    }

    @Test
    fun aTreeIsReleasedOnlyAfterTheLastKeptCopyAndCurrentLocationStopUsingIt() {
        val other = location.copy(workingCopy = File(directory, "other-copy").path)
        locations.keep(location)
        locations.keep(other)
        val released = mutableListOf<String>()
        fun tryRelease() = locations.releaseUnusedTree(location.treeUri) { released += location.treeUri }

        locations.current = null
        locations.updateKept { KeptCopies.withoutAccess(it, location.workingCopy) }
        tryRelease()
        assertTrue(released.isEmpty())

        locations.current = location
        locations.updateKept { KeptCopies.withoutAccess(it, other.workingCopy) }
        tryRelease()
        assertTrue(released.isEmpty())

        locations.current = null
        tryRelease()
        assertEquals(listOf(location.treeUri), released)
    }

    private suspend fun openSharedLibrary() {
        val shared = File(repository.sharedLibrariesDir, "visit").apply { mkdirs() }
        repository.openExisting(shared.path)
        assertEquals(shared.path, repository.libraryRoot)
        assertFalse(repository.inCloudFolder)
    }

    private class TestPreferences(private val stored: SharedPreferences) : SharedPreferences by stored {
        var rejectCommit = false

        override fun edit(): SharedPreferences.Editor {
            val editor = stored.edit()
            return object : SharedPreferences.Editor by editor {
                override fun putString(key: String, value: String?): SharedPreferences.Editor = apply {
                    editor.putString(key, value)
                }

                override fun commit(): Boolean {
                    if (!rejectCommit) return editor.commit()
                    // A disk failure can still publish the edit to in-memory readers.
                    editor.apply()
                    return false
                }
            }
        }
    }

    private companion object {
        const val READ_WRITE = Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION
    }
}
