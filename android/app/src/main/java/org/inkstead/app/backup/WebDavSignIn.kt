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
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkPasswordField
import org.inkstead.inkdesign.InkSegmented
import org.inkstead.inkdesign.InkTextField

/** A Nextcloud login under way: the flow and what waits for it. */
class NextcloudLogin internal constructor(internal val flow: NextcloudSignIn, private val scope: CoroutineScope) {
    private var job: Job? = null

    internal fun start(server: String, onSignedIn: (WebDavCredentials) -> Unit) {
        job?.cancel()
        job = scope.launch {
            flow.start(server)
            flow.waitForAccess()
            flow.take()?.let(onSignedIn)
        }
    }

    internal fun cancel() {
        job?.cancel()
        flow.cancel()
    }
}

/** The login of a [WebDavSignIn]; it ends with the place that remembers it. */
@Composable
fun rememberNextcloudLogin(): NextcloudLogin {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val login = remember {
        val support = BackupBridge.support
        NextcloudLogin(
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
            ),
            scope,
        )
    }
    DisposableEffect(login) { onDispose(login::cancel) }
    return login
}

/**
 * Signing in to a WebDAV server (SYN-19), for backups and for folder sync: Nextcloud through
 * Login Flow v2 (its own page in the browser hands Inkstead an app password), or any other
 * WebDAV server with its address, user name and app password. Hands the result to [onSignedIn];
 * the caller checks it with the core and shows [problem] when that fails.
 *
 * When the core refused a plain http:// address outside the person's own network ([needsHttps],
 * #877), the form says to use https and offers "Edit address": the address and user name of the
 * attempt, or [prefill] (the running sync's), in the Other WebDAV fields with the address focused.
 *
 * [passwordNote] says what happens to the app password; a caller that does not keep it passes its own.
 * A caller in a dialog keeps [nextcloud] outside it: a dialog goes while the app is locked.
 */
@Composable
fun WebDavSignIn(
    confirmLabel: String,
    busy: Boolean,
    problem: String?,
    tagPrefix: String,
    needsHttps: Boolean = false,
    prefill: Pair<String, String>? = null,
    passwordNote: String = stringResource(R.string.backup_password_footer),
    nextcloud: NextcloudLogin = rememberNextcloudLogin(),
    onSignedIn: (WebDavCredentials) -> Unit,
) {
    val ink = LocalInkColors.current
    var nextcloudMode by rememberSaveable { mutableStateOf(prefill == null) }
    var server by rememberSaveable { mutableStateOf("") }
    var url by rememberSaveable { mutableStateOf(prefill?.first.orEmpty()) }
    var user by rememberSaveable { mutableStateOf(prefill?.second.orEmpty()) }
    val urlFocus = remember { FocusRequester() }
    val serverFocus = remember { FocusRequester() }
    // The Nextcloud server or the address the core refused (#877), to put back in the fields.
    var attempt by rememberSaveable { mutableStateOf<String?>(null) }
    // Opened from "Edit address" on the running sync (#877): the address to fix has the focus.
    LaunchedEffect(Unit) { if (prefill != null) runCatching { urlFocus.requestFocus() } }
    // Kept in memory only, never in saved state.
    var password by remember { mutableStateOf("") }
    val flow = nextcloud.flow
    val waiting = flow.phase == NextcloudSignIn.Phase.Browser
    val starting = flow.phase == NextcloudSignIn.Phase.Starting

    fun startNextcloud() {
        if (!NextcloudSignIn.canStart(server) || busy) return
        attempt = null
        nextcloud.start(server, onSignedIn)
    }

    fun confirm() {
        if (busy || !BackupText.canConnect(url, user, password)) return
        attempt = url.trim()
        onSignedIn(WebDavCredentials(url.trim(), user.trim(), password))
        password = ""
    }

    Column(Modifier.fillMaxWidth()) {
        InkSegmented(
            options = listOf("Nextcloud", stringResource(R.string.wd_other)),
            selected = if (nextcloudMode) 0 else 1,
            onSelect = { nextcloudMode = it == 0 },
            enabled = !waiting && !busy,
            tags = listOf("$tagPrefix-mode-nextcloud", "$tagPrefix-mode-webdav"),
        )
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
                InkButton(stringResource(R.string.cancel), nextcloud::cancel, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("$tagPrefix-cancel"))
            } else {
                InkTextField(server, { server = it }, stringResource(R.string.wd_nextcloud_server), modifier = Modifier.fillMaxWidth().focusRequester(serverFocus).testTag("$tagPrefix-server"), placeholder = stringResource(R.string.backup_server_placeholder), keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Uri, imeAction = ImeAction.Go, autoCorrectEnabled = false), keyboardActions = KeyboardActions(onGo = { startNextcloud() }))
                Spacer(Modifier.height(Spacing.s3))
                InkButton(stringResource(R.string.wd_nextcloud_sign_in), ::startNextcloud, enabled = NextcloudSignIn.canStart(server) && !busy && !starting, modifier = Modifier.testTag("$tagPrefix-nextcloud"))
            }
        } else {
            InkTextField(url, { url = it }, stringResource(R.string.backup_server_label), modifier = Modifier.fillMaxWidth().focusRequester(urlFocus).testTag("$tagPrefix-url"), placeholder = stringResource(R.string.backup_server_placeholder), keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Uri, imeAction = ImeAction.Next, autoCorrectEnabled = false))
            Spacer(Modifier.height(Spacing.s2))
            InkTextField(user, { user = it }, stringResource(R.string.backup_user_label), modifier = Modifier.fillMaxWidth().testTag("$tagPrefix-user"), keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Email, imeAction = ImeAction.Next, autoCorrectEnabled = false))
            Spacer(Modifier.height(Spacing.s2))
            InkPasswordField(
                password,
                { password = it },
                stringResource(R.string.backup_password_label),
                stringResource(R.string.password_show), stringResource(R.string.password_hide),
                keyboardActions = KeyboardActions(onDone = { confirm() }),
                fieldModifier = Modifier.testTag("$tagPrefix-password"),
            )
            Spacer(Modifier.height(Spacing.s2))
            Text(passwordNote, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
            Spacer(Modifier.height(Spacing.s3))
            InkButton(confirmLabel, ::confirm, enabled = BackupText.canConnect(url, user, password) && !busy, modifier = Modifier.testTag("$tagPrefix-connect"))
        }
        if (busy || starting) {
            Spacer(Modifier.height(Spacing.s2))
            Row(verticalAlignment = Alignment.CenterVertically) {
                CircularProgressIndicator(Modifier.size(20.dp), color = ink.accent, strokeWidth = 2.dp)
                Text(stringResource(R.string.backup_connecting), color = ink.onSurfaceMuted, modifier = Modifier.padding(start = Spacing.s2))
            }
        }
        val failed = flow.phase as? NextcloudSignIn.Phase.Failed
        // #877: known by the error's kind (the flag), never by its sentence.
        val insecure = if (failed != null) failed.insecure else needsHttps && !busy
        val shown = when {
            insecure -> stringResource(R.string.wd_use_https)
            failed?.timedOut == true -> stringResource(R.string.wd_nextcloud_timed_out)
            failed != null -> stringResource(R.string.wd_failed, failed.message ?: stringResource(R.string.wd_browser_failed))
            else -> problem
        }
        if (shown != null) {
            Spacer(Modifier.height(Spacing.s2))
            Text(shown, style = MaterialTheme.typography.bodySmall, color = ink.danger, modifier = Modifier.testTag("$tagPrefix-error"))
        }
        if (insecure) {
            InkButton(
                stringResource(R.string.wd_edit_address),
                {
                    if (failed != null) {
                        // A Nextcloud server: back to its field, as typed.
                        flow.cancel()
                        nextcloudMode = true
                        runCatching { serverFocus.requestFocus() }
                    } else {
                        nextcloudMode = false
                        WebDavEditAddress.address(attempt, prefill)?.let { url = it }
                        if (attempt == null) prefill?.second?.let { user = it }
                        runCatching { urlFocus.requestFocus() }
                    }
                },
                style = InkButtonStyle.Quiet,
                modifier = Modifier.testTag("$tagPrefix-editAddress"),
            )
        }
    }
}

/** What "Edit address" puts in the address field (#877): the refused attempt, else the running sync's. */
internal object WebDavEditAddress {
    fun address(attempt: String?, prefill: Pair<String, String>?): String? = attempt ?: prefill?.first
}
