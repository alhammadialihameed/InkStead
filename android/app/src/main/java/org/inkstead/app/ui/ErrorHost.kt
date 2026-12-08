// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import android.content.ClipData
import android.content.ClipboardManager
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.launch
import org.inkstead.app.R
import org.inkstead.app.core.AppErrorEntry
import org.inkstead.app.core.ErrorBatchController
import org.inkstead.app.core.ErrorTextFormatter
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle

/** App-wide error reporter for Flow 13 ("Copy details", "View list", "Try these again"). */
object AppErrors {
    val controller = ErrorBatchController()
    var listOpen by mutableStateOf(false)

    fun report(
        title: String,
        message: String,
        rawDetails: String = message,
        retry: (suspend () -> Boolean)? = null,
    ): AppErrorEntry = controller.report(title, message, rawDetails, retry)
}

/**
 * Renders the single-error dialog ("Copy details") or grouped multi-error dialog ("View list",
 * "Try these again") using Ink* controls.
 */
@Composable
fun ErrorHost(snackbar: SnackbarHostState) {
    val context = LocalContext.current
    val ink = LocalInkColors.current
    val scope = rememberCoroutineScope()
    val entries = AppErrors.controller.entries
    var retrying by remember { mutableStateOf(false) }
    val copiedLabel = stringResource(R.string.error_details_copied)

    fun copyText(text: String) {
        val clipboard = context.getSystemService(ClipboardManager::class.java)
        clipboard?.setPrimaryClip(ClipData.newPlainText("Inkstead error details", text))
        scope.launch { snackbar.showSnackbar(copiedLabel) }
    }

    if (entries.isEmpty()) {
        if (AppErrors.listOpen) AppErrors.listOpen = false
        return
    }

    if (AppErrors.listOpen) {
        InkAlertDialog(
            onDismissRequest = { AppErrors.listOpen = false },
            modifier = Modifier.testTag("errorListDialog"),
            title = { Text(pluralStringResource(R.plurals.error_many_title, entries.size, entries.size)) },
            text = {
                LazyColumn(
                    verticalArrangement = Arrangement.spacedBy(Spacing.s3),
                    modifier = Modifier.fillMaxWidth().heightIn(max = 360.dp),
                ) {
                    items(entries, key = { it.id }) { entry ->
                        Column(verticalArrangement = Arrangement.spacedBy(Spacing.s1), modifier = Modifier.fillMaxWidth()) {
                            Text(
                                entry.title,
                                style = MaterialTheme.typography.titleSmall,
                                color = ink.onSurface,
                                maxLines = 2,
                                overflow = TextOverflow.Ellipsis,
                            )
                            Text(
                                entry.message,
                                style = MaterialTheme.typography.bodySmall,
                                color = ink.onSurfaceMuted,
                                maxLines = 3,
                                overflow = TextOverflow.Ellipsis,
                            )
                            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                                InkButton(
                                    stringResource(R.string.error_copy_details),
                                    onClick = { copyText(ErrorTextFormatter.formatDetails(entry)) },
                                    style = InkButtonStyle.Quiet,
                                    modifier = Modifier.testTag("errorItemCopy"),
                                )
                                if (entry.retry != null) {
                                    InkButton(
                                        stringResource(R.string.error_try_again),
                                        onClick = {
                                            if (!retrying) {
                                                retrying = true
                                                scope.launch {
                                                    AppErrors.controller.retryOne(entry.id)
                                                    retrying = false
                                                }
                                            }
                                        },
                                        style = InkButtonStyle.Secondary,
                                        enabled = !retrying,
                                    )
                                }
                            }
                            HorizontalDivider(color = ink.outline, modifier = Modifier.padding(top = Spacing.s2))
                        }
                    }
                }
            },
            confirmButton = {
                if (AppErrors.controller.retryableCount > 0) {
                    InkButton(
                        stringResource(R.string.error_try_these_again),
                        onClick = {
                            if (!retrying) {
                                retrying = true
                                scope.launch {
                                    AppErrors.controller.retryAll()
                                    retrying = false
                                }
                            }
                        },
                        enabled = !retrying,
                        modifier = Modifier.testTag("errorTryTheseAgain"),
                    )
                } else {
                    InkButton(
                        stringResource(R.string.error_copy_details),
                        onClick = { copyText(ErrorTextFormatter.formatBatch(entries.toList())) },
                        modifier = Modifier.testTag("errorCopyAllDetails"),
                    )
                }
            },
            dismissButton = {
                InkButton(
                    stringResource(R.string.close),
                    onClick = {
                        AppErrors.listOpen = false
                        AppErrors.controller.dismissAll()
                    },
                    style = InkButtonStyle.Quiet,
                )
            },
        )
        return
    }

    if (entries.size == 1) {
        val single = entries.first()
        InkAlertDialog(
            onDismissRequest = { AppErrors.controller.dismiss(single.id) },
            modifier = Modifier.testTag("errorSingleDialog"),
            title = { Text(single.title) },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                    Text(single.message, style = MaterialTheme.typography.bodyMedium, color = ink.onSurface)
                    InkButton(
                        stringResource(R.string.error_copy_details),
                        onClick = { copyText(ErrorTextFormatter.formatDetails(single)) },
                        style = InkButtonStyle.Secondary,
                        modifier = Modifier.testTag("errorCopyDetails"),
                    )
                }
            },
            confirmButton = {
                if (single.retry != null) {
                    InkButton(
                        stringResource(R.string.error_try_again),
                        onClick = {
                            if (!retrying) {
                                retrying = true
                                scope.launch {
                                    AppErrors.controller.retryOne(single.id)
                                    retrying = false
                                }
                            }
                        },
                        enabled = !retrying,
                        modifier = Modifier.testTag("errorRetrySingle"),
                    )
                } else {
                    InkButton(
                        stringResource(R.string.ok),
                        onClick = { AppErrors.controller.dismiss(single.id) },
                    )
                }
            },
            dismissButton = {
                if (single.retry != null) {
                    InkButton(
                        stringResource(R.string.dismiss),
                        onClick = { AppErrors.controller.dismiss(single.id) },
                        style = InkButtonStyle.Quiet,
                    )
                }
            },
        )
    } else {
        InkAlertDialog(
            onDismissRequest = { AppErrors.controller.dismissAll() },
            modifier = Modifier.testTag("errorBatchDialog"),
            title = { Text(pluralStringResource(R.plurals.error_many_title, entries.size, entries.size)) },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                    Text(
                        stringResource(R.string.error_many_body),
                        style = MaterialTheme.typography.bodyMedium,
                        color = ink.onSurfaceMuted,
                    )
                    InkButton(
                        stringResource(R.string.error_view_list),
                        onClick = { AppErrors.listOpen = true },
                        style = InkButtonStyle.Secondary,
                        modifier = Modifier.fillMaxWidth().testTag("errorViewList"),
                    )
                }
            },
            confirmButton = {
                if (AppErrors.controller.retryableCount > 0) {
                    InkButton(
                        stringResource(R.string.error_try_these_again),
                        onClick = {
                            if (!retrying) {
                                retrying = true
                                scope.launch {
                                    AppErrors.controller.retryAll()
                                    retrying = false
                                }
                            }
                        },
                        enabled = !retrying,
                        modifier = Modifier.testTag("errorBatchRetry"),
                    )
                } else {
                    InkButton(
                        stringResource(R.string.error_copy_details),
                        onClick = { copyText(ErrorTextFormatter.formatBatch(entries.toList())) },
                        modifier = Modifier.testTag("errorBatchCopy"),
                    )
                }
            },
            dismissButton = {
                InkButton(
                    stringResource(R.string.dismiss),
                    onClick = { AppErrors.controller.dismissAll() },
                    style = InkButtonStyle.Quiet,
                )
            },
        )
    }
}
