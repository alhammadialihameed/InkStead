// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.backup

import org.inkstead.inkdesign.lumenCard
import org.inkstead.inkdesign.LumenCard
import org.inkstead.app.lumen.extras.ExtrasNotice
import org.inkstead.app.lumen.extras.extrasOn
import android.text.format.Formatter
import androidx.activity.compose.BackHandler
import androidx.annotation.DrawableRes
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.launch
import org.inkstead.app.R
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.encryption.EncryptionActions
import org.inkstead.app.encryption.LocalEncryption
import org.inkstead.app.ui.ConfirmDialog
import org.inkstead.app.ui.sync.relativeTime
import org.inkstead.app.ui.sync.rememberNow
import java.text.DateFormat
import java.util.Date
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkIconButton
import org.inkstead.inkdesign.InkPasswordField
import org.inkstead.inkdesign.InkSwitch

private enum class BackupPage { Main, Restore }

/**
 * Settings › Backup (SYN-19, SYN-22): back the open library up to Nextcloud (Login Flow v2),
 * another WebDAV server or a folder, now or on a schedule (in the background while the tablet
 * charges), encrypt the backups with the password for encrypted notes, restore a backup as a
 * new library (asking for that password when it is encrypted), and disconnect.
 * [onLibraryChanged] runs after a restore opened the restored library.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun BackupScreen(repository: InkRepository, onBack: () -> Unit, onLibraryChanged: () -> Unit) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val support = BackupBridge.support
    val model = remember(repository, support) {
        val service = runCatching { support?.service(repository.library) }.getOrNull()
        if (support == null || service == null) {
            null
        } else {
            lateinit var made: BackupModel
            made = BackupModel(
                service, support, BackupPasswords(context),
                onSchedule = { BackupRunner.schedule(context, it, folder = made.settings.isFolder) },
                store = SafTree(context),
                staging = java.io.File(context.cacheDir, "backup-staging"),
            )
            made
        }
    }
    var page by rememberSaveable { mutableStateOf(BackupPage.Main) }

    fun back() {
        if (page != BackupPage.Main) page = BackupPage.Main else onBack()
    }
    BackHandler { back() }
    LaunchedEffect(model) { runCatching { model?.load() } }

    val snackbar = remember { androidx.compose.material3.SnackbarHostState() }
    val exchange = org.inkstead.app.ui.rememberExchange(repository)
    var showEncryptedExport by remember { mutableStateOf(false) }
    val appLocked = org.inkstead.app.design.LocalAppLocked.current

    Scaffold(
        snackbarHost = { androidx.compose.material3.SnackbarHost(snackbar) },
        topBar = {
            TopAppBar(
                title = {
                    Text(
                        stringResource(if (page == BackupPage.Restore) R.string.backup_restore_open else R.string.backup_title),
                        style = MaterialTheme.typography.titleLarge,
                    )
                },
                navigationIcon = {
                    InkIconButton(painterResource(R.drawable.ic_back), stringResource(R.string.back), ::back, modifier = Modifier.testTag("backupBack"))
                },
                colors = TopAppBarDefaults.topAppBarColors(
                    containerColor = ink.surface,
                    titleContentColor = ink.onSurface,
                    navigationIconContentColor = ink.onSurface,
                ),
            )
        },
        containerColor = if (extrasOn) ink.surfaceGrouped else ink.surface,
    ) { padding ->
        Box(Modifier.padding(padding).fillMaxSize(), contentAlignment = Alignment.TopCenter) {
            Column(
                Modifier
                    .widthIn(max = 640.dp)
                    .fillMaxWidth()
                    .verticalScroll(rememberScrollState())
                    .padding(horizontal = Spacing.s4, vertical = Spacing.s4),
            ) {
                if (model != null) {
                    when {
                        page == BackupPage.Restore && model.settings.isSetUp -> RestorePage(repository, model, onLibraryChanged)
                        model.settings.isSetUp -> SetUp(model, onRestore = { page = BackupPage.Restore })
                        else -> NotSetUp(model)
                    }
                }
                if (page == BackupPage.Main && exchange != null) {
                    SectionTitle(stringResource(R.string.ex_settings_export))
                    Card {
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable(role = Role.Button) {
                                    exchange.export("", org.inkstead.app.exchange.ExportFormat.Zip)
                                }
                                .heightIn(min = Size.hitTarget)
                                .padding(horizontal = Spacing.s4, vertical = Spacing.s3)
                                .testTag("backupExportZip"),
                        ) {
                            Text(
                                stringResource(R.string.ex_export_library),
                                style = MaterialTheme.typography.bodyLarge,
                                color = ink.onSurface,
                                modifier = Modifier.weight(1f),
                            )
                            Icon(painterResource(R.drawable.ic_share), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(20.dp))
                        }
                        HorizontalDivider(color = ink.outline)
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable(role = Role.Button) {
                                    val lock = org.inkstead.app.encryption.AppLockController.of(context)
                                    if (org.inkstead.app.encryption.AppLockGuards.canExportEncrypted(appLocked || lock.locked)) {
                                        showEncryptedExport = true
                                    }
                                }
                                .heightIn(min = Size.hitTarget)
                                .padding(horizontal = Spacing.s4, vertical = Spacing.s3)
                                .testTag("backupExportEncrypted"),
                        ) {
                            Column(Modifier.weight(1f).padding(end = Spacing.s3)) {
                                Text(
                                    stringResource(R.string.ex_export_encrypted_zip_age),
                                    style = MaterialTheme.typography.bodyLarge,
                                    color = ink.onSurface,
                                )
                                Text(
                                    stringResource(R.string.ex_export_encrypted_detail),
                                    style = MaterialTheme.typography.bodySmall,
                                    color = ink.onSurfaceMuted,
                                )
                            }
                            Icon(painterResource(R.drawable.ic_lock), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(20.dp))
                        }
                    }
                }
            }
        }
    }
    if (exchange != null) {
        org.inkstead.app.ui.ExchangeDialogs(exchange)
        if (showEncryptedExport) {
            org.inkstead.app.ui.EncryptedExportDialog(
                onDismiss = { showEncryptedExport = false },
                onExport = { password ->
                    showEncryptedExport = false
                    exchange.exportEncryptedLibrary(password)
                },
            )
        }
    }
}

/** Signing in to Nextcloud or another WebDAV server, or choosing a folder. */
@Composable
private fun NotSetUp(model: BackupModel) {
    val ink = LocalInkColors.current
    val scope = rememberCoroutineScope()
    Card {
        Column(Modifier.padding(Spacing.s4)) {
            Text(stringResource(R.string.backup_intro), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
            Spacer(Modifier.height(Spacing.s4))
            WebDavSignIn(
                confirmLabel = stringResource(R.string.backup_connect),
                busy = model.connecting,
                problem = model.connectProblem?.let { problemText(it) },
                tagPrefix = "backup",
                needsHttps = model.connectProblem == BackupProblem.NeedsHttps,
            ) { c -> scope.launch { model.connect(c.url, c.user, c.password) } }
        }
    }
    FolderCard(model)
}

/**
 * "Back up to a folder": a folder picked with the system's folder picker (on the tablet, a USB
 * drive, or a cloud app's folder). The permission is kept so background backups reach it.
 */
@Composable
private fun FolderCard(model: BackupModel) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val picker = androidx.activity.compose.rememberLauncherForActivityResult(
        androidx.activity.result.contract.ActivityResultContracts.OpenDocumentTree(),
    ) { uri ->
        if (uri == null) return@rememberLauncherForActivityResult
        runCatching {
            context.contentResolver.takePersistableUriPermission(
                uri,
                android.content.Intent.FLAG_GRANT_READ_URI_PERMISSION or android.content.Intent.FLAG_GRANT_WRITE_URI_PERMISSION,
            )
        }
        val label = SafTree.label(context, uri)
        scope.launch { model.chooseFolder(uri.toString(), label) }
    }
    SectionTitle(stringResource(R.string.backup_folder_title))
    Card {
        Column(Modifier.padding(Spacing.s4)) {
            Text(stringResource(R.string.backup_folder_body), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
            Spacer(Modifier.height(Spacing.s3))
            InkButton(stringResource(if (model.settings.isFolder) R.string.backup_folder_change else R.string.backup_folder_choose), { picker.launch(null) }, style = InkButtonStyle.Secondary, icon = painterResource(R.drawable.ic_folder), modifier = Modifier.testTag("backupChooseFolder"))
        }
    }
}

/** Server, Back up now, the schedule, Restore and Disconnect. */
@Composable
private fun SetUp(model: BackupModel, onRestore: () -> Unit) {
    val ink = LocalInkColors.current
    val scope = rememberCoroutineScope()
    val settings = model.settings
    val now = rememberNow()
    var disconnect by remember { mutableStateOf(false) }

    SectionTitle(stringResource(if (settings.isFolder) R.string.backup_location else R.string.backup_server_section), top = false)
    Card {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(min = Size.hitTarget)
                .padding(horizontal = Spacing.s4, vertical = Spacing.s3)
                .testTag("backupServerRow"),
        ) {
            Icon(
                painterResource(if (settings.isFolder) R.drawable.ic_folder else R.drawable.ic_server),
                contentDescription = null,
                tint = ink.accent,
                modifier = Modifier.size(22.dp),
            )
            Column(Modifier.weight(1f).padding(start = Spacing.s3)) {
                if (settings.isFolder) {
                    Text(settings.folderLabel.ifBlank { stringResource(R.string.backup_folder_title) }, style = MaterialTheme.typography.bodyLarge, color = ink.onSurface)
                } else {
                    // Isolated, so an address reads left to right in Arabic too.
                    Text("\u2066${BackupText.serverLine(settings)}\u2069", style = MaterialTheme.typography.bodyLarge, color = ink.onSurface)
                }
                Text(
                    if (settings.lastBackupMs > 0) {
                        stringResource(R.string.backup_last, relativeTime(settings.lastBackupMs, now))
                    } else {
                        stringResource(R.string.backup_none_yet)
                    },
                    style = MaterialTheme.typography.bodySmall,
                    color = ink.onSurfaceMuted,
                    modifier = Modifier.testTag("backupLast"),
                )
                model.lastProblem?.let { problem ->
                    Text(
                        problemText(problem),
                        style = MaterialTheme.typography.bodySmall,
                        color = ink.danger,
                        modifier = Modifier.testTag("backupError"),
                    )
                }
            }
        }
        HorizontalDivider(color = ink.outline)
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier.fillMaxWidth().padding(horizontal = Spacing.s4, vertical = Spacing.s3),
        ) {
            InkButton(stringResource(R.string.backup_now), { scope.launch { model.backUpNow() } }, enabled = !model.backingUp, modifier = Modifier.testTag("backupNow"))
            if (model.backingUp) Busy(stringResource(R.string.backup_backing_up))
        }
    }

    // Z6 (Ali 2026-11-27): one menu row, Off / Every day / Every week, run while charging (and on Wi-Fi for a server).
    val schedules = listOf(
        BackupSchedule.Off to R.string.backup_schedule_off,
        BackupSchedule.Daily to R.string.backup_schedule_daily,
        BackupSchedule.Weekly to R.string.backup_schedule_weekly,
    )
    var scheduleMenu by remember { mutableStateOf(false) }
    Card {
        Box {
            org.inkstead.inkdesign.InkSettingsValueRow(
                title = stringResource(R.string.backup_schedule_title),
                value = stringResource(schedules.first { it.first == settings.schedule }.second),
                onClick = { scheduleMenu = true },
                modifier = Modifier.testTag("backupSchedule"),
            )
            org.inkstead.inkdesign.InkListMenu(
                expanded = scheduleMenu,
                onDismiss = { scheduleMenu = false },
                items = schedules.map { (schedule, label) ->
                    org.inkstead.inkdesign.InkMenuItem.Tick(stringResource(label), settings.schedule == schedule) {
                        scheduleMenu = false
                        scope.launch { model.setSchedule(schedule) }
                    }
                },
                modifier = Modifier.testTag("backupScheduleMenu"),
            )
        }
    }
    Text(
        stringResource(if (settings.isFolder) R.string.backup_schedule_when_folder else R.string.backup_schedule_when) + " " +
            stringResource(R.string.backup_schedule_footer),
        style = MaterialTheme.typography.bodySmall,
        color = ink.onSurfaceMuted,
        modifier = Modifier.padding(start = Spacing.s4, end = Spacing.s4, top = Spacing.s2),
    )

    LocalEncryption.current?.let { EncryptSection(model, it) }

    if (settings.isFolder) FolderCard(model)

    SectionTitle(stringResource(R.string.backup_restore_section))
    Card {
        NavRow(R.drawable.ic_import, stringResource(R.string.backup_restore_open), onRestore, "backupRestore")
    }

    Spacer(Modifier.height(Spacing.s6))
    Card {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier
                .fillMaxWidth()
                .clickable(role = Role.Button) { disconnect = true }
                .heightIn(min = Size.hitTarget)
                .padding(horizontal = Spacing.s4, vertical = Spacing.s3)
                .testTag("backupDisconnect"),
        ) {
            Text(stringResource(R.string.backup_disconnect), style = MaterialTheme.typography.bodyLarge, color = ink.danger)
        }
    }

    if (disconnect) {
        ConfirmDialog(
            title = stringResource(R.string.backup_disconnect_title),
            text = stringResource(R.string.backup_disconnect_text),
            confirmLabel = stringResource(R.string.backup_disconnect),
            onDismiss = { disconnect = false },
            onConfirm = {
                disconnect = false
                scope.launch { model.disconnect() }
            },
        )
    }
}

/**
 * "Encrypt backup". Without a password for encrypted notes yet, turning it on opens "Choose a
 * password" first (the app frame's sheet) and turns it on once one is chosen.
 */
@Composable
private fun EncryptSection(model: BackupModel, encryption: EncryptionActions) {
    val ink = LocalInkColors.current
    val scope = rememberCoroutineScope()
    val setUp = encryption.model.status.setUp
    val step = encryption.model.step
    var pending by rememberSaveable { mutableStateOf(false) }
    LaunchedEffect(pending, setUp, step) {
        when {
            !pending -> Unit
            setUp -> {
                pending = false
                model.setEncrypt(true)
            }
            // "Choose a password" was cancelled.
            step == null -> pending = false
        }
    }

    fun toggle() {
        val on = !model.settings.encrypt
        if (on && !setUp) {
            pending = true
            encryption.model.startSetUp()
        } else {
            scope.launch { model.setEncrypt(on) }
        }
    }

    Spacer(Modifier.height(Spacing.s6))
    Card {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier
                .fillMaxWidth()
                .clickable(role = Role.Switch, onClick = ::toggle)
                .heightIn(min = Size.hitTarget)
                .padding(horizontal = Spacing.s4, vertical = Spacing.s2)
                .testTag("backupEncrypt"),
        ) {
            Icon(painterResource(R.drawable.ic_lock), contentDescription = null, tint = ink.accent, modifier = Modifier.size(22.dp))
            Text(
                stringResource(R.string.backup_encrypt),
                style = MaterialTheme.typography.bodyLarge,
                color = ink.onSurface,
                modifier = Modifier.weight(1f).padding(start = Spacing.s3),
            )
            InkSwitch(
                checked = model.settings.encrypt,
                onCheckedChange = null,
            )
        }
    }
    Text(
        stringResource(if (setUp) R.string.backup_encrypt_footer else R.string.backup_encrypt_footer_setup),
        style = MaterialTheme.typography.bodySmall,
        color = ink.onSurfaceMuted,
        modifier = Modifier.padding(start = Spacing.s4, end = Spacing.s4, top = Spacing.s2),
    )
    model.encryptProblem?.let { problem ->
        Text(
            problemText(problem),
            style = MaterialTheme.typography.bodySmall,
            color = ink.danger,
            modifier = Modifier.padding(start = Spacing.s4, end = Spacing.s4, top = Spacing.s1).testTag("backupEncryptError"),
        )
    }
}

/** The backups on the server, newest first; picking one restores it after a confirm. */
@Composable
private fun RestorePage(repository: InkRepository, model: BackupModel, onLibraryChanged: () -> Unit) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var confirm by remember { mutableStateOf<BackupEntry?>(null) }
    var askPassword by remember { mutableStateOf<BackupEntry?>(null) }
    LaunchedEffect(model) { if (model.backups == null) model.loadBackups() }

    fun restore(entry: BackupEntry, backupPassword: String?) {
        scope.launch {
            if (model.restore(entry, backupPassword) { unpack -> repository.openRestored(unpack) }) onLibraryChanged()
        }
    }

    val backups = model.backups
    when {
        model.listing -> Row(Modifier.then(if (extrasOn) Modifier.lumenCard() else Modifier).padding(Spacing.s4), verticalAlignment = Alignment.CenterVertically) {
            CircularProgressIndicator(Modifier.size(20.dp), strokeWidth = 2.dp)
            Text(
                stringResource(R.string.backup_restore_loading),
                style = MaterialTheme.typography.bodyMedium,
                color = ink.onSurfaceMuted,
                modifier = Modifier.padding(start = Spacing.s3),
            )
        }
        model.listProblem != null -> Column(Modifier.padding(Spacing.s4)) {
            if (extrasOn) ExtrasNotice(problemText(model.listProblem!!), Modifier.testTag("backupListError"))
            else Text(problemText(model.listProblem!!), style = MaterialTheme.typography.bodyMedium, color = ink.danger, modifier = Modifier.testTag("backupListError"))
            Spacer(Modifier.height(Spacing.s3))
            InkButton(stringResource(R.string.backup_retry), { scope.launch { model.loadBackups() } }, style = InkButtonStyle.Secondary)
        }
        backups.isNullOrEmpty() -> Text(
            stringResource(R.string.backup_restore_empty),
            style = MaterialTheme.typography.bodyMedium,
            color = ink.onSurfaceMuted,
            modifier = Modifier.then(if (extrasOn) Modifier.fillMaxWidth().lumenCard() else Modifier).padding(Spacing.s4).testTag("backupListEmpty"),
        )
        else -> Card {
            val dates = remember { DateFormat.getDateTimeInstance(DateFormat.MEDIUM, DateFormat.SHORT) }
            backups.forEachIndexed { i, entry ->
                if (i > 0) HorizontalDivider(color = ink.outline)
                val busy = model.restoring == entry
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable(enabled = model.restoring == null, role = Role.Button) { confirm = entry }
                        .semantics(mergeDescendants = true) {}
                        .heightIn(min = Size.hitTarget)
                        .padding(horizontal = Spacing.s4, vertical = Spacing.s3)
                        .testTag("backupEntry-$i"),
                ) {
                    Icon(
                        painterResource(if (entry.encrypted) R.drawable.ic_lock else R.drawable.ic_file),
                        contentDescription = if (entry.encrypted) stringResource(R.string.backup_encrypted) else null,
                        tint = ink.accent,
                        modifier = Modifier.size(22.dp),
                    )
                    Column(Modifier.weight(1f).padding(start = Spacing.s3)) {
                        Text(dates.format(Date(entry.createdMs)), style = MaterialTheme.typography.bodyLarge, color = ink.onSurface)
                        Text(
                            "\u2068${entry.library}\u2069 · ${Formatter.formatShortFileSize(context, entry.size)}",
                            style = MaterialTheme.typography.bodySmall,
                            color = ink.onSurfaceMuted,
                        )
                    }
                    if (busy) Busy(stringResource(R.string.backup_restoring))
                }
            }
        }
    }
    model.restoreProblem?.let { problem ->
        if (extrasOn) ExtrasNotice(problemText(problem), Modifier.padding(top = Spacing.s3).testTag("backupRestoreError"))
        else Text(
            problemText(problem),
            style = MaterialTheme.typography.bodySmall,
            color = ink.danger,
            modifier = Modifier.padding(Spacing.s4).testTag("backupRestoreError"),
        )
    }

    confirm?.let { entry ->
        InkAlertDialog(
            onDismissRequest = { confirm = null },
            title = { Text(stringResource(R.string.backup_restore_confirm_title)) },
            text = { Text(stringResource(R.string.backup_restore_confirm_text)) },
            confirmButton = {
                InkButton(stringResource(R.string.backup_restore_confirm), {
                        confirm = null
                        if (entry.encrypted) askPassword = entry else restore(entry, null)
                    }, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("confirm"))
            },
            dismissButton = { InkButton(stringResource(R.string.cancel), { confirm = null }, style = InkButtonStyle.Quiet) },
        )
    }

    askPassword?.let { entry ->
        BackupPasswordDialog(
            model = model,
            onDismiss = {
                askPassword = null
                model.clearPasswordProblem()
            },
            onPassword = { backupPassword ->
                scope.launch {
                    if (model.checkBackupPassword(entry, backupPassword)) {
                        askPassword = null
                        restore(entry, backupPassword)
                    }
                }
            },
        )
    }
}

/**
 * Asks for the password of an encrypted backup: the password for encrypted notes of the library
 * it came from, or its recovery code. It is checked before the library is switched.
 */
@Composable
private fun BackupPasswordDialog(model: BackupModel, onDismiss: () -> Unit, onPassword: (String) -> Unit) {
    val ink = LocalInkColors.current
    // In memory only, never in saved state.
    var password by remember { mutableStateOf("") }
    val canRestore = password.isNotEmpty() && !model.checkingPassword

    InkAlertDialog(
        onDismissRequest = { if (!model.checkingPassword) onDismiss() },
        icon = { Icon(painterResource(R.drawable.ic_lock), contentDescription = null, tint = ink.accent) },
        title = { Text(stringResource(R.string.backup_password_title)) },
        text = {
            Column {
                Text(stringResource(R.string.backup_password_text), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
                Spacer(Modifier.height(Spacing.s3))
                InkPasswordField(
                    password,
                    { password = it },
                    stringResource(R.string.backup_password_field),
                    stringResource(R.string.password_show), stringResource(R.string.password_hide),
                    enabled = !model.checkingPassword,
                    keyboardActions = androidx.compose.foundation.text.KeyboardActions(onDone = { if (canRestore) onPassword(password) }),
                    fieldModifier = Modifier.testTag("backupBackupPassword"),
                )
                model.passwordProblem?.let { problem ->
                    Spacer(Modifier.height(Spacing.s2))
                    Text(
                        problemText(problem),
                        style = MaterialTheme.typography.bodySmall,
                        color = ink.danger,
                        modifier = Modifier.testTag("backupPasswordError"),
                    )
                }
                if (model.checkingPassword) {
                    Row(Modifier.padding(top = Spacing.s2), verticalAlignment = Alignment.CenterVertically) {
                        Busy(stringResource(R.string.backup_password_checking))
                    }
                }
            }
        },
        confirmButton = {
            InkButton(stringResource(R.string.backup_restore_confirm), { onPassword(password) }, style = InkButtonStyle.Quiet, enabled = canRestore, modifier = Modifier.testTag("backupPasswordRestore"))
        },
        dismissButton = {
            InkButton(stringResource(R.string.cancel), onDismiss, style = InkButtonStyle.Quiet, enabled = !model.checkingPassword)
        },
    )
}

@Composable
private fun problemText(problem: BackupProblem): String = when (problem) {
    is BackupProblem.Message -> problem.text
    BackupProblem.NoPassword -> stringResource(R.string.backup_no_password)
    BackupProblem.WrongPassword -> stringResource(R.string.enc_wrong_password)
    BackupProblem.NeedsHttps -> stringResource(R.string.wd_use_https)
    BackupProblem.Unknown -> stringResource(R.string.sync_failed_unknown)
}

@Composable
private fun Busy(label: String) {
    CircularProgressIndicator(Modifier.padding(start = Spacing.s3).size(20.dp), strokeWidth = 2.dp)
    Text(
        label,
        style = MaterialTheme.typography.bodySmall,
        color = LocalInkColors.current.onSurfaceMuted,
        modifier = Modifier.padding(start = Spacing.s2),
    )
}

@Composable
private fun Card(content: @Composable () -> Unit) {
    if (extrasOn) LumenCard(Modifier.fillMaxWidth()) { content() } else Surface(color = LocalInkColors.current.surfaceRaised, shape = MaterialTheme.shapes.large, modifier = Modifier.fillMaxWidth()) {
        Column { content() }
    }
}

@Composable
private fun SectionTitle(text: String, top: Boolean = true) {
    Text(
        text = text,
        style = if (extrasOn) MaterialTheme.typography.titleSmall else MaterialTheme.typography.labelMedium,
        color = LocalInkColors.current.onSurfaceMuted,
        modifier = Modifier.padding(start = Spacing.s4, top = if (top) Spacing.s6 else 0.dp, bottom = Spacing.s2),
    )
}

@Composable
private fun NavRow(@DrawableRes icon: Int, title: String, onClick: () -> Unit, tag: String) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .clickable(role = Role.Button, onClick = onClick)
            .semantics(mergeDescendants = true) {}
            .heightIn(min = Size.hitTarget)
            .padding(horizontal = Spacing.s4, vertical = Spacing.s3)
            .testTag(tag),
    ) {
        Icon(painterResource(icon), contentDescription = null, tint = ink.accent, modifier = Modifier.size(22.dp))
        Text(title, style = MaterialTheme.typography.bodyLarge, color = ink.onSurface, modifier = Modifier.weight(1f).padding(start = Spacing.s3))
        Icon(painterResource(R.drawable.ic_chevron_right), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(18.dp))
    }
}
