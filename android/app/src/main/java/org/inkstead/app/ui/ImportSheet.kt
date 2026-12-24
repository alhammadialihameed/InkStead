// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import android.content.Context
import android.net.Uri
import android.provider.DocumentsContract
import android.provider.OpenableColumns
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import org.inkstead.app.backup.BackupBridge
import org.inkstead.app.lumen.extras.LumenPage
import org.inkstead.app.lumen.extras.TonalAction
import org.inkstead.app.lumen.importer.featuredSources
import org.inkstead.inkdesign.InkSearchField
import androidx.activity.result.contract.ActivityResultContracts
import androidx.annotation.StringRes
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Checkbox
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Switch
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.SnackbarDuration
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.SnackbarResult
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.DialogProperties
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.filterNotNull
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.lumen.importer.PdfImport
import org.inkstead.app.lumen.importer.PdfPrompt
import org.inkstead.app.lumen.importer.pdfImportMessage
import org.inkstead.app.lumen.importer.ImportAvailability
import org.inkstead.app.lumen.importer.ImportDestination
import org.inkstead.app.lumen.importer.ImportService
import org.inkstead.app.notify.PostNotification
import org.inkstead.app.lumen.importer.LumenChooseExport
import org.inkstead.app.lumen.importer.LumenImportHeader
import org.inkstead.app.lumen.importer.LumenImportProgress
import org.inkstead.app.lumen.importer.LumenImportResult
import org.inkstead.app.lumen.importer.ImportHistory
import org.inkstead.app.lumen.importer.ImportJournal
import org.inkstead.app.lumen.importer.EarlierImports
import org.inkstead.app.lumen.importer.LumenImportHistory
import org.inkstead.app.lumen.importer.LumenImportSources
import org.inkstead.app.lumen.importer.importCounts
import org.inkstead.app.lumen.importer.importLtr
import org.inkstead.app.lumen.importer.importSection
import org.inkstead.inkdesign.LumenMotionMode
import org.inkstead.inkdesign.lumenMotionMode
import org.inkstead.app.core.DocumentBridge
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkDialog
import org.inkstead.app.design.InkLoader
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.document.DocFiles
import org.inkstead.app.document.DuplicatePdfAction
import org.inkstead.app.document.DuplicatePdfDialog
import org.inkstead.app.document.OfficeImport
import org.inkstead.app.document.OfficeImportChoiceDialog
import org.inkstead.app.document.OfficeImportFormat
import org.inkstead.app.document.OfficeOutcome
import org.inkstead.app.document.PdfDuplicateCheck
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.exchange.EncryptedArchiveRules
import org.inkstead.app.exchange.ExchangeBridge
import org.inkstead.app.exchange.ImportReport
import org.inkstead.app.library.ActiveImportBannerState
import org.inkstead.app.library.ArchivePasswordDecision
import org.inkstead.app.library.ImportApp
import org.inkstead.app.library.BackupFiles
import org.inkstead.app.library.ImportApps
import org.inkstead.app.library.ImportBannerAction
import org.inkstead.app.library.ImportChoices
import org.inkstead.app.library.ImportDuplicateBatchState
import org.inkstead.app.library.ImportDuplicateChoice
import org.inkstead.app.library.ImportDuplicateMatcher
import org.inkstead.app.library.ImportDuplicatePrompt
import org.inkstead.app.library.ImportOption
import org.inkstead.app.library.ImportOptionsBridge
import org.inkstead.app.library.ImportGroup
import org.inkstead.app.library.ImportOutcome
import org.inkstead.app.library.ImportPick
import org.inkstead.app.library.ImportProgress
import org.inkstead.app.library.ImportStat
import org.inkstead.app.library.ImportUnit
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.LibraryPaths
import org.inkstead.app.library.NotebookFiles
import org.inkstead.app.library.NotebookImportBridge
import org.inkstead.app.library.NotebookImportReport
import org.inkstead.app.library.OneNoteConfig
import org.inkstead.app.library.OneNoteNotebook
import org.inkstead.app.library.OneNoteSession
import org.inkstead.app.library.ServerFiles
import org.inkstead.app.library.ServerImport
import org.inkstead.app.library.SortOrder
import org.inkstead.app.library.ZipEncryptionDetector
import org.inkstead.app.library.options
import org.inkstead.app.library.signsIn
import org.inkstead.app.library.takesBackup
import org.inkstead.app.sync.CloudSignIn
import org.inkstead.app.sync.OneNoteRedirects
import org.inkstead.app.library.StatKind
import java.io.File
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkCheckbox
import org.inkstead.inkdesign.InkIconButton
import org.inkstead.inkdesign.InkPasswordField
import org.inkstead.inkdesign.InkSwitch

/*
 * Flow 1's import sheet: Choose app A1 (the apps in groups, with a search), Choose backup A1
 * (how to get the notes out, then the file or folder), Importing A2 (the shelf fills up) and
 * Report A2 (what came in and what needs a look). Every app goes through an import the library
 * already had: notebook files, PDFs and other files one by one, vaults and folders, Evernote and
 * OneNote exports and Inkstead .zip files through the core's exchange API.
 */

/** The step the sheet is on. */
enum class ImportStep { Pick, Source, Importing, Report }

/** The file, files or folder picked in step 2. */
data class PickedExport(
    val uris: List<Uri>,
    val tree: Boolean,
    val label: String,
    val meta: String,
    val partial: Boolean = false,
    /** The app's own copy of a folder on a WebDAV server; removed after the import. */
    val serverCopy: File? = null,
)

/** Password prompt shown while importing an encrypted `.zip.age` archive. */
data class ArchivePasswordPrompt(val fileName: String, val error: String? = null)

/**
 * The import running now, for the app-level progress banner ("Importing, 62%", Stop import,
 * Show progress, Decide): its progress while an import runs with the sheet open or closed,
 * null otherwise.
 */
object RunningImport {
    var progress by mutableStateOf<ImportProgress?>(null)
        internal set
    var needsDecision by mutableStateOf(false)
        internal set
    var stopping by mutableStateOf(false)
        internal set
    var sheetOpen by mutableStateOf(false)
        internal set
    internal var onShowProgress: (() -> Unit)? = null
    internal var onStopImport: (() -> Unit)? = null

    val bannerState: ActiveImportBannerState?
        get() = progress?.let { ActiveImportBannerState(it, needsDecision, stopping) }

    internal fun clear() {
        progress = null
        needsDecision = false
        stopping = false
        sheetOpen = false
        onShowProgress = null
        onStopImport = null
    }
}

/**
 * The import sheet and the import it runs. It lives as long as its library, not as long as the
 * library screen: with the sheet closed ("Continue in background") or another place shown, the
 * import goes on and a toast says when it is done.
 */
@Stable
class ImportFlow internal constructor(
    private val context: Context,
    private val repository: InkRepository,
    private val scope: CoroutineScope,
    internal var snackbar: SnackbarHostState,
) {
    private var journalKey: Pair<Int, Int>? = null
    private var journal: ImportHistory? = null
    internal val history: ImportHistory
        get() {
            val key = repository.librarySwitches to repository.encryptionRevision
            if (key == journalKey) return requireNotNull(journal)
            val target = repository.library
            val current = ImportHistory(scope, {
                check(repository.library === target && key == (repository.librarySwitches to repository.encryptionRevision))
                target as ImportJournal
            }, repository::changed)
            journalKey = key
            journal = current
            return current
        }
    var open by mutableStateOf(false)
        private set
    var step by mutableStateOf(ImportStep.Pick)
        private set
    internal var allSources by mutableStateOf(false)
    var query by mutableStateOf("")
    var app by mutableStateOf<ImportApp?>(null)
        private set
    var picked by mutableStateOf<PickedExport?>(null)
        private set
    var progress by mutableStateOf(ImportProgress(0, 0))
        private set

    /** Pages of the notebooks read so far (Goodnotes and Notability), for "pages as ink". */
    var pages by mutableStateOf(0)
        private set

    /** True while the import runs, with the sheet open or closed. */
    val running: Boolean get() = step == ImportStep.Importing
    val arrived = mutableStateListOf<LibraryItem>()
    var outcome by mutableStateOf<ImportOutcome?>(null)
        private set

    /** The launch folder until the person chooses another destination. */
    internal var folder by mutableStateOf("")
    internal suspend fun folders(path: String) = withContext(Dispatchers.IO) {
        repository.library.listFolder(path, SortOrder.Default).filter { it.kind == ItemKind.Folder }
    }

    /** Choosing a backup on a WebDAV server, while its dialog is open. */
    internal var server by mutableStateOf<ServerImport?>(null)
        private set

    private val serverFiles: ServerFiles? get() = BackupBridge.support?.serverFiles

    /** Copies from a server, each in a folder of its own. */
    private val serverRoot = File(context.cacheDir, "import-server")

    /** Goodnotes can back up to a WebDAV server, so its backup can be read from there. */
    fun offersServer(app: ImportApp): Boolean =
        app == ImportApp.Goodnotes && serverFiles != null && ImportOptionsBridge.support != null

    internal fun chooseServer(files: ServerFiles? = serverFiles) {
        if (files == null || running) return
        closeServer()
        server = ServerImport(files, File(serverRoot, "${System.nanoTime()}"), scope, listOf("goodnotes")) { copy ->
            closeServer()
            selectionJob?.cancel()
            dropPicked()
            val count = context.resources.getQuantityString(R.plurals.imp_picked_files, copy.files, copy.files)
            val size = if (copy.bytes > 0) ", " + formatSize(context, copy.bytes) else ""
            picked = PickedExport(listOf(Uri.fromFile(copy.dir)), true, copy.dir.name, count + size, serverCopy = copy.dir)
        }
    }

    internal fun closeServer() {
        server?.close()
        server = null
    }

    /** Forgets what was picked; a copy from a server goes with it. */
    private fun dropPicked() {
        picked?.serverCopy?.parentFile?.let { copy -> scope.launch(Dispatchers.IO) { copy.deleteRecursively() } }
        picked = null
    }

    private var lumenRun = false
    private var selectionJob: Job? = null
    internal var pdfChoice by mutableStateOf<PdfPrompt?>(null)
        private set
    private var pdfDecision: CompletableDeferred<PdfImport?>? = null

    private suspend fun askPdf(prompt: PdfPrompt): PdfImport? = withContext(Dispatchers.Main.immediate) {
        if (stopping) return@withContext null
        val answer = CompletableDeferred<PdfImport?>()
        pdfDecision = answer
        pdfChoice = prompt
        syncBanner()
        try {
            answer.await()
        } finally {
            if (pdfDecision === answer) decidePdf(null)
        }
    }

    internal fun decidePdf(choice: PdfImport?) {
        val answer = pdfDecision
        pdfChoice = null
        pdfDecision = null
        syncBanner()
        answer?.complete(choice)
    }

    internal var pickDocuments: (Array<String>) -> Unit = {}
    internal var pickFolder: () -> Unit = {}
    internal var onShowFolder: (String) -> Unit = {}
    internal var onOpenItem: (LibraryItem) -> Unit = {}

    /** "3. Options" (ORG-19). */
    var choices by mutableStateOf(ImportChoices())

    /** "How to export from each app" is open. */
    var howTo by mutableStateOf(false)

    /** Password dialog waiting on the user for an encrypted `.zip.age` or password-protected `.zip` archive. */
    var archivePasswordPrompt by mutableStateOf<ArchivePasswordPrompt?>(null)
        private set
    private var archivePasswordDeferred: CompletableDeferred<ArchivePasswordDecision>? = null

    /** Office format choice dialog ("A PDF to read and write on" or "A Markdown note", Flow 4). */
    var officeChoicePrompt by mutableStateOf<String?>(null)
        private set
    private var officeChoiceDeferred: CompletableDeferred<OfficeImportFormat?>? = null

    /** Duplicate PDF dialog ("Import a copy", Flow 4): file name + whether matched by content hash. */
    var duplicatePdfPrompt by mutableStateOf<Pair<String, Boolean>?>(null)
        private set
    private var duplicatePdfDeferred: CompletableDeferred<DuplicatePdfAction?>? = null

    /** Duplicate item dialog waiting on the user during a batch import. */
    var duplicatePrompt by mutableStateOf<ImportDuplicatePrompt?>(null)
        private set
    private var duplicateDeferred: CompletableDeferred<Pair<ImportDuplicateChoice, Boolean>>? = null

    /** True once the user requested Stop import for the current run. */
    var stopping by mutableStateOf(false)
        private set
    private var importJob: Job? = null

    /** True while the import is paused mid-way waiting for a duplicate or password decision. */
    val needsDecision: Boolean
        get() = pdfChoice != null || duplicatePrompt != null || archivePasswordPrompt != null || officeChoicePrompt != null || duplicatePdfPrompt != null

    suspend fun askOfficeFormat(fileName: String): OfficeImportFormat? = withContext(Dispatchers.Main.immediate) {
        if (stopping) return@withContext null
        val deferred = CompletableDeferred<OfficeImportFormat?>()
        officeChoiceDeferred = deferred
        officeChoicePrompt = fileName
        syncBanner()
        deferred.await()
    }

    fun decideOfficeFormat(format: OfficeImportFormat?) {
        val deferred = officeChoiceDeferred
        officeChoiceDeferred = null
        officeChoicePrompt = null
        syncBanner()
        deferred?.complete(format)
    }

    suspend fun askDuplicatePdf(fileName: String, matchedByContent: Boolean): DuplicatePdfAction? = withContext(Dispatchers.Main.immediate) {
        if (stopping) return@withContext null
        val deferred = CompletableDeferred<DuplicatePdfAction?>()
        duplicatePdfDeferred = deferred
        duplicatePdfPrompt = fileName to matchedByContent
        syncBanner()
        deferred.await()
    }

    fun decideDuplicatePdf(action: DuplicatePdfAction?) {
        val deferred = duplicatePdfDeferred
        duplicatePdfDeferred = null
        duplicatePdfPrompt = null
        syncBanner()
        deferred?.complete(action)
    }

    private fun syncBanner() {
        RunningImport.needsDecision = needsDecision
        RunningImport.stopping = stopping
        RunningImport.sheetOpen = open
        if (running) {
            RunningImport.onShowProgress = ::showProgress
            RunningImport.onStopImport = ::stopImport
        }
    }

    internal suspend fun requestArchivePassword(fileName: String, error: String? = null): ArchivePasswordDecision {
        if (stopping) return ArchivePasswordDecision.Cancel
        val deferred = CompletableDeferred<ArchivePasswordDecision>()
        archivePasswordDeferred = deferred
        archivePasswordPrompt = ArchivePasswordPrompt(fileName, error)
        syncBanner()
        return deferred.await()
    }

    fun submitArchivePassword(password: String) {
        val prompt = archivePasswordPrompt ?: return
        if (password.isEmpty()) {
            archivePasswordPrompt = prompt.copy(error = context.getString(R.string.ex_encrypted_password_required))
            return
        }
        val deferred = archivePasswordDeferred
        archivePasswordDeferred = null
        archivePasswordPrompt = null
        syncBanner()
        deferred?.complete(ArchivePasswordDecision.Submit(password))
    }

    /** "I don't know it": skips this password-protected archive and continues importing the rest. */
    fun skipArchivePassword() {
        val deferred = archivePasswordDeferred
        archivePasswordDeferred = null
        archivePasswordPrompt = null
        syncBanner()
        deferred?.complete(ArchivePasswordDecision.SkipUnknown)
    }

    fun cancelArchivePassword() {
        val deferred = archivePasswordDeferred
        archivePasswordDeferred = null
        archivePasswordPrompt = null
        syncBanner()
        deferred?.complete(ArchivePasswordDecision.Cancel)
    }

    internal suspend fun requestDuplicateDecision(name: String, remainingDuplicates: Int): Pair<ImportDuplicateChoice, Boolean> {
        if (stopping) return ImportDuplicateChoice.Skip to false
        val deferred = CompletableDeferred<Pair<ImportDuplicateChoice, Boolean>>()
        duplicateDeferred = deferred
        duplicatePrompt = ImportDuplicatePrompt(name, remainingDuplicates)
        syncBanner()
        return deferred.await()
    }

    fun decideDuplicate(choice: ImportDuplicateChoice, applyToRest: Boolean) {
        val deferred = duplicateDeferred
        duplicateDeferred = null
        duplicatePrompt = null
        syncBanner()
        deferred?.complete(choice to applyToRest)
    }

    /** Reopens the import progress sheet (and any waiting decision dialog) from the app banner. */
    fun showProgress() {
        open = true
        syncBanner()
    }

    /** Stops a running import cleanly after the current item and releases any pending prompt. */
    fun stopImport() {
        if (!running) return
        stopping = true
        if (readsAccount && lumenRun) oneNote?.cancel()
        decidePdf(null)
        archivePasswordDeferred?.complete(ArchivePasswordDecision.Cancel)
        archivePasswordDeferred = null
        archivePasswordPrompt = null
        duplicateDeferred?.complete(ImportDuplicateChoice.Skip to true)
        duplicateDeferred = null
        duplicatePrompt = null
        officeChoiceDeferred?.complete(null)
        officeChoiceDeferred = null
        officeChoicePrompt = null
        duplicatePdfDeferred?.complete(null)
        duplicatePdfDeferred = null
        duplicatePdfPrompt = null
        syncBanner()
    }

    /** "I only have PDFs": leaves another app's export steps and switches straight to PDF import. */
    fun switchToPdfImport() {
        app = ImportApp.Other
        picked = null
        oneNoteFile = false
        step = ImportStep.Source
        pickDocuments(arrayOf("application/pdf"))
    }

    // OneNote through a Microsoft account.
    var oneNote by mutableStateOf<OneNoteSession?>(null)
        private set
    var oneNoteBooks by mutableStateOf<List<OneNoteNotebook>>(emptyList())
        private set
    val chosenBooks = mutableStateListOf<String>()
    var signingIn by mutableStateOf(false)
        private set
    var signInError by mutableStateOf<String?>(null)
        private set

    /** OneNote from a file (.one, .onepkg, .mht) instead of the account. */
    var oneNoteFile by mutableStateOf(false)

    /** Reading OneNote from the account: the progress counts pages. */
    var readsAccount by mutableStateOf(false)
        private set

    /** True when OneNote is read from the account for this app. */
    fun usesAccount(app: ImportApp): Boolean = app.signsIn && !oneNoteFile

    val oneNoteConfigured: Boolean
        get() = ImportOptionsBridge.oneNoteOverride != null ||
            (ImportOptionsBridge.support != null && OneNoteConfig.isConfigured(oneNoteClientId))

    private val oneNoteClientId: String
        get() = OneNoteConfig.clientId(org.inkstead.app.BuildConfig.ONENOTE_CLIENT_ID, org.inkstead.app.BuildConfig.ONEDRIVE_CLIENT_ID)

    fun canStart(app: ImportApp): Boolean =
        if (usesAccount(app)) oneNote != null && chosenBooks.isNotEmpty() else picked != null

    /** Opens Microsoft's sign-in in a Custom Tab; the redirect comes back through [OneNoteRedirects]. */
    fun signInToMicrosoft() {
        val service = ImportOptionsBridge.oneNote ?: return
        signInError = null
        signingIn = true
        scope.launch {
            val started = withContext(Dispatchers.IO) { runCatching { service.signInStart(oneNoteClientId, OneNoteConfig.REDIRECT_URI) } }
            val request = started.getOrElse {
                signingIn = false
                signInError = it.message
                return@launch
            }
            val redirect = if (ImportOptionsBridge.oneNoteOverride != null) {
                "${OneNoteConfig.REDIRECT_URI}?code=stub&state=${request.state}"
            } else {
                OneNoteRedirects.take()
                if (!CloudSignIn.open(context, request.url)) {
                    signingIn = false
                    signInError = context.getString(R.string.ex_import_failed)
                    return@launch
                }
                OneNoteRedirects.urls.filterNotNull().first().also { OneNoteRedirects.take() }
            }
            val session = withContext(Dispatchers.IO) {
                runCatching {
                    val s = service.signInFinish(redirect)
                    s to s.notebooks()
                }
            }
            signingIn = false
            session
                .onSuccess { (s, books) ->
                    oneNote = s
                    oneNoteBooks = books
                    chosenBooks.clear()
                    chosenBooks.addAll(books.map { it.id })
                }
                .onFailure { signInError = it.message }
        }
    }

    /** The person gave up waiting for the browser. */
    fun cancelSignIn() {
        signingIn = false
    }

    fun signOut() {
        oneNote?.signOut()
        oneNote = null
        oneNoteBooks = emptyList()
        chosenBooks.clear()
    }

    fun toggleBook(id: String) {
        if (id in chosenBooks) chosenBooks.remove(id) else chosenBooks.add(id)
    }

    /** "Open pages" on a finding: closes the sheet and opens the item. */
    fun openItem(path: String) {
        open = false
        scope.launch {
            val item = withContext(Dispatchers.IO) { runCatching { repository.library.item(path) }.getOrNull() } ?: return@launch
            onOpenItem(item)
        }
    }

    /** The apps this build can read: the core's importers decide. */
    val apps: List<ImportApp>
        get() = ImportApp.entries.filter {
            it.available(exchange = ExchangeBridge.support != null, notebookImporter = NotebookImportBridge.importer.isNative)
        }

    fun start(folder: String) {
        // An import still running in the background comes back into view instead.
        if (running) {
            showProgress()
            return
        }
        selectionJob?.cancel()
        this.folder = folder
        query = ""
        allSources = false
        app = null
        dropPicked()
        // What a stopped app left behind.
        val stale = serverRoot.listFiles().orEmpty()
        scope.launch(Dispatchers.IO) { stale.forEach { it.deleteRecursively() } }
        outcome = null
        stopping = false
        step = ImportStep.Pick
        open = true
        syncBanner()
    }

    fun importMore() {
        if (step != ImportStep.Report) return
        choices = ImportChoices()
        arrived.clear()
        progress = ImportProgress(0, 0)
        pages = 0
        readsAccount = false
        oneNoteFile = false
        chosenBooks.clear()
        start(folder)
    }

    fun choose(app: ImportApp) {
        selectionJob?.cancel()
        this.app = app
        dropPicked()
        choices = ImportChoices()
        oneNoteFile = false
        step = ImportStep.Source
    }

    fun back() {
        selectionJob?.cancel()
        dropPicked()
        step = ImportStep.Pick
    }

    /** A whole backup folder of a handwriting app (its folders are kept). */
    fun chooseBackupFolder() {
        pickFolder()
    }

    fun chooseExport() {
        val app = app ?: return
        if (app.pick == ImportPick.Folder) {
            pickFolder()
        } else {
            pickDocuments((app.types.ifEmpty { DocFiles.importTypes.toList() }).toTypedArray())
        }
    }

    internal fun onPicked(uris: List<Uri>, tree: Boolean, inspectProvider: Boolean = false) {
        if (uris.isEmpty()) return
        val single = app?.pick == ImportPick.Archive
        val chosen = if (single) uris.take(1) else uris
        selectionJob?.cancel()
        dropPicked()
        selectionJob = scope.launch {
            try {
                picked = withContext(Dispatchers.IO) { describe(context, chosen, tree, inspectProvider) }
            } catch (_: java.io.IOException) {
                snackbar.showSnackbar(context.getString(R.string.ex_import_failed))
            } catch (_: SecurityException) {
                snackbar.showSnackbar(context.getString(R.string.ex_import_failed))
            }
        }
    }

    /**
     * Closes the sheet; after a report, the toast offers it again. While importing, the import
     * goes on and the toast comes when it is done (Continue in background).
     */
    fun close() {
        history.close()
        open = false
        syncBanner()
        if (step == ImportStep.Importing) return
        closeServer()
        dropPicked()
        val done = outcome
        if (step == ImportStep.Report && done != null) toast(done)
    }

    fun showInLibrary() {
        val done = outcome ?: return
        open = false
        onShowFolder(done.folder)
        toast(done)
    }

    private fun toast(done: ImportOutcome) {
        val res = context.resources
        val head = when (done.unit) {
            ImportUnit.Notebooks -> res.getQuantityString(R.plurals.imp_toast_notebooks, done.count, done.count)
            ImportUnit.Notes -> res.getQuantityString(R.plurals.imp_toast_notes, done.count, done.count)
            ImportUnit.Items -> res.getQuantityString(R.plurals.imp_toast_items, done.count, done.count)
        }
        val look = done.lookCount.takeIf { it > 0 }?.let { " " + res.getQuantityString(R.plurals.imp_toast_look, it, it) } ?: ""
        scope.launch {
            val result = snackbar.showSnackbar(head + look, actionLabel = context.getString(R.string.imp_view_report), withDismissAction = true, duration = SnackbarDuration.Long)
            if (result == SnackbarResult.ActionPerformed && !open && outcome === done) {
                outcome = done
                step = ImportStep.Report
                open = true
            }
        }
    }

    fun run(lumen: Boolean = false) {
        val app = app ?: return
        if (step != ImportStep.Source) return
        lumenRun = lumen
        val session = oneNote
        if (usesAccount(app) && session != null) {
            runOneNote(app, session, oneNoteBooks.map { it.id }.filter { it in chosenBooks })
            return
        }
        val picked = picked ?: return
        step = ImportStep.Importing
        stopping = false
        readsAccount = false
        arrived.clear()
        pages = 0
        progress = ImportProgress(0, 0)
        RunningImport.progress = progress
        syncBanner()
        if (lumenRun) ImportService.start(context)
        val parent = folder
        val choices = choices
        val options = ImportOptionsBridge.support
        importJob = scope.launch {
            val result = runCatching {
                when {
                    // A backup folder of a handwriting app: the core keeps its folders.
                    picked.tree && app.takesBackup && options != null -> importCore(app, picked.uris, parent) { _, dir, uri ->
                        val source = picked.serverCopy ?: copyTree(context, uri, dir)
                        options.importBackup(repository.library, source.absolutePath, parent, choices)
                    }
                    app.pick == ImportPick.AppExport && options != null -> importCore(app, picked.uris, parent) { _, dir, uri ->
                        options.importAppExport(repository.library, copyDocument(context, uri, dir).absolutePath, parent, choices)
                    }
                    else -> when (app.pick) {
                    ImportPick.Files -> importFiles(app, picked.uris, parent)
                    ImportPick.Folder -> importCore(app, picked.uris, parent) { support, dir, uri ->
                        val source = copyTree(context, uri, dir)
                        support.importFolder(repository.library, source.absolutePath, parent)
                    }
                    ImportPick.AppExport -> importCore(app, picked.uris, parent) { support, dir, uri ->
                        support.importAppExport(repository.library, copyDocument(context, uri, dir).absolutePath, parent)
                    }
                    ImportPick.Archive -> importArchives(app, picked.uris, parent)
                    }
                }
            }
            repository.changed()
            val wasStopped = stopping
            stopping = false
            RunningImport.clear()
            result
                .onSuccess { done ->
                    if (done != null) {
                        finished(if (wasStopped) done.copy(stopped = true) else done)
                    } else {
                        step = ImportStep.Source
                    }
                }
                .onFailure {
                    if (wasStopped) {
                        step = ImportStep.Source
                        return@onFailure
                    }
                    android.util.Log.w("Inkstead", "Import failed", it)
                    dropPicked()
                    open = false
                    step = ImportStep.Pick
                    snackbar.showSnackbar(context.getString(R.string.ex_import_failed))
                }
        }
    }

    private fun finished(done: ImportOutcome) {
        if (choices.recognizeNow) {
            // The new notebooks go to the front of the handwriting queue.
            org.inkstead.app.search.HandwritingQueue.libraryChanged()
            org.inkstead.app.search.HandwritingQueue.setOpen(done.items.filter { it.kind == ItemKind.Notebook }.map { it.path })
        }
        dropPicked()
        outcome = done
        step = ImportStep.Report
        // Closed while it ran: the toast says it is done and offers the report.
        if (!open) toast(done)
    }

    /** OneNote from the account: the core reads the pages; the progress counts them. */
    private fun runOneNote(app: ImportApp, session: OneNoteSession, ids: List<String>) {
        step = ImportStep.Importing
        readsAccount = true
        arrived.clear()
        pages = 0
        progress = ImportProgress(0, 0)
        RunningImport.progress = progress
        syncBanner()
        if (lumenRun) ImportService.start(context)
        val parent = folder
        val choices = choices
        scope.launch {
            val watcher = launch {
                while (true) {
                    val p = session.progress()
                    if (p.pages > 0) {
                        progress = ImportProgress(p.pagesDone, p.pages)
                        RunningImport.progress = progress
                    }
                    kotlinx.coroutines.delay(300)
                }
            }
            val result = withContext(Dispatchers.IO) { runCatching { session.import(repository.library, ids, parent, choices) } }
            watcher.cancel()
            val last = session.progress()
            if (last.pages > 0) progress = ImportProgress(last.pages, last.pages)
            val wasStopped = stopping
            stopping = false
            session.signOut()
            oneNote = null
            repository.changed()
            RunningImport.clear()
            result
                .onSuccess { report ->
                    pages = report.notes + report.notebooks
                    withContext(Dispatchers.IO) { runCatching { repository.library.item(report.folder) }.getOrNull() }?.let { arrived += it }
                    finished(ImportOutcome(app, report.folder, exchange = listOf(report), items = arrived.toList(), stopped = wasStopped))
                }
                .onFailure {
                    if (wasStopped) {
                        // OneNote stages the entire account export before a single commit.
                        finished(ImportOutcome(app, parent, stopped = true))
                        return@onFailure
                    }
                    android.util.Log.w("Inkstead", "OneNote import failed", it)
                    open = false
                    step = ImportStep.Pick
                    snackbar.showSnackbar(context.getString(R.string.ex_import_failed))
                }
        }
    }

    /** One file after the other, as the library's Import always did; the shelf fills as they come in. */
    private suspend fun importFiles(app: ImportApp, uris: List<Uri>, parent: String): ImportOutcome {
        val notebooks = mutableListOf<NotebookImportReport>()
        val office = mutableListOf<OfficeOutcome>()
        val failed = mutableListOf<String>()
        val skippedDuplicates = mutableListOf<String>()
        val skippedPasswordArchives = mutableListOf<String>()
        var files = 0
        val existingNames = withContext(Dispatchers.IO) {
            runCatching { repository.library.listFolder(parent, SortOrder.Default).map { it.name } }.getOrDefault(emptyList())
        }
        val existingSet = ImportDuplicateMatcher.existingSet(existingNames)
        val incomingNames = withContext(Dispatchers.IO) {
            uris.map { uri -> runCatching { displayName(context, uri) }.getOrNull() ?: uri.lastPathSegment?.substringAfterLast('/') ?: "Imported" }
        }
        val duplicateState = ImportDuplicateBatchState()
        progress = ImportProgress(0, uris.size)
        RunningImport.progress = progress
        syncBanner()
        for ((i, uri) in uris.withIndex()) {
            if (stopping) break
            val incomingName = incomingNames[i]
            if (ImportDuplicateMatcher.isDuplicate(incomingName, existingSet)) {
                val remaining = ImportDuplicateMatcher.remainingDuplicatesAfter(i, incomingNames, existingSet)
                val choice = duplicateState.resolveAsync { requestDuplicateDecision(incomingName, remaining) }
                if (stopping) break
                if (choice == ImportDuplicateChoice.Skip) {
                    skippedDuplicates += incomingName
                    progress = ImportProgress(i + 1, uris.size)
                    RunningImport.progress = progress
                    continue
                }
            }
            if (incomingName.lowercase().endsWith(".zip")) {
                val encryptedZip = withContext(Dispatchers.IO) {
                    val dir = File(context.cacheDir, "import-check/${System.nanoTime()}").apply { mkdirs() }
                    try {
                        val copy = copyDocument(context, uri, dir)
                        ZipEncryptionDetector.isPasswordProtectedZip(copy)
                    } catch (_: Throwable) {
                        false
                    } finally {
                        dir.deleteRecursively()
                    }
                }
                if (stopping) break
                if (encryptedZip) {
                    var promptError: String? = null
                    var skipArchive = false
                    var stopNow = false
                    while (true) {
                        when (val decision = requestArchivePassword(incomingName, promptError)) {
                            ArchivePasswordDecision.SkipUnknown -> {
                                skippedPasswordArchives += incomingName
                                skipArchive = true
                                break
                            }
                            ArchivePasswordDecision.Cancel -> {
                                stopNow = true
                                break
                            }
                            is ArchivePasswordDecision.Submit -> {
                                val support = ExchangeBridge.support
                                if (support == null) {
                                    failed += incomingName
                                    skipArchive = true
                                    break
                                }
                                val decrypted = withContext(Dispatchers.IO) {
                                    val dir = File(context.cacheDir, "import/${System.nanoTime()}").apply { mkdirs() }
                                    try {
                                        val copied = copyDocument(context, uri, dir)
                                        runCatching { support.importEncryptedArchive(repository.library, copied.absolutePath, parent, decision.password) }
                                    } finally {
                                        dir.deleteRecursively()
                                    }
                                }
                                if (decrypted.isSuccess) {
                                    files++
                                    skipArchive = true
                                    break
                                }
                                val err = decrypted.exceptionOrNull()
                                if (err != null && EncryptedArchiveRules.isWrongPasswordError(err)) {
                                    promptError = context.getString(R.string.ex_encrypted_wrong_password)
                                } else {
                                    failed += incomingName
                                    skipArchive = true
                                    break
                                }
                            }
                        }
                    }
                    progress = ImportProgress(i + 1, uris.size)
                    RunningImport.progress = progress
                    if (stopNow || stopping) break
                    if (skipArchive) continue
                }
            }
            var report: NotebookImportReport? = null
            if (stopping) break
            val officeExt = incomingName.substringAfterLast('.', "").lowercase()
            val officeFormat = if (DocFiles.convertsToPdf(incomingName) || officeExt == "odt" || officeExt == "rtf") {
                askOfficeFormat(incomingName) ?: continue
            } else {
                OfficeImportFormat.Pdf
            }
            val item = withContext(Dispatchers.IO) {
                runCatching {
                    importUri(
                        context, repository, uri, parent, { report = it }, { office += it },
                        choices = choices, pdfExport = app == ImportApp.Noteful || app == ImportApp.StarNote,
                        officeFormat = officeFormat,
                        onPdfChoice = if (lumenRun) ::askPdf else null,
                        onDuplicatePdf = { fileName, matchedByContent ->
                            val answer = askDuplicatePdf(fileName, matchedByContent)
                            if (lumenRun && (answer == null || answer == DuplicatePdfAction.OpenExisting)) {
                                throw SkippedImport()
                            }
                            answer
                        },
                    )
                }
            }
            item
                .onSuccess {
                    arrived += it
                    report?.let { r ->
                        notebooks += r
                        pages += r.pages
                    } ?: run { files++ }
                }
                .onFailure {
                    if (it is SkippedImport) {
                        if (!stopping) skippedDuplicates += incomingName
                    } else {
                        val reason = if (lumenRun && BackupFiles.isPdf(incomingName)) pdfImportMessage(it.message) else null
                        failed += if (reason == null) incomingName else context.getString(reason, isolate(incomingName))
                    }
                }
            progress = ImportProgress(i + 1, uris.size)
            RunningImport.progress = progress
        }
        val officeNote = office.takeIf { list -> list.any { it is OfficeOutcome.Failed } }?.let { OfficeImport.summary(context.resources, it) }
        return ImportOutcome(
            app = app,
            folder = parent,
            notebooks = notebooks,
            includesPdf = lumenRun && arrived.any { it.kind == ItemKind.File && BackupFiles.isPdf(it.name) },
            items = arrived.toList(),
            files = files,
            failed = failed,
            officeNote = officeNote,
            skippedDuplicates = skippedDuplicates,
            skippedPasswordArchives = skippedPasswordArchives,
            stopped = stopping,
        )
    }

    /** One core import per picked export, each in a folder of its own. */
    private suspend fun importCore(
        app: ImportApp,
        uris: List<Uri>,
        parent: String,
        read: (org.inkstead.app.exchange.ExchangeSupport, File, Uri) -> ImportReport,
    ): ImportOutcome {
        val support = ExchangeBridge.support ?: throw UnsupportedOperationException("No exchange API")
        val reports = mutableListOf<ImportReport>()
        val failed = mutableListOf<String>()
        progress = ImportProgress(0, uris.size)
        RunningImport.progress = progress
        for ((i, uri) in uris.withIndex()) {
            if (stopping) break
            val one = withContext(Dispatchers.IO) {
                val dir = File(context.cacheDir, "import/${System.nanoTime()}").apply { mkdirs() }
                try {
                    runCatching { read(support, dir, uri) }
                } finally {
                    dir.deleteRecursively()
                }
            }
            one.onSuccess { reports += it }
                .onFailure { failed += withContext(Dispatchers.IO) { if (uris.size == 1) null else runCatching { displayName(context, uri) }.getOrNull() } ?: uri.lastPathSegment.orEmpty() }
            progress = ImportProgress(i + 1, uris.size)
            RunningImport.progress = progress
        }
        // Nothing came in at all: the import did not work.
        if (reports.isEmpty() && !stopping) throw IllegalStateException("No export could be read")
        val into = reports.singleOrNull()?.folder ?: parent
        return ImportOutcome(app, into, exchange = reports, failed = failed)
    }

    /**
     * Imports `.zip` and password-encrypted `.zip.age` archives. Returns null when the user
     * cancels the password prompt before anything was imported.
     */
    private suspend fun importArchives(
        app: ImportApp,
        uris: List<Uri>,
        parent: String,
    ): ImportOutcome? {
        val support = ExchangeBridge.support ?: throw UnsupportedOperationException("No exchange API")
        val reports = mutableListOf<ImportReport>()
        val failed = mutableListOf<String>()
        val skippedPasswordArchives = mutableListOf<String>()
        var cancelled = false
        progress = ImportProgress(0, uris.size)
        RunningImport.progress = progress
        syncBanner()
        for ((i, uri) in uris.withIndex()) {
            if (stopping) break
            val dir = withContext(Dispatchers.IO) {
                File(context.cacheDir, "import/${System.nanoTime()}").apply { mkdirs() }
            }
            try {
                val copied = withContext(Dispatchers.IO) { copyDocument(context, uri, dir) }
                var needsPassword = EncryptedArchiveRules.isEncryptedArchiveName(copied.name) ||
                    withContext(Dispatchers.IO) { ZipEncryptionDetector.isPasswordProtectedZip(copied) }
                if (stopping) break
                if (!needsPassword) {
                    val plain = withContext(Dispatchers.IO) {
                        runCatching { support.importArchive(repository.library, copied.absolutePath, parent) }
                    }
                    plain.onSuccess { reports += it }
                        .onFailure { err ->
                            if (EncryptedArchiveRules.isPasswordRequiredError(err)) {
                                needsPassword = true
                            } else {
                                failed += copied.name
                            }
                        }
                }
                if (needsPassword) {
                    var promptError: String? = null
                    while (true) {
                        when (val decision = requestArchivePassword(copied.name, promptError)) {
                            ArchivePasswordDecision.Cancel -> {
                                cancelled = true
                                break
                            }
                            ArchivePasswordDecision.SkipUnknown -> {
                                skippedPasswordArchives += copied.name
                                break
                            }
                            is ArchivePasswordDecision.Submit -> {
                                val password = decision.password
                                if (password.isEmpty()) {
                                    promptError = context.getString(R.string.ex_encrypted_password_required)
                                    continue
                                }
                                val encrypted = withContext(Dispatchers.IO) {
                                    runCatching {
                                        support.importEncryptedArchive(repository.library, copied.absolutePath, parent, password)
                                    }
                                }
                                val report = encrypted.getOrNull()
                                if (report != null) {
                                    reports += report
                                    break
                                }
                                val err = encrypted.exceptionOrNull()
                                when {
                                    err != null && EncryptedArchiveRules.isWrongPasswordError(err) -> {
                                        promptError = context.getString(R.string.ex_encrypted_wrong_password)
                                    }
                                    err != null && EncryptedArchiveRules.isPasswordRequiredError(err) -> {
                                        promptError = context.getString(R.string.ex_encrypted_password_required)
                                    }
                                    else -> {
                                        failed += copied.name
                                        break
                                    }
                                }
                            }
                        }
                    }
                }
            } catch (_: Throwable) {
                failed += withContext(Dispatchers.IO) { displayName(context, uri) } ?: uri.lastPathSegment.orEmpty()
            } finally {
                withContext(Dispatchers.IO) { dir.deleteRecursively() }
            }
            progress = ImportProgress(i + 1, uris.size)
            RunningImport.progress = progress
            if (cancelled || stopping) break
        }
        if (cancelled && !stopping && reports.isEmpty() && failed.isEmpty() && skippedPasswordArchives.isEmpty()) return null
        if (!stopping && reports.isEmpty() && skippedPasswordArchives.isEmpty()) throw IllegalStateException("No export could be read")
        val into = reports.singleOrNull()?.folder ?: parent
        return ImportOutcome(
            app = app,
            folder = into,
            exchange = reports,
            failed = failed,
            skippedPasswordArchives = skippedPasswordArchives,
            stopped = stopping,
        )
    }
}

/** The library's [ImportFlow] with its two pickers. */
@Composable
fun rememberImportFlow(
    repository: InkRepository,
    snackbar: SnackbarHostState,
    onShowFolder: (String) -> Unit,
    onOpenItem: (LibraryItem) -> Unit = {},
): ImportFlow {
    val context = LocalContext.current
    val flow = remember(repository) { ImportFlows.of(repository, context.applicationContext, snackbar) }
    flow.snackbar = snackbar
    val lumen = LocalAppSettings.current?.lumen?.importer == true
    val documents = rememberLauncherForActivityResult(ActivityResultContracts.OpenMultipleDocuments()) { uris ->
        flow.onPicked(uris, tree = false, inspectProvider = lumen)
    }
    val tree = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocumentTree()) { uri -> if (uri != null) flow.onPicked(listOf(uri), tree = true) }
    flow.pickDocuments = { types -> documents.launch(types) }
    flow.pickFolder = { tree.launch(null) }
    flow.onShowFolder = onShowFolder
    flow.onOpenItem = onOpenItem
    return flow
}

/** One [ImportFlow] per open library, kept while the app runs, so an import outlives the screen that started it. */
private object ImportFlows {
    private var repository: InkRepository? = null
    private var flow: ImportFlow? = null

    fun of(repository: InkRepository, context: Context, snackbar: SnackbarHostState): ImportFlow {
        flow?.takeIf { this.repository === repository }?.let { return it }
        val made = ImportFlow(context, repository, kotlinx.coroutines.MainScope(), snackbar)
        this.repository = repository
        flow = made
        return made
    }
}

/** The picked files' name (or how many there are) and their size; a folder's name. */
private fun describe(context: Context, uris: List<Uri>, tree: Boolean, inspectProvider: Boolean): PickedExport {
    if (tree) {
        val uri = uris.first()
        val doc = DocumentsContract.buildDocumentUriUsingTree(uri, DocumentsContract.getTreeDocumentId(uri))
        val name = displayName(context, doc) ?: uri.lastPathSegment?.substringAfterLast(':') ?: ""
        return PickedExport(uris, true, name, context.getString(R.string.kind_folder))
    }
    var size = 0L
    var partial = false
    val names = uris.map { uri ->
        if (inspectProvider && !partial && DocumentsContract.isDocumentUri(context, uri)) {
            val flags = DocumentsContract.Document.COLUMN_FLAGS
            partial = runCatching {
                context.contentResolver.query(uri, arrayOf(flags), null, null, null)?.use {
                    it.moveToFirst() && (it.getInt(it.getColumnIndexOrThrow(flags)) and DocumentsContract.Document.FLAG_PARTIAL) != 0
                } == true
            }.getOrDefault(false)
        }
        context.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE), null, null, null)?.use { c ->
            if (c.moveToFirst()) {
                if (!c.isNull(1)) size += c.getLong(1)
                c.getString(0)
            } else {
                null
            }
        } ?: uri.lastPathSegment.orEmpty()
    }
    val label = names.singleOrNull() ?: context.resources.getQuantityString(R.plurals.imp_picked_files, names.size, names.size)
    return PickedExport(uris, false, label, if (size > 0) formatSize(context, size) else "", partial)
}

private class SkippedImport : Exception()

/**
 * Copies a picked document to a private temporary file under its own name, then lets the core
 * copy it into the library (the core needs a file path, the picker gives a content URI).
 * Goodnotes and Notability notebooks are converted instead (M8); their report goes to [onNotebook].
 * Office files become PDFs with the original next to them (DOC-11); what came of each goes to
 * [onOffice].
 */
internal suspend fun importUri(
    context: Context,
    repository: InkRepository,
    uri: Uri,
    folder: String,
    onNotebook: (NotebookImportReport) -> Unit,
    onOffice: (OfficeOutcome) -> Unit,
    choices: ImportChoices? = null,
    pdfExport: Boolean = false,
    officeFormat: OfficeImportFormat = OfficeImportFormat.Pdf,
    onPdfChoice: (suspend (PdfPrompt) -> PdfImport?)? = null,
    onDuplicatePdf: (suspend (fileName: String, matchedByContent: Boolean) -> DuplicatePdfAction?)? = null,
): LibraryItem {
    val name = displayName(context, uri) ?: uri.lastPathSegment?.substringAfterLast('/') ?: "Imported"
    val safe = LibraryPaths.cleanName(name) ?: "Imported"
    val dir = File(context.cacheDir, "import/${System.nanoTime()}").apply { mkdirs() }
    val temp = File(dir, safe)
    try {
        context.contentResolver.openInputStream(uri)?.use { input ->
            temp.outputStream().use { input.copyTo(it) }
        } ?: throw java.io.FileNotFoundException(uri.toString())
        // ORG-19: with the sheet's options, notebooks, PDF exports with their ink, and backups.
        val options = if (choices != null) ImportOptionsBridge.support else null
        if (options != null) {
            if (NotebookFiles.isNotebook(safe)) {
                val report = options.importNotebook(repository.library, temp.absolutePath, folder, choices!!)
                onNotebook(report)
                return report.items.first()
            }
            if (onPdfChoice != null && BackupFiles.isPdf(safe)) {
                val target = repository.library
                val generation = repository.librarySwitches
                val lock = repository.encryptionRevision
                val prompt = PdfPrompt(safe, options.pdfHasRecoverableInk(temp.absolutePath))
                val choice = onPdfChoice(prompt)
                check(repository.librarySwitches == generation && repository.encryptionRevision == lock && repository.library === target)
                val report = when (choice) {
                    PdfImport.Read -> null // Keep the normal duplicate check below.
                    PdfImport.Recover -> options.importPdfExport(
                        target, temp.absolutePath, folder, requireNotNull(choices).copy(keepInk = true),
                    )
                    PdfImport.Notebook -> options.importPdfNotebook(target, temp.absolutePath, folder)
                    null -> throw SkippedImport()
                }
                if (report != null) {
                    onNotebook(report)
                    return report.items.first()
                }
            } else if (pdfExport && BackupFiles.isPdf(safe)) {
                val report = options.importPdfExport(repository.library, temp.absolutePath, folder, choices!!)
                onNotebook(report)
                return report.items.first()
            }
            if (pdfExport && BackupFiles.isBackup(safe)) {
                val report = options.importBackup(repository.library, temp.absolutePath, folder, choices!!)
                onNotebook(
                    NotebookImportReport(
                        format = "backup", title = LibraryPaths.stem(report.folder), items = emptyList(),
                        pages = 0, strokes = 0, images = 0, texts = 0, issues = emptyList(),
                    ),
                )
                return repository.library.item(report.folder)
            }
        }
        val importer = NotebookImportBridge.importer
        if (NotebookFiles.isNotebook(safe) && importer.isNative) {
            val report = importer.importNotebook(repository.library, temp.absolutePath, folder)
            onNotebook(report)
            return report.items.first()
        }
        val documents = DocumentBridge.documents
        val ext = safe.substringAfterLast('.', "").lowercase()
        if ((DocFiles.convertsToPdf(safe) && documents.isNative) || (officeFormat == OfficeImportFormat.Markdown && (ext == "odt" || ext == "rtf" || DocFiles.convertsToPdf(safe)))) {
            val (outcome, original) = OfficeImport.import(documents, repository.library, temp.absolutePath, safe, folder, officeFormat)
            onOffice(outcome)
            return when (outcome) {
                is OfficeOutcome.Converted -> outcome.pdf
                is OfficeOutcome.ConvertedAsNote -> outcome.note
                is OfficeOutcome.Failed -> original
            }
        }
        if (PdfDuplicateCheck.isPdfName(safe) && onDuplicatePdf != null) {
            val existing = runCatching { repository.library.listFolder(folder, SortOrder.Default) }.getOrDefault(emptyList())
            val match = PdfDuplicateCheck.findDuplicate(existing, safe, temp) { repository.fileOf(it) }
            if (match != null) {
                when (onDuplicatePdf(match.existing.name, match.matchedByContent)) {
                    DuplicatePdfAction.OpenExisting -> return match.existing
                    DuplicatePdfAction.ImportCopy -> {
                        val copyName = PdfDuplicateCheck.uniqueCopyName(safe, existing.mapTo(HashSet()) { it.name })
                        val copyTemp = File(dir, copyName)
                        temp.copyTo(copyTemp, overwrite = true)
                        return repository.library.importFile(copyTemp.absolutePath, folder)
                    }
                    DuplicatePdfAction.Replace -> {
                        runCatching { repository.library.trashItem(match.existing.path) }
                        return repository.library.importFile(temp.absolutePath, folder)
                    }
                    null -> return match.existing
                }
            }
        }
        return repository.library.importFile(temp.absolutePath, folder)
    } finally {
        dir.deleteRecursively()
    }
}

/* ---------------------------------------------------------------- the sheet */

@get:StringRes
internal val ImportApp.what: Int
    get() = when (this) {
        ImportApp.Goodnotes -> R.string.imp_what_goodnotes
        ImportApp.Notability -> R.string.imp_what_notability
        ImportApp.OneNote -> R.string.imp_what_onenote
        ImportApp.Noteful, ImportApp.StarNote -> R.string.imp_what_noteful
        ImportApp.Obsidian -> R.string.imp_what_obsidian
        ImportApp.Niman -> R.string.imp_what_niman
        ImportApp.Evernote -> R.string.imp_what_evernote
        ImportApp.Other -> R.string.imp_what_other
        ImportApp.Inkstead -> R.string.imp_what_inkstead
    }

@get:StringRes
private val ImportApp.accepts: Int
    get() = when (this) {
        ImportApp.Goodnotes -> R.string.imp_accepts_goodnotes
        ImportApp.Notability -> R.string.imp_accepts_notability
        ImportApp.OneNote -> R.string.imp_accepts_onenote
        ImportApp.Noteful, ImportApp.StarNote -> R.string.imp_accepts_pdf
        ImportApp.Obsidian -> R.string.imp_accepts_obsidian
        ImportApp.Niman -> R.string.imp_accepts_niman
        ImportApp.Evernote -> R.string.imp_accepts_evernote
        ImportApp.Other -> R.string.imp_accepts_other
        ImportApp.Inkstead -> R.string.imp_accepts_inkstead
    }

private val ImportApp.steps: List<Int>
    get() = when (this) {
        ImportApp.Goodnotes -> listOf(R.string.imp_step1_goodnotes, R.string.imp_step2_goodnotes)
        ImportApp.Notability -> listOf(R.string.imp_step1_notability, R.string.imp_step2_notability)
        ImportApp.OneNote -> listOf(R.string.imp_step1_onenote, R.string.imp_step2_onenote)
        ImportApp.Noteful -> listOf(R.string.imp_step1_noteful, R.string.imp_step2_noteful)
        ImportApp.StarNote -> listOf(R.string.imp_step1_starnote, R.string.imp_step2_starnote)
        ImportApp.Obsidian -> listOf(R.string.imp_step1_obsidian, R.string.imp_step2_obsidian)
        ImportApp.Niman -> listOf(R.string.imp_step1_niman, R.string.imp_step2_niman)
        ImportApp.Evernote -> listOf(R.string.imp_step1_evernote, R.string.imp_step2_evernote)
        ImportApp.Other -> listOf(R.string.imp_step1_other, R.string.imp_step2_other)
        ImportApp.Inkstead -> listOf(R.string.imp_step1_inkstead, R.string.imp_step2_inkstead)
    }

/** The app's name as shown: its own name, or "Other files" in the reader's language. */
@Composable
internal fun ImportApp.name(): String = if (this == ImportApp.Other) stringResource(R.string.imp_other_files) else title

@get:StringRes
private val ImportGroup.label: Int
    get() = when (this) {
        ImportGroup.Handwriting -> R.string.imp_group_handwriting
        ImportGroup.Text -> R.string.imp_group_text
        ImportGroup.Other -> R.string.imp_group_other
    }

/** The sheet of [flow] while it is open; [onExportLibrary] adds "Export library as .zip" under the apps. */
@Composable
fun ImportSheet(flow: ImportFlow, onExportLibrary: (() -> Unit)?) {
    if (!flow.open) return
    val lumen = LocalAppSettings.current?.lumen?.importer == true
    val ink = LocalInkColors.current
    val history = if (lumen && flow.step == ImportStep.Pick) flow.history.page else null
    val contents: @Composable () -> Unit = {
        if (history != null) {
            LumenImportHistory(flow.history, history, flow::close)
        } else Column {
            if (flow.step != ImportStep.Report && !(lumen && flow.step == ImportStep.Pick)) SheetHeader(flow, lumen)
            when (flow.step) {
                ImportStep.Pick -> PickStep(flow, onExportLibrary, lumen)
                ImportStep.Source -> SourceStep(flow, lumen)
                ImportStep.Importing -> ImportingStep(flow, lumen)
                ImportStep.Report -> flow.outcome?.let { ReportStep(flow, it, lumen) }
            }
        }
    }
    if (lumen) {
        fun back() {
            when {
                history != null -> flow.history.back()
                flow.step == ImportStep.Source -> flow.back()
                flow.step == ImportStep.Pick && flow.allSources -> {
                    flow.query = ""
                    flow.allSources = false
                }
                else -> flow.close()
            }
        }
        BackHandler(onBack = ::back)
        Surface(Modifier.fillMaxSize().testTag("importSheet"), color = ink.surfaceGrouped, contentColor = ink.onSurface) {
            if (flow.step == ImportStep.Pick && history == null) {
                LumenPage(
                    stringResource(if (flow.allSources) R.string.lumen_import_more_apps else R.string.imp_banner_title),
                    ::back, if (flow.allSources) "importAllBack" else "importClose", Modifier.testTag("lumenImport"),
                ) { androidx.compose.runtime.key(flow.allSources) { contents() } }
            } else {
                Box(Modifier.systemBarsPadding()) { contents() }
            }
        }
    } else {
        InkDialog(onDismissRequest = flow::close, properties = DialogProperties(usePlatformDefaultWidth = false)) {
            BoxWithConstraints(Modifier.padding(Spacing.s4), contentAlignment = Alignment.Center) {
                Surface(
                    color = ink.surfaceRaised, contentColor = ink.onSurface, shape = RoundedCornerShape(20.dp),
                    modifier = Modifier.widthIn(max = 640.dp).fillMaxWidth()
                        .heightIn(max = minOf(maxHeight, 720.dp)).testTag("importSheet"),
                    content = contents,
                )
            }
        }
    }
    flow.server?.let { ServerImportDialog(it, flow::closeServer) }
    flow.archivePasswordPrompt?.let { prompt ->
        ArchivePasswordDialog(
            prompt = prompt,
            lumen = lumen,
            onDismiss = { flow.cancelArchivePassword() },
            onSkip = { flow.skipArchivePassword() },
            onSubmit = { flow.submitArchivePassword(it) },
        )
    }
    flow.duplicatePrompt?.let { prompt ->
        DuplicateImportDialog(
            prompt = prompt,
            lumen = lumen,
            onDecide = { choice, applyToRest -> flow.decideDuplicate(choice, applyToRest) },
        )
    }
    flow.pdfChoice?.let { prompt ->
        InkAlertDialog(
            onDismissRequest = flow::stopImport,
            title = { Text(isolate(prompt.name)) },
            text = {
                Text(stringResource(if (prompt.recoverable) R.string.lumen_import_pdf_hint else R.string.lumen_import_pdf_loss))
            },
            confirmButton = {
                Column(horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                    PdfImportButton(prompt.primary, InkButtonStyle.Primary) { flow.decidePdf(prompt.primary) }
                    PdfImportButton(prompt.secondary, InkButtonStyle.Secondary) { flow.decidePdf(prompt.secondary) }
                }
            },
        )
    }
    flow.officeChoicePrompt?.let { fileName ->
        OfficeImportChoiceDialog(
            fileName = fileName,
            onDismiss = { flow.decideOfficeFormat(null) },
            onConfirm = { format -> flow.decideOfficeFormat(format) },
        )
    }
    flow.duplicatePdfPrompt?.let { (fileName, matchedByContent) ->
        DuplicatePdfDialog(
            fileName = fileName,
            matchedByContent = matchedByContent,
            onDismiss = { flow.decideDuplicatePdf(null) },
            onAction = { action -> flow.decideDuplicatePdf(action) },
        )
    }
}

@Composable
private fun PdfImportButton(choice: PdfImport, style: InkButtonStyle, onClick: () -> Unit) {
    val label = when (choice) {
        PdfImport.Read -> R.string.lumen_import_read
        PdfImport.Recover -> R.string.lumen_import_recover
        PdfImport.Notebook -> R.string.lumen_import_pdf_notebook
    }
    if (style == InkButtonStyle.Secondary) TonalAction(stringResource(label), onClick, Modifier.testTag("importPdf${choice.name}"))
    else InkButton(stringResource(label), onClick, style = style, modifier = Modifier.testTag("importPdf${choice.name}"))
}

@Composable
private fun DuplicateImportDialog(
    prompt: ImportDuplicatePrompt,
    lumen: Boolean,
    onDecide: (ImportDuplicateChoice, Boolean) -> Unit,
) {
    val ink = LocalInkColors.current
    var applyToRest by remember(prompt.name) { mutableStateOf(false) }
    InkAlertDialog(
        onDismissRequest = { onDecide(ImportDuplicateChoice.Skip, applyToRest) },
        title = { Text(stringResource(R.string.imp_duplicate_title)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(Spacing.s3)) {
                Text(
                    stringResource(R.string.imp_duplicate_body, if (lumen) isolate(prompt.name) else prompt.name),
                    style = MaterialTheme.typography.bodyMedium,
                    color = ink.onSurfaceMuted,
                )
                if (prompt.remainingDuplicates > 0) {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
                        modifier = Modifier
                            .fillMaxWidth()
                            .heightIn(min = 48.dp)
                            .toggleable(value = applyToRest, role = Role.Checkbox) { applyToRest = it }
                            .testTag("importDuplicateApplyAll"),
                    ) {
                        InkCheckbox(checked = applyToRest, onCheckedChange = null)
                        Text(
                            pluralStringResource(R.plurals.imp_duplicate_apply_rest, prompt.remainingDuplicates, prompt.remainingDuplicates)
                                .let { if (lumen) importCounts(it) else it },
                            style = MaterialTheme.typography.bodyMedium,
                            color = ink.onSurface,
                        )
                    }
                }
            }
        },
        confirmButton = {
            InkButton(
                stringResource(R.string.imp_duplicate_import_anyway),
                { onDecide(ImportDuplicateChoice.ImportAnyway, applyToRest) },
                modifier = Modifier.testTag("importDuplicateAnyway"),
            )
        },
        dismissButton = {
            InkButton(
                stringResource(R.string.imp_duplicate_skip),
                { onDecide(ImportDuplicateChoice.Skip, applyToRest) },
                style = InkButtonStyle.Quiet,
                modifier = Modifier.testTag("importDuplicateSkip"),
            )
        },
        modifier = Modifier.testTag("importDuplicateDialog"),
    )
}

@Composable
private fun ArchivePasswordDialog(
    prompt: ArchivePasswordPrompt,
    lumen: Boolean,
    onDismiss: () -> Unit,
    onSkip: () -> Unit,
    onSubmit: (String) -> Unit,
) {
    val ink = LocalInkColors.current
    var password by remember(prompt.fileName) { mutableStateOf("") }
    InkAlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.ex_encrypted_import_title)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(Spacing.s3)) {
                Text(
                    stringResource(R.string.ex_encrypted_import_body, if (lumen) isolate(prompt.fileName) else prompt.fileName),
                    style = MaterialTheme.typography.bodyMedium,
                    color = ink.onSurfaceMuted,
                )
                InkPasswordField(
                    value = password,
                    onValueChange = { password = it },
                    label = stringResource(R.string.enc_password),
                    showLabel = stringResource(R.string.password_show),
                    hideLabel = stringResource(R.string.password_hide),
                    error = prompt.error,
                    fieldModifier = Modifier.testTag("importArchivePassword"),
                )
                if (lumen) TonalAction(
                    stringResource(R.string.imp_zip_dont_know), onSkip, Modifier.fillMaxWidth().testTag("importArchiveDontKnow"),
                ) else InkButton(
                    stringResource(R.string.imp_zip_dont_know),
                    onSkip,
                    style = InkButtonStyle.Secondary,
                    modifier = Modifier.fillMaxWidth().testTag("importArchiveDontKnow"),
                )
            }
        },
        confirmButton = {
            InkButton(
                stringResource(R.string.imp_start),
                { onSubmit(password) },
                modifier = Modifier.testTag("importArchivePasswordConfirm"),
            )
        },
        dismissButton = {
            InkButton(
                stringResource(R.string.cancel),
                onDismiss,
                style = InkButtonStyle.Quiet,
                modifier = Modifier.testTag("importArchivePasswordCancel"),
            )
        },
        modifier = Modifier.testTag("importArchivePasswordDialog"),
    )
}

@Composable
private fun SheetHeader(flow: ImportFlow, lumen: Boolean) {
    val ink = LocalInkColors.current
    val title = when (flow.step) {
        ImportStep.Pick -> stringResource(R.string.imp_title)
        ImportStep.Source -> flow.app?.name() ?: ""
        else -> stringResource(R.string.imp_importing)
    }
    if (lumen) {
        LumenImportHeader(
            if (flow.step == ImportStep.Pick) stringResource(R.string.imp_banner_title) else title,
            flow::close,
            if (flow.step == ImportStep.Source) flow::back else null,
        )
        return
    }
    Box(Modifier.fillMaxWidth().height(64.dp).padding(horizontal = Spacing.s3)) {
        if (flow.step == ImportStep.Source) {
            InkButton(stringResource(R.string.back), { flow.back() }, style = InkButtonStyle.Quiet, icon = painterResource(R.drawable.ic_chevron_left), modifier = Modifier.align(Alignment.CenterStart).testTag("importBack"))
        }
        Text(
            title,
            style = MaterialTheme.typography.titleMedium,
            fontWeight = FontWeight.SemiBold,
            textAlign = TextAlign.Center,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.align(Alignment.Center).padding(horizontal = 96.dp).semantics { heading() },
        )
        run {
            InkIconButton(painterResource(R.drawable.ic_close), stringResource(R.string.close), { flow.close() }, modifier = Modifier.align(Alignment.CenterEnd).testTag("importClose"), tint = ink.onSurfaceMuted)
        }
    }
    HorizontalDivider(color = ink.outline)
}

/** Step 1 (Choose app A1). */
@Composable
private fun PickStep(flow: ImportFlow, onExportLibrary: (() -> Unit)?, lumen: Boolean) {
    val ink = LocalInkColors.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    val apps = flow.apps
    val groups = ImportApps.groups(flow.query, apps) { app -> uiResources.getString(app.what) + " " + uiResources.getString(app.accepts) }
    val inset = if (lumen && androidx.compose.ui.platform.LocalConfiguration.current.screenWidthDp >= 600) 32.dp else Spacing.s4
    Column(
        Modifier.verticalScroll(rememberScrollState()).padding(
            horizontal = if (lumen) inset else Spacing.s6,
        ).padding(top = if (lumen) Spacing.s2 else 20.dp, bottom = Spacing.s6),
        verticalArrangement = Arrangement.spacedBy(if (lumen) Spacing.s3 else Spacing.s4),
    ) {
        if (lumen) {
            ImportAvailability()
            if (flow.allSources) {
                InkSearchField(
                    flow.query, { flow.query = it }, stringResource(R.string.imp_search_hint),
                    stringResource(R.string.clear_search), fieldModifier = Modifier.testTag("importSearch"), lumen = true,
                )
            } else Text(stringResource(R.string.lumen_import_hint), style = MaterialTheme.typography.bodyLarge, color = ink.onSurfaceMuted)
        } else {
            Banner()
            SearchBox(flow.query, onChange = { flow.query = it }, lumen = false)
        }
        if (groups.isEmpty()) {
            Text(
                stringResource(R.string.imp_no_match),
                style = MaterialTheme.typography.bodyMedium,
                color = ink.onSurfaceMuted,
                modifier = Modifier.padding(vertical = Spacing.s3).testTag("importNoMatch"),
            )
        }
        if (lumen) {
            val visible = groups.flatMap { it.apps }
            LumenImportSources(if (flow.allSources) visible else featuredSources(visible), flow::choose)
            if (!flow.allSources) {
                InkButton(
                    stringResource(R.string.lumen_import_more_apps), { flow.allSources = true },
                    Modifier.testTag("importAll"), style = InkButtonStyle.Quiet, icon = painterResource(R.drawable.ic_more),
                )
                EarlierImports(flow.history)
            }
        } else BoxWithConstraints {
            val columns = if (maxWidth >= 480.dp && LocalDensity.current.fontScale < 1.5f) 2 else 1
            Column(verticalArrangement = Arrangement.spacedBy(Spacing.s4)) {
                groups.forEach { g ->
                    Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                        GroupTitle(stringResource(g.group.label))
                        g.apps.chunked(columns).forEach { row ->
                            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                                row.forEach { app -> AppRow(app, Modifier.weight(1f)) { flow.choose(app) } }
                                repeat(columns - row.size) { Spacer(Modifier.weight(1f)) }
                            }
                        }
                    }
                }
            }
        }
        InkButton(stringResource(R.string.import_how_to), { flow.howTo = true }, style = InkButtonStyle.Quiet, icon = painterResource(R.drawable.ic_info), modifier = Modifier.testTag("importHowTo"))
        if (flow.howTo) HowToExportDialog(apps) { flow.howTo = false }
        if (onExportLibrary != null) {
            InkButton(stringResource(R.string.ex_export_library), onExportLibrary, style = InkButtonStyle.Quiet, icon = painterResource(R.drawable.ic_share), modifier = Modifier.align(Alignment.CenterHorizontally).testTag("exportLibrary"))
        }
    }
}

@Composable
private fun GroupTitle(text: String) {
    // Small capitals as in the prototype; Arabic has no case, and its Latin names stay as written.
    val ltr = androidx.compose.ui.platform.LocalLayoutDirection.current == androidx.compose.ui.unit.LayoutDirection.Ltr
    Text(
        if (ltr) text.uppercase() else text,
        style = MaterialTheme.typography.labelMedium.copy(fontSize = 13.sp, letterSpacing = 0.4.sp),
        fontWeight = FontWeight.SemiBold,
        color = LocalInkColors.current.onSurfaceMuted,
        modifier = Modifier.padding(top = Spacing.s1).semantics { heading() },
    )
}

/** "Bring your notes along": other apps' tiles, a dashed arrow and Inkstead's mark. */
@Composable
private fun Banner() {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(20.dp),
        modifier = Modifier.fillMaxWidth().background(ink.surface, RoundedCornerShape(16.dp)).padding(horizontal = 20.dp, vertical = 18.dp),
    ) {
        BoxWithConstraints(Modifier.weight(1f)) {
            val roomy = maxWidth >= 300.dp
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(20.dp)) {
                if (roomy) {
                    Box(Modifier.size(width = 76.dp, height = 64.dp).clearAndSetSemantics {}) {
                        MiniTile("N", Modifier.offset(0.dp, 14.dp).rotate(-8f), ink.onSurfaceMuted)
                        MiniTile("O", Modifier.offset(16.dp, 4.dp), ink.onSurfaceMuted)
                        MiniTile("G", Modifier.offset(34.dp, 18.dp).rotate(6f), ink.onSurface)
                    }
                    DashedArrow()
                    InksteadMark(Modifier.size(56.dp))
                }
                Column(verticalArrangement = Arrangement.spacedBy(Spacing.s1)) {
                    Text(stringResource(R.string.imp_banner_title), style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold)
                    Text(stringResource(R.string.imp_banner_text), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
                }
            }
        }
    }
}

@Composable
private fun MiniTile(letter: String, modifier: Modifier, color: Color) {
    val ink = LocalInkColors.current
    Box(
        contentAlignment = Alignment.Center,
        modifier = modifier
            .size(40.dp)
            .background(ink.surfaceRaised, RoundedCornerShape(11.dp))
            .border(1.dp, ink.outline, RoundedCornerShape(11.dp)),
    ) {
        Text(letter, fontWeight = FontWeight.Bold, color = color)
    }
}

@Composable
private fun DashedArrow() {
    val color = LocalInkColors.current.outlineStrong
    val rtl = androidx.compose.ui.platform.LocalLayoutDirection.current == androidx.compose.ui.unit.LayoutDirection.Rtl
    Canvas(Modifier.size(width = 40.dp, height = 16.dp).then(if (rtl) Modifier.rotate(180f) else Modifier)) {
        val k = size.width / 40f
        val w = 2.dp.toPx()
        drawLine(color, Offset(2 * k, 8 * k), Offset(34 * k, 8 * k), w, StrokeCap.Round, PathEffect.dashPathEffect(floatArrayOf(3 * k, 4 * k)))
        drawLine(color, Offset(30 * k, 3 * k), Offset(36 * k, 8 * k), w, StrokeCap.Round)
        drawLine(color, Offset(30 * k, 13 * k), Offset(36 * k, 8 * k), w, StrokeCap.Round)
    }
}

/** Inkstead's mark (design/logo/inkstead-mark.svg): the door in the arch on the teal square. */
@Composable
internal fun InksteadMark(modifier: Modifier) {
    Canvas(modifier) {
        val k = size.minDimension / 120f
        drawRoundRect(
            Brush.linearGradient(listOf(Color(0xFF18B3C4), Color(0xFF00687A), Color(0xFF00313A)), Offset.Zero, Offset(size.width, size.height)), // ink-content: the Inkstead mark in its brand colors (design/logo/inkstead-mark.svg)
            cornerRadius = CornerRadius(27 * k),
        )
        val arch = androidx.compose.ui.graphics.Path().apply {
            moveTo(32 * k, 96 * k)
            lineTo(32 * k, 58 * k)
            arcTo(Rect(32 * k, 30 * k, 88 * k, 86 * k), 180f, 180f, false)
            lineTo(88 * k, 96 * k)
            close()
        }
        drawPath(arch, Color.White) // ink-content: the Inkstead mark in its brand colors (design/logo/inkstead-mark.svg)
        val door = androidx.compose.ui.graphics.Path().apply {
            moveTo(52 * k, 96 * k)
            lineTo(52 * k, 72 * k)
            arcTo(Rect(52 * k, 64 * k, 68 * k, 80 * k), 180f, 180f, false)
            lineTo(68 * k, 96 * k)
            close()
        }
        drawPath(door, InkTokens.Ink.hlYellow)
        drawCircle(Color(0xFF00687A), 5 * k, Offset(60 * k, 46 * k)) // ink-content: the Inkstead mark in its brand colors (design/logo/inkstead-mark.svg)
    }
}

@Composable
private fun SearchBox(query: String, onChange: (String) -> Unit, lumen: Boolean) {
    val ink = LocalInkColors.current
    val label = stringResource(R.string.imp_search_label)
    BasicTextField(
        value = query,
        onValueChange = onChange,
        singleLine = true,
        textStyle = MaterialTheme.typography.bodyLarge.copy(color = ink.onSurface),
        cursorBrush = SolidColor(ink.accent),
        modifier = Modifier.fillMaxWidth().semantics { contentDescription = label }.testTag("importSearch"),
        decorationBox = { field ->
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
                modifier = Modifier
                    .heightIn(min = if (lumen) 48.dp else 44.dp)
                    .background(if (lumen) ink.surfaceRaised else ink.surface, RoundedCornerShape(12.dp))
                    .border(1.dp, ink.outline, RoundedCornerShape(12.dp))
                    .padding(horizontal = Spacing.s3),
            ) {
                Icon(painterResource(R.drawable.ic_search), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(18.dp))
                Box(Modifier.weight(1f)) {
                    if (query.isEmpty()) {
                        Text(stringResource(R.string.imp_search_hint), style = MaterialTheme.typography.bodyLarge, color = ink.onSurfaceMuted, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    }
                    field()
                }
            }
        },
    )
}

@Composable
private fun AppRow(app: ImportApp, modifier: Modifier, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    val name = app.name()
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
        modifier = modifier
            .heightIn(min = 68.dp)
            .clip(RoundedCornerShape(14.dp))
            .border(1.dp, ink.outline, RoundedCornerShape(14.dp))
            .background(ink.surfaceRaised)
            .clickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = Spacing.s3, vertical = 10.dp)
            .testTag("importApp-${app.name}"),
    ) {
        Box(Modifier.size(40.dp).background(ink.surfaceSunken, RoundedCornerShape(10.dp)).clearAndSetSemantics {}, contentAlignment = Alignment.Center) {
            Text(app.initial, fontWeight = FontWeight.Bold, fontSize = 15.sp, color = ink.onSurface)
        }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(name, style = MaterialTheme.typography.bodyLarge, fontWeight = FontWeight.SemiBold)
            Text(stringResource(app.what), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
        }
        Icon(painterResource(R.drawable.ic_chevron_right), contentDescription = null, tint = ink.outlineStrong, modifier = Modifier.size(16.dp))
    }
}

/** Step 2 (Choose backup A1): how to get the notes out, then the export. */
@Composable
private fun SourceStep(flow: ImportFlow, lumen: Boolean) {
    val ink = LocalInkColors.current
    val app = flow.app ?: return
    val picked = flow.picked
    Column(
        Modifier.verticalScroll(rememberScrollState()).padding(
            horizontal = if (lumen) Spacing.s4 else Spacing.s6,
        ).padding(top = if (lumen) Spacing.s1 else 20.dp, bottom = Spacing.s6),
        verticalArrangement = Arrangement.spacedBy(20.dp),
    ) {
        Column(Modifier.importSection(lumen), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            GroupTitle(stringResource(R.string.imp_get_out, app.name()))
            val steps = if (flow.usesAccount(app)) listOf(R.string.import_onenote_step1, R.string.import_onenote_step2) else app.steps
            steps.forEachIndexed { i, step ->
                Row {
                    Text("${i + 1}.", style = MaterialTheme.typography.bodyLarge, modifier = Modifier.width(20.dp))
                    Text(stringResource(step), style = MaterialTheme.typography.bodyLarge)
                }
            }
        }
        val online = if (lumen) ImportAvailability(picked?.partial == true) else true
        if (flow.usesAccount(app)) {
            AccountStep(flow, lumen, online)
        } else Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            GroupTitle(stringResource(R.string.imp_choose_export))
            if (picked == null) {
                if (lumen) LumenChooseExport(app, stringResource(app.accepts), flow::chooseExport)
                else ChooseButton(app) { flow.chooseExport() }
                if (app.takesBackup) {
                    InkButton(stringResource(R.string.imp_choose_folder), { flow.chooseBackupFolder() }, style = InkButtonStyle.Quiet, icon = painterResource(R.drawable.ic_folder), modifier = Modifier.testTag("importChooseFolder"))
                }
                if (flow.offersServer(app)) {
                    InkButton(stringResource(R.string.imp_choose_server), { flow.chooseServer() }, style = InkButtonStyle.Quiet, icon = painterResource(R.drawable.ic_cloud), modifier = Modifier.testTag("importChooseServer"))
                }
            } else {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
                    modifier = Modifier
                        .fillMaxWidth()
                        .background(ink.accentContainer, RoundedCornerShape(14.dp))
                        .padding(start = 14.dp, end = Spacing.s1, top = Spacing.s1, bottom = Spacing.s1)
                        .heightIn(min = 56.dp)
                        .testTag("importPicked"),
                ) {
                    Icon(
                        painterResource(if (picked.tree) R.drawable.ic_folder else R.drawable.ic_file),
                        contentDescription = null,
                        tint = ink.onAccentContainer,
                    )
                    Column(Modifier.weight(1f)) {
                        Text(if (lumen && picked.uris.size > 1) importCounts(picked.label) else picked.label, style = MaterialTheme.typography.bodyLarge, fontWeight = FontWeight.SemiBold, color = ink.onAccentContainer, maxLines = 2, overflow = TextOverflow.MiddleEllipsis)
                        if (picked.meta.isNotEmpty()) Text(if (lumen && !picked.tree) importLtr(picked.meta) else picked.meta, style = MaterialTheme.typography.bodySmall, color = ink.onAccentContainer)
                    }
                    InkButton(stringResource(R.string.imp_change), { if (picked.serverCopy != null) flow.chooseServer() else flow.chooseExport() }, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("importChange"))
                }
            }
        }
        if (app.signsIn && flow.oneNoteFile) {
            InkButton(stringResource(R.string.import_onenote_use_account), { flow.oneNoteFile = false }, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("importOneNoteUseAccount"))
        }
        if (app.offersPdfFallback) {
            InkButton(
                stringResource(R.string.imp_only_pdfs),
                { flow.switchToPdfImport() },
                style = InkButtonStyle.Quiet,
                modifier = Modifier.testTag("importOnlyPdfs"),
            )
        }
        if (lumen) ImportDestination(flow)
        if (app.options.isNotEmpty()) OptionsStep(flow, app, lumen)
        val ready = !lumen || if (flow.usesAccount(app)) online else picked?.partial != true
        InkButton(stringResource(R.string.imp_start), { flow.run(lumen) }, enabled = ready && flow.canStart(app), modifier = Modifier.fillMaxWidth().heightIn(min = 52.dp).testTag("importStart"))
    }
}

/** "3. Options": what to keep, and whether to read the handwriting now. */
@Composable
private fun OptionsStep(flow: ImportFlow, app: ImportApp, lumen: Boolean) {
    val ink = LocalInkColors.current
    Column(Modifier.importSection(lumen), verticalArrangement = Arrangement.spacedBy(4.dp)) {
        GroupTitle(stringResource(R.string.import_options_title))
        app.options.forEach { option ->
            val on = option.isOn(flow.choices)
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(min = 48.dp)
                    .toggleable(value = on, role = Role.Switch) { flow.choices = option.toggled(flow.choices) }
                    .padding(vertical = 4.dp)
                    .testTag("importOption-${option.name}"),
            ) {
                Column(Modifier.weight(1f)) {
                    Text(stringResource(option.label), style = MaterialTheme.typography.bodyLarge, fontWeight = FontWeight.SemiBold)
                    Text(stringResource(option.meta), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                }
                InkSwitch(checked = on, onCheckedChange = null)
            }
        }
    }
}

@get:StringRes
private val ImportOption.label: Int
    get() = when (this) {
        ImportOption.Folders -> R.string.import_opt_folders
        ImportOption.Ink -> R.string.import_opt_ink
        ImportOption.Recordings -> R.string.import_opt_audio
        ImportOption.Recognize -> R.string.import_opt_search
    }

@get:StringRes
private val ImportOption.meta: Int
    get() = when (this) {
        ImportOption.Folders -> R.string.import_opt_folders_meta
        ImportOption.Ink -> R.string.import_opt_ink_meta
        ImportOption.Recordings -> R.string.import_opt_audio_meta
        ImportOption.Recognize -> R.string.import_opt_search_meta
    }

/** OneNote's step 2: sign in with Microsoft, then tick the notebooks. */
@Composable
private fun AccountStep(flow: ImportFlow, lumen: Boolean, online: Boolean) {
    val ink = LocalInkColors.current
    Column(Modifier.importSection(lumen), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        GroupTitle(stringResource(R.string.import_connect_title))
        flow.signInError?.let {
            Text(it, style = MaterialTheme.typography.bodySmall, color = ink.danger, modifier = Modifier.testTag("importOneNoteError"))
        }
        if (flow.oneNote == null) {
            val configured = flow.oneNoteConfigured
            org.inkstead.inkdesign.InkButton(
                onClick = { flow.signInToMicrosoft() },
                enabled = online && configured && !flow.signingIn,
                modifier = Modifier.fillMaxWidth().heightIn(min = 52.dp).testTag("importOneNoteSignIn"),
            ) {
                if (flow.signingIn) {
                    CircularProgressIndicator(Modifier.size(18.dp), color = androidx.compose.material3.LocalContentColor.current, strokeWidth = 2.dp)
                } else {
                    Icon(painterResource(R.drawable.ic_lock), contentDescription = null, modifier = Modifier.size(18.dp))
                }
                Text(stringResource(R.string.import_onenote_sign_in), fontWeight = FontWeight.SemiBold, modifier = Modifier.padding(start = Spacing.s2))
            }
            if (!configured) {
                Text(
                    stringResource(R.string.import_not_configured),
                    style = MaterialTheme.typography.bodySmall,
                    color = ink.onSurfaceMuted,
                    modifier = Modifier.testTag("importOneNoteNotConfigured"),
                )
            }
            Text(stringResource(R.string.import_onenote_read_only), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
        } else {
            Surface(color = ink.surface, shape = RoundedCornerShape(14.dp), border = BorderStroke(1.dp, ink.outline)) {
                Column {
                    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(start = 14.dp)) {
                        Text(stringResource(R.string.import_onenote_signed_in), fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f))
                        InkButton(stringResource(R.string.import_onenote_sign_out), { flow.signOut() }, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("importOneNoteSignOut"))
                    }
                    if (flow.oneNoteBooks.isEmpty()) {
                        Text(stringResource(R.string.import_onenote_none), style = MaterialTheme.typography.bodySmall, modifier = Modifier.padding(14.dp))
                    }
                    flow.oneNoteBooks.forEach { book ->
                        val on = book.id in flow.chosenBooks
                        HorizontalDivider(color = ink.outline)
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
                            modifier = Modifier
                                .fillMaxWidth()
                                .heightIn(min = 56.dp)
                                .toggleable(value = on, role = Role.Checkbox) { flow.toggleBook(book.id) }
                                .padding(horizontal = 14.dp)
                                .testTag("importOneNoteBook-${book.id}"),
                        ) {
                            InkCheckbox(checked = on, onCheckedChange = null)
                            Column(Modifier.weight(1f)) {
                                Text(book.name, fontWeight = FontWeight.SemiBold)
                                Text(
                                    stringResource(R.string.import_onenote_sections, book.sections.size).let { if (lumen) importCounts(it) else it },
                                    style = MaterialTheme.typography.bodySmall,
                                    color = ink.onSurfaceMuted,
                                )
                            }
                        }
                    }
                }
            }
        }
        InkButton(stringResource(R.string.import_onenote_use_file), { flow.oneNoteFile = true }, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("importOneNoteUseFile"))
    }
}

/** "How to export from each app": every app with its two steps. */
@Composable
private fun HowToExportDialog(apps: List<ImportApp>, onDismiss: () -> Unit) {
    val ink = LocalInkColors.current
    org.inkstead.app.design.InkAlertDialog(
        onDismissRequest = onDismiss,
        confirmButton = { InkButton(stringResource(R.string.done), onDismiss, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("howToDone")) },
        title = { Text(stringResource(R.string.import_how_to)) },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState()).testTag("importHowToList"), verticalArrangement = Arrangement.spacedBy(Spacing.s3)) {
                apps.forEach { app ->
                    Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text(app.name(), fontWeight = FontWeight.SemiBold, modifier = Modifier.semantics { heading() })
                        app.steps.forEachIndexed { i, step ->
                            Text("${i + 1}. " + stringResource(step), style = MaterialTheme.typography.bodySmall)
                        }
                        if (app.signsIn) {
                            Text(stringResource(R.string.import_how_to_onenote), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                        }
                        Text(stringResource(R.string.import_how_to_takes, stringResource(app.accepts)), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                    }
                }
            }
        },
    )
}

/** "Choose in Files" on a dashed field, with what the app's export looks like. */
@Composable
private fun ChooseButton(app: ImportApp, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    val dash = ink.outlineStrong
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(6.dp, Alignment.CenterVertically),
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 108.dp)
            .clip(RoundedCornerShape(14.dp))
            .background(ink.surface)
            .drawBehind {
                val w = 1.5.dp.toPx()
                drawRoundRect(
                    dash,
                    topLeft = Offset(w / 2, w / 2),
                    size = androidx.compose.ui.geometry.Size(size.width - w, size.height - w),
                    cornerRadius = CornerRadius(14.dp.toPx()),
                    style = Stroke(width = w, pathEffect = PathEffect.dashPathEffect(floatArrayOf(6.dp.toPx(), 4.dp.toPx()))),
                )
            }
            .clickable(role = Role.Button, onClick = onClick)
            .padding(Spacing.s4)
            .testTag("importChoose"),
    ) {
        Icon(painterResource(if (app.pick == ImportPick.Folder) R.drawable.ic_folder else R.drawable.ic_import), contentDescription = null, tint = ink.accent)
        Text(stringResource(R.string.imp_choose_in_files), style = MaterialTheme.typography.bodyLarge, fontWeight = FontWeight.SemiBold)
        Text(stringResource(app.accepts), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted, textAlign = TextAlign.Center)
    }
}

/** Importing A2: the mark, the progress and the shelf that fills up. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun ImportingStep(flow: ImportFlow, lumen: Boolean) {
    val ink = LocalInkColors.current
    val app = flow.app ?: return
    val p = flow.progress
    val notebooks = app.bringsNotebooks
    val line = when {
        !p.counted -> stringResource(R.string.imp_progress_reading)
        notebooks -> stringResource(R.string.imp_progress_notebook, p.current, p.total)
        else -> stringResource(R.string.imp_progress_file, p.current, p.total)
    }
    Column(Modifier.verticalScroll(rememberScrollState()).padding(start = 28.dp, end = 28.dp, top = Spacing.s6, bottom = 26.dp), verticalArrangement = Arrangement.spacedBy(18.dp)) {
        if (lumen) {
            LumenImportProgress(stringResource(if (notebooks) R.string.imp_bringing_notebooks else R.string.imp_bringing_notes), line, p)
        } else Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(18.dp)) {
            InkLoader(ink.accent, InkTokens.Ink.hlYellow, Modifier.size(72.dp))
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(Spacing.s1)) {
                Text(
                    stringResource(if (notebooks) R.string.imp_bringing_notebooks else R.string.imp_bringing_notes),
                    style = MaterialTheme.typography.headlineSmall,
                    fontWeight = FontWeight.Bold,
                )
                Text(line, style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted, modifier = Modifier.testTag("importProgressText"))
            }
            if (p.counted) Text("${p.percent}%", style = MaterialTheme.typography.headlineMedium, fontWeight = FontWeight.Bold, color = ink.accent)
        }
        val label = stringResource(R.string.imp_progress_label)
        val bar = Modifier.fillMaxWidth().height(8.dp).clip(RoundedCornerShape(InkTokens.Radius.full)).semantics { contentDescription = label }
        if (p.counted) {
            LinearProgressIndicator(progress = { p.percent / 100f }, modifier = bar, color = ink.accent, trackColor = ink.surfaceSunken, drawStopIndicator = {}, gapSize = 0.dp)
        } else if (!lumen || lumenMotionMode() == LumenMotionMode.Full) {
            LinearProgressIndicator(modifier = bar, color = ink.accent, trackColor = ink.surfaceSunken, gapSize = 0.dp)
        }
        Shelf(flow.arrived, lumen)
        // Goodnotes and Notability notebooks count their pages as they come in (Importing A2).
        val countsPages = app.needs == org.inkstead.app.library.ImportNeeds.NotebookImporter
        if (p.counted || countsPages) {
            val stacked = LocalDensity.current.fontScale >= 1.5f
            val tiles: List<@Composable (Modifier) -> Unit> = buildList {
                if (p.counted) {
                    add { m ->
                        CountTile(
                            p.done.toString(),
                            pluralStringResource(if (notebooks) R.plurals.imp_tile_of_notebooks else R.plurals.imp_tile_of_files, p.total, p.total)
                                .let { if (lumen) importCounts(it) else it },
                            m.testTag("importDoneTile"),
                        )
                    }
                }
                if (countsPages) add { m -> CountTile(flow.pages.toString(), stringResource(R.string.imp_tile_pages), m.testTag("importPagesTile")) }
            }
            if (stacked) {
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) { tiles.forEach { it(Modifier.fillMaxWidth()) } }
            } else {
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.height(IntrinsicSize.Max)) {
                    tiles.forEach { it(Modifier.weight(1f).fillMaxHeight()) }
                    if (!lumen) repeat(3 - tiles.size) { Spacer(Modifier.weight(1f)) }
                }
            }
        }
        if (lumen && android.os.Build.VERSION.SDK_INT >= 33) {
            val context = LocalContext.current
            var allowed by remember { mutableStateOf(PostNotification.allowed(context)) }
            val permission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { allowed = it }
            if (!allowed) {
                InkButton(
                    stringResource(R.string.lumen_import_notify),
                    { permission.launch(android.Manifest.permission.POST_NOTIFICATIONS) },
                    style = InkButtonStyle.Quiet, modifier = Modifier.heightIn(min = 48.dp).testTag("importNotify"),
                )
            }
        }
        // The sheet may close while the import goes on; the banner and toast keep the person in control.
        FlowRow(
            horizontalArrangement = Arrangement.spacedBy(10.dp),
            verticalArrangement = Arrangement.spacedBy(Spacing.s2),
            itemVerticalAlignment = Alignment.CenterVertically,
            modifier = Modifier.fillMaxWidth(),
        ) {
            Text(
                stringResource(R.string.imp_background_hint),
                style = MaterialTheme.typography.bodySmall,
                color = ink.onSurfaceMuted,
                modifier = Modifier.weight(1f).widthIn(min = 180.dp),
            )
            InkButton(
                stringResource(R.string.imp_stop_import),
                { flow.stopImport() },
                style = InkButtonStyle.Danger,
                enabled = !flow.stopping,
                modifier = Modifier.heightIn(min = 48.dp).testTag("importStop"),
            )
            if (lumen) TonalAction(stringResource(R.string.imp_background), { flow.close() }, Modifier.testTag("importBackground"))
            else InkButton(stringResource(R.string.imp_background), { flow.close() }, style = InkButtonStyle.Secondary, modifier = Modifier.heightIn(min = 48.dp).testTag("importBackground"))
        }
    }
}

/**
 * Active import progress banner shown over the app when an import runs in the background (flow 1):
 * shows progress or a pending decision prompt, with Stop import and Show progress / Decide.
 */
@Composable
fun ImportProgressBanner(
    state: ActiveImportBannerState,
    onShowProgress: () -> Unit,
    onStopImport: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val ink = LocalInkColors.current
    val lumen = LocalAppSettings.current?.lumen?.importer == true
    val pct = state.progress.runningPercent
    val title = when {
        state.needsDecision -> stringResource(R.string.imp_banner_needs_decision)
        pct != null -> stringResource(R.string.imp_banner_importing_percent, pct)
        else -> stringResource(R.string.imp_importing)
    }
    val actionLabel = stringResource(
        if (state.action == ImportBannerAction.Decide) R.string.imp_banner_decide else R.string.imp_banner_show_progress,
    )
    Surface(
        color = if (state.needsDecision) ink.warningContainer else ink.surfaceRaised,
        shape = RoundedCornerShape(16.dp),
        border = BorderStroke(1.dp, if (state.needsDecision) ink.warning else ink.outline),
        shadowElevation = if (lumen) 0.dp else 6.dp,
        modifier = modifier.fillMaxWidth().testTag("importProgressBanner"),
    ) {
        Column(
            verticalArrangement = Arrangement.spacedBy(Spacing.s2),
            modifier = Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s3),
        ) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
            ) {
                Text(
                    if (lumen) importCounts(title) else title,
                    style = MaterialTheme.typography.titleSmall,
                    fontWeight = FontWeight.SemiBold,
                    color = ink.onSurface,
                    modifier = Modifier.weight(1f).testTag("importBannerTitle"),
                )
                InkButton(
                    stringResource(R.string.imp_stop_import),
                    onStopImport,
                    style = InkButtonStyle.Quiet,
                    enabled = !state.stopping,
                    modifier = Modifier.heightIn(min = if (lumen) 48.dp else 40.dp).testTag("importBannerStop"),
                )
                if (lumen && !state.needsDecision) TonalAction(
                    actionLabel, onShowProgress, Modifier.testTag("importBannerShowProgress"),
                ) else InkButton(
                    actionLabel,
                    onShowProgress,
                    style = if (state.needsDecision) InkButtonStyle.Primary else InkButtonStyle.Secondary,
                    modifier = Modifier.heightIn(min = if (lumen) 48.dp else 40.dp).testTag(if (state.needsDecision) "importBannerDecide" else "importBannerShowProgress"),
                )
            }
            if (!state.needsDecision) {
                val bar = Modifier.fillMaxWidth().height(6.dp).clip(RoundedCornerShape(InkTokens.Radius.full))
                if (state.progress.counted) {
                    LinearProgressIndicator(
                        progress = { state.progress.percent / 100f },
                        modifier = bar,
                        color = ink.accent,
                        trackColor = ink.surfaceSunken,
                        drawStopIndicator = {},
                        gapSize = 0.dp,
                    )
                } else if (!lumen || lumenMotionMode() == LumenMotionMode.Full) {
                    LinearProgressIndicator(
                        modifier = bar,
                        color = ink.accent,
                        trackColor = ink.surfaceSunken,
                        gapSize = 0.dp,
                    )
                }
            }
        }
    }
}

/** "Just arrived": the covers of what came in, in seven places on a shelf. */
@Composable
private fun Shelf(arrived: List<LibraryItem>, lumen: Boolean) {
    val ink = LocalInkColors.current
    val places = if (lumen) 3 else SHELF_PLACES
    val shown = arrived.takeLast(places)
    Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(stringResource(R.string.imp_just_arrived), style = MaterialTheme.typography.labelLarge, color = ink.onSurfaceMuted, modifier = Modifier.weight(1f))
            if (arrived.size > places) {
                val more = stringResource(R.string.imp_more, arrived.size - places)
                Text(if (lumen) importCounts(more) else more, style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted)
            }
        }
        Row(
            horizontalArrangement = Arrangement.spacedBy(10.dp),
            verticalAlignment = Alignment.Bottom,
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(topStart = 14.dp, topEnd = 14.dp, bottomStart = 14.dp, bottomEnd = 14.dp))
                .background(ink.surface)
                .drawBehind { drawRect(ink.outline, topLeft = Offset(0f, size.height - 4.dp.toPx())) }
                .padding(start = 14.dp, end = 14.dp, top = 14.dp, bottom = 4.dp)
                .testTag("importShelf"),
        ) {
            repeat(places) { i ->
                val item = shown.getOrNull(i)
                if (item != null) {
                    MiniCover(item, Modifier.size(width = 52.dp, height = 70.dp))
                } else {
                    val dash = ink.outline
                    Box(
                        Modifier.size(width = 52.dp, height = 70.dp).drawBehind {
                            val w = 1.5.dp.toPx()
                            drawRoundRect(
                                dash,
                                topLeft = Offset(w / 2, w / 2),
                                size = androidx.compose.ui.geometry.Size(size.width - w, size.height - w),
                                cornerRadius = CornerRadius(8.dp.toPx()),
                                style = Stroke(width = w, pathEffect = PathEffect.dashPathEffect(floatArrayOf(5.dp.toPx(), 4.dp.toPx()))),
                            )
                        },
                    )
                }
            }
        }
        Text(
            arrived.lastOrNull()?.let { stringResource(R.string.imp_arrived, isolate(shownName(it))) } ?: stringResource(R.string.imp_progress_reading),
            style = MaterialTheme.typography.bodySmall,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
    }
}

private const val SHELF_PLACES = 7

@Composable
private fun CountTile(value: String, label: String, modifier: Modifier = Modifier, big: Boolean = false) {
    val ink = LocalInkColors.current
    Column(modifier.background(ink.surface, RoundedCornerShape(if (big) 14.dp else 12.dp)).padding(horizontal = 14.dp, vertical = Spacing.s3)) {
        Text(value, style = if (big) MaterialTheme.typography.headlineMedium else MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.Bold)
        Text(label, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
    }
}

/** A row under "N things need a look". */
/** What the button beside a finding does: open the item, or say how to unlock it in the other app. */
private sealed interface LookAction {
    data class Open(val path: String) : LookAction
    data class Unlock(val app: String) : LookAction
}

private data class LookRow(
    val icon: Int,
    val title: String,
    val detail: String,
    val entries: List<String> = emptyList(),
    val action: LookAction? = null,
    val userTitle: Boolean = false,
)

private fun lookRows(context: Context, outcome: ImportOutcome): List<LookRow> = buildList {
    outcome.notebooksWithIssues.forEach { report ->
        add(
            LookRow(
                R.drawable.ic_notebook, report.title, report.issues.joinToString("\n") { NotebookFiles.issueLine(context.resources, it) },
                action = report.items.firstOrNull()?.let { LookAction.Open(it.path) },
                userTitle = true,
            ),
        )
    }
    val report = outcome.exchange.firstOrNull()
    if (report != null) {
        outcome.findings.forEach { finding ->
            val (title, detail) = findingText(context, finding, report)
            val icon = when (finding.id) {
                "encrypted", "encryptedText" -> R.drawable.ic_lock
                "missing" -> R.drawable.ic_image
                "links", "appLinks" -> R.drawable.ic_link
                else -> R.drawable.ic_alert
            }
            val source = when {
                outcome.app != ImportApp.Other -> outcome.app.title
                report.source == org.inkstead.app.exchange.ImportSource.OneNote -> "OneNote"
                report.source == org.inkstead.app.exchange.ImportSource.Evernote -> "Evernote"
                else -> null
            }
            val action = if ((finding.id == "encrypted" || finding.id == "encryptedText") && source != null) LookAction.Unlock(source) else null
            add(LookRow(icon, title, detail, finding.entries.take(if (finding.id == "plugins") 0 else 3), action))
        }
    }
    if (outcome.skippedDuplicates.isNotEmpty()) {
        add(LookRow(R.drawable.ic_file, context.resources.getQuantityString(R.plurals.imp_skipped_duplicates_title, outcome.skippedDuplicates.size, outcome.skippedDuplicates.size), outcome.skippedDuplicates.joinToString(", ")))
    }
    if (outcome.skippedPasswordArchives.isNotEmpty()) {
        add(LookRow(R.drawable.ic_lock, context.resources.getQuantityString(R.plurals.imp_skipped_password_title, outcome.skippedPasswordArchives.size, outcome.skippedPasswordArchives.size), outcome.skippedPasswordArchives.joinToString(", ")))
    }
    if (outcome.failed.isNotEmpty()) add(LookRow(R.drawable.ic_alert, context.getString(R.string.imp_failed_title), outcome.failed.joinToString(", ")))
    outcome.officeNote?.let { add(LookRow(R.drawable.ic_file, context.getString(R.string.office_title), it)) }
}

@Composable
private fun headline(outcome: ImportOutcome): String = when (outcome.unit) {
    ImportUnit.Notebooks -> pluralStringResource(R.plurals.imp_report_notebooks, outcome.count, outcome.count)
    ImportUnit.Notes -> pluralStringResource(R.plurals.imp_report_notes, outcome.count, outcome.count)
    ImportUnit.Items -> pluralStringResource(R.plurals.imp_report_items, outcome.count, outcome.count)
}

private fun subtitle(context: Context, outcome: ImportOutcome): String {
    val folder = isolate(folderLabel(context, outcome.folder))
    return if (outcome.app == ImportApp.Other) {
        context.getString(R.string.imp_report_into, folder)
    } else {
        context.getString(R.string.imp_report_from, outcome.app.title, folder)
    }
}

private fun statLabel(context: Context, stat: ImportStat): String = when (stat.kind) {
    StatKind.Notebooks -> if (stat.skipped > 0) context.getString(R.string.imp_stat_notebooks_skipped, stat.skipped) else context.getString(R.string.imp_stat_notebooks)
    StatKind.Items -> if (stat.skipped > 0) context.getString(R.string.imp_stat_items_skipped, stat.skipped) else context.getString(R.string.imp_stat_items)
    StatKind.Notes -> context.getString(R.string.imp_stat_notes)
    StatKind.Files -> context.getString(R.string.imp_stat_files)
    StatKind.Pages -> context.getString(R.string.imp_stat_pages)
    StatKind.Strokes -> context.getString(R.string.imp_stat_strokes)
    StatKind.Links -> context.getString(R.string.imp_stat_links)
}

/** Report A2: the check, how many came in and where, the numbers and what needs a look. */
@Composable
private fun ReportStep(flow: ImportFlow, outcome: ImportOutcome, lumen: Boolean) {
    val ink = LocalInkColors.current
    val host = LocalContext.current
    val sheetResources = androidx.compose.ui.platform.LocalResources.current
    // A dialog can supply its own host context while the sheet uses the selected app language.
    val context = remember(host, sheetResources, sheetResources.configuration.locales, lumen) {
        if (lumen) object : android.content.ContextWrapper(host) {
            override fun getResources() = sheetResources
        } else host
    }
    val rows = remember(outcome, context) { lookRows(context, outcome) }
    val title = headline(outcome)
    var unlockHelp by remember { mutableStateOf<String?>(null) }
    unlockHelp?.let { help ->
        org.inkstead.app.design.InkAlertDialog(
            onDismissRequest = { unlockHelp = null },
            confirmButton = { InkButton(stringResource(android.R.string.ok), { unlockHelp = null }, style = InkButtonStyle.Quiet) },
            title = { Text(stringResource(R.string.import_finding_unlock)) },
            text = { Text(help) },
        )
    }
    Column(Modifier.verticalScroll(rememberScrollState()).testTag("importReport")) {
        if (lumen) {
            val detail = subtitle(context, outcome)
            LumenImportResult(
                title,
                if (outcome.stopped) stringResource(R.string.lumen_import_stopped) + " " + detail else detail,
                rows.isNotEmpty() || outcome.stopped,
                flow::close,
            )
        } else Box(
            Modifier
                .fillMaxWidth()
                .background(ink.surfaceRaised)
                .drawBehind {
                    val step = 22.dp.toPx()
                    val r = 1.2.dp.toPx()
                    var y = step / 2
                    while (y < size.height) {
                        var x = step / 2
                        while (x < size.width) {
                            drawCircle(ink.outline, r, Offset(x, y))
                            x += step
                        }
                        y += step
                    }
                },
        ) {
            Column(
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(10.dp),
                modifier = Modifier.fillMaxWidth().padding(start = 28.dp, end = 28.dp, top = 30.dp, bottom = 22.dp),
            ) {
                Box(Modifier.size(68.dp).background(ink.accent, CircleShape), contentAlignment = Alignment.Center) {
                    Icon(painterResource(R.drawable.ic_check), contentDescription = null, tint = ink.onAccent, modifier = Modifier.size(36.dp))
                }
                Text(
                    title,
                    style = MaterialTheme.typography.headlineMedium,
                    fontWeight = FontWeight.Bold,
                    textAlign = TextAlign.Center,
                    modifier = Modifier.semantics { heading() }.testTag("reportTitle"),
                )
                Text(subtitle(context, outcome), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted, textAlign = TextAlign.Center)
            }
            InkIconButton(painterResource(R.drawable.ic_close), stringResource(R.string.close), { flow.close() }, modifier = Modifier
                    .align(Alignment.TopEnd)
                    .padding(14.dp)
                    .size(44.dp)
                    .background(ink.surfaceRaised, CircleShape)
                    .border(1.dp, ink.surfaceSunken, CircleShape)
                    .testTag("reportClose"), tint = ink.onSurface)
        }
        if (!lumen) HorizontalDivider(color = ink.surfaceSunken)
        Column(Modifier.padding(start = Spacing.s6, end = Spacing.s6, top = 18.dp, bottom = 22.dp), verticalArrangement = Arrangement.spacedBy(Spacing.s4)) {
            val stats = if (lumen) outcome.stats.filter { it.count > 0 || it.skipped > 0 } else outcome.stats
            val columns = when {
                !lumen -> 3
                LocalDensity.current.fontScale >= 1.3f -> 1
                else -> stats.size.coerceIn(1, 3)
            }
            stats.chunked(columns).forEach { row ->
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.height(IntrinsicSize.Max)) {
                    row.forEach { stat ->
                        val label = statLabel(context, stat)
                        CountTile("%,d".format(stat.count), if (lumen) importCounts(label) else label, Modifier.weight(1f).fillMaxHeight(), big = true)
                    }
                    repeat(columns - row.size) { Spacer(Modifier.weight(1f)) }
                }
            }
            if (rows.isEmpty()) {
                if (!lumen || !outcome.stopped) Text(stringResource(R.string.ex_report_clean), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
            } else {
                Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                    val review = pluralStringResource(R.plurals.imp_report_look, rows.size, rows.size)
                    Text(
                        if (lumen) importCounts(review) else review,
                        style = MaterialTheme.typography.titleSmall,
                        fontWeight = FontWeight.SemiBold,
                        modifier = Modifier.semantics { heading() },
                    )
                    Surface(
                        color = ink.warningContainer,
                        shape = RoundedCornerShape(14.dp),
                        border = BorderStroke(1.dp, ink.warningContainer),
                    ) {
                        Column {
                            rows.forEachIndexed { i, row ->
                                if (i > 0) HorizontalDivider(color = ink.warningContainer)
                                // Only generated headings contain counts. Notebook titles are user text.
                                val display = if (lumen && !row.userTitle) {
                                    row.copy(title = importCounts(row.title))
                                } else row
                                LookRowView(display, Modifier.testTag("finding-$i")) { action ->
                                    when (action) {
                                        is LookAction.Open -> flow.openItem(action.path)
                                        is LookAction.Unlock -> unlockHelp = unlockSteps(context, action.app)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            if (lumen) {
                TonalAction(stringResource(R.string.lumen_import_more), flow::importMore,
                    modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp).testTag("reportMore"))
            }
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s3)) {
                if (lumen) TonalAction(
                    stringResource(R.string.ex_report_save), { saveReport(context, outcome, title, rows) },
                    Modifier.weight(1f).heightIn(min = 50.dp).testTag("reportSave"),
                ) else InkButton(stringResource(R.string.ex_report_save), { saveReport(context, outcome, title, rows) }, style = InkButtonStyle.Secondary, modifier = Modifier.weight(1f).heightIn(min = 50.dp).testTag("reportSave"))
                InkButton(stringResource(R.string.ex_report_show), { flow.showInLibrary() }, modifier = Modifier.weight(1f).heightIn(min = 50.dp).testTag("reportShow"))
            }
        }
    }
}

/** How to remove a password in the app the notes came from. */
private fun unlockSteps(context: Context, app: String): String = when (app) {
    "OneNote" -> context.getString(R.string.import_unlock_onenote)
    "Evernote" -> context.getString(R.string.import_unlock_evernote)
    else -> context.getString(R.string.import_unlock_other, app)
}

@Composable
private fun LookRowView(row: LookRow, modifier: Modifier, onAction: (LookAction) -> Unit = {}) {
    val ink = LocalInkColors.current
    Row(modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = Spacing.s3), horizontalArrangement = Arrangement.spacedBy(Spacing.s3)) {
        Box(Modifier.size(36.dp).background(ink.warningContainer, RoundedCornerShape(10.dp)), contentAlignment = Alignment.Center) {
            Icon(painterResource(row.icon), contentDescription = null, tint = ink.warning, modifier = Modifier.size(20.dp))
        }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(row.title, style = MaterialTheme.typography.bodyLarge, fontWeight = FontWeight.SemiBold)
            Text(row.detail, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
            row.entries.forEach { entry ->
                Text(
                    entry,
                    style = MaterialTheme.typography.bodySmall.copy(fontFamily = androidx.compose.ui.text.font.FontFamily.Monospace),
                    color = ink.onSurfaceMuted,
                    maxLines = 1,
                    overflow = TextOverflow.MiddleEllipsis,
                )
            }
        }
        row.action?.let { action ->
            val label = stringResource(if (action is LookAction.Open) R.string.import_finding_open else R.string.import_finding_unlock)
            val button = Modifier.heightIn(min = 48.dp).testTag(if (action is LookAction.Open) "findingOpen" else "findingUnlock")
            if (LocalAppSettings.current?.lumen?.importer == true) TonalAction(label, { onAction(action) }, button)
            else InkButton(label, { onAction(action) }, button, style = InkButtonStyle.Secondary)
        }
    }
}

/** The report as a text file, shared. */
private fun saveReport(context: Context, outcome: ImportOutcome, title: String, rows: List<LookRow>) {
    val lines = mutableListOf(title, subtitle(context, outcome), "")
    outcome.stats.forEach { lines += "${it.count} ${statLabel(context, it)}" }
    rows.forEach { row ->
        lines += ""
        lines += row.title
        lines += row.detail
        row.entries.forEach { lines += "  $it" }
    }
    val dir = File(context.cacheDir, "export/${System.nanoTime()}").apply { mkdirs() }
    val name = LibraryPaths.fileName(outcome.folder).ifEmpty { outcome.app.title }
    val file = File(dir, LibraryPaths.cleanName("${context.getString(R.string.ex_report_file)} $name.txt") ?: "report.txt")
    file.writeText(lines.joinToString("\n"))
    shareFiles(context, listOf(file))
}

/* ---------------------------------------------------------------- small covers */

/** A small cover for the shelf and the Recent cards: a notebook's cover, a page for other kinds. */
@Composable
fun MiniCover(item: LibraryItem, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    if (item.kind == ItemKind.Notebook && !item.encrypted) {
        Box(modifier.clip(RoundedCornerShape(topStart = 4.dp, bottomStart = 4.dp, topEnd = 8.dp, bottomEnd = 8.dp))) {
            org.inkstead.app.looks.NotebookCover(item, fallback = { Box(Modifier.fillMaxSize().background(plainCoverColor(item))) })
            Box(Modifier.width(4.dp).fillMaxHeight().background(ink.outline))
        }
    } else {
        Box(
            contentAlignment = Alignment.Center,
            modifier = modifier
                .clip(RoundedCornerShape(4.dp))
                .background(if (item.kind == ItemKind.Folder) ink.accentContainer else ink.page)
                .border(1.dp, ink.outline, RoundedCornerShape(4.dp)),
        ) {
            Icon(painterResource(iconFor(item.kind, item.path)), contentDescription = null, tint = ink.outlineStrong, modifier = Modifier.size(18.dp))
        }
    }
}
