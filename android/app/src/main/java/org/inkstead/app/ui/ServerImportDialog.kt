// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.backup.WebDavSignIn
import org.inkstead.app.backup.rememberNextcloudLogin
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.library.ServerImport
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle

/** Choosing a Goodnotes backup on a WebDAV server: the sign-in, then the server's folders. */
@Composable
internal fun ServerImportDialog(server: ServerImport, onDismiss: () -> Unit) {
    val ink = LocalInkColors.current
    // Outside the dialog, which goes while the app is locked: a login in the browser goes on.
    val nextcloud = rememberNextcloudLogin()
    InkAlertDialog(
        // A tap beside it does not throw away a download; Cancel does.
        onDismissRequest = { if (server.work == null && server.partial == null) onDismiss() },
        title = {
            val name = if (server.signedIn) server.folder.lastOrNull() ?: server.host else null
            Text(name?.let(::isolate) ?: stringResource(R.string.sync_webdav_title), maxLines = 2, overflow = TextOverflow.MiddleEllipsis)
        },
        confirmButton = {
            if (server.signedIn) {
                InkButton(stringResource(R.string.imp_server_use), { server.choose() }, enabled = server.work == null, modifier = Modifier.testTag("importServerUse"))
            }
        },
        dismissButton = {
            InkButton(stringResource(R.string.cancel), onDismiss, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("importServerCancel"))
        },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState()).testTag("importServer"), verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                if (!server.signedIn) {
                    WebDavSignIn(
                        confirmLabel = stringResource(R.string.backup_connect),
                        busy = server.work != null,
                        problem = server.problem,
                        tagPrefix = "importServer",
                        needsHttps = server.needsHttps,
                        passwordNote = stringResource(R.string.imp_server_password),
                        nextcloud = nextcloud,
                        onSignedIn = server::signIn,
                    )
                    return@Column
                }
                Text(stringResource(R.string.imp_server_hint), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                val problem = if (server.foundNothing) stringResource(R.string.imp_server_none) else server.problem
                if (problem != null) {
                    Text(
                        problem,
                        style = MaterialTheme.typography.bodySmall,
                        color = ink.danger,
                        modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite }.testTag("importServerProblem"),
                    )
                }
                server.missing?.let {
                    Text(
                        stringResource(R.string.imp_server_missing, it.done, it.total),
                        style = MaterialTheme.typography.bodyMedium,
                        modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite }.testTag("importServerMissing"),
                    )
                }
                if (server.partial != null) {
                    InkButton(stringResource(R.string.imp_server_rest), server::usePartial, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("importServerRest"))
                }
                when (server.work) {
                    ServerImport.Work.Search -> Busy(stringResource(R.string.imp_server_searching), Modifier.semantics { liveRegion = LiveRegionMode.Polite })
                    ServerImport.Work.Download -> Busy(stringResource(R.string.imp_server_downloading, server.progress.current, server.progress.total))
                    else -> {
                        val idle = server.work == null
                        if (server.folder.isNotEmpty()) {
                            FolderRow(R.drawable.ic_back, stringResource(R.string.imp_server_up), idle, "importServerUp", server::up)
                        }
                        server.items.forEach { item ->
                            if (item.isFolder) {
                                FolderRow(R.drawable.ic_folder, isolate(item.name), idle, "importServerFolder-${item.name}") { server.open(item.name) }
                            } else {
                                FolderRow(R.drawable.ic_file, isolate(item.name), false, "importServerFile-${item.name}", null)
                            }
                        }
                        if (server.items.isEmpty()) {
                            Text(stringResource(R.string.imp_server_empty), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
                        }
                    }
                }
            }
        },
    )
}

@Composable
private fun Busy(text: String, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s3), modifier = Modifier.heightIn(min = Size.hitTarget).testTag("importServerBusy")) {
        CircularProgressIndicator(Modifier.size(20.dp), color = ink.accent, strokeWidth = 2.dp)
        Text(text, style = MaterialTheme.typography.bodyMedium, modifier = modifier)
    }
}

/** A folder to open; a file (no [onClick]) only shows what is there. */
@Composable
private fun FolderRow(icon: Int, name: String, enabled: Boolean, tag: String, onClick: (() -> Unit)?) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
        modifier = Modifier
            .fillMaxWidth()
            .then(if (onClick != null) Modifier.clickable(enabled = enabled, role = Role.Button, onClick = onClick) else Modifier)
            .heightIn(min = Size.hitTarget)
            .testTag(tag),
    ) {
        Icon(painterResource(icon), contentDescription = null, tint = if (onClick != null) ink.accent else ink.onSurfaceMuted)
        Text(name, style = MaterialTheme.typography.bodyLarge, color = if (onClick != null) ink.onSurface else ink.onSurfaceMuted, maxLines = 2, overflow = TextOverflow.MiddleEllipsis)
    }
}
