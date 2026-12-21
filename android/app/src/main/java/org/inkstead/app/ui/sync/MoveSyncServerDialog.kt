// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui.sync

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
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
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.toggleableState
import androidx.compose.ui.state.ToggleableState
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.DialogProperties
import kotlinx.coroutines.launch
import org.inkstead.app.R
import org.inkstead.app.design.InkDialog
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.encryption.AppLockController
import org.inkstead.app.encryption.AppLockGuards
import org.inkstead.app.library.MoveServerResult
import org.inkstead.app.library.TransportText
import org.inkstead.app.library.MoveSyncServerValidation
import org.inkstead.app.library.SyncErrors
import org.inkstead.app.sync.DeviceAuth
import org.inkstead.inkdesign.InkBanner
import org.inkstead.inkdesign.InkBannerKind
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkIconButton
import org.inkstead.inkdesign.InkSwitch
import org.inkstead.inkdesign.InkTextField

/**
 * Settings › Sync and devices › Move to another server (Flow 7, SYN-27).
 * Uploads the encrypted library to a new inkstead-sync server, reports any files not present
 * locally, optionally removes the copy on the old server, and offers a retry if old-server
 * deletion fails. A library without a server (Same Wi-Fi, cloud folders) adds one here: the
 * same move, from no server, with nothing to delete.
 */
@Composable
fun MoveSyncServerDialog(
    repository: InkRepository,
    onDismiss: () -> Unit,
) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    val appLock = remember(context) { AppLockController.of(context) }
    val appLocked = org.inkstead.app.design.LocalAppLocked.current || appLock.locked
    val scope = rememberCoroutineScope()

    val currentServer = TransportText.serverOf(repository.syncStatus)
    // Set when the move starts, so the result keeps saying "added" once the new server is the current one.
    var startedWithoutServer by remember { mutableStateOf<Boolean?>(null) }
    // No server yet: this dialog adds one.
    val adds = startedWithoutServer ?: (currentServer == null)
    var server by rememberSaveable { mutableStateOf("") }
    var inviteToken by rememberSaveable { mutableStateOf("") }
    var deleteFromOldServer by rememberSaveable { mutableStateOf(true) }
    var tried by remember { mutableStateOf(false) }
    var isMoving by remember { mutableStateOf(false) }
    var isRetryingDelete by remember { mutableStateOf(false) }
    var errorMessage by remember { mutableStateOf<String?>(null) }
    var result by remember { mutableStateOf<MoveServerResult?>(null) }
    var oldServerDeleted by remember { mutableStateOf(false) }
    var oldServerDeleteError by remember { mutableStateOf<String?>(null) }

    val normalized = MoveSyncServerValidation.normalizedUrl(server)
    val sameAsCurrent = MoveSyncServerValidation.isSameServer(server, currentServer)
    val canMove = MoveSyncServerValidation.canMove(server, currentServer, isMoving, appLocked)

    fun startMove() {
        tried = true
        val target = normalized ?: return
        if (!canMove) return
        val token = inviteToken.trim().ifEmpty { null }
        val shouldDeleteOld = deleteFromOldServer && currentServer != null
        DeviceAuth.confirm(context, uiResources.getString(if (adds) R.string.sync_add_server else R.string.sync_move_server)) {
            if (!AppLockGuards.canMoveSyncServer(appLock.locked)) return@confirm
            errorMessage = null
            startedWithoutServer = adds
            isMoving = true
            scope.launch {
                runCatching {
                    repository.io { moveSyncServer(target, token, shouldDeleteOld) }
                }.onSuccess { outcome ->
                    result = outcome
                    oldServerDeleted = outcome.oldServerDeleted
                    oldServerDeleteError = outcome.oldServerDeleteError
                    repository.refreshSync()
                }.onFailure { err ->
                    errorMessage = SyncErrors.clean(err.message) ?: uiResources.getString(R.string.sync_failed_unknown)
                }
                isMoving = false
            }
        }
    }

    fun retryDeleteOld(previousServer: String) {
        if (isRetryingDelete || !AppLockGuards.canMoveSyncServer(appLock.locked)) return
        isRetryingDelete = true
        scope.launch {
            runCatching {
                repository.io { deleteOldSyncServer(previousServer) }
            }.onSuccess {
                oldServerDeleteError = null
                oldServerDeleted = true
                repository.refreshSync()
            }.onFailure { err ->
                oldServerDeleteError = SyncErrors.clean(err.message) ?: uiResources.getString(R.string.sync_failed_unknown)
            }
            isRetryingDelete = false
        }
    }

    val busy = isMoving || isRetryingDelete
    InkDialog(
        onDismissRequest = { if (!busy) onDismiss() },
        properties = DialogProperties(dismissOnBackPress = !busy, dismissOnClickOutside = !busy, usePlatformDefaultWidth = false),
    ) {
        Surface(
            color = ink.surfaceRaised,
            shape = MaterialTheme.shapes.large,
            modifier = Modifier
                .padding(Spacing.s4)
                .widthIn(max = 540.dp)
                .fillMaxWidth()
                .testTag("moveSyncServerDialog"),
        ) {
            Column {
                Box(
                    Modifier
                        .fillMaxWidth()
                        .padding(start = Spacing.s4, end = Spacing.s2, top = Spacing.s2, bottom = Spacing.s1),
                    contentAlignment = Alignment.CenterStart,
                ) {
                    Text(
                        stringResource(if (adds) R.string.sync_add_server else R.string.sync_move_server),
                        style = MaterialTheme.typography.titleLarge,
                        color = ink.onSurface,
                        modifier = Modifier.semantics { heading() },
                    )
                    if (!busy) {
                        InkIconButton(
                            painterResource(R.drawable.ic_close),
                            stringResource(R.string.close),
                            onDismiss,
                            modifier = Modifier.align(Alignment.CenterEnd).testTag("moveServerClose"),
                            tint = ink.onSurface,
                        )
                    }
                }
                HorizontalDivider(color = ink.outline)
                Column(
                    verticalArrangement = Arrangement.spacedBy(Spacing.s3),
                    modifier = Modifier
                        .weight(1f, fill = false)
                        .verticalScroll(rememberScrollState())
                        .padding(Spacing.s4),
                ) {
                    val outcome = result
                    if (outcome == null) {
                        Text(
                            stringResource(if (adds) R.string.sync_add_server_intro else R.string.sync_move_server_intro),
                            style = MaterialTheme.typography.bodyMedium,
                            color = ink.onSurfaceMuted,
                        )
                        if (currentServer != null) {
                            DetailRow(stringResource(R.string.sync_move_current_server), currentServer, ltr = true)
                        }
                        errorMessage?.let { msg ->
                            InkBanner(
                                title = stringResource(if (adds) R.string.sync_add_server_failed_title else R.string.sync_move_failed_title),
                                kind = InkBannerKind.Danger,
                                message = msg,
                                modifier = Modifier.testTag("moveServerError"),
                            )
                        }
                        val invalid = tried && normalized == null
                        InkTextField(
                            value = server,
                            onValueChange = { server = it },
                            label = stringResource(if (adds) R.string.sync_server_label else R.string.sync_move_new_server_label),
                            placeholder = stringResource(R.string.sync_server_placeholder),
                            hint = if (!sameAsCurrent && !invalid) stringResource(if (adds) R.string.sync_add_server_hint else R.string.sync_move_new_server_hint) else null,
                            error = when {
                                sameAsCurrent -> stringResource(R.string.sync_move_same_server_error)
                                invalid -> stringResource(R.string.sync_server_invalid)
                                else -> null
                            },
                            enabled = !isMoving,
                            keyboardOptions = KeyboardOptions(
                                keyboardType = KeyboardType.Uri,
                                imeAction = ImeAction.Next,
                                autoCorrectEnabled = false,
                            ),
                            modifier = Modifier.fillMaxWidth().testTag("moveServerUrlField"),
                        )
                        InkTextField(
                            value = inviteToken,
                            onValueChange = { inviteToken = it },
                            label = stringResource(R.string.sync_move_invite_label),
                            placeholder = stringResource(R.string.sync_move_invite_placeholder),
                            hint = stringResource(if (adds) R.string.sync_add_server_invite_hint else R.string.sync_move_invite_hint),
                            enabled = !isMoving,
                            keyboardOptions = KeyboardOptions(
                                imeAction = ImeAction.Done,
                                autoCorrectEnabled = false,
                            ),
                            modifier = Modifier.fillMaxWidth().testTag("moveServerInviteField"),
                        )
                        val switchEnabled = !isMoving && currentServer != null
                        // Adding a server leaves no old copy to remove.
                        if (!adds) Row(
                            verticalAlignment = Alignment.CenterVertically,
                            modifier = Modifier
                                .fillMaxWidth()
                                .heightIn(min = Size.hitTarget)
                                .clickable(enabled = switchEnabled, role = Role.Switch) {
                                    deleteFromOldServer = !deleteFromOldServer
                                }
                                .semantics(mergeDescendants = true) {
                                    toggleableState = ToggleableState(deleteFromOldServer && currentServer != null)
                                }
                                .testTag("moveServerDeleteOldSwitch"),
                        ) {
                            Column(Modifier.weight(1f).padding(end = Spacing.s3)) {
                                Text(
                                    stringResource(R.string.sync_move_delete_old),
                                    style = MaterialTheme.typography.bodyLarge,
                                    color = if (switchEnabled) ink.onSurface else ink.onSurfaceMuted,
                                )
                                Text(
                                    stringResource(R.string.sync_move_delete_old_detail),
                                    style = MaterialTheme.typography.bodySmall,
                                    color = ink.onSurfaceMuted,
                                )
                            }
                            InkSwitch(
                                checked = deleteFromOldServer && currentServer != null,
                                onCheckedChange = null,
                                enabled = switchEnabled,
                            )
                        }
                        Text(
                            stringResource(if (adds) R.string.sync_add_server_asks_lock else R.string.sync_move_asks_lock),
                            style = MaterialTheme.typography.bodySmall,
                            color = ink.onSurfaceMuted,
                        )
                    } else {
                        InkBanner(
                            title = stringResource(if (adds) R.string.sync_add_server_success_title else R.string.sync_move_success_title),
                            kind = InkBannerKind.Success,
                            message = stringResource(R.string.sync_move_success_message, outcome.newServer),
                            modifier = Modifier.testTag("moveServerSuccess"),
                        )
                        DetailRow(stringResource(if (adds) R.string.sync_detail_server else R.string.sync_move_new_server_short), outcome.newServer, ltr = true)
                        outcome.previousServer?.takeIf { it.isNotBlank() }?.let { prev ->
                            DetailRow(stringResource(R.string.sync_move_previous_server), prev, ltr = true)
                        }
                        DetailRow(stringResource(R.string.diag_state), syncStateName(outcome.status.state))

                        if (outcome.unmovableFiles.isNotEmpty()) {
                            InkBanner(
                                title = stringResource(R.string.sync_move_unmovable_title),
                                kind = InkBannerKind.Warning,
                                message = stringResource(R.string.sync_move_unmovable_detail),
                                modifier = Modifier.testTag("moveServerUnmovable"),
                            )
                            Surface(color = ink.surfaceSunken, shape = MaterialTheme.shapes.medium, modifier = Modifier.fillMaxWidth()) {
                                Column(Modifier.padding(Spacing.s3), verticalArrangement = Arrangement.spacedBy(Spacing.s1)) {
                                    outcome.unmovableFiles.forEach { path ->
                                        Text(
                                            path,
                                            style = MaterialTheme.typography.bodySmall.copy(
                                                fontFamily = FontFamily.Monospace,
                                                textDirection = TextDirection.Ltr,
                                            ),
                                            color = ink.onSurfaceMuted,
                                        )
                                    }
                                }
                            }
                        }

                        val deleteErr = oldServerDeleteError
                        val prev = outcome.previousServer?.takeIf { it.isNotBlank() }
                        if (deleteErr != null && prev != null) {
                            InkBanner(
                                title = stringResource(R.string.sync_move_delete_old_failed_title),
                                kind = InkBannerKind.Warning,
                                message = deleteErr,
                                modifier = Modifier.testTag("moveServerDeleteError"),
                            )
                            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                                InkButton(
                                    text = stringResource(R.string.sync_move_retry_delete_old),
                                    onClick = { retryDeleteOld(prev) },
                                    style = InkButtonStyle.Secondary,
                                    enabled = !isRetryingDelete && !appLocked,
                                    modifier = Modifier.testTag("moveServerRetryDelete"),
                                )
                                if (isRetryingDelete) {
                                    CircularProgressIndicator(Modifier.size(18.dp), strokeWidth = 2.dp)
                                }
                            }
                        } else if (oldServerDeleted) {
                            InkBanner(
                                title = stringResource(R.string.sync_move_old_deleted_title),
                                kind = InkBannerKind.Success,
                                modifier = Modifier.testTag("moveServerOldDeleted"),
                            )
                        }
                    }
                }
                HorizontalDivider(color = ink.outline)
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.End,
                    modifier = Modifier.fillMaxWidth().padding(horizontal = Spacing.s4, vertical = Spacing.s3),
                ) {
                    if (result != null) {
                        InkButton(
                            text = stringResource(R.string.done),
                            onClick = onDismiss,
                            enabled = !isRetryingDelete,
                            modifier = Modifier.testTag("moveServerDone"),
                        )
                    } else {
                        InkButton(
                            text = stringResource(R.string.cancel),
                            onClick = onDismiss,
                            style = InkButtonStyle.Quiet,
                            enabled = !isMoving,
                            modifier = Modifier.testTag("moveServerCancel"),
                        )
                        Spacer(Modifier.size(Spacing.s2))
                        if (isMoving) {
                            CircularProgressIndicator(Modifier.padding(end = Spacing.s2).size(18.dp), strokeWidth = 2.dp)
                        }
                        InkButton(
                            text = stringResource(
                                when {
                                    adds && isMoving -> R.string.sync_add_server_working
                                    adds -> R.string.sync_add_server_submit
                                    isMoving -> R.string.sync_move_working
                                    else -> R.string.sync_move_submit
                                },
                            ),
                            onClick = ::startMove,
                            enabled = canMove,
                            modifier = Modifier.testTag("moveServerSubmit"),
                        )
                    }
                }
            }
        }
    }
}
