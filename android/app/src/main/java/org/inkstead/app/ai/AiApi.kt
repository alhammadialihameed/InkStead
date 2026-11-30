// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ai

import org.inkstead.app.ink.InkLibraryHandle

// The M5 AI side of the core (AUD-15 to AUD-17, AUD-20), without Android imports: the engine
// choice, summaries, questions, the consent sheet's plan and the AI log. NativeAi (in
// src/nativeai) adapts the bindings; AiBridge loads it by name. See docs/formats/ai-format.md.

enum class EngineKind(val key: String) {
    Local("local"),
    System("system"),
    OwnKey("openai-compatible"),
    OwnServer("own-server"),
    Off("off"),
    ;

    /** Text leaves the device. */
    val isExternal: Boolean get() = this == OwnKey || this == OwnServer

    companion object {
        fun of(key: String): EngineKind = entries.firstOrNull { it.key == key } ?: Off
    }
}

enum class AiFeature { Summarize, Ask, Quiz, Transcribe }

enum class ConsentMode { Request, Session, Note }

enum class SummaryFormat { Short, KeyPoints, Detailed, ActionItems }

enum class AskScope { Note, Folder, Library }

/** The engine settings as they sync, without the key. */
data class EngineConfig(
    val engine: EngineKind = EngineKind.Off,
    /** The connection name. */
    val name: String = "",
    val baseUrl: String = "",
    val model: String = "",
    /** Empty for OpenAI-compatible, `anthropic`, or a custom adapter. */
    val adapter: String = "",
    /** The model reads pictures (AUD-24). */
    val pictures: Boolean = false,
)

/** `ai.settings`, synced. */
data class AiValues(
    val consent: ConsentMode = ConsentMode.Request,
    val temperature: Float = 0.3f,
    val contextTokens: Int = 8192,
    val summaryFormat: SummaryFormat = SummaryFormat.KeyPoints,
    /** `source`, `nl`, `en` or `ar`. */
    val summaryLanguage: String = "source",
    val showSourceRefs: Boolean = true,
    val askScope: AskScope = AskScope.Note,
    val askChunks: Int = 8,
    val saveChats: Boolean = false,
    val logContent: Boolean = false,
    val logDays: Int = 90,
    val privateLocal: Boolean = true,
)

data class ExcludeRules(val tags: List<String> = listOf("private"), val folders: List<String> = emptyList())

data class AdapterInfo(val name: String, val label: String, val custom: Boolean, val embeddings: Boolean)

/** What an engine is, for the consent sheet; [external] shows the cloud icon. */
data class EngineInfo(
    val engine: String,
    val name: String,
    val baseUrl: String,
    val model: String,
    val external: Boolean,
    val contextTokens: Int,
)

enum class SourceKind { Note, Handwriting, Pdf, Ocr, Transcript, Selection }

enum class AnchorKind { Line, Page, DocPage, Time, Selection }

/** Where a passage is; only the fields of its kind are set. [link] opens the spot. */
data class Anchor(
    val kind: AnchorKind,
    val line: Int = 0,
    val heading: String? = null,
    val pageId: String? = null,
    /** From 0. */
    val page: Int = 0,
    val recording: String? = null,
    val atMs: Long = 0,
    val link: String = "",
)

/** A passage of a plan or a source of an answer; [n] is the number the answer cites. */
data class Passage(
    val id: String,
    val n: Int,
    val path: String,
    val kind: SourceKind,
    val anchor: Anchor,
    val label: String,
    val text: String,
    val tokens: Int,
    val included: Boolean,
)

sealed interface Notice {
    data object ShortText : Notice
    data object KeywordsOnly : Notice
    data class Excluded(val count: Int) : Notice
    data class InParts(val parts: Int) : Notice

    /** The engine reads text only, not the picture of the selection (AUD-24). */
    data object TextOnly : Notice
}

data class ExcludedItem(val path: String, val tag: String?, val folder: String?)

enum class PartStyle { Paragraph, Heading, Bullet, Task }

/** One line of an answer; [refs] are shown as small numbers after it. */
data class Part(val text: String, val style: PartStyle, val refs: List<Int>)

enum class Finish { Done, Stopped, Interrupted }

data class Outcome(
    val text: String,
    val parts: List<Part>,
    val sources: List<Passage>,
    val droppedRefs: Int = 0,
    /** "Not in your notes" (questions) or "No action items" (summaries). */
    val notFound: Boolean = false,
    /** The answer cites no source. */
    val noSource: Boolean = false,
    val finish: Finish = Finish.Done,
    val tokensIn: Int = 0,
    val tokensOut: Int = 0,
    val engine: EngineInfo,
) {
    fun source(n: Int): Passage? = sources.firstOrNull { it.n == n }
}

data class Turn(val question: String, val outcome: Outcome)

/** One line of the AI log; [status] is `200`, `401`, `incomplete` or `stopped`. */
data class LogEntry(
    val time: String,
    val timeMs: Long,
    val connection: String,
    val url: String,
    val feature: String,
    val tokensIn: Int?,
    val tokensOut: Int?,
    val audioSeconds: Int?,
    val bytes: Long?,
    val sources: List<String>,
    val status: String,
    val model: String?,
    val content: String?,
) {
    val isComplete: Boolean get() = status.startsWith("2")
}

/** Why an AI call failed, with the core's readable detail. */
class AiFailure(val kind: Kind, val detail: String, val status: Int = 0) : Exception(detail) {
    enum class Kind { NotAvailable, Http, Network, Blocked, NoConsent, NoText, Other }
}

/** A prepared request: what the consent sheet shows. */
interface AiPlan {
    val engine: EngineInfo
    val needsConsent: Boolean
    val passages: List<Passage>
    val notices: List<Notice>
    val excluded: List<ExcludedItem>
    /** The text that will be sent. */
    val preview: String
    val tokensToSend: Int
    fun setIncluded(id: String, included: Boolean)
}

/** A chat; earlier questions are the context of a follow-up. */
interface AiChat {
    val turns: List<Turn>
    fun clear()
}

/** "Stop". */
interface AiCancel {
    fun cancel()
}

/**
 * A local model from the signed model list (AUD-15): [kind] `llm` answers, `embed` gives the vectors
 * for search by meaning. Downloaded into the app's data, never part of the app.
 */
data class LocalModel(
    val id: String,
    val kind: String,
    /** `small`, `standard` or `large` for answer models. */
    val modelClass: String,
    val version: String,
    /** Download size in bytes. */
    val size: Long,
    val license: String,
    val installed: Boolean,
    /** In the model list, so it can be downloaded. */
    val downloadable: Boolean,
    val fits: Boolean,
    /** The catalog default for this device. */
    val recommended: Boolean,
    val newerVersion: String?,
) {
    val isEmbedding: Boolean get() = kind == "embed"
}

/** What loading the local models did; [runtime] is false when the core has no llama.cpp. */
data class LocalStatus(
    val runtime: Boolean = false,
    val chat: String? = null,
    val embed: String? = null,
    val error: String? = null,
)

/** The AI features of one library on this device. Blocking calls: never on the main thread. */
interface AiService : AiSwitchService, AiViewsService, AiCardsService, AiAskService, AiListenService {
    val settings: AiValues
    fun setSettings(values: AiValues)
    /** A feature's engine, or the shared one for null. */
    fun engineConfig(feature: AiFeature?): EngineConfig
    fun setEngineConfig(feature: AiFeature?, config: EngineConfig?)
    fun adapters(): List<AdapterInfo>
    val excludeRules: ExcludeRules
    fun setExcludeRules(rules: ExcludeRules)
    fun setExternalAllowed(allowed: Boolean)
    val localAvailable: Boolean
    fun appBackgrounded()
    /** Where the key of [config] is kept on this device. */
    fun keyId(config: EngineConfig): String

    /** Blocking. */
    fun testConnection(config: EngineConfig, key: String?): String
    fun prepareSummary(path: String, pages: IntRange?, format: SummaryFormat?, key: String?): AiPlan
    fun prepareSummaryOfSelection(path: String, text: String, format: SummaryFormat?, key: String?): AiPlan
    fun newChat(): AiChat
    /** Blocking: updates the question index of the scope. */
    fun prepareAsk(chat: AiChat, question: String, scope: AskScope, path: String, key: String?): AiPlan
    fun newCancel(): AiCancel
    /** Blocking. [onText] runs on the calling thread as text arrives. */
    fun run(plan: AiPlan, send: Boolean, cancel: AiCancel, onText: (String) -> Unit, onPhase: (Int, Int) -> Unit): Outcome
    fun summaryMarkdown(plan: AiPlan, title: String, links: Boolean): String?
    fun insertSummary(plan: AiPlan, notePath: String, title: String)
    fun summaryNote(plan: AiPlan, sourcePath: String, title: String): String
    fun saveChat(chat: AiChat, title: String, notFound: String): String
    fun logEntries(): List<LogEntry>
    fun clearLog()

    /** The local models in the model list and those installed; [ramBytes] is the device's memory. */
    fun localModels(ramBytes: Long): List<LocalModel>
    /** Blocking: fetches the model list. */
    fun refreshModelList()
    /** Blocking: downloads, checks and installs a model. */
    fun downloadLocalModel(id: String, ramBytes: Long)
    fun localModelDownload(id: String): org.inkstead.app.speech.ModelDownload?
    fun stopLocalModelDownload(id: String)
    fun deleteLocalModel(id: String)
    /** Blocking: loads the installed models into llama.cpp; a loaded model stays. */
    fun loadLocalModels(ramBytes: Long): LocalStatus
    /** Blocking: the question index and, with an embedding model, its vectors. */
    fun updateIndex()

    /**
     * Whether summaries or questions show (AUD-22): AI features on, the feature's switch on, and
     * an engine chosen ("Off" hides them all).
     */
    val isOn: Boolean
        get() {
            val state = aiState
            return (state.shows(AiSwitch.Summaries) && engineConfig(AiFeature.Summarize).engine != EngineKind.Off) ||
                (state.shows(AiSwitch.Ask) && engineConfig(AiFeature.Ask).engine != EngineKind.Off)
        }
}

/** The AI side of the core, for the handles NativeCore made. */
interface AiSupport {
    fun service(library: InkLibraryHandle): AiService?
}

/**
 * Picks the AI side of the core like AudioBridge does: the adapter in src/nativeai when it was
 * compiled and the library loads. Without it there is no AI: the menus and settings stay hidden.
 */
object AiBridge {
    internal const val NATIVE_AI_CLASS = "org.inkstead.app.core.NativeAi"

    private val loaded: AiSupport? by lazy { load(NATIVE_AI_CLASS) }

    /** Tests put a fake here, so nothing real is ever asked. Only debug builds use it. */
    @androidx.annotation.VisibleForTesting
    @Volatile
    internal var testSupport: AiSupport? = null

    /** None in safe mode (PLT-14): the AI isn't loaded after crashes at launch. */
    val support: AiSupport?
        get() = (if (org.inkstead.app.BuildConfig.DEBUG) testSupport else null) ?: if (org.inkstead.app.crash.SafeMode.active) null else loaded

    internal fun load(className: String): AiSupport? =
        try {
            Class.forName(className).getField("INSTANCE").get(null) as AiSupport
        } catch (e: ReflectiveOperationException) {
            null
        } catch (e: LinkageError) {
            null
        } catch (e: RuntimeException) {
            null
        }

    /** The service of the shared library, when there is one. */
    fun shared(): AiService? =
        org.inkstead.app.editor.InkRepository.sharedOrNull()?.let { repo ->
            runCatching { support?.service(repo.library) }.getOrNull()
        }
}
