// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.crash

import org.inkstead.app.lumen.extras.CrashMark
import org.inkstead.app.lumen.extras.extrasOn
import org.inkstead.inkdesign.InkTextField
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.widget.Toast
import androidx.annotation.StringRes
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Checkbox
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.RadioButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.BuildConfig
import org.inkstead.app.R
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkCheckbox
import org.inkstead.inkdesign.InkRadio

/**
 * The prompt on the next launch (PLT-14): "Inkstead quit unexpectedly last time…" with View,
 * Send, Not now and "Always send from now on". In safe mode it says so too. Over the whole
 * activity, under the app lock.
 */
@Composable
fun CrashPromptGate() {
    val context = LocalContext.current
    if (!CrashCenter.promptDue) return
    val service = CrashCenter.service ?: return
    val scope = rememberCoroutineScope()
    var always by remember { mutableStateOf(false) }
    var viewing by remember { mutableStateOf<String?>(null) }
    val reports = remember { runCatching { service.reports() }.getOrDefault(emptyList()) }
    val close = {
        runCatching { service.markOffered() }
        CrashCenter.promptDue = false
        CrashCenter.safeModeShown = false
    }
    viewing?.let { text ->
        ReportText(text) { viewing = null }
        return
    }
    InkAlertDialog(
        onDismissRequest = close,
        modifier = Modifier.testTag("crashPrompt"),
        icon = if (extrasOn) { { CrashMark() } } else null,
        title = { Text(stringResource(R.string.crash_prompt_title)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(Spacing.s3)) {
                if (CrashCenter.safeModeShown) Text(stringResource(R.string.crash_prompt_safe_mode))
                if (reports.isNotEmpty()) {
                    Text(stringResource(R.string.crash_prompt_body))
                    Text(stringResource(R.string.crash_prompt_privacy), style = MaterialTheme.typography.bodySmall)
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        modifier = Modifier
                            .fillMaxWidth()
                            .toggleable(value = always, role = Role.Checkbox, onValueChange = { always = it })
                            .heightIn(min = Size.hitTarget)
                            .testTag("crashAlways"),
                    ) {
                        InkCheckbox(checked = always, onCheckedChange = null)
                        Text(stringResource(R.string.crash_always), modifier = Modifier.padding(start = Spacing.s2))
                    }
                }
            }
        },
        confirmButton = {
            if (reports.isNotEmpty()) {
                InkButton(stringResource(R.string.crash_send), {
                    val (setting, _) = CrashPromptRules.answer(CrashCenter.setting(context), send = true, alwaysTicked = always)
                    CrashCenter.setSetting(context, setting)
                    close()
                    scope.launch { sendAll(context, service) }
                }, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("crashSend"))
            } else {
                InkButton(stringResource(R.string.crash_close), close, style = InkButtonStyle.Quiet)
            }
        },
        dismissButton = {
            if (reports.isNotEmpty()) {
                Row {
                    InkButton(stringResource(R.string.crash_view), {
                        viewing = reports.joinToString("\n\n") { r -> runCatching { service.view(r.id) }.getOrDefault("") }
                    }, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("crashView"))
                    InkButton(stringResource(R.string.crash_not_now), close, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("crashNotNow"))
                }
            }
        },
    )
}

/** Sends every waiting report: to the server off the main thread, or into the mail app. */
private suspend fun sendAll(context: Context, service: CrashService) {
    val endpoint = CrashCenter.endpoint(context)
    if (endpoint.kind == CrashEndpoint.Kind.Email) {
        val reports = runCatching { service.reports() }.getOrDefault(emptyList())
        val mails = reports.mapNotNull { r -> runCatching { service.email(r.id, endpoint) }.getOrNull() }
        val first = mails.firstOrNull() ?: return
        openMail(context, first.copy(body = mails.joinToString("\n\n") { it.body }))
        // The mail app has it now; whether it goes out is the person's call.
        reports.forEach { r -> runCatching { service.delete(r.id) } }
        return
    }
    val result = withContext(Dispatchers.IO) { runCatching { service.sendAll(endpoint) } }
    val noServer = endpoint.kind == CrashEndpoint.Kind.Inkstead && CrashBridge.support?.hasBuiltInServer == false
    val message = when {
        result.isSuccess -> R.string.crash_sent
        noServer -> R.string.crash_no_server
        else -> R.string.crash_send_failed
    }
    Toast.makeText(context, message, Toast.LENGTH_LONG).show()
}

private fun openMail(context: Context, mail: CrashMail) {
    val intent = Intent(Intent.ACTION_SENDTO, Uri.parse("mailto:")).apply {
        putExtra(Intent.EXTRA_EMAIL, arrayOf(mail.to))
        putExtra(Intent.EXTRA_SUBJECT, mail.subject)
        putExtra(Intent.EXTRA_TEXT, mail.body)
    }
    runCatching {
        context.startActivity(
            Intent.createChooser(intent, context.getString(R.string.crash_email_chooser)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        )
    }
}

/** The report as text, exactly what would be sent: English technical text, left to right. */
@Composable
private fun ReportText(text: String, onClose: () -> Unit) {
    InkAlertDialog(
        onDismissRequest = onClose,
        modifier = Modifier.testTag("crashReportText"),
        title = { Text(stringResource(R.string.crash_view_title)) },
        icon = if (extrasOn) { { CrashMark() } } else null,
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                Text(stringResource(R.string.crash_view_note), style = MaterialTheme.typography.bodySmall)
                CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) {
                    SelectionContainer {
                        Text(
                            text,
                            fontFamily = FontFamily.Monospace,
                            fontSize = 11.sp,
                            modifier = Modifier
                                .heightIn(max = Size.hitTarget * 8)
                                .verticalScroll(rememberScrollState())
                                .horizontalScroll(rememberScrollState()),
                        )
                    }
                }
            }
        },
        confirmButton = { InkButton(stringResource(R.string.crash_close), onClose, style = InkButtonStyle.Quiet) },
    )
}

/** Settings › Privacy: whether and where reports go, and the reports kept on this device. */
@Composable
fun CrashSettingsSection() {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var setting by remember { mutableStateOf(CrashCenter.setting(context)) }
    var endpoint by remember { mutableStateOf(CrashCenter.endpoint(context)) }
    var address by remember { mutableStateOf(endpoint.address) }
    var reports by remember { mutableStateOf(CrashCenter.service?.reports().orEmpty()) }
    var viewing by remember { mutableStateOf<String?>(null) }
    viewing?.let { ReportText(it) { viewing = null } }
    org.inkstead.app.ui.SettingsSectionHeader(stringResource(R.string.crash_settings))
    Surface(color = ink.surfaceRaised, shape = MaterialTheme.shapes.large, modifier = Modifier.fillMaxWidth()) {
        Column {
            Text(
                stringResource(R.string.crash_settings_body),
                style = MaterialTheme.typography.bodySmall,
                color = ink.onSurfaceMuted,
                modifier = Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s3),
            )
            for ((choice, label) in listOf(
                CrashSetting.Never to R.string.crash_setting_never,
                CrashSetting.Ask to R.string.crash_setting_ask,
                CrashSetting.Always to R.string.crash_setting_always,
            )) {
                Choice(label, setting == choice, "crashSetting-${choice.value}") {
                    setting = choice
                    CrashCenter.setSetting(context, choice)
                }
            }
            HorizontalDivider(color = ink.outline)
            Text(
                stringResource(R.string.crash_destination),
                style = MaterialTheme.typography.bodyLarge,
                color = ink.onSurface,
                modifier = Modifier.padding(start = Spacing.s4, top = Spacing.s3),
            )
            for ((kind, label) in listOf(
                CrashEndpoint.Kind.Inkstead to R.string.crash_dest_inkstead,
                CrashEndpoint.Kind.Email to R.string.crash_dest_email,
                CrashEndpoint.Kind.Custom to R.string.crash_dest_custom,
            )) {
                Choice(label, endpoint.kind == kind, "crashEndpoint-${kind.name}") {
                    endpoint = CrashEndpoint(kind, if (kind == endpoint.kind) address else "")
                    address = endpoint.address
                    if (endpoint.valid) CrashCenter.setEndpoint(context, endpoint)
                }
            }
            if (endpoint.kind != CrashEndpoint.Kind.Inkstead) {
                val next = endpoint.copy(address = address)
                CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) {
                    InkTextField(
                        address,
                        {
                            address = it
                            val e = endpoint.copy(address = it)
                            if (e.valid) CrashCenter.setEndpoint(context, e)
                        },
                        stringResource(if (endpoint.kind == CrashEndpoint.Kind.Email) R.string.crash_email_hint else R.string.crash_dsn_hint),
                        error = if (!next.valid) stringResource(R.string.crash_invalid) else null,
                        modifier = Modifier.fillMaxWidth().padding(horizontal = Spacing.s4, vertical = Spacing.s2).testTag("crashAddress"),
                    )
                }
            }
            HorizontalDivider(color = ink.outline)
            Text(
                stringResource(R.string.crash_saved_reports),
                style = MaterialTheme.typography.bodyLarge,
                color = ink.onSurface,
                modifier = Modifier.padding(start = Spacing.s4, top = Spacing.s3),
            )
            if (reports.isEmpty()) {
                Text(
                    stringResource(R.string.crash_none),
                    color = ink.onSurfaceMuted,
                    modifier = Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s3),
                )
            }
            val service = CrashCenter.service
            for (r in reports) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable(role = Role.Button) { viewing = runCatching { service?.view(r.id) }.getOrNull() }
                        .heightIn(min = Size.hitTarget)
                        .padding(start = Spacing.s4, end = Spacing.s2)
                        .testTag("crashReport"),
                ) {
                    Text(
                        "\u2066${r.title}\u2069",
                        maxLines = 2,
                        style = MaterialTheme.typography.bodyMedium,
                        color = ink.onSurface,
                        modifier = Modifier.weight(1f),
                    )
                    InkButton(stringResource(R.string.crash_delete), {
                        runCatching { service?.delete(r.id) }
                        reports = service?.reports().orEmpty()
                    }, style = InkButtonStyle.Quiet)
                }
            }
            if (reports.isNotEmpty()) {
                Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2), modifier = Modifier.padding(horizontal = Spacing.s2)) {
                    InkButton(stringResource(R.string.crash_send), {
                        scope.launch {
                            if (service != null) sendAll(context, service)
                            reports = service?.reports().orEmpty()
                        }
                    }, style = InkButtonStyle.Quiet)
                    InkButton(stringResource(R.string.crash_delete_all), {
                        runCatching { service?.deleteAll() }
                        reports = emptyList()
                    }, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("crashDeleteAll"))
                }
            }
            // Developer builds: a deliberate crash, to see the report and the prompt.
            if (BuildConfig.DEBUG) {
                HorizontalDivider(color = ink.outline)
                Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2), modifier = Modifier.padding(horizontal = Spacing.s2)) {
                    InkButton(stringResource(R.string.crash_test_kotlin), { throw IllegalStateException("deliberate test crash") }, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("crashTestKotlin"))
                    CrashBridge.support?.let { support ->
                        InkButton(stringResource(R.string.crash_test_rust), { support.testPanic() }, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("crashTestRust"))
                    }
                }
            }
        }
    }
}

@Composable
private fun Choice(@StringRes label: Int, selected: Boolean, tag: String, onClick: () -> Unit) {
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
        InkRadio(selected = selected, onClick = null)
        Text(stringResource(label), color = ink.onSurface, modifier = Modifier.padding(start = Spacing.s3))
    }
}
