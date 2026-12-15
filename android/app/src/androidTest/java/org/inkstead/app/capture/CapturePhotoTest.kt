// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.capture

import android.content.Context
import android.content.ContextWrapper
import android.graphics.Bitmap
import android.net.Uri
import android.os.Handler
import android.os.Looper
import androidx.activity.compose.LocalActivityResultRegistryOwner
import androidx.activity.result.ActivityResultRegistry
import androidx.activity.result.ActivityResultRegistryOwner
import androidx.activity.result.contract.ActivityResultContract
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.requiredWidth
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.junit4.StateRestorationTester
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.longClick
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.unit.dp
import androidx.core.app.ActivityOptionsCompat
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.canvas.CanvasBridge
import org.inkstead.app.canvas.CanvasController
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.lumen.LumenTestTheme
import org.inkstead.app.editor.CanvasScreenState
import org.inkstead.app.editor.CanvasTitleActions
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.editor.addPendingPhoto
import org.inkstead.app.editor.rememberCanvasPickers
import org.inkstead.app.encryption.AppLockController
import org.inkstead.app.encryption.AppLockSettings
import org.inkstead.app.encryption.EncryptionBridge
import org.inkstead.app.encryption.PlainAppLockRules
import org.inkstead.app.ink.InkCore
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.ink.InkNotebookHandle
import org.inkstead.app.ink.ObjectKind
import org.inkstead.app.ink.StubCore
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.SortOrder
import org.inkstead.app.math.SearchMathBridge
import org.inkstead.app.ui.LockCover
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import java.io.OutputStream
import java.util.concurrent.atomic.AtomicInteger
import java.util.concurrent.atomic.AtomicReference

@RunWith(AndroidJUnit4::class)
class CapturePhotoTest {
    @get:Rule val compose = createComposeRule()

    private val app = InstrumentationRegistry.getInstrumentation().targetContext
    private lateinit var scratch: File
    private lateinit var storage: Context

    @Before
    fun setUp() {
        scratch = File(app.cacheDir, "capture-test-${System.nanoTime()}").apply { mkdirs() }
        storage = isolatedStorage(app)
    }

    @After
    fun tearDown() {
        scratch.deleteRecursively()
    }

    private fun isolatedStorage(base: Context): Context = object : ContextWrapper(base) {
        override fun getNoBackupFilesDir(): File = scratch
    }

    private fun repository(core: InkCore = StubCore()): InkRepository {
        val main = Handler(Looper.getMainLooper())
        return InkRepository(core, File(scratch, "library").path, null, { null }, { main.post(it) })
    }

    private fun writePhoto(out: OutputStream) {
        val bitmap = Bitmap.createBitmap(32, 24, Bitmap.Config.ARGB_8888)
        try {
            bitmap.eraseColor(android.graphics.Color.BLUE)
            assertTrue(bitmap.compress(Bitmap.CompressFormat.JPEG, 90, out))
        } finally {
            bitmap.recycle()
        }
    }

    private fun keptPhoto(repo: InkRepository, notebookId: String): PendingPhotos.Photo {
        val file = File(scratch, "camera.jpg")
        val photo = PendingPhotos.begin(storage, file, PendingPhotos.NOTEBOOK, repo.libraryRoot, notebookId)
        file.outputStream().use(::writePhoto)
        return PendingPhotos.cameraDone(storage, photo)!!
    }

    private fun imageCount(notebook: InkNotebookHandle): Int {
        val page = notebook.openPage(notebook.pages().first().id)
        return CanvasBridge.support.page(page)!!.objects().count { it.kind == ObjectKind.Image }
    }

    private fun cameraRegistry(take: (Uri, () -> Unit) -> Unit): ActivityResultRegistryOwner {
        val main = Handler(Looper.getMainLooper())
        return object : ActivityResultRegistryOwner {
            override val activityResultRegistry = object : ActivityResultRegistry() {
                override fun <I, O> onLaunch(
                    requestCode: Int,
                    contract: ActivityResultContract<I, O>,
                    input: I,
                    options: ActivityOptionsCompat?,
                ) {
                    when (contract) {
                        is ActivityResultContracts.RequestPermission -> main.post { dispatchResult(requestCode, true) }
                        is ActivityResultContracts.TakePicture -> main.post {
                            take(input as Uri) { dispatchResult(requestCode, true) }
                        }
                        else -> error("Unexpected activity result contract")
                    }
                }
            }
        }
    }

    @Composable
    private fun CameraFixture(registry: ActivityResultRegistryOwner, content: @Composable () -> Unit) {
        CompositionLocalProvider(
            LocalContext provides isolatedStorage(LocalContext.current),
            LocalActivityResultRegistryOwner provides registry,
        ) {
            val camera = rememberActivityPhotoCapture()
            CompositionLocalProvider(LocalActivityPhotoCapture provides camera) { LumenTestTheme { content() } }
        }
    }

    private fun openCamera() {
        compose.onNodeWithTag("insert").performClick()
        compose.onNodeWithText(app.getString(R.string.cv_insert_camera)).performClick()
    }

    private fun chooseFromMore(tag: String) {
        val item = compose.onNodeWithTag(tag)
        if (compose.onAllNodesWithTag("moreSheet").fetchSemanticsNodes().isNotEmpty()) item.performScrollTo()
        item.performClick()
    }

    private fun selectFirstPageInOverview() {
        chooseFromMore("pageOverview")
        compose.onNodeWithTag("overviewSelect").performClick()
        compose.onNodeWithTag("overviewPage-0").performClick()
    }

    @Composable
    private fun QuickCaptureFixture(
        repo: InkRepository,
        access: QuickCaptureAccess,
        onOpenInApp: (LibraryItem) -> Unit = { error("Unexpected library navigation") },
    ) {
        CompositionLocalProvider(LocalContext provides isolatedStorage(LocalContext.current)) {
            LumenTestTheme {
                Box {
                    Box(Modifier.width(360.dp)) {
                        QuickCaptureScreen(
                            kind = "notebook",
                            via = "shortcut",
                            access = access,
                            overKeyguard = { false },
                            openRepository = { repo },
                            firstTime = true,
                            onOpenInApp = onOpenInApp,
                            onClose = {},
                        )
                    }
                }
            }
        }
    }

    private fun awaitCaptureNotebook() {
        compose.waitUntil(10_000) { compose.onAllNodesWithTag("inkSurface").fetchSemanticsNodes().isNotEmpty() }
    }

    @Test
    fun aCameraPhotoInAQuickCaptureNotebookIsRecordedForItsLibraryAndSaved() {
        captureNotebookPhoto(locked = false)
    }

    @Test
    fun aCameraPhotoInALockedQuickCaptureNotebookStillSaves() {
        captureNotebookPhoto(locked = true)
    }

    private fun captureNotebookPhoto(locked: Boolean) {
        val repo = repository()
        val notebook = repo.library.createNotebook("Quick Capture")
        val started = AtomicReference<PendingPhotos.Photo?>()
        val registry = cameraRegistry { uri, finish ->
            started.set(PendingPhotos.all(storage).single())
            app.contentResolver.openOutputStream(uri)!!.use(::writePhoto)
            finish()
        }

        compose.setContent {
            CameraFixture(registry) {
                // Exercise the same compact Insert menu on phone and tablet.
                Box {
                    Box(Modifier.width(360.dp)) { CaptureNotebook(repo, notebook.id, locked = locked, onClose = {}) }
                }
            }
        }

        openCamera()
        compose.waitUntil(10_000) {
            started.get() != null && PendingPhotos.all(storage).isEmpty()
        }
        val record = started.get()!!
        assertEquals(repo.libraryRoot, record.library)
        assertEquals(notebook.id, record.into)
        assertEquals(PendingPhotos.NOTEBOOK, record.target)
        assertFalse(record.taken)
        compose.runOnIdle { assertEquals(1, imageCount(repo.library.openNotebook(notebook.id))) }
    }

    @Test
    fun aCompactCameraResultAddsItsPhotoAfterRestoringTheWideEditor() {
        val repo = repository()
        val notebook = repo.library.createNotebook("Rotating Quick Capture")
        val width = mutableStateOf(360.dp)
        val workspacePage = mutableStateOf<String?>(null)
        val deliver = AtomicReference<(() -> Unit)?>()
        val registry = cameraRegistry { uri, finish ->
            deliver.set {
                app.contentResolver.openOutputStream(uri)!!.use(::writePhoto)
                finish()
            }
        }
        val restoration = StateRestorationTester(compose)
        restoration.setContent {
            CameraFixture(registry) {
                Box {
                    Box(Modifier.requiredWidth(width.value)) {
                        key(workspacePage.value) {
                            CaptureNotebook(repo, notebook.id, locked = false, onClose = {})
                        }
                    }
                }
            }
        }

        openCamera()
        compose.waitUntil(10_000) { deliver.get() != null }
        val started = PendingPhotos.all(storage).single()
        assertFalse(started.taken)

        compose.runOnIdle {
            width.value = 720.dp
            // The workspace can restore the tab with a page ID that the original open did not have.
            workspacePage.value = repo.library.openNotebook(notebook.id).pages().first().id
        }
        restoration.emulateSavedInstanceStateRestore()
        compose.onNodeWithTag("insert").assertDoesNotExist()
        compose.runOnIdle { deliver.get()!!.invoke() }

        compose.waitUntil(10_000) { PendingPhotos.find(storage, started.id) == null }
        assertFalse(File(started.file).exists())
        compose.runOnIdle { assertEquals(1, imageCount(repo.library.openNotebook(notebook.id))) }
    }

    @Test
    fun aCameraResultFromADroppedNotebookMovesOutOfCacheAndAppearsInQuickCapture() {
        val repo = repository()
        val trailing = repo.library.createNotebook("Trailing notebook")
        val leading = repo.library.createNotebook("Leading notebook")
        val dropped = mutableStateOf(false)
        val deliver = AtomicReference<(() -> Unit)?>()
        val registry = cameraRegistry { uri, finish ->
            deliver.set {
                app.contentResolver.openOutputStream(uri)!!.use(::writePhoto)
                finish()
            }
        }
        val restoration = StateRestorationTester(compose)
        restoration.setContent {
            CameraFixture(registry) {
                Column {
                    if (dropped.value) {
                        QuickCaptureWaitingPhotos(repo.libraryRoot, onTryAgain = {}, onRemove = {})
                    }
                    Box(Modifier.width(360.dp).weight(1f)) {
                        val id = if (dropped.value) leading.id else trailing.id
                        key(id) { CaptureNotebook(repo, id, locked = false, onClose = {}) }
                    }
                }
            }
        }

        openCamera()
        compose.waitUntil(10_000) { deliver.get() != null }
        val started = PendingPhotos.all(storage).single()
        assertEquals(trailing.id, started.into)
        assertFalse(started.taken)

        compose.runOnIdle { dropped.value = true }
        restoration.emulateSavedInstanceStateRestore()
        compose.onNodeWithTag("waitingPhotos").assertDoesNotExist()
        compose.runOnIdle { deliver.get()!!.invoke() }

        compose.waitUntil(10_000) { compose.onAllNodesWithTag("waitingPhotos").fetchSemanticsNodes().isNotEmpty() }
        compose.onNodeWithTag("waitingPhotoTryAgain").assertExists()
        val kept = PendingPhotos.find(storage, started.id)!!
        assertEquals(trailing.id, kept.into)
        assertTrue(kept.taken)
        assertTrue(kept.moved)
        assertFalse(File(started.file).exists())
        assertEquals(PendingPhotos.folder(storage), File(kept.file).parentFile)
        assertTrue(File(kept.file).length() > 0L)
        compose.runOnIdle {
            assertEquals(0, imageCount(repo.library.openNotebook(leading.id)))
            assertEquals(0, imageCount(repo.library.openNotebook(trailing.id)))
        }
    }

    @Test
    fun theNotebookCameraWithoutALibraryReportsAnErrorBeforeLaunching() {
        val repo = repository()
        val editor = repo.openEditor(repo.library.createNotebook("No repository provided").id)
        val screen = CanvasScreenState(CanvasController(editor))
        var errors = 0
        val registry = cameraRegistry { _, _ -> error("the camera opened without a library") }
        try {
            compose.setContent {
                CameraFixture(registry) {
                    val pickers = rememberCanvasPickers(screen, photoLibraryRoot = null) { errors++ }
                    CanvasTitleActions(screen, compact = true, pickers = pickers)
                }
            }
            openCamera()
            compose.runOnIdle { assertEquals(1, errors) }
            assertTrue(PendingPhotos.all(storage).isEmpty())
        } finally {
            compose.runOnIdle { editor.close() }
        }
    }

    @Test
    fun aLockedQuickCaptureNotebookHidesItsWaitingPhotoAndFoundFiles() {
        val repo = repository()
        val notebook = repo.library.createNotebook("Locked Quick Capture")
        keptPhoto(repo, notebook.id)
        File(PendingPhotos.folder(storage), "unmatched.jpg").writeBytes(byteArrayOf(1))
        val locked = mutableStateOf(false)

        compose.setContent {
            CompositionLocalProvider(LocalContext provides isolatedStorage(LocalContext.current)) {
                LumenTestTheme { CaptureNotebook(repo, notebook.id, locked.value, onClose = {}) }
            }
        }

        val found = app.getString(R.string.photo_found_title)
        compose.waitUntil(10_000) { compose.onAllNodesWithText(found).fetchSemanticsNodes().isNotEmpty() }
        val waiting = app.getString(R.string.photo_waiting_title)
        compose.onNodeWithText(waiting).assertExists()
        compose.runOnIdle { locked.value = true }
        compose.onNodeWithText(found).assertDoesNotExist()
        compose.onNodeWithText(waiting).assertDoesNotExist()
        compose.runOnIdle { locked.value = false }
        compose.waitUntil(10_000) { compose.onAllNodesWithText(waiting).fetchSemanticsNodes().isNotEmpty() }
        compose.onNodeWithText(found).assertExists()
    }

    @Test
    fun lockedQuickCaptureCannotOpenLibraryStudyOrMovePagesToAnExistingNotebook() {
        val repo = repository()
        val notebook = repo.library.createNotebook("New capture")
        val otherNotebook = repo.library.createNotebook("Existing private notebook")
        val deckFolder = repo.library.createFolder("", "Flashcards")
        val deck = repo.library.openNote(repo.library.createNote(deckFolder.path, "Existing private deck").path)
        val card = "A private question::A private answer"
        deck.setText(card)
        val locked = mutableStateOf(false)

        compose.setContent {
            LumenTestTheme {
                Box {
                    Box(Modifier.width(360.dp)) { CaptureNotebook(repo, notebook.id, locked.value, onClose = {}) }
                }
            }
        }

        // The study entry is available in this same editor with the device unlocked.
        compose.onNodeWithTag("more").performClick()
        compose.onNodeWithTag("lassoPicksCards").assertExists()
        compose.runOnIdle { locked.value = true }
        compose.onNodeWithTag("lassoPicksCards").assertDoesNotExist()
        compose.onNodeWithText(deck.title()).assertDoesNotExist()

        compose.onNodeWithTag("more").performClick()
        compose.onNodeWithTag("lassoPicksCards").assertDoesNotExist()
        selectFirstPageInOverview()
        compose.onNodeWithTag("overviewMoveTo").assertDoesNotExist()
        compose.onNodeWithText(otherNotebook.title).assertDoesNotExist()

        // Unlocking restores the regular actions and shows the fixture's existing notebook.
        compose.runOnIdle { locked.value = false }
        compose.onNodeWithTag("overview").assertDoesNotExist()
        compose.onNodeWithTag("more").performClick()
        selectFirstPageInOverview()
        compose.onNodeWithTag("overviewMoveTo").performClick()
        compose.onNodeWithText(otherNotebook.title).assertExists()
        compose.runOnIdle { locked.value = true }
        compose.onNodeWithText(otherNotebook.title).assertDoesNotExist()
        compose.runOnIdle { locked.value = false }
        compose.onNodeWithText(otherNotebook.title).assertDoesNotExist()
        assertEquals(1, repo.library.openNotebook(otherNotebook.id).pages().size)
        assertEquals(card, deck.text())
    }

    @Test
    fun appLockAloneKeepsQuickCapturePrivateUntilTheAppUnlocks() {
        val repo = repository(CoreBridge.core)
        val otherNotebook = repo.library.createNotebook("Private notebook")
        val deckFolder = repo.library.createFolder("", "Flashcards")
        val deck = repo.library.openNote(repo.library.createNote(deckFolder.path, "Private deck").path)
        val contents = "A private question::A private answer"
        deck.setText(contents)
        deck.save()
        val deckBeforeCapture = deck.text()
        assertTrue(deckBeforeCapture.contains(contents))
        val photo = keptPhoto(repo, otherNotebook.id)
        val prefsName = scratch.name + "-lock"
        val prefs = app.getSharedPreferences(prefsName, Context.MODE_PRIVATE)
        val appLock = AppLockController(prefs, PlainAppLockRules)
        appLock.save(AppLockSettings(on = true, afterMinutes = 0, quickCapture = true))
        appLock.left(nowMs = 1L)
        appLock.returned(nowMs = 2L)
        val deviceLocked = mutableStateOf(false)
        val access = QuickCaptureAccess(appLock) { deviceLocked.value }
        assertTrue(appLock.locked)
        assertTrue(appLock.capturesWhileLocked)

        try {
            compose.setContent { QuickCaptureFixture(repo, access) }

            awaitCaptureNotebook()
            compose.onNodeWithTag("waitingPhotos").assertDoesNotExist()
            compose.onNodeWithTag("captureOpen").assertDoesNotExist()
            compose.onNodeWithTag("more").performClick()
            compose.onNodeWithTag("lassoPicksCards").assertDoesNotExist()
            selectFirstPageInOverview()
            compose.onNodeWithTag("overviewMoveTo").assertDoesNotExist()
            assertEquals(deckBeforeCapture, deck.text())
            assertEquals(photo, PendingPhotos.find(storage, photo.id))

            runBlocking { withContext(Dispatchers.Main) { appLock.unlock { true } } }
            compose.onNodeWithTag("overview").assertDoesNotExist()
            compose.onNodeWithTag("more").performClick()
            selectFirstPageInOverview()
            compose.onNodeWithTag("overviewMoveTo").assertExists()
            compose.onNodeWithTag("overviewDone").performClick()
            compose.waitUntil(10_000) { compose.onAllNodesWithTag("waitingPhotos").fetchSemanticsNodes().isNotEmpty() }
            compose.onNodeWithTag("captureOpen").assertExists()

            // The same restrictions still apply when only the device lock is active.
            compose.runOnIdle { deviceLocked.value = true }
            compose.onNodeWithTag("waitingPhotos").assertDoesNotExist()
            compose.onNodeWithTag("captureOpen").assertDoesNotExist()
        } finally {
            app.deleteSharedPreferences(prefsName)
        }
    }

    @Test
    fun eitherLockClosesAnOpenQuickCaptureSearchAndUnlockDoesNotRestoreIt() {
        assumeTrue("Requires notebook search bindings", SearchMathBridge.search != null)
        val repo = repository(CoreBridge.core)
        val prefsName = scratch.name + "-relock"
        val appLock = AppLockController(app.getSharedPreferences(prefsName, Context.MODE_PRIVATE), PlainAppLockRules)
        appLock.save(AppLockSettings(on = true, afterMinutes = 0, quickCapture = true))
        val deviceLocked = mutableStateOf(false)
        val access = QuickCaptureAccess(appLock) { deviceLocked.value }

        fun openFind() {
            compose.onNodeWithTag("more").performClick()
            chooseFromMore("findInNotebook")
            compose.onNodeWithTag("findField").assertExists()
        }

        fun assertFindIsLocked() {
            compose.onNodeWithTag("findBar").assertDoesNotExist()
            compose.onNodeWithTag("findField").assertDoesNotExist()
            compose.onNodeWithTag("captureOpen").assertDoesNotExist()
            compose.onNodeWithTag("more").performClick()
            compose.onNodeWithTag("findInNotebook").assertDoesNotExist()
        }

        try {
            compose.setContent { QuickCaptureFixture(repo, access) }
            awaitCaptureNotebook()
            openFind()
            compose.runOnIdle {
                appLock.left(nowMs = 1L)
                appLock.returned(nowMs = 2L)
            }
            assertFindIsLocked()
            runBlocking { withContext(Dispatchers.Main) { appLock.unlock { true } } }
            compose.onNodeWithTag("findBar").assertDoesNotExist()
            openFind()
            compose.runOnIdle { deviceLocked.value = true }
            assertFindIsLocked()
            compose.runOnIdle { deviceLocked.value = false }
            compose.onNodeWithTag("findBar").assertDoesNotExist()
            openFind()
        } finally {
            app.deleteSharedPreferences(prefsName)
        }
    }

    @Test
    fun quickCaptureShowsOneWaitingRowAndRetriesOnItsOriginalNotebookPage() {
        val repo = repository(CoreBridge.core)
        val prefsName = scratch.name + "-waiting"
        val appLock = AppLockController(app.getSharedPreferences(prefsName, Context.MODE_PRIVATE), PlainAppLockRules)
        val registry = cameraRegistry { uri, finish ->
            app.contentResolver.openOutputStream(uri)!!.use(::writePhoto)
            finish()
        }

        fun togglePageLock() {
            val thumb = compose.onNodeWithTag("pageThumb-0")
            if (compose.onAllNodesWithTag("pageThumb-0").fetchSemanticsNodes().isEmpty()) {
                compose.onNodeWithTag("togglePanel").performClick()
            }
            thumb.performTouchInput { longClick() }
            compose.onNodeWithTag("pageMenuLock").performScrollTo().performClick()
        }

        try {
            compose.setContent {
                CameraFixture(registry) { QuickCaptureFixture(repo, QuickCaptureAccess(appLock) { false }) }
            }
            awaitCaptureNotebook()
            val notebookId = repo.library.listNotebooks().single().id
            togglePageLock()
            openCamera()
            compose.waitUntil(10_000) {
                val waiting = PendingPhotos.all(storage).singleOrNull()
                waiting?.taken == true && !PendingPhotos.isAdding(waiting) &&
                    compose.onAllNodesWithTag("waitingPhoto").fetchSemanticsNodes().isNotEmpty()
            }
            val photo = PendingPhotos.all(storage).single()
            assertEquals(PendingPhotos.NOTEBOOK, photo.target)
            assertEquals(notebookId, photo.into)
            assertEquals(0, imageCount(repo.library.openNotebook(notebookId)))
            compose.onAllNodesWithTag("waitingPhoto").assertCountEquals(1)
            compose.onAllNodesWithTag("waitingPhotoTryAgain").assertCountEquals(1)
            compose.onAllNodesWithTag("waitingPhotoRemove").assertCountEquals(1)

            togglePageLock()
            compose.onNodeWithTag("waitingPhotoTryAgain").assertIsEnabled().performClick()
            compose.waitUntil(10_000) { PendingPhotos.find(storage, photo.id) == null }
            assertEquals(notebookId, repo.library.listNotebooks().single().id)
            assertEquals(1, imageCount(repo.library.openNotebook(notebookId)))
            assertFalse(File(photo.file).exists())
        } finally {
            app.deleteSharedPreferences(prefsName)
        }
    }

    @Test
    fun aDetachedWaitingPhotoOpensOnlyItsOriginalNotebookForRetry() {
        val repo = repository(CoreBridge.core)
        val folder = repo.library.createFolder("", "Photo notebooks")
        val destination = repo.library.createNotebookIn(folder.path, "Camera origin")
        val photo = keptPhoto(repo, requireNotNull(destination.notebookId))
        val prefsName = scratch.name + "-detached"
        val appLock = AppLockController(app.getSharedPreferences(prefsName, Context.MODE_PRIVATE), PlainAppLockRules)
        val opened = AtomicReference<LibraryItem?>()
        try {
            compose.setContent {
                QuickCaptureFixture(repo, QuickCaptureAccess(appLock) { false }, onOpenInApp = { opened.set(it) })
            }
            awaitCaptureNotebook()
            compose.waitUntil(10_000) { compose.onAllNodesWithTag("waitingPhoto").fetchSemanticsNodes().isNotEmpty() }
            compose.onAllNodesWithTag("waitingPhoto").assertCountEquals(1)
            compose.onNodeWithTag("waitingPhotoTryAgain").performClick()
            compose.waitUntil(10_000) { opened.get() != null }
            assertEquals(destination.path, opened.get()?.path)
            assertEquals(destination.notebookId, opened.get()?.notebookId)
            assertEquals(photo, PendingPhotos.find(storage, photo.id))
            assertEquals(2, repo.library.listNotebooks().size)
        } finally {
            app.deleteSharedPreferences(prefsName)
        }
    }

    @Test
    fun aDetachedPhotoOpensItsMovedNotebookOnlyWhenTheVaultIsOpen() {
        assumeTrue("Requires vault bindings", CoreBridge.core.isNative && EncryptionBridge.support != null)
        val repo = repository(CoreBridge.core)
        val library = repo.library
        val notebook = library.createNotebookIn("", "Camera source")
        val notebookId = requireNotNull(notebook.notebookId)
        val photo = keptPhoto(repo, notebookId)
        val folder = library.createFolder("", "Vault")
        val vault = requireNotNull(EncryptionBridge.support?.service(library))
        val password = "correct horse battery staple"
        vault.setUp(password, recoveryCode = false)
        vault.encrypt(folder.path)
        val moved = library.moveItem(notebook.path, folder.path)
        assertTrue(moved.encrypted)
        assertEquals(notebookId, moved.notebookId)
        vault.lock()
        assertThrows(Exception::class.java) { library.notebookItem(notebookId) }
        val prefsName = scratch.name + "-vault"
        val appLock = AppLockController(app.getSharedPreferences(prefsName, Context.MODE_PRIVATE), PlainAppLockRules)
        val opened = AtomicReference<LibraryItem?>()
        try {
            compose.setContent {
                QuickCaptureFixture(repo, QuickCaptureAccess(appLock) { false }, onOpenInApp = { opened.set(it) })
            }
            awaitCaptureNotebook()
            val retry = compose.onNodeWithTag("waitingPhotoTryAgain")
            compose.waitUntil(10_000) { compose.onAllNodesWithTag("waitingPhotoTryAgain").fetchSemanticsNodes().isNotEmpty() }
            retry.performClick()
            compose.waitUntil(10_000) { !PendingPhotos.isAdding(photo) }
            retry.assertIsEnabled()
            assertNull(opened.get())
            assertEquals(photo, PendingPhotos.find(storage, photo.id))

            vault.unlock(password)
            retry.performClick()
            compose.waitUntil(10_000) { opened.get() != null }
            assertEquals(moved.path, opened.get()?.path)
            assertEquals(notebookId, opened.get()?.notebookId)
            assertEquals(photo, PendingPhotos.find(storage, photo.id))
            assertTrue(File(photo.file).exists())
        } finally {
            vault.lock()
            app.deleteSharedPreferences(prefsName)
        }
    }

    @Test
    fun aFailedQuickCaptureImportClaimsThePhotoAndRetriesInTheSameNotebook() {
        val stub = StubCore()
        val lib = stub.openLibrary("capture", null)
        var failOpen = true
        var failLookup = false
        val failingLibrary = object : InkLibraryHandle by lib {
            override fun notebookItem(id: String): LibraryItem {
                check(!failLookup) { "The capture notebook is temporarily unavailable" }
                return lib.notebookItem(id)
            }

            override fun openNotebook(id: String): InkNotebookHandle {
                check(!failOpen) { "Notebook is temporarily unavailable" }
                return lib.openNotebook(id)
            }
        }
        val core = object : InkCore by stub {
            override fun openLibrary(path: String, deviceId: String?): InkLibraryHandle = failingLibrary
        }
        val repo = repository(core)
        val original = repo.library.createNotebook("Origin")
        val photo = keptPhoto(repo, original.id)
        val inbox = repo.library.createFolder("", "Inbox").path
        val makeNotebook = { repo.library.createNotebookIn(inbox, "Captured photo") }

        val error = assertThrows(IllegalStateException::class.java) {
            PhotoCapture.addWaitingPhoto(storage, repo, photo, makeNotebook)
        }
        assertEquals("Notebook is temporarily unavailable", error.message)
        val claimed = PendingPhotos.find(storage, photo.id)!!
        val created = repo.library.listFolder(inbox, SortOrder.Default).single()
        assertEquals(PendingPhotos.CAPTURE, claimed.target)
        assertEquals(created.notebookId, claimed.captureNotebookId)
        assertNull(claimed.into)
        assertTrue(File(claimed.file).exists())

        failOpen = false
        failLookup = true
        assertThrows(IllegalStateException::class.java) {
            PhotoCapture.addWaitingPhoto(storage, repo, claimed, makeNotebook)
        }
        assertEquals(claimed, PendingPhotos.find(storage, photo.id))
        assertEquals(listOf(created.path), repo.library.listFolder(inbox, SortOrder.Default).map { it.path })
        failLookup = false
        val movedFolder = repo.library.createFolder("", "Moved captures")
        val renamed = repo.library.renameItem(created.path, "Renamed photo notebook")
        val moved = repo.library.moveItem(renamed.path, movedFolder.path)
        assertEquals(created.notebookId, moved.notebookId)
        val replacement = makeNotebook()
        assertEquals(created.path, replacement.path)
        val saved = PhotoCapture.addWaitingPhoto(storage, repo, claimed, makeNotebook)
        assertEquals(moved.path, saved.path)
        assertEquals(created.notebookId, saved.notebookId)
        assertEquals(listOf(created.path), repo.library.listFolder(inbox, SortOrder.Default).map { it.path })
        assertEquals(1, imageCount(repo.library.openNotebook(saved.notebookId!!)))
        assertEquals(0, imageCount(repo.library.openNotebook(replacement.notebookId!!)))
        assertNull(PendingPhotos.find(storage, claimed.id))
        assertFalse(File(claimed.file).exists())
    }

    @Test
    fun aLegacyPathClaimNeverUsesTheNotebookNowAtThatPath() {
        val repo = repository()
        val inbox = repo.library.createFolder("", "Inbox").path
        val original = repo.library.createNotebookIn(inbox, "Capture")
        val photo = keptPhoto(repo, requireNotNull(original.notebookId))
        val legacy = PendingPhotos.setInto(storage, photo, original.path, target = PendingPhotos.CAPTURE)
        val moved = repo.library.renameItem(original.path, "Old capture")
        val replacement = repo.library.createNotebookIn(inbox, "Capture")
        assertEquals(original.path, replacement.path)

        assertThrows(IllegalStateException::class.java) {
            PhotoCapture.addWaitingPhoto(storage, repo, legacy) { throw AssertionError("An ambiguous claim created another notebook") }
        }
        assertEquals(legacy, PendingPhotos.find(storage, legacy.id))
        assertTrue(File(legacy.file).exists())
        assertEquals(0, imageCount(repo.library.openNotebook(moved.notebookId!!)))
        assertEquals(0, imageCount(repo.library.openNotebook(replacement.notebookId!!)))
    }

    @Test
    fun appLockClosesThePreviewOfAClaimedInboxPhoto() {
        val repo = repository(CoreBridge.core)
        val destination = repo.library.createNotebookIn("", "Existing photo notebook")
        val notebookId = requireNotNull(destination.notebookId)
        val waiting = keptPhoto(repo, notebookId)
        PendingPhotos.claimCapture(storage, waiting, notebookId)
        val prefsName = scratch.name + "-preview-lock"
        val appLock = AppLockController(app.getSharedPreferences(prefsName, Context.MODE_PRIVATE), PlainAppLockRules)
        appLock.save(AppLockSettings(on = true, afterMinutes = 0, quickCapture = true))
        try {
            compose.setContent { QuickCaptureFixture(repo, QuickCaptureAccess(appLock) { false }) }
            awaitCaptureNotebook()
            val capture = repo.library.listNotebooks().single { it.id != notebookId }
            compose.waitUntil(10_000) { compose.onAllNodesWithTag("waitingPhotoTryAgain").fetchSemanticsNodes().isNotEmpty() }
            compose.onNodeWithTag("waitingPhotoTryAgain").performClick()
            compose.waitUntil(10_000) {
                PendingPhotos.find(storage, waiting.id) == null &&
                    compose.onAllNodesWithText(destination.name).fetchSemanticsNodes().isNotEmpty()
            }
            assertEquals(1, imageCount(repo.library.openNotebook(notebookId)))

            compose.runOnIdle {
                appLock.left(nowMs = 1L)
                appLock.returned(nowMs = 2L)
            }
            compose.onAllNodesWithText(destination.name).assertCountEquals(0)
            assertTrue(compose.onAllNodesWithText(capture.title).fetchSemanticsNodes().isNotEmpty())
            compose.onNodeWithTag("waitingPhotos").assertDoesNotExist()
            compose.onNodeWithTag("captureOpen").assertDoesNotExist()
            runBlocking { withContext(Dispatchers.Main) { appLock.unlock { true } } }
            compose.onAllNodesWithText(destination.name).assertCountEquals(0)
        } finally {
            app.deleteSharedPreferences(prefsName)
        }
    }

    @Test
    fun aRestoredResultCannotAddThePhotoToADifferentNotebook() = runBlocking {
        val repo = repository()
        val original = repo.library.createNotebook("Camera origin")
        val different = repo.library.createNotebook("Startup notebook")
        val kept = keptPhoto(repo, original.id)
        withContext(Dispatchers.Main) {
            suspend fun addTo(notebookId: String, photo: PendingPhotos.Photo = kept): Boolean {
                val editor = repo.openEditor(notebookId)
                try {
                    val screen = CanvasScreenState(CanvasController(editor)).apply { viewW = 400f; viewH = 500f }
                    return addPendingPhoto(storage, screen, repo.libraryRoot, photo)
                } finally {
                    editor.close()
                }
            }
            assertFalse(addTo(different.id))
            assertEquals(0, imageCount(repo.library.openNotebook(different.id)))
            assertNotNull(PendingPhotos.find(storage, kept.id))
            assertFalse(addTo(original.id, kept.copy(target = PendingPhotos.CAPTURE)))
            assertEquals(0, imageCount(repo.library.openNotebook(original.id)))
            assertNotNull(PendingPhotos.find(storage, kept.id))
            assertTrue(addTo(original.id))
            assertEquals(1, imageCount(repo.library.openNotebook(original.id)))
            assertNull(PendingPhotos.find(storage, kept.id))
        }
    }

    @Test
    fun tryingAgainDisablesRetryAndRemoveUntilTheImportFinishes() {
        val repo = repository()
        val photo = keptPhoto(repo, repo.library.createNotebook("Import in progress").id)
        val entered = AtomicInteger()
        val release = CompletableDeferred<Unit>()
        compose.setContent {
            LumenTestTheme {
                WaitingPhotosLines(listOf(photo), onTryAgain = {
                    entered.incrementAndGet()
                    release.await()
                }, onRemove = { error("the photo was not removed") })
            }
        }

        val retry = compose.onNodeWithTag("waitingPhotoTryAgain")
        val remove = compose.onNodeWithTag("waitingPhotoRemove")
        try {
            retry.assertIsEnabled().performClick()
            compose.waitUntil(10_000) { entered.get() == 1 }
            retry.assertIsNotEnabled()
            remove.assertIsNotEnabled()
            assertEquals(1, entered.get())
        } finally {
            release.complete(Unit)
        }
        retry.assertIsEnabled()
        remove.assertIsEnabled()
    }

    @Test
    fun aCoverDismissesTheRemoveDialogAndUnlockingDoesNotReopenIt() {
        val covered = mutableStateOf(false)
        val repo = repository()
        val photo = keptPhoto(repo, repo.library.createNotebook("Covered").id)
        compose.setContent {
            LumenTestTheme {
                LockCover(covered.value, onRetry = {}) {
                    WaitingPhotosLines(listOf(photo), onTryAgain = {}, onRemove = { error("the photo was not removed") })
                }
            }
        }
        compose.onNodeWithTag("waitingPhotoRemove").performClick()
        compose.onNodeWithTag("waitingPhotoRemoveConfirm").assertExists()
        compose.runOnIdle { covered.value = true }
        compose.onNodeWithTag("notebookLockCover").assertExists()
        compose.onNodeWithTag("waitingPhotoRemoveConfirm").assertDoesNotExist()
        compose.runOnIdle { covered.value = false }
        compose.onNodeWithTag("waitingPhotoRemove").assertExists()
        compose.onNodeWithTag("waitingPhotoRemoveConfirm").assertDoesNotExist()
    }
}
