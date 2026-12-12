// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import android.app.Activity
import android.app.KeyguardManager
import android.content.ClipData
import android.content.Context
import android.content.ContextWrapper
import android.content.Intent
import android.net.Uri
import android.os.Looper
import android.os.PowerManager
import android.provider.DocumentsContract
import android.webkit.MimeTypeMap
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.annotation.StringRes
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.DialogProperties
import androidx.core.content.FileProvider
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.lumen.share.LumenExportResult
import org.inkstead.inkdesign.LumenSettingsTile
import org.inkstead.inkdesign.LumenTileHue
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkBottomSheet
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalAppLocked
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.InkLoader
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.encryption.AppLockController
import org.inkstead.app.encryption.AppLockGuards
import org.inkstead.app.exchange.EncryptedArchiveRules
import org.inkstead.app.exchange.EncryptedExportPasswordError
import org.inkstead.app.exchange.ExchangeBridge
import org.inkstead.app.exchange.ExchangeSupport
import org.inkstead.app.exchange.ExportFormat
import org.inkstead.app.exchange.ImportFinding
import org.inkstead.app.exchange.ImportReport
import org.inkstead.app.exchange.ImportSource
import org.inkstead.app.exchange.WaitingExports
import org.inkstead.app.library.LibraryPaths
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkPasswordField
import java.io.File
import java.text.DateFormat
import java.util.Date

/** What an [Exchange] needs: the core's export, null without it, and where the files go. Tests put in their own. */
internal class ExchangePorts(
    val support: ExchangeSupport?,
    /** Whether the device's screen is on and unlocked ([OpenGate]). */
    val device: (Context) -> Boolean = ::deviceInUse,
    val share: (Context, List<File>) -> Unit,
)

internal val LocalExchangePorts = staticCompositionLocalOf { ExchangePorts(ExchangeBridge.support, share = ::shareFiles) }

/**
 * Whether something may open now: only when this window is in use ([Lifecycle.State.RESUMED]), the screen is on, the
 * device isn't locked and Inkstead isn't either. A paused window isn't in use: the person may be leaving it. A lock that
 * is due comes on when its window comes back, so before that the window isn't in use. Inkstead's own lock is read last,
 * and whatever can't be read keeps it closed. Ask on the main thread right before opening, with nothing that suspends in
 * between. A short moment until the system opens it always remains.
 */
internal class OpenGate(private val window: Lifecycle, private val device: () -> Boolean, private val locked: () -> Boolean) {
    /** [device] says whether the device's screen is on and unlocked. */
    fun isOpen(): Boolean =
        runCatching { window.currentState == Lifecycle.State.RESUMED && device() && !locked() }.getOrDefault(false)
}

/** The screen is on and the device isn't locked. Fails when either can't be read. */
internal fun deviceInUse(context: Context): Boolean {
    val power = requireNotNull(context.getSystemService(PowerManager::class.java))
    val keyguard = requireNotNull(context.getSystemService(KeyguardManager::class.java))
    return power.isInteractive && !keyguard.isKeyguardLocked && !keyguard.isDeviceLocked
}

/** The exports that wait, in app storage that other apps can't be given anything from. */
private fun waitingExports(context: Context) =
    WaitingExports(root = File(context.noBackupFilesDir, "exports"), shared = File(context.cacheDir, "export"))

/** Opens finished exports, and only when [gate] says so at that moment. */
internal class ExportOpener(
    private val context: Context,
    private val ports: ExchangePorts,
    private val gate: OpenGate,
    val exports: WaitingExports,
) {
    val isOpen: Boolean get() = gate.isOpen()

    /**
     * Opens export [id] when [gate] is open. Otherwise, and when it couldn't be opened, it waits, and it never opens
     * again without a tap. [WaitingExportHost] then says that it couldn't be opened. False when the gate was closed,
     * so nothing was tried. Never throws. Main thread: anywhere else the gate counts as closed, because a lock or a
     * pause could come between reading it and opening.
     */
    fun open(id: String): Boolean {
        if (Looper.myLooper() != Looper.getMainLooper()) return false
        if (!gate.isOpen()) return false
        val files = exports.take(id) ?: return true
        // Again, after the files moved.
        if (!gate.isOpen()) {
            exports.putBack(id, failed = false)
            return false
        }
        try {
            ports.share(context, files)
        } catch (e: Exception) {
            // Only its kind: its text may have a name in it.
            android.util.Log.w("Inkstead", "The export couldn't be opened: ${e.javaClass.simpleName}")
            exports.putBack(id, failed = true)
            return true
        }
        exports.opened(id)
        return true
    }
}

@Composable
private fun rememberExportOpener(): ExportOpener {
    val app = LocalContext.current.applicationContext
    val ports = LocalExchangePorts.current
    val window = LocalLifecycleOwner.current.lifecycle
    return remember(app, ports, window) {
        ExportOpener(app, ports, OpenGate(window, { ports.device(app) }) { AppLockController.of(app).locked }, waitingExports(app))
    }
}

/**
 * Export from the library (M8, SYN-21, SYN-22): the work runs off the main thread and ends in
 * the share sheet. Imports (ORG-15, ORG-16) run in [ImportFlow]. Null when the core has no
 * export and import API.
 *
 * Every export here goes through [start]. When it ends, it opens only if this window is in use and nothing is
 * locked ([OpenGate]). Otherwise it waits in private storage, and [WaitingExportHost] asks the person after the unlock.
 * One that fails is reported there too.
 */
@Stable
class Exchange internal constructor(
    private val context: Context,
    private val repository: InkRepository,
    private val scope: CoroutineScope,
    private val support: ExchangeSupport?,
    private val opener: ExportOpener,
) {
    @get:StringRes
    var busy by mutableStateOf<Int?>(null)
        private set

    /** Exports the item at [path] ("" is the whole library) as [format]. */
    fun export(path: String, format: ExportFormat) = start { support, dir ->
        support.export(repository.library, path, format, dir.absolutePath, 300, false).map(::File)
    }

    /**
     * Exports several items in one go (#313, Select's Export), each in its first format (a
     * notebook or note as PDF, a folder as .zip), and shares the files together.
     */
    fun exportAll(items: List<org.inkstead.app.library.LibraryItem>) {
        val jobs = items.mapNotNull { item -> ExportFormat.formats(item.kind).firstOrNull()?.let { item.path to it } }
        if (jobs.isEmpty()) return
        start { support, dir ->
            jobs.flatMap { (path, format) -> support.export(repository.library, path, format, dir.absolutePath, 300, false).map(::File) }
        }
    }

    /**
     * Writes a password-encrypted `.zip.age` archive of the whole library and hands it to the
     * share sheet. Blocked while the app lock is active.
     */
    fun exportEncryptedLibrary(password: String, withHistory: Boolean = false) {
        if (password.isEmpty()) return
        if (!AppLockGuards.canExportEncrypted(AppLockController.of(context).locked)) return
        start { support, dir ->
            listOf(File(support.exportEncryptedLibrary(repository.library, dir.absolutePath, withHistory, password)))
        }
    }

    private fun start(make: (ExchangeSupport, File) -> List<File>) {
        val support = support ?: return
        if (busy != null) return
        busy = R.string.ex_exporting
        scope.launch {
            var id: String? = null
            try {
                // It also finishes when this screen goes away. Then it isn't opened here, so it waits.
                withContext(Dispatchers.IO + NonCancellable) { id = opener.exports.make { dir -> make(support, dir) } }
                // Back on the main thread whatever [scope] runs on (a test's composition resumes on the IO thread), so
                // the gate is read right before opening, with nothing in between.
                withContext(Dispatchers.Main.immediate) {
                    ensureActive()
                    busy = null
                    id?.let(opener::open)
                }
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                // Its empty folder is still there, and WaitingExportHost says that it didn't finish.
                // Only its kind: its text may have a note's name in it.
                android.util.Log.w("Inkstead", "The export failed: ${e.javaClass.simpleName}")
            } finally {
                busy = null
                id?.let(opener.exports::letGo)
            }
        }
    }
}

/** The library's [Exchange] for exports; null without the core API. Imports go through [ImportFlow]. */
@Composable
fun rememberExchange(repository: InkRepository): Exchange? {
    val app = LocalContext.current.applicationContext
    val scope = rememberCoroutineScope()
    val support = LocalExchangePorts.current.support
    val opener = rememberExportOpener()
    val exchange = remember(app, repository, support, opener) { Exchange(app, repository, scope, support, opener) }
    return if (support != null) exchange else null
}

/**
 * Asks about an export that wasn't opened when it finished, or that couldn't be. It also says when one didn't finish or
 * can't be checked, when a button can't do anything now, or when not all of a removed copy could be deleted. Once for the whole app, so also with a notebook open. Each question
 * says when its export started, which tells two of them apart, and never a name. Nothing shows while Inkstead is locked
 * or when that can't be read.
 *
 * "Later" and Back close a question without changing anything, also when storage keeps failing, so it never keeps
 * people from their notes. It's asked again when this window comes back, after an unlock and after a restart.
 */
@Composable
internal fun WaitingExportHost() {
    val context = LocalContext.current
    val window = LocalLifecycleOwner.current
    val scope = rememberCoroutineScope()
    val opener = rememberExportOpener()
    var found by remember(opener) { mutableStateOf(WaitingExports.Waiting()) }
    // The one that couldn't be removed, and the one whose button couldn't do anything right then.
    var notRemoved by remember(opener) { mutableStateOf<String?>(null) }
    var notNow by remember(opener) { mutableStateOf<String?>(null) }
    // What was put off. A rotation keeps it; leaving and coming back doesn't.
    var later by rememberSaveable { mutableStateOf(emptyList<String>()) }
    val locked = runCatching { AppLockController.of(context).locked }.getOrDefault(true)

    suspend fun look() {
        found = withContext(Dispatchers.IO) { runCatching { opener.exports.waiting() }.getOrDefault(found) }
    }

    fun remove(id: String, onlyNotWhole: Boolean) {
        notRemoved = null
        // It says so, and changes nothing. Later still works.
        notNow = if (opener.isOpen) null else id
        if (notNow == null) scope.launch {
            val removal = withContext(Dispatchers.IO + NonCancellable) {
                runCatching { opener.exports.remove(id, onlyNotWhole) }.getOrDefault(WaitingExports.Removal.Failed)
            }
            notRemoved = id.takeIf { removal == WaitingExports.Removal.Failed }
            // One that was kept is asked about again, as what it is now.
            look()
        }
    }
    DisposableEffect(window) {
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_STOP && context.activity()?.isChangingConfigurations != true) {
                later = emptyList()
                notNow = null
            }
        }
        window.lifecycle.addObserver(observer)
        onDispose { window.lifecycle.removeObserver(observer) }
    }
    LaunchedEffect(opener, window, locked) {
        if (locked) {
            later = emptyList()
        } else {
            // Each time this window comes back, after an unlock or a restart, and when an export ends, opens or goes.
            window.repeatOnLifecycle(Lifecycle.State.STARTED) { opener.exports.changes.collect { look() } }
        }
    }
    if (locked) return
    val lumen = LocalAppSettings.current?.lumen?.share == true
    val ready = found.ready.firstOrNull { it !in later }
    val unfinished = found.unfinished.firstOrNull { it !in later }
    val unreadable = found.unreadable.firstOrNull { it !in later }
    when {
        ready != null -> ExportQuestion(
            tag = "waitingExport",
            title = R.string.ex_waiting_title,
            text = when (ready) {
                notNow -> R.string.ex_export_not_now
                notRemoved -> R.string.ex_waiting_not_removed
                in found.notOpened -> R.string.ex_waiting_not_opened
                else -> R.string.ex_waiting_text
            },
            id = ready,
            onLater = { later = later + ready },
            buttons = {
                InkButton(
                    stringResource(R.string.ex_waiting_remove),
                    { remove(ready, onlyNotWhole = false) },
                    style = InkButtonStyle.Quiet,
                    modifier = Modifier.testTag("waitingExportRemove"),
                )
                InkButton(
                    stringResource(R.string.nb_share),
                    {
                        notRemoved = null
                        // Another window may have taken it. The next look shows what is left.
                        notNow = if (opener.open(ready)) null else ready
                        scope.launch { look() }
                    },
                    style = if (lumen) InkButtonStyle.Primary else InkButtonStyle.Quiet,
                    modifier = Modifier.testTag("waitingExportShare"),
                )
            },
        )
        unfinished != null -> ExportQuestion(
            tag = "unfinishedExport",
            title = null,
            text = when (unfinished) {
                notNow -> R.string.ex_export_not_now
                notRemoved -> R.string.ex_waiting_not_removed
                // It says what Done removes.
                else -> R.string.ex_export_unfinished
            },
            id = unfinished,
            onLater = { later = later + unfinished },
            buttons = {
                InkButton(
                    stringResource(R.string.done),
                    // What was left of it goes only now that the person has seen this, and only if it still isn't whole.
                    { remove(unfinished, onlyNotWhole = true) },
                    style = InkButtonStyle.Quiet,
                    modifier = Modifier.testTag("unfinishedExportDone"),
                )
            },
        )
        // Nothing is removed and nothing opens: it's only looked at again.
        unreadable != null -> ExportQuestion(
            tag = "unreadableExport",
            title = null,
            text = R.string.ex_export_unreadable,
            id = unreadable,
            onLater = { later = later + unreadable },
            buttons = {
                InkButton(
                    stringResource(R.string.library_retry),
                    { scope.launch { look() } },
                    style = InkButtonStyle.Quiet,
                    modifier = Modifier.testTag("unreadableExportRetry"),
                )
            },
        )
        found.leftovers && LEFTOVERS !in later -> ExportQuestion(
            tag = "exportLeftovers",
            title = null,
            text = R.string.ex_export_leftovers,
            id = null,
            onLater = { later = later + LEFTOVERS },
            buttons = {},
        )
    }
}

private const val LEFTOVERS = "leftovers"

private tailrec fun Context.activity(): Activity? = when (this) {
    is Activity -> this
    is ContextWrapper -> baseContext.activity()
    else -> null
}

/** One question of [WaitingExportHost], about the export [id] when it's about one. [tag] with "Later" is its Later button. */
@Composable
private fun ExportQuestion(
    tag: String,
    @StringRes title: Int?,
    @StringRes text: Int,
    id: String?,
    onLater: () -> Unit,
    buttons: @Composable () -> Unit,
) {
    val lumen = LocalAppSettings.current?.lumen?.share == true
    InkAlertDialog(
        onDismissRequest = onLater,
        // A tap beside it is too easy to make by accident.
        properties = DialogProperties(dismissOnClickOutside = false),
        confirmButton = buttons,
        dismissButton = {
            InkButton(stringResource(R.string.kb_later), onLater, style = InkButtonStyle.Quiet, modifier = Modifier.testTag(tag + "Later"))
        },
        title = title?.let { label ->
            {
                if (lumen && label == R.string.ex_waiting_title && text == R.string.ex_waiting_text) {
                    LumenExportResult(stringResource(label))
                } else {
                    Text(stringResource(label))
                }
            }
        },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                Text(stringResource(text))
                if (id != null) {
                    // With seconds, so two exports started in the same minute differ.
                    val started = remember(id) {
                        DateFormat.getDateTimeInstance(DateFormat.MEDIUM, DateFormat.MEDIUM).format(Date(WaitingExports.startedMs(id)))
                    }
                    Text(stringResource(R.string.ex_export_started, if (lumen) "\u2066$started\u2069" else started), modifier = Modifier.testTag("exportStarted"))
                }
            }
        },
        modifier = Modifier.testTag(tag),
    )
}

/** "Export as PDF" and the other formats of an item, for its context menu. */
@Composable
fun ExportMenuItems(kind: org.inkstead.app.library.ItemKind, onExport: (ExportFormat) -> Unit) {
    val lumen = LocalAppSettings.current?.lumen?.share == true
    ExportFormat.formats(kind).forEach { format ->
        DropdownMenuItem(
            text = { Text(stringResource(format.label)) },
            leadingIcon = {
                if (lumen && format != ExportFormat.Zip) {
                    when (format) {
                        ExportFormat.Pdf -> LumenSettingsTile(painterResource(R.drawable.ic_pdf), LumenTileHue.Red)
                        ExportFormat.Png -> LumenSettingsTile(painterResource(R.drawable.ic_image), LumenTileHue.Green)
                        ExportFormat.Markdown -> LumenSettingsTile(painterResource(R.drawable.ic_note), LumenTileHue.Blue)
                        ExportFormat.Zip -> Unit
                    }
                } else {
                    Icon(painterResource(R.drawable.ic_share), contentDescription = null)
                }
            },
            onClick = { onExport(format) },
            modifier = Modifier.testTag("export-${format.name}"),
        )
    }
}

@get:StringRes
private val ExportFormat.label: Int
    get() = when (this) {
        ExportFormat.Pdf -> R.string.ex_export_pdf
        ExportFormat.Png -> R.string.ex_export_png
        ExportFormat.Markdown -> R.string.ex_export_markdown
        ExportFormat.Zip -> R.string.ex_export_zip
    }

/** The progress of an export of [exchange]. */
@Composable
fun ExchangeDialogs(exchange: Exchange) {
    exchange.busy?.let { message ->
        InkAlertDialog(
            onDismissRequest = {},
            confirmButton = {},
            text = {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    InkLoader(LocalInkColors.current.accent, InkTokens.Ink.hlYellow, Modifier.size(32.dp))
                    Text(stringResource(message), style = MaterialTheme.typography.titleMedium, modifier = Modifier.padding(start = Spacing.s4))
                }
            },
            modifier = Modifier.testTag("exchangeProgress"),
        )
    }
}

/**
 * Password prompt for exporting the whole library as an encrypted `.zip.age` archive (flow 8).
 * Validates non-empty and matching passwords and blocks export while the app is locked.
 */
@Composable
fun EncryptedExportDialog(
    onDismiss: () -> Unit,
    onExport: (String) -> Unit,
) {
    val ink = LocalInkColors.current
    val appLocked = LocalAppLocked.current
    var password by remember { mutableStateOf("") }
    var confirm by remember { mutableStateOf("") }
    var error by remember { mutableStateOf<EncryptedExportPasswordError?>(null) }

    fun submit() {
        if (!AppLockGuards.canExportEncrypted(appLocked)) return
        val validation = EncryptedArchiveRules.validateExportPassword(password, confirm)
        if (validation != null) {
            error = validation
            return
        }
        onExport(password)
    }

    val errorText = when (error) {
        EncryptedExportPasswordError.EMPTY -> stringResource(R.string.ex_encrypted_password_required)
        EncryptedExportPasswordError.MISMATCH -> stringResource(R.string.enc_mismatch)
        null -> null
    }

    InkAlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.ex_export_encrypted_zip_age)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(Spacing.s3)) {
                Text(
                    stringResource(R.string.ex_export_encrypted_dialog_body),
                    style = MaterialTheme.typography.bodyMedium,
                    color = ink.onSurfaceMuted,
                )
                InkPasswordField(
                    value = password,
                    onValueChange = {
                        password = it
                        error = null
                    },
                    label = stringResource(R.string.enc_password),
                    showLabel = stringResource(R.string.password_show),
                    hideLabel = stringResource(R.string.password_hide),
                    error = if (error == EncryptedExportPasswordError.EMPTY) errorText else null,
                    fieldModifier = Modifier.testTag("encryptedExportPassword"),
                )
                InkPasswordField(
                    value = confirm,
                    onValueChange = {
                        confirm = it
                        error = null
                    },
                    label = stringResource(R.string.enc_repeat_password),
                    showLabel = stringResource(R.string.password_show),
                    hideLabel = stringResource(R.string.password_hide),
                    error = if (error == EncryptedExportPasswordError.MISMATCH) errorText else null,
                    fieldModifier = Modifier.testTag("encryptedExportConfirm"),
                )
            }
        },
        confirmButton = {
            InkButton(
                stringResource(R.string.ex_export_action),
                ::submit,
                enabled = !appLocked,
                modifier = Modifier.testTag("encryptedExportConfirmButton"),
            )
        },
        dismissButton = {
            InkButton(
                stringResource(R.string.cancel),
                onDismiss,
                style = InkButtonStyle.Quiet,
                modifier = Modifier.testTag("encryptedExportCancelButton"),
            )
        },
        modifier = Modifier.testTag("encryptedExportDialog"),
    )
}

/** A finding of the core's import report as its title and the line under it. */
internal fun findingText(context: Context, finding: ImportFinding, report: ImportReport): Pair<String, String> {
    val n = finding.count
    return when (finding.id) {
        "links" -> context.getString(R.string.ex_finding_links, n) to context.getString(R.string.ex_finding_links_detail)
        "unsafe" -> context.getString(R.string.ex_finding_unsafe, n) to context.getString(R.string.ex_finding_unsafe_detail)
        "encrypted" -> context.getString(R.string.ex_finding_encrypted, n) to context.getString(
            // A OneNote section is unlocked in OneNote, not unzipped.
            if (report.source == ImportSource.OneNote) R.string.ex_finding_encrypted_onenote_detail else R.string.ex_finding_encrypted_detail
        )
        "unreadable" -> context.getString(R.string.ex_finding_unreadable, n) to context.getString(R.string.ex_finding_unreadable_detail)
        "settings" -> context.getString(R.string.ex_finding_settings) to context.getString(R.string.ex_finding_settings_detail)
        "trash" -> context.getString(R.string.ex_finding_trash) to context.getString(R.string.ex_finding_trash_detail)
        "encryptedText" -> context.getString(R.string.ex_finding_encrypted_text, n) to context.getString(R.string.ex_finding_encrypted_text_detail)
        "missing" -> context.getString(R.string.ex_finding_missing, n) to context.getString(R.string.ex_finding_missing_detail)
        "unsupported" -> context.getString(R.string.ex_finding_unsupported, n) to context.getString(R.string.ex_finding_unsupported_detail)
        "appLinks" -> context.getString(R.string.ex_finding_app_links, n) to context.getString(R.string.ex_finding_app_links_detail)
        else -> context.getString(R.string.ex_finding_plugins) to
            context.getString(R.string.ex_finding_plugins_detail, report.plugins.joinToString(", "))
    }
}

/** Hands the exported files to the share sheet through the app's FileProvider. */
internal fun shareFiles(context: Context, files: List<File>) {
    if (files.isEmpty()) return
    val uris = files.map { FileProvider.getUriForFile(context, context.packageName + ".files", it) }
    val types = files.map { mimeOf(it.name) }.distinct()
    val send = if (uris.size == 1) {
        Intent(Intent.ACTION_SEND).putExtra(Intent.EXTRA_STREAM, uris[0])
    } else {
        Intent(Intent.ACTION_SEND_MULTIPLE).putParcelableArrayListExtra(Intent.EXTRA_STREAM, ArrayList(uris))
    }.apply {
        type = types.singleOrNull() ?: "*/*"
        clipData = ClipData.newRawUri(null, uris[0]).also { clip -> uris.drop(1).forEach { clip.addItem(ClipData.Item(it)) } }
        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
    }
    val chooser = Intent.createChooser(send, null).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    val controller = AppLockController.of(context)
    if (!controller.locked) {
        context.startActivity(chooser)
    } else {
        controller.runOrDeferWhileLocked {
            runCatching { context.startActivity(chooser) }
        }
    }
}

internal fun mimeOf(name: String): String {
    val ext = name.substringAfterLast('.', "").lowercase()
    return when (ext) {
        "md" -> "text/markdown"
        "zip" -> "application/zip"
        else -> MimeTypeMap.getSingleton().getMimeTypeFromExtension(ext) ?: "application/octet-stream"
    }
}

/** Copies a picked document into [dir] under its own name. */
internal fun copyDocument(context: Context, uri: Uri, dir: File): File {
    val name = displayName(context, uri) ?: "Import.zip"
    val out = File(dir, LibraryPaths.cleanName(name) ?: "Import.zip")
    context.contentResolver.openInputStream(uri)?.use { input -> out.outputStream().use { input.copyTo(it) } }
        ?: throw java.io.FileNotFoundException(uri.toString())
    return out
}

internal fun displayName(context: Context, uri: Uri): String? =
    context.contentResolver.query(uri, arrayOf(android.provider.OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
        if (c.moveToFirst()) c.getString(0) else null
    }

/**
 * Copies a folder picked with the Storage Access Framework into [dir], keeping its tree, so the
 * core can read it as files. Returns the copy.
 */
internal fun copyTree(context: Context, tree: Uri, dir: File): File {
    val rootId = DocumentsContract.getTreeDocumentId(tree)
    val rootName = queryName(context, DocumentsContract.buildDocumentUriUsingTree(tree, rootId)) ?: "Vault"
    val root = File(dir, LibraryPaths.cleanName(rootName) ?: "Vault").apply { mkdirs() }
    fun copy(docId: String, into: File, depth: Int) {
        if (depth > 64) return
        val children = DocumentsContract.buildChildDocumentsUriUsingTree(tree, docId)
        val columns = arrayOf(
            DocumentsContract.Document.COLUMN_DOCUMENT_ID,
            DocumentsContract.Document.COLUMN_DISPLAY_NAME,
            DocumentsContract.Document.COLUMN_MIME_TYPE,
        )
        context.contentResolver.query(children, columns, null, null, null)?.use { c ->
            while (c.moveToNext()) {
                val id = c.getString(0)
                // Names come from another app; the core checks the tree again.
                val name = c.getString(1)?.takeIf { it.isNotEmpty() && it != "." && it != ".." && '/' !in it } ?: continue
                val target = File(into, name)
                if (c.getString(2) == DocumentsContract.Document.MIME_TYPE_DIR) {
                    target.mkdirs()
                    copy(id, target, depth + 1)
                } else {
                    runCatching {
                        context.contentResolver.openInputStream(DocumentsContract.buildDocumentUriUsingTree(tree, id))?.use { input ->
                            target.outputStream().use { input.copyTo(it) }
                        }
                    }
                }
            }
        }
    }
    copy(rootId, root, 0)
    return root
}

private fun queryName(context: Context, uri: Uri): String? =
    context.contentResolver.query(uri, arrayOf(DocumentsContract.Document.COLUMN_DISPLAY_NAME), null, null, null)?.use { c ->
        if (c.moveToFirst()) c.getString(0) else null
    }
