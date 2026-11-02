// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.backup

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
import androidx.compose.foundation.selection.selectable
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
import androidx.compose.material3.RadioButton
import androidx.compose.material3.RadioButtonDefaults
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

private enum class BackupPage { Main, Restore }

/**
 * Settings › Backup (SYN-19, SYN-22): connect the open library to a WebDAV server or Nextcloud,
 * back up now or on a schedule, encrypt the backups with the password for encrypted notes,
 * restore a backup as a new library (asking for that password when it is encrypted), and
 * disconnect.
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
            BackupModel(service, support, BackupPasswords(context), onSchedule = { BackupRunner.schedule(context, it) })
        }
    }
    var page by rememberSaveable { mutableStateOf(BackupPage.Main) }

    fun back() {
        if (page != BackupPage.Main) page = BackupPage.Main else onBack()
    }
    BackHandler { back() }
    LaunchedEffect(model) { runCatching { model?.load() } }

    Scaffold(
        topBar = {
            TopAppBar(
                title = {
                    Text(
                        stringResource(if (page == BackupPage.Restore) R.string.backup_restore_open else R.string.backup_title),
                        style = MaterialTheme.typography.titleLarge,
                    )
                },
                navigationIcon = {
                    IconButton(onClick = ::back, modifier = Modifier.testTag("backupBack")) {
                        Icon(painterResource(R.drawable.ic_back), contentDescription = stringResource(R.string.back))
                    }
                },
                colors = TopAppBarDefaults.topAppBarColors(
                    containerColor = ink.surface,
                    titleContentColor = ink.onSurface,
                    navigationIconContentColor = ink.onSurface,
                ),
            )
        },
        containerColor = ink.surface,
    ) { padding ->
        Box(Modifier.padding(padding).fillMaxSize(), contentAlignment = Alignment.TopCenter) {
            Column(
                Modifier
                    .widthIn(max = 640.dp)
                    .fillMaxWidth()
                    .verticalScroll(rememberScrollState())
                    .padding(horizontal = Spacing.s4, vertical = Spacing.s4),
            ) {
                if (model == null) return@Column
                when {
                    page == BackupPage.Restore && model.settings.isSetUp -> RestorePage(repository, model, onLibraryChanged)
                    model.settings.isSetUp -> SetUp(model, onRestore = { page = BackupPage.Restore })
                    else -> NotSetUp(model)
                }
            }
        }
    }
}

/** The connect form. */
@Composable
private fun NotSetUp(model: BackupModel) {
    val ink = LocalInkColors.current
    val scope = rememberCoroutineScope()
    var url by rememberSaveable { mutableStateOf("") }
    var user by rememberSaveable { mutableStateOf("") }
    // Kept in memory only, never in saved state: it goes to the Keystore after connecting.
    var password by remember { mutableStateOf("") }
    val canConnect = BackupText.canConnect(url, user, password) && !model.connecting

    fun connect() {
        if (!canConnect) return
        scope.launch {
            if (model.connect(url, user, password)) password = ""
        }
    }

    Card {
        Column(Modifier.padding(Spacing.s4)) {
            Text(stringResource(R.string.backup_intro), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
            Spacer(Modifier.height(Spacing.s4))
            OutlinedTextField(
                value = url,
                onValueChange = { url = it },
                label = { Text(stringResource(R.string.backup_server_label)) },
                placeholder = { Text(stringResource(R.string.backup_server_placeholder)) },
                singleLine = true,
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Uri, imeAction = ImeAction.Next, autoCorrectEnabled = false),
                modifier = Modifier.fillMaxWidth().testTag("backupServer"),
            )
            Spacer(Modifier.height(Spacing.s2))
            OutlinedTextField(
                value = user,
                onValueChange = { user = it },
                label = { Text(stringResource(R.string.backup_user_label)) },
                singleLine = true,
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Email, imeAction = ImeAction.Next, autoCorrectEnabled = false),
                modifier = Modifier.fillMaxWidth().testTag("backupUser"),
            )
            Spacer(Modifier.height(Spacing.s2))
            OutlinedTextField(
                value = password,
                onValueChange = { password = it },
                label = { Text(stringResource(R.string.backup_password_label)) },
                singleLine = true,
                visualTransformation = PasswordVisualTransformation(),
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password, imeAction = ImeAction.Done, autoCorrectEnabled = false),
                keyboardActions = androidx.compose.foundation.text.KeyboardActions(onDone = { connect() }),
                modifier = Modifier.fillMaxWidth().testTag("backupPassword"),
            )
            Spacer(Modifier.height(Spacing.s2))
            Text(stringResource(R.string.backup_password_footer), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
            model.connectProblem?.let { problem ->
                Spacer(Modifier.height(Spacing.s2))
                Text(
                    problemText(problem),
                    style = MaterialTheme.typography.bodySmall,
                    color = ink.danger,
                    modifier = Modifier.testTag("backupConnectError"),
                )
            }
            Spacer(Modifier.height(Spacing.s3))
            Row(verticalAlignment = Alignment.CenterVertically) {
                Button(
                    onClick = ::connect,
                    enabled = canConnect,
                    colors = ButtonDefaults.buttonColors(containerColor = ink.accent, contentColor = ink.onAccent),
                    modifier = Modifier.testTag("backupConnect"),
                ) { Text(stringResource(R.string.backup_connect)) }
                if (model.connecting) Busy(stringResource(R.string.backup_connecting))
            }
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

    SectionTitle(stringResource(R.string.backup_server_section), top = false)
    Card {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(min = Size.hitTarget)
                .padding(horizontal = Spacing.s4, vertical = Spacing.s3)
                .testTag("backupServerRow"),
        ) {
            Icon(painterResource(R.drawable.ic_server), contentDescription = null, tint = ink.accent, modifier = Modifier.size(22.dp))
            Column(Modifier.weight(1f).padding(start = Spacing.s3)) {
                // Isolated, so an address reads left to right in Arabic too.
                Text("⁦${BackupText.serverLine(settings)}⁩", style = MaterialTheme.typography.bodyLarge, color = ink.onSurface)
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
            Button(
                onClick = { scope.launch { model.backUpNow() } },
                enabled = !model.backingUp,
                colors = ButtonDefaults.buttonColors(containerColor = ink.accent, contentColor = ink.onAccent),
                modifier = Modifier.testTag("backupNow"),
            ) { Text(stringResource(R.string.backup_now)) }
            if (model.backingUp) Busy(stringResource(R.string.backup_backing_up))
        }
    }

    SectionTitle(stringResource(R.string.backup_schedule_title))
    Card {
        listOf(
            BackupSchedule.Off to R.string.backup_schedule_off,
            BackupSchedule.Daily to R.string.backup_schedule_daily,
            BackupSchedule.Weekly to R.string.backup_schedule_weekly,
        ).forEachIndexed { i, (schedule, label) ->
            if (i > 0) HorizontalDivider(color = ink.outline)
            ChoiceRow(
                label = stringResource(label),
                selected = settings.schedule == schedule,
                onClick = { scope.launch { model.setSchedule(schedule) } },
                tag = "backupSchedule-${schedule.name}",
            )
        }
    }
    Text(
        stringResource(R.string.backup_schedule_footer),
        style = MaterialTheme.typography.bodySmall,
        color = ink.onSurfaceMuted,
        modifier = Modifier.padding(start = Spacing.s4, end = Spacing.s4, top = Spacing.s2),
    )

    LocalEncryption.current?.let { EncryptSection(model, it) }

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
            Switch(
                checked = model.settings.encrypt,
                onCheckedChange = null,
                colors = SwitchDefaults.colors(checkedTrackColor = ink.accent, checkedThumbColor = ink.onAccent),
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
        model.listing -> Row(Modifier.padding(Spacing.s4), verticalAlignment = Alignment.CenterVertically) {
            CircularProgressIndicator(Modifier.size(20.dp), strokeWidth = 2.dp)
            Text(
                stringResource(R.string.backup_restore_loading),
                style = MaterialTheme.typography.bodyMedium,
                color = ink.onSurfaceMuted,
                modifier = Modifier.padding(start = Spacing.s3),
            )
        }
        model.listProblem != null -> Column(Modifier.padding(Spacing.s4)) {
            Text(problemText(model.listProblem!!), style = MaterialTheme.typography.bodyMedium, color = ink.danger, modifier = Modifier.testTag("backupListError"))
            Spacer(Modifier.height(Spacing.s3))
            OutlinedButton(onClick = { scope.launch { model.loadBackups() } }) { Text(stringResource(R.string.backup_retry)) }
        }
        backups.isNullOrEmpty() -> Text(
            stringResource(R.string.backup_restore_empty),
            style = MaterialTheme.typography.bodyMedium,
            color = ink.onSurfaceMuted,
            modifier = Modifier.padding(Spacing.s4).testTag("backupListEmpty"),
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
                            "⁨${entry.library}⁩ · ${Formatter.formatShortFileSize(context, entry.size)}",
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
        Text(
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
                TextButton(
                    onClick = {
                        confirm = null
                        if (entry.encrypted) askPassword = entry else restore(entry, null)
                    },
                    modifier = Modifier.testTag("confirm"),
                ) { Text(stringResource(R.string.backup_restore_confirm), color = ink.accent) }
            },
            dismissButton = { TextButton(onClick = { confirm = null }) { Text(stringResource(R.string.cancel)) } },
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
                OutlinedTextField(
                    value = password,
                    onValueChange = { password = it },
                    label = { Text(stringResource(R.string.backup_password_field)) },
                    singleLine = true,
                    enabled = !model.checkingPassword,
                    visualTransformation = PasswordVisualTransformation(),
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password, imeAction = ImeAction.Done, autoCorrectEnabled = false),
                    keyboardActions = androidx.compose.foundation.text.KeyboardActions(onDone = { if (canRestore) onPassword(password) }),
                    modifier = Modifier.fillMaxWidth().testTag("backupBackupPassword"),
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
            TextButton(
                onClick = { onPassword(password) },
                enabled = canRestore,
                modifier = Modifier.testTag("backupPasswordRestore"),
            ) { Text(stringResource(R.string.backup_restore_confirm), color = if (canRestore) ink.accent else ink.onSurfaceMuted) }
        },
        dismissButton = {
            TextButton(onClick = onDismiss, enabled = !model.checkingPassword) { Text(stringResource(R.string.cancel)) }
        },
    )
}

@Composable
private fun problemText(problem: BackupProblem): String = when (problem) {
    is BackupProblem.Message -> problem.text
    BackupProblem.NoPassword -> stringResource(R.string.backup_no_password)
    BackupProblem.WrongPassword -> stringResource(R.string.enc_wrong_password)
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
    Surface(color = LocalInkColors.current.surfaceRaised, shape = MaterialTheme.shapes.large, modifier = Modifier.fillMaxWidth()) {
        Column { content() }
    }
}

@Composable
private fun SectionTitle(text: String, top: Boolean = true) {
    Text(
        text = text,
        style = MaterialTheme.typography.labelMedium,
        color = LocalInkColors.current.onSurfaceMuted,
        modifier = Modifier.padding(start = Spacing.s4, top = if (top) Spacing.s6 else 0.dp, bottom = Spacing.s2),
    )
}

@Composable
private fun ChoiceRow(label: String, selected: Boolean, onClick: () -> Unit, tag: String) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .selectable(selected = selected, role = Role.RadioButton, onClick = onClick)
            .heightIn(min = Size.hitTarget)
            .padding(horizontal = Spacing.s4, vertical = Spacing.s1)
            .testTag(tag),
    ) {
        Text(label, style = MaterialTheme.typography.bodyLarge, color = ink.onSurface, modifier = Modifier.weight(1f))
        RadioButton(
            selected = selected,
            onClick = null,
            colors = RadioButtonDefaults.colors(selectedColor = ink.accent, unselectedColor = ink.outlineStrong),
        )
    }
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
