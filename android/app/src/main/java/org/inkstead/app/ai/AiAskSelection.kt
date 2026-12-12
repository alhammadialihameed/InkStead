// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ai

import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Popup
import androidx.compose.ui.window.PopupProperties
import kotlinx.coroutines.launch
import org.inkstead.app.R
import org.inkstead.app.design.InkBottomSheet
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.lumen.ai.lumenAiOn
import org.inkstead.inkdesign.InkAskCard
import org.inkstead.inkdesign.InkAssistAction

/**
 * "Ask about the selection" (AUD-24; `f14_ask_about_the_selection`, `f14_ask_the_answer`; Ali 2026-11-27 S3, S4): the
 * card beside the page on tablets, a sheet on phones. Before: the suggestions Explain / Check my working / Summarize, the
 * field and Send, and what it reads. After: the question as the title, the answer, Put on page (filled) and Continue in
 * Ask; Stop while it streams. An external engine asks for consent first.
 */
@OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
@Composable
fun AskSelectionCard(state: AskState, onClose: () -> Unit, onPutOnPage: (String) -> Unit, onContinue: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val compact = org.inkstead.app.ui.currentWidthClass().isCompact
    val entry = state.entries.lastOrNull()
    val external = runCatching { state.config.engine.isExternal }.getOrDefault(false)
    val device = thisDevice()
    val selected = state.selection?.text?.replace('\n', ' ')?.trim().orEmpty().let { if (it.length > 60) it.take(59) + "…" else it }
    val reads = when {
        entry != null && entry.outcome != null -> stringResource(if (entry.external) R.string.ai_answered_external else R.string.ai_answered_local)
        external -> stringResource(R.string.ai_ask_sel_reads_external, selected.ifEmpty { stringResource(R.string.ai_ask_sel_nothing) })
        else -> stringResource(R.string.ai_ask_sel_reads, selected.ifEmpty { stringResource(R.string.ai_ask_sel_nothing) }, device)
    }
    val answer = entry?.let { e ->
        e.outcome?.text ?: e.error?.let { aiFailureText(context, it) } ?: e.streamed
    }
    val suggestions = listOf(
        R.string.ai_ask_sel_explain to AskSuggestion.Explain,
        R.string.ai_ask_sel_check to AskSuggestion.Check,
        R.string.ai_summarize to AskSuggestion.Summarize,
    ).map { (label, suggestion) ->
        InkAssistAction(stringResource(label), enabled = !state.busy) {
            state.question = suggestion.question
            scope.launch { state.ask() }
        }
    }
    val card = @Composable { modifier: Modifier ->
        InkAskCard(
            title = entry?.question ?: stringResource(R.string.ai_ask_sel_title),
            reads = if (lumenAiOn() && entry != null && entry.error == null) {
                stringResource(R.string.lumen_ai_made) + " · " + reads
            } else reads,
            question = state.question,
            onQuestion = { state.question = it },
            fieldLabel = stringResource(R.string.ai_ask_sel_field),
            send = InkAssistAction(stringResource(R.string.ai_send), enabled = !state.busy) { scope.launch { state.ask() } },
            suggestions = suggestions,
            answer = answer,
            streaming = entry?.running == true,
            primary = InkAssistAction(stringResource(R.string.cv_put_on_page), enabled = entry?.outcome != null) {
                entry?.outcome?.text?.let(onPutOnPage)
            },
            secondary = InkAssistAction(stringResource(R.string.ai_continue_in_ask), enabled = entry?.running != true) { onContinue() },
            close = InkAssistAction(stringResource(R.string.close)) { onClose() },
            stop = InkAssistAction(stringResource(R.string.ai_stop)) { state.stop() },
            modifier = modifier.testTag("askCard"),
        )
    }
    if (compact) {
        InkBottomSheet(onDismissRequest = onClose) { card(Modifier.padding(horizontal = Spacing.s4).padding(bottom = Spacing.s4)) }
    } else if (!org.inkstead.app.design.LocalAppLocked.current) {
        val offset = with(LocalDensity.current) { IntOffset(-24.dp.roundToPx(), 96.dp.roundToPx()) }
        Popup(
            alignment = Alignment.TopEnd,
            offset = offset,
            onDismissRequest = onClose,
            properties = PopupProperties(focusable = true, dismissOnClickOutside = false),
        ) { card(Modifier) }
    }
    state.consentPlan?.let { plan ->
        AiConsentSheet(
            plan,
            // "Do it locally" waits for a local override (flow 5, R12).
            localAvailable = false,
            onSend = { scope.launch { state.approve() } },
            onLocal = {},
            onCancel = { scope.launch { state.decline() } },
        )
    }
}
