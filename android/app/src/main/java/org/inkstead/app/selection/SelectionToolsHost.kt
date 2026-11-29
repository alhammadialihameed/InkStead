// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.selection

import android.content.Context
import android.content.Intent
import android.os.LocaleList
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import java.util.Locale
import org.inkstead.app.R
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.reader.LookUpSheet
import org.inkstead.app.reader.ReaderSheetOrDialog
import org.inkstead.app.reader.WebSearchConfirm
import org.inkstead.app.reader.canDefine
import org.inkstead.app.reader.define
import org.inkstead.app.reader.webSearch
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkLookUpAction
import org.inkstead.inkdesign.InkLookUpCard

/**
 * Shows what a selection asked for (UI-28) and calls [onDone] when it is over. Look up is the readers' card without
 * This book and My notes: an app on the device that defines words, or the web. Android has no system dictionary.
 * Translate is the look-up card holding the translation (look-up-card "Translation (M12)") with Copy, Replace where
 * the text is the person's own, and Change language; without a translator on the device (F-Droid) the text goes to
 * the person's own translation app. Search the web always asks first.
 */
@Composable
fun SelectionToolsHost(call: SelectionToolCall?, onDone: () -> Unit, onMessage: (String) -> Unit) {
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    val failed = stringResource(R.string.sel_failed)
    // Look up's "Search the web…" turns the call into the question.
    var asking by remember(call) { mutableStateOf(call?.tool == SelectionTool.SearchWeb) }
    // The F-Droid build's translation: the person's app, which may send a replacement back.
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
            val translator = DeviceTranslator.onDevice
            if (translator == null) {
                LaunchedEffect(call) {
                    val intent = Intent.createChooser(SelectionActions.processText(call.text, readOnly = call.replace == null), null)
                    if (runCatching { handOff.launch(intent) }.isFailure) {
                        onMessage(uiResources.getString(R.string.sel_no_translator))
                        onDone()
                    }
                }
            } else {
                TranslateSheet(call, translator, onDone, onMessage)
            }
        }
    }
}

/** Where a translation stands. */
private sealed interface Translating {
    data object Working : Translating
    data class Done(val translated: DeviceTranslator.Translated) : Translating
    data class NeedsDownload(val target: String) : Translating
    data object Failed : Translating
}

@Composable
private fun TranslateSheet(call: SelectionToolCall, translator: DeviceTranslator, onDone: () -> Unit, onMessage: (String) -> Unit) {
    val context = LocalContext.current
    var target by remember { mutableStateOf(TranslateTargets.first()) }
    var allowDownload by remember { mutableStateOf(false) }
    var state by remember { mutableStateOf<Translating>(Translating.Working) }
    var languages by remember { mutableStateOf(false) }
    // Text already in the first language goes to the next one, once.
    var moved by remember { mutableStateOf(false) }
    LaunchedEffect(call, target, allowDownload) {
        state = Translating.Working
        translator.translate(call.text, target, allowDownload) { result ->
            val source = result.getOrNull()?.source
            val next = TranslateTargets.firstOrNull { it != source }
            if (!moved && source == target && next != null) {
                moved = true
                target = next
                return@translate
            }
            state = result.fold(
                onSuccess = { Translating.Done(it) },
                onFailure = { if (it is DeviceTranslator.NeedsDownload) Translating.NeedsDownload(target) else Translating.Failed },
            )
        }
    }
    val copied = stringResource(R.string.sel_copied)
    ReaderSheetOrDialog(onDone, "translateSheet") {
        Column(Modifier.padding(horizontal = Spacing.s4).padding(bottom = Spacing.s4)) {
            when (val s = state) {
                Translating.Working -> InkLookUpCard(
                    word = languageName(target),
                    meta = stringResource(R.string.sel_translating),
                    text = call.text.take(200),
                    actions = emptyList(),
                    modifier = Modifier.fillMaxWidth(),
                )
                is Translating.NeedsDownload -> InkLookUpCard(
                    word = languageName(s.target),
                    meta = stringResource(R.string.sel_translate_download_meta),
                    text = stringResource(R.string.sel_translate_download, languageName(s.target)),
                    actions = listOf(InkLookUpAction(stringResource(R.string.sel_download)) { allowDownload = true }),
                    modifier = Modifier.fillMaxWidth().testTag("translateDownload"),
                )
                Translating.Failed -> InkLookUpCard(
                    word = languageName(target),
                    meta = stringResource(R.string.sel_translate),
                    text = stringResource(R.string.sel_translate_failed),
                    actions = emptyList(),
                    modifier = Modifier.fillMaxWidth(),
                )
                is Translating.Done -> InkLookUpCard(
                    word = languageName(s.translated.source) + " → " + languageName(target),
                    meta = stringResource(R.string.sel_translate_meta),
                    text = s.translated.text,
                    actions = buildList {
                        add(
                            InkLookUpAction(stringResource(R.string.sel_copy)) {
                                copyText(context, s.translated.text)
                                onMessage(copied)
                            },
                        )
                        call.replace?.let { replace ->
                            add(
                                InkLookUpAction(stringResource(R.string.sel_replace)) {
                                    replace(s.translated.text)
                                    onDone()
                                },
                            )
                        }
                    },
                    modifier = Modifier.fillMaxWidth().testTag("translateCard"),
                )
            }
            androidx.compose.foundation.layout.Box {
                InkButton(stringResource(R.string.sel_change_language), { languages = true }, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("translateLanguage"))
                InkDropdownMenu(expanded = languages, onDismissRequest = { languages = false }) {
                    TranslateTargets.forEach { tag ->
                        DropdownMenuItem(text = { Text(languageName(tag)) }, onClick = {
                            languages = false
                            target = tag
                        })
                    }
                }
            }
        }
    }
}

/** The languages Translate offers: the device's own first, then the app's (English, Dutch, Arabic). */
private val TranslateTargets: List<String>
    get() {
        val device = (0 until LocaleList.getDefault().size()).map { LocaleList.getDefault()[it].language }
        return (device + listOf("en", "nl", "ar")).filter { it.isNotEmpty() }.distinct()
    }

private fun languageName(tag: String): String {
    val name = Locale.forLanguageTag(tag).getDisplayLanguage(Locale.getDefault())
    return name.replaceFirstChar { if (it.isLowerCase()) it.titlecase(Locale.getDefault()) else it.toString() }.ifEmpty { tag }
}

private fun copyText(context: Context, text: String) {
    val clipboard = context.getSystemService(android.content.ClipboardManager::class.java) ?: return
    clipboard.setPrimaryClip(android.content.ClipData.newPlainText("translation", text))
}

/** The text menu's labels (UI-28). */
@Composable
fun rememberSelectionMenuLabels(): SelectionMenuLabels = SelectionMenuLabels(
    lookUp = stringResource(R.string.reader_look_up),
    translate = stringResource(R.string.sel_translate),
    searchWeb = stringResource(R.string.sel_search_web),
)
