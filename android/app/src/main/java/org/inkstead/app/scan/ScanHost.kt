// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.scan

import android.Manifest
import android.app.Activity
import android.content.pm.PackageManager
import android.net.Uri
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.IntentSenderRequest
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
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import kotlinx.coroutines.Dispatchers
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
import org.inkstead.app.workspace.findActivity
import java.io.File
import java.text.DateFormat
import java.util.Date
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle

/**
 * Scanning (flow 10) over the whole app: [content] can start a scan through [LocalScan], and the
 * scan's screens cover it until the pages are saved or thrown away. The system scanner runs as its
 * own activity; without one, Inkstead's camera screen stands in.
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
    var flow by ActiveScan.flow
    var form by ActiveScan.form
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
        flow?.clear()
        flow = null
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
        when {
            !hasCamera(context) -> f.screen = ScanScreen.Denied
            context.checkSelfPermission(Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED -> f.screen = ScanScreen.Camera
            // C2 (Ali 2026-11-27): say what the camera is for once, before the system asks.
            !ScanStart.shown(context) -> f.screen = ScanScreen.Start
            else -> askPermission()
        }
    }

    val permission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        val f = flow ?: return@rememberLauncherForActivityResult
        f.screen = if (granted) ScanScreen.Camera else ScanScreen.Denied
    }

    /** The system scanner failed: Inkstead's own camera from now on in this scan, and a word why. */
    fun ownCamera(f: ScanFlow) {
        if (flow !== f) return
        val first = f.system
        f.system = false
        if (first) show(uiResources.getString(R.string.scan_scanner_fallback))
        openCamera(f) { permission.launch(Manifest.permission.CAMERA) }
    }

    // The system scanner's result: its pages join the scan (or replace the page being retaken). A
    // cancel with nothing scanned is the person's, unless the scanner's module is still missing.
    val scanner = rememberLauncherForActivityResult(ActivityResultContracts.StartIntentSenderForResult()) { result ->
        val f = flow ?: return@rememberLauncherForActivityResult
        val uris = if (result.resultCode == Activity.RESULT_OK) runCatching { SystemScanners.platform?.pages(result.data) }.getOrNull().orEmpty() else emptyList()
        fun next(step: ScannerFallback.Next) {
            when (step) {
                ScannerFallback.Next.UsePages -> scope.launch {
                    val pages = withContext(Dispatchers.IO) { f.importPhotos(context, uris) }
                    val retaken = f.retake
                    f.add(pages)
                    f.screen = ScanScreen.Review
                    if (retaken >= 0 && pages.isNotEmpty()) show(uiResources.getString(R.string.scan_page_retaken, retaken + 1))
                }
                ScannerFallback.Next.Cancelled -> {
                    f.retake = -1
                    if (f.pages.isEmpty()) end() else f.screen = ScanScreen.Review
                }
                ScannerFallback.Next.OwnCamera -> ownCamera(f)
            }
        }
        val system = SystemScanners.platform
        val activity = context.findActivity()
        if (result.resultCode == Activity.RESULT_CANCELED && uris.isEmpty() && system != null && activity != null) {
            system.moduleReady(activity) { ready -> next(ScannerFallback.afterResult(result.resultCode, 0, ready)) }
        } else {
            next(ScannerFallback.afterResult(result.resultCode, uris.size, null))
        }
    }

    /** Pages from the system scanner, or Inkstead's camera where there is none or it can't start. */
    fun capture(f: ScanFlow, pageLimit: Int) {
        val system = SystemScanners.platform
        val activity = context.findActivity()
        if (f.system && system != null && activity != null) {
            f.screen = ScanScreen.Scanner
            system.prepare(activity, pageLimit, ready = { sender ->
                runCatching { scanner.launch(IntentSenderRequest.Builder(sender).build()) }.onFailure { ownCamera(f) }
            }, unavailable = {
                if (ScannerFallback.afterStartFailure() == ScannerFallback.Next.OwnCamera) ownCamera(f)
            })
        } else {
            f.system = false
            openCamera(f) { permission.launch(Manifest.permission.CAMERA) }
        }
    }

    // "Import a photo or PDF instead": pictures become pages of the scan; a PDF goes into the library.
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.OpenMultipleDocuments()) { uris ->
        val f = flow ?: return@rememberLauncherForActivityResult
        if (uris.isEmpty()) return@rememberLauncherForActivityResult
        scope.launch {
            val (pdfs, pictures) = uris.partition { context.contentResolver.getType(it) == "application/pdf" }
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
            if (pages.isNotEmpty()) {
                f.add(pages)
                f.screen = ScanScreen.Review
            } else if (imported.isNotEmpty()) {
                end()
                openItem(imported.first())
            }
        }
    }

    val docSettings = org.inkstead.app.ui.LocalAppSettings.current?.documents
    val launcher = remember(docSettings) {
        ScanLauncher { origin, notebook ->
            val dir = File(context.cacheDir, "scan/${System.currentTimeMillis()}")
            val mode = ScanCapturePrefs.load(context)
            val system = mode == ScanCaptureMode.Automatic && SystemScanners.platform != null && !ScanSamples.ownCamera
            val f = ScanFlow(origin, dir, notebook, system, initialCaptureMode = mode)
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
                capture(f, 0)
            }
        }
    }

    // Debug builds and UI tests: start in Review with sample pictures.
    LaunchedEffect(Unit) {
        val samples = ScanSamples.take() ?: return@LaunchedEffect
        val f = ScanFlow(ScanOrigin.Library(folderNow()), File(context.cacheDir, "scan/samples-${System.currentTimeMillis()}"), null, system = false)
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
        val f = flow
        if (f != null) {
            Box(Modifier.fillMaxSize().pointerInput(Unit) { detectTapGestures { } })
            val count = f.pages.size
            fun close() {
                if (f.pages.isEmpty()) end() else f.discardOpen = true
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
                    onToast = ::show,
                    onCaptureModeChanged = { mode ->
                        if (mode == ScanCaptureMode.Automatic && SystemScanners.platform != null && !ScanSamples.ownCamera) {
                            f.system = true
                            capture(f, if (f.retake >= 0) 1 else 0)
                        }
                    },
                )
                ScanScreen.Start -> ScanStartScreen(
                    onContinue = {
                        ScanStart.markShown(context)
                        permission.launch(Manifest.permission.CAMERA)
                    },
                    onImport = { picker.launch(arrayOf("image/*", "application/pdf")) },
                    onClose = { if (f.pages.isEmpty()) end() else f.screen = ScanScreen.Review },
                )
                ScanScreen.Denied -> ScanDeniedScreen(
                    noCamera = !hasCamera(context),
                    onGranted = { f.screen = ScanScreen.Camera },
                    onImport = { picker.launch(arrayOf("image/*", "application/pdf")) },
                    onClose = { if (f.pages.isEmpty()) end() else f.screen = ScanScreen.Review },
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
                            capture(f, 0)
                        },
                        onSave = { f.saveOpen = true },
                        onRetake = {
                            f.retake = f.selected
                            capture(f, 1)
                        },
                        onToast = { show(it) },
                        onUndoToast = { text, undo -> show(text, undoLabel to { undo(); toast = null; toastAction = null }) },
                        toastAction = toastAction,
                    )
                }
            }
            if (f.screen == ScanScreen.Camera && toast != null) {
                Box(Modifier.fillMaxSize(), contentAlignment = Alignment.BottomCenter) { ScanToast(toast.orEmpty()) }
            }
            if (f.saveOpen) {
                fun performSave(chosen: SaveForm) {
                    f.saveError = null
                    f.saving = true
                    scope.launch {
                        val result = withContext(Dispatchers.IO) { runCatching { ScanSaver.save(context, repository.library, f, chosen) } }
                        f.saving = false
                        result.onSuccess {
                            f.saveError = null
                            f.saveOpen = false
                            saved(f, it)
                        }.onFailure {
                            f.saveError = failedText
                        }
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
            if (f.discardOpen && org.inkstead.app.ui.currentWidthClass().isCompact) {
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
private object ActiveScan {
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
