// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.scan

import android.Manifest
import android.content.pm.PackageManager
import android.net.Uri
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
import kotlinx.coroutines.asCoroutineDispatcher
import kotlinx.coroutines.flow.conflate
import androidx.compose.runtime.snapshotFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.capture.PendingPhotos
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkTokens.Motion
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.ink.EditorController
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.LibraryPaths
import org.inkstead.app.ui.folderLabel
import org.inkstead.app.ui.isolate
import org.inkstead.app.ui.sync.hasCamera
import java.io.File
import java.text.DateFormat
import java.util.Date
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle

/**
 * Scanning (flow 10) over the whole app: [content] can start a scan through [LocalScan], and the
 * scan's screens cover it until the pages are saved or thrown away. Pages come from Inkstead's own
 * camera screen: the app carries no Google Play services, so there is no system document scanner.
 */
@OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
@Composable
fun ScanHost(
    repository: InkRepository,
    currentFolder: () -> String,
    /** Opens a saved PDF in the reader. */
    openDocument: (String) -> Unit,
    /** Opens a library item (a new notebook, a note, an imported PDF). */
    openItem: (LibraryItem) -> Unit,
    /** Opens a note by path. */
    openNote: (String) -> Unit,
    message: (String) -> Unit,
    content: @Composable () -> Unit,
) {
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    val scope = rememberCoroutineScope()
    // The scan lives as long as the app: turning the tablet or a font change keeps its pages.
    val smartScan = org.inkstead.app.lumen.scan.lumenScan()
    val library = repository.libraryRoot
    val root = remember(smartScan, library) {
        if (smartScan) ScanDraft.root(context.noBackupFilesDir, library) else File(context.cacheDir, "scan")
    }
    val session = remember(root) { ActiveScan.forRoot(root) }
    var flow by session.flow
    var form by session.form
    var toast by remember { mutableStateOf<String?>(null) }
    // The toast's Undo (flow 10): it stays longer while it has one.
    var toastAction by remember { mutableStateOf<Pair<String, () -> Unit>?>(null) }
    var toastSerial by remember { mutableIntStateOf(0) }
    val undoLabel = stringResource(R.string.undo)
    val folderNow by rememberUpdatedState(currentFolder)
    fun show(text: String, action: Pair<String, () -> Unit>? = null) {
        toast = text
        toastAction = action
        toastSerial++
    }
    LaunchedEffect(toastSerial) {
        if (toast != null) {
            kotlinx.coroutines.delay(Motion.toastHold.toLong() * if (toastAction != null) 3 else 1)
            toast = null
            toastAction = null
        }
    }

    fun end() {
        val completed = flow
        flow = null
        if (completed != null) PendingPhotos.cameraIo.execute { completed.clear() }
    }

    /** The scan was saved, or the person discarded it: the camera shots its pages came from go too. */
    fun forgetShots(f: ScanFlow) {
        val session = f.dir.name
        val app = context.applicationContext
        PendingPhotos.cameraIo.execute { runCatching { PendingPhotos.doneFor(app, PendingPhotos.SCAN, session) } }
    }

    val failedText = stringResource(R.string.scan_save_failed)
    val defaultName = stringResource(R.string.scan_default_name, DateFormat.getDateInstance(DateFormat.LONG).format(Date()))

    fun openCamera(f: ScanFlow, askPermission: () -> Unit) {
        f.unavailable = false
        when {
            !hasCamera(context) -> f.screen = ScanScreen.Denied
            context.checkSelfPermission(Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED -> f.screen = ScanScreen.Camera
            // C2 (Ali 2026-11-27): say what the camera is for once, before the system asks.
            f.smartScan && ScanStart.refused(context) -> f.screen = ScanScreen.Denied
            f.smartScan || !ScanStart.shown(context) -> f.screen = ScanScreen.Start
            else -> askPermission()
        }
    }

    val permission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        val f = flow ?: return@rememberLauncherForActivityResult
        if (f.smartScan) ScanStart.markRefused(context, !granted)
        f.screen = if (granted) ScanScreen.Camera else ScanScreen.Denied
    }

    /** Pages from Inkstead's own camera (CameraX); there is no system scanner (PLT-03, no Play services). */
    fun capture(f: ScanFlow) {
        openCamera(f) { permission.launch(Manifest.permission.CAMERA) }
    }

    // "Import a photo or PDF instead": pictures become pages of the scan; a PDF goes into the library.
    fun importFiles(uris: List<android.net.Uri>) {
        val f = flow ?: return
        if (uris.isEmpty()) return
        scope.launch {
            val (pdfs, pictures) = withContext(Dispatchers.IO) {
                uris.partition { runCatching { context.contentResolver.getType(it) }.getOrNull() == "application/pdf" }
            }
            val pages = withContext(Dispatchers.IO) { f.importPhotos(context, pictures) }
            val folder = folderOf(f.origin)
            val imported = withContext(Dispatchers.IO) {
                pdfs.mapNotNull { uri ->
                    runCatching {
                        val dir = File(context.cacheDir, "pick").apply { deleteRecursively(); mkdirs() }
                        val file = org.inkstead.app.workspace.copyToFile(context, uri, dir, 0)
                        repository.library.importFile(file.path, folder).also { dir.deleteRecursively() }
                    }.getOrNull()
                }
            }
            if (imported.isNotEmpty()) repository.changed()
            if (flow !== f) return@launch
            if (pages.isNotEmpty()) {
                f.add(pages)
                f.screen = ScanScreen.Review
            } else if (imported.isNotEmpty() && f.smartScan && f.pages.isNotEmpty()) {
                f.retake = -1
                f.screen = ScanScreen.Review
                show(uiResources.getString(R.string.scan_saved_in, isolate(folderLabel(context, folder))))
            } else if (imported.isNotEmpty()) {
                end()
                openItem(imported.first())
            } else if (f.smartScan) {
                show(uiResources.getString(R.string.scan_capture_failed))
            }
        }
    }

    val picker = rememberLauncherForActivityResult(ActivityResultContracts.OpenMultipleDocuments(), ::importFiles)
    val photos = rememberLauncherForActivityResult(ActivityResultContracts.PickMultipleVisualMedia(), ::importFiles)

    val docSettings = org.inkstead.app.ui.LocalAppSettings.current?.documents
    // Queue metadata, shot associations and final removal on the same executor. Once the last
    // page is discarded, a delayed write must never recreate its directory.
    LaunchedEffect(flow) {
        val active = flow ?: return@LaunchedEffect
        if (!active.smartScan || active.dir.parentFile != root) return@LaunchedEffect
        snapshotFlow { ScanDraft(active.pages, active.selected) }.conflate().collect { draft ->
            val saved = withContext(ActiveScan.disk) { runCatching { draft.write(active.dir) }.isSuccess }
            if (!saved && flow === active) show(failedText)
        }
    }

    val launcher = remember(docSettings, smartScan, root) {
        ScanLauncher { origin, notebook ->
            val dir = File(root, if (smartScan) java.util.UUID.randomUUID().toString() else System.currentTimeMillis().toString())
            val f = ScanFlow(origin, dir, notebook, smartScan)
            form = SaveForm(
                destination = if (origin is ScanOrigin.Notebook) ScanDestination.NotebookPages else ScanDestination.Pdf,
                name = defaultName,
                folder = folderOf(origin),
                recognize = OcrBridge.available,
                languages = docSettings?.recognitionLanguages.orEmpty(),
            )
            flow = f
            val samples = ScanSamples.takeNext()
            if (samples != null) {
                // Debug builds and UI tests: the sample pictures stand in for the camera.
                scope.launch {
                    f.add(withContext(Dispatchers.IO) { f.importPhotos(context, samples.map { Uri.fromFile(it) }) })
                    f.screen = ScanScreen.Review
                }
            } else {
                capture(f)
            }
        }
    }

    // Debug builds and UI tests: start in Review with sample pictures.
    LaunchedEffect(root) {
        val samples = ScanSamples.take()
        if (samples == null) {
            if (smartScan && flow == null) {
                val restored = withContext(ActiveScan.disk) {
                    root.listFiles().orEmpty().filter { it.isDirectory }
                        .sortedByDescending { it.lastModified() }.firstNotNullOfOrNull { ScanDraft.restore(it) }
                }
                if (flow == null && restored != null) {
                    // A notebook editor may no longer be open. Review first and let the user
                    // choose where to save rather than silently writing to another notebook.
                    form = SaveForm(ScanDestination.Pdf, defaultName, "", recognize = OcrBridge.available,
                        languages = docSettings?.recognitionLanguages.orEmpty())
                    flow = restored
                }
            }
            return@LaunchedEffect
        }
        val f = ScanFlow(ScanOrigin.Library(folderNow()), File(context.cacheDir, "scan/samples-${System.currentTimeMillis()}"), null, smartScan)
        form = SaveForm(ScanDestination.Pdf, defaultName, folderNow(), recognize = OcrBridge.available)
        val pages = withContext(Dispatchers.IO) { f.importPhotos(context, samples.map { Uri.fromFile(it) }) }
        f.add(pages)
        f.screen = ScanScreen.Review
        flow = f
    }

    /** "2 pages added to Physics lab. Recognizing text on 2 pages": the notebook editor has no progress bar. */
    fun withReading(text: String, reading: Boolean, pages: Int): String =
        if (reading && pages > 0) text + ". " + context.resources.getQuantityString(R.plurals.scan_recognizing_pages, pages, pages) else text

    /** Shows [text] over the notebook's editor; on the snackbar when no editor shows it soon. */
    fun toEditor(notebookPath: String, text: String) {
        val notice = org.inkstead.app.editor.EditorNotices.post(notebookPath, text)
        scope.launch {
            kotlinx.coroutines.delay(EDITOR_NOTICE_WAIT_MS)
            org.inkstead.app.editor.EditorNotices.take(notice)?.let(message)
        }
    }

    fun saved(f: ScanFlow, result: ScanSaved) {
        forgetShots(f)
        repository.changed()
        end()
        when (result) {
            is ScanSaved.Pdf -> {
                ScanResults.put(
                    result.item.path,
                    uiResources.getString(R.string.scan_saved_pdf, isolate(folderLabel(context, result.folder)), isolate(LibraryPaths.fileName(result.item.path))),
                    result.recognize,
                    result.languages,
                )
                openDocument(result.item.path)
            }
            is ScanSaved.NewNotebook -> {
                openItem(result.item)
                val created = uiResources.getString(R.string.scan_notebook_created, isolate(result.item.name), isolate(folderLabel(context, result.folder)))
                toEditor(result.item.path, withReading(created, result.recognize, result.count))
            }
            is ScanSaved.Pages -> {
                f.notebook?.let { ScanSaver.showInserted(it, result.firstPageId) }
                val added = context.resources.getQuantityString(R.plurals.scan_pages_added, result.count, result.count, isolate(result.notebookTitle))
                toEditor(result.notebookPath, withReading(added, result.recognize, result.count))
            }
            is ScanSaved.Attached -> {
                openNote(result.notePath)
                message(uiResources.getString(R.string.scan_attached, isolate(LibraryPaths.stem(result.notePath))))
                if (result.recognize) {
                    ScanOcr.start(repository.library, result.pdf.path, 0, OcrBridge.languages(org.inkstead.app.recognize.HandwritingReaders.preferredLanguages(), result.languages))
                }
            }
        }
    }

    Box(Modifier.fillMaxSize()) {
        // While a scan is open, the app under it is out of reach of touch and TalkBack.
        Box(if (flow != null) Modifier.fillMaxSize().clearAndSetSemantics {} else Modifier.fillMaxSize()) {
            CompositionLocalProvider(LocalScan provides launcher) { content() }
        }
        // An app lock must release the sensor even if the activity remains resumed underneath it.
        val locked = org.inkstead.app.design.LocalAppLocked.current
        val f = flow?.takeUnless { locked && it.smartScan }
        if (f != null) {
            Box(Modifier.fillMaxSize().pointerInput(Unit) { detectTapGestures { } })
            val count = f.pages.size
            fun close() {
                if (f.pages.isEmpty()) {
                    if (f.smartScan) forgetShots(f)
                    end()
                } else f.discardOpen = true
            }
            BackHandler {
                when {
                    f.saving -> Unit
                    f.saveOpen -> f.saveOpen = false
                    f.draft != null -> f.draft = null
                    f.screen == ScanScreen.Camera && (f.retake >= 0 || f.pages.isNotEmpty()) -> {
                        f.retake = -1
                        f.screen = ScanScreen.Review
                    }
                    else -> close()
                }
            }
            when (f.screen) {
                ScanScreen.Scanner -> Box(Modifier.fillMaxSize().background(LocalInkColors.current.scrim).testTag("scanWaiting"), contentAlignment = Alignment.Center) {
                    androidx.compose.foundation.layout.Column(horizontalAlignment = Alignment.CenterHorizontally) {
                        CircularProgressIndicator()
                        Text(
                            stringResource(R.string.scan_scanner_waiting),
                            // On the scrim: the dark set's words.
                            color = org.inkstead.app.design.InkTokens.Theme.DARK.colors.onSurface,
                            modifier = Modifier.padding(top = org.inkstead.app.design.InkTokens.Spacing.s4),
                        )
                    }
                }
                ScanScreen.Camera -> ScanCameraScreen(
                    flow = f,
                    library = repository.libraryRoot,
                    isCameraOpen = { flow === f && f.screen == ScanScreen.Camera },
                    onClose = {
                        if (f.retake >= 0) {
                            f.retake = -1
                            f.screen = ScanScreen.Review
                        } else {
                            close()
                        }
                    },
                    onReview = {
                        f.retake = -1
                        f.screen = ScanScreen.Review
                    },
                    onDenied = { f.screen = ScanScreen.Denied },
                    onUnavailable = {
                        f.unavailable = true
                        f.screen = ScanScreen.Denied
                    },
                    onToast = ::show,
                )
                ScanScreen.Start -> ScanStartScreen(
                    onContinue = {
                        if (!f.smartScan) ScanStart.markShown(context)
                        permission.launch(Manifest.permission.CAMERA)
                    },
                    onImport = { picker.launch(arrayOf("image/*", "application/pdf")) },
                    onClose = {
                        f.retake = -1
                        if (f.pages.isEmpty()) close() else f.screen = ScanScreen.Review
                    },
                )
                ScanScreen.Denied -> ScanDeniedScreen(
                    noCamera = !hasCamera(context),
                    unavailable = f.unavailable,
                    onPhotos = {
                        photos.launch(androidx.activity.result.PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))
                    },
                    onGranted = {
                        if (f.smartScan) ScanStart.markRefused(context, false)
                        f.screen = ScanScreen.Camera
                    },
                    onImport = { picker.launch(arrayOf("image/*", "application/pdf")) },
                    onClose = {
                        f.retake = -1
                        if (f.pages.isEmpty()) close() else f.screen = ScanScreen.Review
                    },
                )
                ScanScreen.Review -> {
                    // C8 (Ali 2026-11-27): "4 pages" only; where it goes is Save's to say, so the line never goes stale.
                    val subtitle = pluralStringResource(R.plurals.scan_pages, count, count)
                    ScanReviewScreen(
                        flow = f,
                        subtitle = subtitle,
                        toast = toast,
                        onClose = ::close,
                        onAddPages = {
                            f.retake = -1
                            capture(f)
                        },
                        onSave = { f.saveOpen = true },
                        onRetake = {
                            f.retake = f.selected
                            capture(f)
                        },
                        onToast = { show(it) },
                        onUndoToast = { text, undo -> show(text, undoLabel to { undo(); toast = null; toastAction = null }) },
                        toastAction = toastAction,
                    )
                }
            }
            if ((f.screen == ScanScreen.Camera || (f.smartScan && f.screen == ScanScreen.Denied)) && toast != null) {
                Box(Modifier.fillMaxSize().padding(bottom = if (f.smartScan && f.screen == ScanScreen.Camera) 200.dp else 0.dp), contentAlignment = Alignment.BottomCenter) {
                    ScanToast(toast.orEmpty())
                }
            }
            if (f.saveOpen) {
                fun finishSave(result: Result<ScanSaved>) {
                    f.saving = false
                    f.saveWork = null
                    result.onSuccess {
                        f.saveError = null
                        f.saveOpen = false
                        saved(f, it)
                    }.onFailure { f.saveError = failedText }
                }
                // A rotation may cancel this composition while the core is writing. The new
                // activity observes the same job and never submits the document a second time.
                LaunchedEffect(f.saveWork) {
                    val work = f.saveWork ?: return@LaunchedEffect
                    val result = work.await()
                    if (flow === f && f.saveWork === work) finishSave(result)
                }
                fun performSave(chosen: SaveForm) {
                    if (f.saving) return
                    f.saveError = null
                    f.saving = true
                    val app = context.applicationContext
                    if (f.smartScan) {
                        f.saveWork = ActiveScan.saves.async {
                            runCatching { ScanSaver.save(app, repository.library, f, chosen) }
                        }
                    } else scope.launch {
                        finishSave(withContext(Dispatchers.IO) { runCatching { ScanSaver.save(app, repository.library, f, chosen) } })
                    }
                }
                ScanSaveSheet(
                    repository = repository,
                    flow = f,
                    form = form,
                    onForm = {
                        f.saveError = null
                        form = it
                    },
                    onCancel = {
                        f.saveError = null
                        f.saveOpen = false
                    },
                    onSave = { performSave(form) },
                    saveError = f.saveError,
                    onRetryInFolder = { newFolder ->
                        val updated = form.copy(folder = newFolder)
                        form = updated
                        performSave(updated)
                    },
                )
            }
            // C7 (Ali 2026-11-27): a sheet on phones with Discard first, a dialog on tablets.
            if (f.discardOpen && org.inkstead.app.lumen.scan.lumenScan()) {
                org.inkstead.app.lumen.scan.DiscardScan(
                    count = count,
                    onKeep = { f.discardOpen = false },
                    onDiscard = {
                        f.discardOpen = false
                        forgetShots(f)
                        end()
                    },
                )
            } else if (f.discardOpen && org.inkstead.app.ui.currentWidthClass().isCompact) {
                org.inkstead.app.design.InkBottomSheet(onDismissRequest = { f.discardOpen = false }, modifier = Modifier.testTag("scanDiscardDialog")) {
                    androidx.compose.foundation.layout.Column(
                        verticalArrangement = androidx.compose.foundation.layout.Arrangement.spacedBy(org.inkstead.app.design.InkTokens.Spacing.s3),
                        modifier = Modifier.padding(horizontal = org.inkstead.app.design.InkTokens.Spacing.s6).padding(bottom = org.inkstead.app.design.InkTokens.Spacing.s6),
                    ) {
                        Text(
                            pluralStringResource(R.plurals.scan_discard_title, count, count),
                            style = androidx.compose.material3.MaterialTheme.typography.titleLarge,
                            color = org.inkstead.app.design.LocalInkColors.current.onSurface,
                        )
                        Text(
                            stringResource(R.string.scan_discard_body),
                            style = androidx.compose.material3.MaterialTheme.typography.bodyMedium,
                            color = org.inkstead.app.design.LocalInkColors.current.onSurfaceMuted,
                        )
                        InkButton(stringResource(R.string.scan_discard), {
                            f.discardOpen = false
                            forgetShots(f)
                            end()
                        }, style = InkButtonStyle.Danger, modifier = Modifier.fillMaxWidth().testTag("scanDiscardConfirm"))
                        InkButton(stringResource(R.string.scan_keep), { f.discardOpen = false }, style = InkButtonStyle.Secondary, modifier = Modifier.fillMaxWidth())
                    }
                }
            } else if (f.discardOpen) {
                InkAlertDialog(
                    onDismissRequest = { f.discardOpen = false },
                    modifier = Modifier.testTag("scanDiscardDialog"),
                    title = { Text(pluralStringResource(R.plurals.scan_discard_title, count, count)) },
                    text = { Text(stringResource(R.string.scan_discard_body)) },
                    confirmButton = {
                        InkButton(stringResource(R.string.scan_discard), {
                            f.discardOpen = false
                            forgetShots(f)
                            end()
                        }, style = InkButtonStyle.QuietDanger, modifier = Modifier.testTag("scanDiscardConfirm"))
                    },
                    dismissButton = {
                        InkButton(stringResource(R.string.scan_keep), { f.discardOpen = false }, style = InkButtonStyle.Quiet)
                    },
                )
            }
        }
    }
}

/** How long a message waits for the notebook's editor to show it before it goes to the snackbar. */
private const val EDITOR_NOTICE_WAIT_MS = 3_000L

/** The scan under way and its save form, kept across activity restarts in the same process. */
private class ActiveScan {
    companion object {
        val disk = PendingPhotos.cameraIo.asCoroutineDispatcher()
        val saves = CoroutineScope(SupervisorJob() + Dispatchers.IO)
        private var current: Pair<File, ActiveScan>? = null

        fun forRoot(root: File): ActiveScan {
            current?.takeIf { it.first == root }?.let { return it.second }
            return ActiveScan().also { current = root to it }
        }
    }

    val flow = mutableStateOf<ScanFlow?>(null)
    val form = mutableStateOf(SaveForm(ScanDestination.Pdf, "", "", recognize = false))
}

/** The folder a scan saves into first: the library's open folder, or the notebook's. */
private fun folderOf(origin: ScanOrigin): String = when (origin) {
    is ScanOrigin.Library -> origin.folder
    is ScanOrigin.Notebook -> LibraryPaths.parentOf(origin.path)
}

/**
 * What the reader shows when it opens a scan that was just saved (Result A1): "Saved to School as
 * Lab 4 worksheet.pdf", and whether to recognize its text right away.
 */
object ScanResults {
    data class Pending(val message: String, val recognize: Boolean, val languages: List<String> = emptyList())

    private val pending = HashMap<String, Pending>()

    fun put(path: String, message: String, recognize: Boolean, languages: List<String> = emptyList()) =
        synchronized(pending) { pending[path] = Pending(message, recognize, languages) }

    fun take(path: String): Pending? = synchronized(pending) { pending.remove(path) }
}
