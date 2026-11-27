// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ai

import android.os.Handler
import android.os.Looper
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

private val main = Handler(Looper.getMainLooper())

/** What the summary panel shows. */
sealed interface SummaryStage {
    data object Idle : SummaryStage
    data object Preparing : SummaryStage
    data object Consent : SummaryStage
    data object Running : SummaryStage
    data object Done : SummaryStage
    data class Failed(val error: Throwable) : SummaryStage
}

/**
 * "Summarize" (AUD-16): prepares the plan, asks for consent when the engine is external, streams
 * the answer and inserts it.
 */
class SummaryState(
    val service: AiService,
    val path: String,
    private val keys: AiKeyStore,
    val selection: String? = null,
    val pages: IntRange? = null,
) {
    var stage by mutableStateOf<SummaryStage>(SummaryStage.Idle)
    var format by mutableStateOf(service.settings.summaryFormat)
    var streamed by mutableStateOf("")
    var outcome by mutableStateOf<Outcome?>(null)
    var notices by mutableStateOf<List<Notice>>(emptyList())
    var engine by mutableStateOf<EngineInfo?>(null)
    var partsDone by mutableStateOf(0)
    var partsTotal by mutableStateOf(0)
    var failedExternally by mutableStateOf(false)
    var plan: AiPlan? = null
        private set
    private var cancel: AiCancel? = null

    val config: EngineConfig get() = service.engineConfig(AiFeature.Summarize)
    val isMarkdownNote: Boolean get() = path.lowercase().endsWith(".md")

    suspend fun start() {
        stage = SummaryStage.Preparing
        streamed = ""
        outcome = null
        partsDone = 0
        partsTotal = 0
        failedExternally = false
        val key = keys.key(service.keyId(config))
        val format = format
        try {
            val p = withContext(Dispatchers.IO) {
                if (selection != null) {
                    service.prepareSummaryOfSelection(path, selection, format, key)
                } else {
                    service.prepareSummary(path, pages, format, key)
                }
            }
            plan = p
            notices = p.notices
            engine = p.engine
            if (p.needsConsent) stage = SummaryStage.Consent else send()
        } catch (e: AiFailure) {
            stage = SummaryStage.Failed(e)
        } catch (e: RuntimeException) {
            stage = SummaryStage.Failed(e)
        }
    }

    /** "Send" on the consent sheet, or the run of a local engine. */
    suspend fun send() {
        val p = plan ?: return
        stage = SummaryStage.Running
        streamed = ""
        val token = service.newCancel()
        cancel = token
        try {
            val result = withContext(Dispatchers.IO) {
                service.run(
                    p, true, token,
                    onText = { text -> main.post { streamed += text } },
                    onPhase = { done, total ->
                        main.post {
                            partsDone = done
                            partsTotal = total
                        }
                    },
                )
            }
            outcome = result
            stage = SummaryStage.Done
        } catch (e: AiFailure) {
            failedExternally = p.engine.external
            stage = SummaryStage.Failed(e)
        } catch (e: RuntimeException) {
            stage = SummaryStage.Failed(e)
        }
    }

    /** "Cancel" on the consent sheet: nothing is sent. */
    suspend fun decline() {
        val p = plan
        if (p != null) {
            withContext(Dispatchers.IO) { runCatching { service.run(p, false, service.newCancel(), {}, { _, _ -> }) } }
        }
        stage = SummaryStage.Idle
    }

    fun stop() {
        cancel?.cancel()
    }

    fun markdown(title: String): String? = plan?.let { service.summaryMarkdown(it, title, service.settings.showSourceRefs) }

    suspend fun insertAsNote(title: String): String {
        val p = plan ?: throw AiFailure(AiFailure.Kind.Other, "nothing to insert yet")
        return withContext(Dispatchers.IO) { service.summaryNote(p, path, title) }
    }

    suspend fun insert(title: String) {
        val p = plan ?: throw AiFailure(AiFailure.Kind.Other, "nothing to insert yet")
        withContext(Dispatchers.IO) { service.insertSummary(p, path, title) }
    }
}

/** One question of a chat. */
data class AskEntry(
    val question: String,
    val streamed: String = "",
    val outcome: Outcome? = null,
    val error: Throwable? = null,
    val running: Boolean = true,
    val external: Boolean = false,
)

/** "Ask" (AUD-17): a chat about one note, a folder or the library. */
/** What a selection's Ask reads (AUD-24): the note it is in and its recognized text and maths. */
data class AskSelection(val path: String, val text: String)

class AskState(
    val service: AiService,
    /** The note or notebook the chat was opened from, if any. */
    val notePath: String?,
    val folderPath: String,
    private val keys: AiKeyStore,
    scope: AskScope? = null,
    /** Set for "Ask about the selection": the questions read the selection (`f14_ask_about_the_selection`). */
    val selection: AskSelection? = null,
) {
    var scope by mutableStateOf(
        (scope ?: service.settings.askScope).let { if (it == AskScope.Note && notePath == null) AskScope.Folder else it },
    )
    val entries = mutableStateListOf<AskEntry>()
    var question by mutableStateOf("")
    var notices by mutableStateOf<List<Notice>>(emptyList())
    var consentPlan by mutableStateOf<AiPlan?>(null)
    var busy by mutableStateOf(false)
    var savedPath by mutableStateOf<String?>(null)
    var error by mutableStateOf<Throwable?>(null)
    private var chat: AiChat = service.newChat()
    private var cancel: AiCancel? = null

    val config: EngineConfig get() = service.engineConfig(AiFeature.Ask)
    val scopes: List<AskScope> get() = if (notePath == null) listOf(AskScope.Folder, AskScope.Library) else AskScope.entries

    private val scopePath: String
        get() = when (scope) {
            AskScope.Note -> notePath.orEmpty()
            AskScope.Folder -> folderPath
            AskScope.Library -> ""
        }

    suspend fun ask() {
        val text = question.trim()
        if (text.isEmpty() || busy) return
        question = ""
        busy = true
        entries.add(AskEntry(text))
        val key = keys.key(service.keyId(config))
        val scope = scope
        val path = scopePath
        try {
            val selection = selection
            val plan = withContext(Dispatchers.IO) {
                if (selection != null) {
                    service.prepareAskSelection(chat, selection.path, selection.text, null, text, key)
                } else {
                    service.prepareAsk(chat, text, scope, path, key)
                }
            }
            notices = plan.notices
            if (plan.needsConsent) consentPlan = plan else send(plan)
        } catch (e: AiFailure) {
            fail(e)
        } catch (e: RuntimeException) {
            fail(e)
        }
    }

    /** "Send" on the consent sheet. */
    suspend fun approve() {
        val plan = consentPlan ?: return
        consentPlan = null
        send(plan)
    }

    /** "Cancel" on the consent sheet: nothing is sent. */
    suspend fun decline() {
        val plan = consentPlan
        consentPlan = null
        if (plan != null) withContext(Dispatchers.IO) { runCatching { service.run(plan, false, service.newCancel(), {}, { _, _ -> }) } }
        if (entries.isNotEmpty()) entries.removeAt(entries.lastIndex)
        busy = false
    }

    private suspend fun send(plan: AiPlan) {
        val token = service.newCancel()
        cancel = token
        val index = entries.lastIndex
        if (index >= 0) entries[index] = entries[index].copy(external = plan.engine.external)
        try {
            val outcome = withContext(Dispatchers.IO) {
                service.run(
                    plan, true, token,
                    onText = { text ->
                        main.post {
                            if (index in entries.indices) entries[index] = entries[index].copy(streamed = entries[index].streamed + text)
                        }
                    },
                    onPhase = { _, _ -> },
                )
            }
            if (index in entries.indices) entries[index] = entries[index].copy(outcome = outcome, running = false)
            busy = false
            if (service.settings.saveChats) savedPath = runCatching { save() }.getOrNull()
        } catch (e: AiFailure) {
            fail(e)
        } catch (e: RuntimeException) {
            fail(e)
        }
    }

    private fun fail(e: Throwable) {
        val last = entries.lastIndex
        if (last >= 0) entries[last] = entries[last].copy(error = e, running = false)
        busy = false
    }

    fun stop() {
        cancel?.cancel()
    }

    /** "New chat". */
    fun newChat() {
        chat.clear()
        chat = service.newChat()
        entries.clear()
        notices = emptyList()
        savedPath = null
    }

    val title: String get() = (entries.firstOrNull()?.question ?: "Chat").take(60)

    /** "Save as note"; [notFound] is the sentence for answers not in the notes. */
    suspend fun save(notFound: String = "Not in your notes."): String =
        withContext(Dispatchers.IO) { service.saveChat(chat, title, notFound) }
}
