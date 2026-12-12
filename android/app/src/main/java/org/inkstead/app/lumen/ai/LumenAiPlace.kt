// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.ai

import androidx.compose.runtime.*
import androidx.compose.ui.platform.LocalContext
import org.inkstead.app.ai.*
import org.inkstead.app.audio.AudioBridge
import org.inkstead.app.audio.AudioRecorder
import org.inkstead.app.design.LocalAppLocked
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.listen.ListenModel
import org.inkstead.app.listen.ListenPanel
import org.inkstead.app.reader.NotePickerDialog
import org.inkstead.app.study.*

internal const val LUMEN_AI_ROUTE = "lumen/ai"

@Composable
internal fun LumenAiPlace(repository: InkRepository, onOpen: (Passage) -> Unit, onUnavailable: () -> Unit) {
    if (LocalAppLocked.current) return
    if (!lumenAiOn()) {
        LaunchedEffect(Unit) { onUnavailable() }
        return
    }
    key(repository, repository.librarySwitches, repository.encryptionRevision) {
        val sheets = rememberAiSheets(repository.library)
        val service = sheets.service
        val live by AudioRecorder.live.collectAsState()
        val recording = live
        var owner by remember(recording?.id) { mutableStateOf<LibraryItem?>(null) }
        LaunchedEffect(recording?.id) {
            if (recording != null && sheets.available) {
                owner = runCatching { repository.io { notebookItem(recording.notebookId) } }
                    .getOrNull()?.takeUnless { it.encrypted }
            }
        }
        val home = service?.dashboard(place = true, recording = owner != null)
        if (service == null || home == null || home.actions.isEmpty()) {
            LaunchedEffect(Unit) { onUnavailable() }
            return@key
        }
        val context = LocalContext.current
        var action by remember(home.actions) { mutableStateOf<HomeAction?>(null) }
        var note by remember(action) { mutableStateOf<LibraryItem?>(null) }
        val close = { action = null }
        AssistantDashboard(home, place = true) {
            if (it == HomeAction.Ask) sheets.ask(null, "", AskScope.Library) else action = it
        }
        DisposableEffect(sheets, home.actions) {
            onDispose {
                sheets.ask?.stop()
                sheets.summary?.stop()
                sheets.ask = null
                sheets.summary = null
            }
        }
        AiSheetsHost(sheets, onOpen)
        val selected = action ?: return@key
        val item = note
        when (selected) {
            HomeAction.Exclusions, HomeAction.Log -> HomeSheet(sheets, "", onOpen, selected, close)
            HomeAction.Summary, HomeAction.Views, HomeAction.Listen -> if (item == null) {
                NotePickerDialog(repository, selected.label, close) {
                    if (selected == HomeAction.Summary) {
                        close()
                        sheets.summarize(it.path)
                    } else note = it
                }
            } else if (selected == HomeAction.Views) {
                HomeSheet(sheets, item.path, onOpen, selected, close)
            } else {
                val model = remember(item) {
                    ListenModel(context, service, AudioBridge.support?.library(repository.library),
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
                    CardsFromNoteSheet(cards, onStudy = {
                        close()
                        org.inkstead.app.knowledge.KnowledgeNav.go(org.inkstead.app.ui.Place.Study)
                    }, onClose = close)
                }
            }
            HomeAction.Recording -> if (recording != null) owner?.let { book ->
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
}
