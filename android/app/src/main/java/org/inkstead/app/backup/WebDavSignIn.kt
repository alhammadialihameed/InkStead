// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.backup

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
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
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors

/**
 * Signing in to a WebDAV server (SYN-19), for backups and for folder sync: Nextcloud through
 * Login Flow v2 (its own page in the browser hands Inkstead an app password), or any other
 * WebDAV server with its address, user name and app password. Hands the result to [onSignedIn];
 * the caller checks it with the core and shows [problem] when that fails.
 */
@Composable
fun WebDavSignIn(
    confirmLabel: String,
    busy: Boolean,
    problem: String?,
    tagPrefix: String,
    onSignedIn: (WebDavCredentials) -> Unit,
) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var nextcloudMode by rememberSaveable { mutableStateOf(true) }
    var server by rememberSaveable { mutableStateOf("") }
    var url by rememberSaveable { mutableStateOf("") }
    var user by rememberSaveable { mutableStateOf("") }
    // Kept in memory only, never in saved state.
    var password by remember { mutableStateOf("") }
    var job by remember { mutableStateOf<Job?>(null) }
    val flow = remember {
        val support = BackupBridge.support
        NextcloudSignIn(
            begin = { s ->
                withContext(Dispatchers.IO) {
                    support?.nextcloudStart(s) ?: throw IllegalStateException("sync: The Nextcloud sign-in is not in this build.")
                }
            },
            poll = { step -> withContext(Dispatchers.IO) { support?.nextcloudPoll(step) } },
            open = { link ->
                try {
                    context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(link)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                    true
                } catch (e: ActivityNotFoundException) {
                    false
                }
            },
        )
    }
    DisposableEffect(Unit) {
        onDispose {
            job?.cancel()
            flow.cancel()
        }
    }
    val waiting = flow.phase == NextcloudSignIn.Phase.Browser
    val starting = flow.phase == NextcloudSignIn.Phase.Starting

    fun startNextcloud() {
        if (!NextcloudSignIn.canStart(server) || busy) return
        job?.cancel()
        job = scope.launch {
            flow.start(server)
            flow.waitForAccess()
            flow.take()?.let(onSignedIn)
        }
    }

    fun confirm() {
        if (busy || !BackupText.canConnect(url, user, password)) return
        onSignedIn(WebDavCredentials(url.trim(), user.trim(), password))
        password = ""
    }

    Column(Modifier.fillMaxWidth()) {
        SingleChoiceSegmentedButtonRow(Modifier.fillMaxWidth()) {
            SegmentedButton(
                selected = nextcloudMode,
                onClick = { nextcloudMode = true },
                enabled = !waiting && !busy,
                shape = SegmentedButtonDefaults.itemShape(index = 0, count = 2),
                modifier = Modifier.testTag("$tagPrefix-mode-nextcloud"),
            ) { Text("Nextcloud") }
            SegmentedButton(
                selected = !nextcloudMode,
                onClick = { nextcloudMode = false },
                enabled = !waiting && !busy,
                shape = SegmentedButtonDefaults.itemShape(index = 1, count = 2),
                modifier = Modifier.testTag("$tagPrefix-mode-webdav"),
            ) { Text(stringResource(R.string.wd_other)) }
        }
        Spacer(Modifier.height(Spacing.s3))
        if (nextcloudMode) {
            Text(stringResource(R.string.wd_nextcloud_hint), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
            Spacer(Modifier.height(Spacing.s2))
            if (waiting) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    CircularProgressIndicator(Modifier.size(20.dp), color = ink.accent, strokeWidth = 2.dp)
                    Text(
                        stringResource(R.string.wd_nextcloud_waiting),
                        style = MaterialTheme.typography.bodyMedium,
                        color = ink.onSurfaceMuted,
                        modifier = Modifier.padding(start = Spacing.s2).weight(1f).testTag("$tagPrefix-waiting"),
                    )
                }
                TextButton(onClick = { job?.cancel(); flow.cancel() }, modifier = Modifier.testTag("$tagPrefix-cancel")) {
                    Text(stringResource(R.string.cancel))
                }
            } else {
                OutlinedTextField(
                    value = server,
                    onValueChange = { server = it },
                    label = { Text(stringResource(R.string.wd_nextcloud_server)) },
                    placeholder = { Text(stringResource(R.string.backup_server_placeholder)) },
                    singleLine = true,
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Uri, imeAction = ImeAction.Go, autoCorrectEnabled = false),
                    keyboardActions = KeyboardActions(onGo = { startNextcloud() }),
                    modifier = Modifier.fillMaxWidth().testTag("$tagPrefix-server"),
                )
                Spacer(Modifier.height(Spacing.s3))
                Button(
                    onClick = ::startNextcloud,
                    enabled = NextcloudSignIn.canStart(server) && !busy && !starting,
                    colors = ButtonDefaults.buttonColors(containerColor = ink.accent, contentColor = ink.onAccent),
                    modifier = Modifier.testTag("$tagPrefix-nextcloud"),
                ) { Text(stringResource(R.string.wd_nextcloud_sign_in)) }
            }
        } else {
            OutlinedTextField(
                value = url,
                onValueChange = { url = it },
                label = { Text(stringResource(R.string.backup_server_label)) },
                placeholder = { Text(stringResource(R.string.backup_server_placeholder)) },
                singleLine = true,
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Uri, imeAction = ImeAction.Next, autoCorrectEnabled = false),
                modifier = Modifier.fillMaxWidth().testTag("$tagPrefix-url"),
            )
            Spacer(Modifier.height(Spacing.s2))
            OutlinedTextField(
                value = user,
                onValueChange = { user = it },
                label = { Text(stringResource(R.string.backup_user_label)) },
                singleLine = true,
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Email, imeAction = ImeAction.Next, autoCorrectEnabled = false),
                modifier = Modifier.fillMaxWidth().testTag("$tagPrefix-user"),
            )
            Spacer(Modifier.height(Spacing.s2))
            OutlinedTextField(
                value = password,
                onValueChange = { password = it },
                label = { Text(stringResource(R.string.backup_password_label)) },
                singleLine = true,
                visualTransformation = PasswordVisualTransformation(),
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password, imeAction = ImeAction.Done, autoCorrectEnabled = false),
                keyboardActions = KeyboardActions(onDone = { confirm() }),
                modifier = Modifier.fillMaxWidth().testTag("$tagPrefix-password"),
            )
            Spacer(Modifier.height(Spacing.s2))
            Text(stringResource(R.string.backup_password_footer), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
            Spacer(Modifier.height(Spacing.s3))
            Button(
                onClick = ::confirm,
                enabled = BackupText.canConnect(url, user, password) && !busy,
                colors = ButtonDefaults.buttonColors(containerColor = ink.accent, contentColor = ink.onAccent),
                modifier = Modifier.testTag("$tagPrefix-connect"),
            ) { Text(confirmLabel) }
        }
        if (busy || starting) {
            Spacer(Modifier.height(Spacing.s2))
            Row(verticalAlignment = Alignment.CenterVertically) {
                CircularProgressIndicator(Modifier.size(20.dp), color = ink.accent, strokeWidth = 2.dp)
                Text(stringResource(R.string.backup_connecting), color = ink.onSurfaceMuted, modifier = Modifier.padding(start = Spacing.s2))
            }
        }
        val failed = flow.phase as? NextcloudSignIn.Phase.Failed
        val shown = when {
            failed?.timedOut == true -> stringResource(R.string.wd_nextcloud_timed_out)
            failed != null -> stringResource(R.string.wd_failed, failed.message ?: stringResource(R.string.wd_browser_failed))
            else -> problem
        }
        if (shown != null) {
            Spacer(Modifier.height(Spacing.s2))
            Text(shown, style = MaterialTheme.typography.bodySmall, color = ink.danger, modifier = Modifier.testTag("$tagPrefix-error"))
        }
    }
}
