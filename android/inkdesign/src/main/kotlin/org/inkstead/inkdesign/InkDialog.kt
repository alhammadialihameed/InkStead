// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.DialogProperties
import org.inkstead.app.design.LocalInkColors

/** One way to answer a dialog: its verb ("Delete", not "OK") and whether it destroys something. */
class InkDialogAction(val label: String, val onClick: () -> Unit, val danger: Boolean = false, val enabled: Boolean = true)

/**
 * Dialog (group 1, `design/elements/dialog.json`): asks first before something that can't be undone at once. A
 * question as the [title], one sentence that says what happens and what stays ([message]), Cancel ([cancelLabel])
 * and the [actions], each named with a verb. Android ladder step: native, the Material 3 AlertDialog with TextButton
 * actions in the element's colors and a 1 dp edge. A destructive dialog doesn't close on a tap outside; Back is
 * Cancel. Two or more actions (the variant "Two ways") stack, each named in full, Cancel last; [field] puts one Text
 * field in it (Rename, New folder).
 */
@Composable
fun InkDialog(
    title: String,
    message: String?,
    cancelLabel: String,
    onCancel: () -> Unit,
    actions: List<InkDialogAction>,
    modifier: Modifier = Modifier,
    field: (@Composable () -> Unit)? = null,
) {
    if (!mayOpenWindow()) return
    val ink = LocalInkColors.current
    val destructive = actions.any { it.danger }
    val shape = RoundedCornerShape(28.dp)
    val cancel: @Composable () -> Unit = {
        TextButton(onClick = onCancel, colors = ButtonDefaults.textButtonColors(contentColor = DialogTokens.action(ink))) { Text(cancelLabel) }
    }
    val action: @Composable (InkDialogAction) -> Unit = { a ->
        TextButton(
            onClick = a.onClick,
            enabled = a.enabled,
            colors = ButtonDefaults.textButtonColors(
                contentColor = if (a.danger) DialogTokens.danger(ink) else DialogTokens.action(ink),
                disabledContentColor = DialogTokens.actionDisabled(ink),
            ),
        ) { Text(a.label) }
    }
    AlertDialog(
        onDismissRequest = onCancel,
        title = { Text(title) },
        text = if (message != null || field != null) {
            {
                Column(verticalArrangement = Arrangement.spacedBy(16.dp)) {
                    message?.let { Text(it) }
                    field?.invoke()
                }
            }
        } else {
            null
        },
        confirmButton = {
            if (actions.size == 1) {
                action(actions.single())
            } else {
                // Two ways: stacked, each named in full, Cancel last.
                Column(horizontalAlignment = androidx.compose.ui.Alignment.End, modifier = Modifier.fillMaxWidth()) {
                    actions.forEach { action(it) }
                    cancel()
                }
            }
        },
        dismissButton = if (actions.size == 1) cancel else null,
        containerColor = DialogTokens.container(ink),
        titleContentColor = DialogTokens.title(ink),
        textContentColor = DialogTokens.message(ink),
        shape = shape,
        properties = DialogProperties(dismissOnClickOutside = !destructive),
        modifier = modifier.border(1.dp, DialogTokens.edge(ink), shape),
    )
}
