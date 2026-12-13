// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ai

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.launch
import kotlinx.coroutines.flow.distinctUntilChangedBy
import org.inkstead.app.R
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.library.ItemKind
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkSearchField
import androidx.compose.ui.platform.LocalContext
import org.inkstead.app.lumen.ai.AssistantDashboard
import org.inkstead.app.lumen.ai.lumenAiOn
import org.inkstead.app.audio.AudioBridge
import org.inkstead.app.audio.AudioRecorder
import org.inkstead.app.design.LocalAppLocked
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.listen.ListenModel
import org.inkstead.app.listen.ListenPanel
import org.inkstead.app.study.*

internal const val LUMEN_AI_ROUTE = "lumen/ai"

@Composable
internal fun showAssistantPlace(repository: InkRepository): Boolean {
    if (!lumenAiOn() || LocalAppLocked.current) return false
    val context = LocalContext.current
    // Checking availability reads the library's privacy settings. Keep the route hidden
    // until the current library and feature switches have been checked.
    return key(repository.library, AiSwitchEvents.version, repository.encryptionRevision) {
        produceState(false, repository.revision) {
            value = repository.io { createAiSheets(context, this).available }
        }.value
    }
}

@Composable
internal fun LumenAiPlace(repository: InkRepository, onOpen: (Passage) -> Unit, onUnavailable: () -> Unit) {
    if (LocalAppLocked.current) return
    if (!lumenAiOn()) {
        LaunchedEffect(Unit) { onUnavailable() }
        return
    }
    key(repository, repository.librarySwitches, repository.encryptionRevision) {
        AssistantContent(repository, onOpen, onUnavailable)
    }
}

@Composable
private fun AssistantContent(repository: InkRepository, onOpen: (Passage) -> Unit, onUnavailable: () -> Unit) {
    val context = LocalContext.current
    val sheets = produceState<AiSheets?>(null, repository.library) {
        value = repository.io { createAiSheets(context, this) }
    }.value ?: return
    val service = sheets.service
    val sessions = remember { AudioRecorder.live.distinctUntilChangedBy { it?.id } }
    val recording = sessions.collectAsState(initial = null).value
    var owner by remember(recording?.id) { mutableStateOf<LibraryItem?>(null) }
    LaunchedEffect(recording?.id) {
        if (recording != null && service != null) {
            owner = runCatching { repository.io { notebookItem(recording.notebookId) } }
                .getOrNull()?.takeUnless { it.encrypted || it.titleHidden }
        }
    }
    val book = owner?.let { if (org.inkstead.app.ui.isLockedNotebook(it)) null else it }
    val home = key(service, AiSwitchEvents.version) {
        produceState<AssistantHome?>(null, book, repository.revision) {
            value = repository.io { service?.dashboard(place = true, recording = book != null) }
                ?: AssistantHome(emptyList(), emptyMap(), 0)
        }.value
    } ?: return
    if (service == null || home.actions.isEmpty()) {
        LaunchedEffect(Unit) { onUnavailable() }
        return
    }
    val scope = rememberCoroutineScope()
    var review by remember { mutableStateOf<StudySessionRequest?>(null) }
    var action by remember { mutableStateOf<HomeAction?>(null) }
    LaunchedEffect(home.actions) {
        if (action != null && action !in home.actions) action = null
    }
    var note by remember(action) { mutableStateOf<LibraryItem?>(null) }
    val close = { action = null }
    AssistantDashboard(home, place = true) {
        if (it == HomeAction.Ask) sheets.ask(null, "", AskScope.Library) else action = it
    }
    DisposableEffect(sheets, HomeAction.Ask in home.actions, HomeAction.Summary in home.actions) {
        onDispose {
            sheets.ask?.stop()
            sheets.summary?.stop()
            sheets.ask = null
            sheets.summary = null
        }
    }
    AiSheetsHost(sheets, onOpen)
    review?.let { request ->
        ReviewSessionDialog(repository, request, onDismiss = { review = null }) { path, line ->
            review = null
            onOpen(Passage(path, 1, path, SourceKind.Note, Anchor(AnchorKind.Line, line), path, "", 0, true))
        }
    }
    val selected = action?.takeIf { it in home.actions } ?: return
    val item = note
    when (selected) {
        HomeAction.Exclusions, HomeAction.Log -> HomeSheet(sheets, "", onOpen, selected, close)
        HomeAction.Summary, HomeAction.Views, HomeAction.Listen -> if (item == null) {
            AssistantNotePicker(repository, selected.label, close) {
                if (selected == HomeAction.Summary) {
                    close()
                    sheets.summarize(it.path)
                } else note = it
            }
        } else if (selected == HomeAction.Views) {
            HomeSheet(sheets, item.path, onOpen, selected, close)
        } else {
            val model = remember(item) {
                ListenModel(context, service, runCatching { AudioBridge.support?.library(repository.library) }.getOrNull(),
                    item.path, item.name, null, conversationOn = true, key = { sheets.keyFor(AiFeature.Summarize) })
            }
            ListenPanel(model, close)
        }
        HomeAction.Cards -> {
            var model by remember { mutableStateOf<CardsFromNoteModel?>(null) }
            LaunchedEffect(Unit) {
                model = CardsFromNoteModel(service, repository, cardDecks(repository), sheets.keyFor(AiFeature.Quiz))
            }
            model?.let { cards ->
                DisposableEffect(cards) { onDispose { cards.stop() } }
                val allDecks = stringResource(R.string.study_all_decks)
                CardsFromNoteSheet(cards, onStudy = { name ->
                    close()
                    scope.launch {
                        val deck = runCatching {
                            repository.studying { overview(System.currentTimeMillis()).decks.firstOrNull { it.name == name } }
                        }.getOrNull()
                        review = StudySessionRequest(deck?.deck.orEmpty(), deck?.name ?: allDecks)
                    }
                }, onClose = close)
            }
        }
        HomeAction.Recording -> if (recording != null && book != null) {
            val model = remember(recording.id, book) {
                AskRecordingModel(service, context, book.path, recording.id, recording.id, book.encrypted) {
                    sheets.keyFor(AiFeature.Ask)
                }
            }
            DisposableEffect(model) { onDispose { model.stop() } }
            AskRecordingPanel(model, close)
        }
        HomeAction.Ask -> Unit // Opens directly in AiSheetsHost.
    }
}

/** Only ordinary, visible Markdown notes can be chosen without an editor unlock flow. */
@Composable
private fun AssistantNotePicker(repository: InkRepository, title: Int, close: () -> Unit, pick: (LibraryItem) -> Unit) {
    var query by remember { mutableStateOf("") }
    var notes by remember(query, repository.revision) { mutableStateOf<List<LibraryItem>?>(null) }
    var failed by remember(query, repository.revision) { mutableStateOf(false) }
    LaunchedEffect(query, repository.revision) {
        runCatching {
            repository.io {
                val recent = quickSwitch(query.trim(), 60)
                // An untouched library has no recent items. Offer its visible root notes too.
                val candidates = if (query.isBlank()) {
                    recent + listFolder("", org.inkstead.app.library.SortOrder.Default)
                } else recent
                candidates.asSequence()
                    .filter { it.kind == ItemKind.Note && !it.encrypted && !it.titleHidden }
                    .distinctBy { it.path }
                    .take(60)
                    .toList()
            }
        }.onSuccess { notes = it }.onFailure { failed = true }
    }
    InkAlertDialog(
        onDismissRequest = close, modifier = Modifier.testTag("aiPickNote"),
        title = { Text(stringResource(title)) },
        text = {
            Column {
                InkSearchField(query, { query = it }, stringResource(R.string.doc_find_note), stringResource(R.string.clear_search))
                when {
                    failed -> Text(stringResource(R.string.kb_action_failed))
                    notes == null -> Text(stringResource(R.string.round7_reading))
                    notes.isNullOrEmpty() -> Text(stringResource(R.string.doc_no_matches))
                    else -> LazyColumn(Modifier.heightIn(max = 320.dp)) {
                        items(notes.orEmpty(), key = { it.path }) { note ->
                            Column(Modifier.fillMaxWidth().clickable { pick(note) }.heightIn(min = 48.dp)
                                .padding(vertical = 12.dp)) {
                                Text(note.name)
                                if (note.parent.isNotEmpty()) Text(note.parent)
                            }
                        }
                    }
                }
            }
        },
        confirmButton = { InkButton(stringResource(R.string.cancel), close) },
    )
}
