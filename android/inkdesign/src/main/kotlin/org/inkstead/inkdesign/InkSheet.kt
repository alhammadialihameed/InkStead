// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.BottomSheetDefaults
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.semantics.paneTitle
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import org.inkstead.app.design.LocalInkColors

/** How a sheet shows: from the bottom (phones), a form in the middle (tablets), or a cover over the screen. */
enum class InkSheetShape { Bottom, Form, Cover }

/**
 * Sheet (group 2, `design/elements/sheet.json`): a modal panel for a short task with its own [cancelLabel] and
 * [doneLabel] in the header, words, not icons, around the [title]. Android ladder step: native, the Material 3
 * ModalBottomSheet with its drag handle on phones; a Dialog with the form, at most 640 dp wide, on tablets; a
 * full-screen Dialog for long tasks ([InkSheetShape.Cover]). [shape] null picks Bottom or Form by the window's width.
 * Back is Cancel; [changed] keeps a tap outside or a drag down from closing it while something was changed. TalkBack:
 * "New folder, sheet", "Cancel, button", "Done, button".
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun InkSheet(
    title: String,
    cancelLabel: String,
    onCancel: () -> Unit,
    modifier: Modifier = Modifier,
    doneLabel: String? = null,
    onDone: () -> Unit = {},
    doneEnabled: Boolean = true,
    changed: Boolean = false,
    shape: InkSheetShape? = null,
    skipPartiallyExpanded: Boolean = false,
    content: @Composable ColumnScope.() -> Unit,
) {
    val ink = LocalInkColors.current
    val wide = LocalConfiguration.current.screenWidthDp >= InkRailWidth.value
    val header: @Composable () -> Unit = {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier.fillMaxWidth().heightIn(min = 56.dp).padding(horizontal = 8.dp),
        ) {
            TextButton(onClick = onCancel, colors = ButtonDefaults.textButtonColors(contentColor = SheetTokens.action(ink))) { Text(cancelLabel) }
            Text(
                title,
                style = MaterialTheme.typography.titleMedium,
                color = SheetTokens.title(ink),
                textAlign = TextAlign.Center,
                maxLines = 2,
                modifier = Modifier.weight(1f),
            )
            if (doneLabel != null) {
                TextButton(
                    onClick = onDone,
                    enabled = doneEnabled,
                    colors = ButtonDefaults.textButtonColors(contentColor = SheetTokens.action(ink), disabledContentColor = SheetTokens.actionDisabled(ink)),
                ) { Text(doneLabel) }
            } else {
                Box(Modifier.widthIn(min = 64.dp))
            }
        }
    }
    val body: @Composable () -> Unit = {
        Column(modifier.semantics { paneTitle = title }) {
            header()
            Column(Modifier.verticalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 8.dp), content = content)
        }
    }
    when (shape ?: if (wide) InkSheetShape.Form else InkSheetShape.Bottom) {
        InkSheetShape.Bottom -> {
            val state = rememberModalBottomSheetState(
                skipPartiallyExpanded = skipPartiallyExpanded,
                confirmValueChange = { !changed || it != androidx.compose.material3.SheetValue.Hidden },
            )
            ModalBottomSheet(
                onDismissRequest = onCancel,
                sheetState = state,
                containerColor = SheetTokens.container(ink),
                dragHandle = { BottomSheetDefaults.DragHandle(color = SheetTokens.grabber(ink)) },
            ) { body() }
        }
        InkSheetShape.Form -> Dialog(onDismissRequest = onCancel, properties = DialogProperties(dismissOnClickOutside = !changed, usePlatformDefaultWidth = false)) {
            Surface(
                shape = RoundedCornerShape(28.dp),
                color = SheetTokens.container(ink),
                border = BorderStroke(1.dp, SheetTokens.edge(ink)),
                modifier = Modifier.widthIn(max = 640.dp).fillMaxWidth().padding(24.dp),
            ) { body() }
        }
        InkSheetShape.Cover -> Dialog(onDismissRequest = onCancel, properties = DialogProperties(dismissOnClickOutside = false, usePlatformDefaultWidth = false)) {
            Surface(color = SheetTokens.container(ink), modifier = Modifier.fillMaxSize()) { body() }
        }
    }
}
