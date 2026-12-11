// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.selection

import android.content.Intent
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import org.inkstead.app.R
import org.inkstead.app.reader.LookUpSheet
import org.inkstead.app.reader.WebSearchConfirm
import org.inkstead.app.reader.canDefine
import org.inkstead.app.reader.define
import org.inkstead.app.reader.webSearch

/**
 * Shows what a selection asked for (UI-28) and calls [onDone] when it is over. Look up is the readers' card without
 * This book and My notes: an app on the device that defines words, or the web. Android has no system dictionary.
 * Translate hands the text to the person's own translation app (ACTION_PROCESS_TEXT): the app carries no Google code
 * (PLT-03), so there is no translator on the device. Search the web always asks first.
 */
@Composable
fun SelectionToolsHost(call: SelectionToolCall?, onDone: () -> Unit, onMessage: (String) -> Unit) {
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    val failed = stringResource(R.string.sel_failed)
    // Look up's "Search the web…" turns the call into the question.
    var asking by remember(call) { mutableStateOf(call?.tool == SelectionTool.SearchWeb) }
    // Translation is the person's own app, which may send a replacement back.
    val handOff = rememberLauncherForActivityResult(ActivityResultContracts.StartActivityForResult()) { result ->
        SelectionActions.replacement(result.data)?.let { text -> call?.replace?.invoke(text) }
        onDone()
    }
    if (call == null) return
    if (asking) {
        WebSearchConfirm(SelectionText.quote(call.text), onDismiss = onDone) {
            onDone()
            if (!webSearch(context, SelectionText.clean(call.text, SelectionText.MAX_SEARCH))) onMessage(failed)
        }
        return
    }
    when (call.tool) {
        SelectionTool.SearchWeb -> Unit
        SelectionTool.LookUp -> LookUpSheet(
            words = call.text,
            notes = null,
            canDefine = remember { canDefine(context) },
            onDismiss = onDone,
            onBook = null,
            onNotes = null,
            onDefine = {
                onDone()
                if (!define(context, call.text)) onMessage(failed)
            },
            onWeb = { asking = true },
            text = stringResource(R.string.sel_lookup_text),
        )
        SelectionTool.Translate -> {
            LaunchedEffect(call) {
                val intent = Intent.createChooser(SelectionActions.processText(call.text, readOnly = call.replace == null), null)
                if (runCatching { handOff.launch(intent) }.isFailure) {
                    onMessage(uiResources.getString(R.string.sel_no_translator))
                    onDone()
                }
            }
        }
    }
}

/** The text menu's labels (UI-28). */
@Composable
fun rememberSelectionMenuLabels(): SelectionMenuLabels = SelectionMenuLabels(
    lookUp = stringResource(R.string.reader_look_up),
    searchWeb = stringResource(R.string.sel_search_web),
)
