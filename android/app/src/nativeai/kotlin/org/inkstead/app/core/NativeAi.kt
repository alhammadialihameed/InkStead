// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.core

import java.util.concurrent.ConcurrentHashMap
import kotlin.concurrent.thread
import org.inkstead.app.ai.AdapterInfo
import org.inkstead.app.ai.AiCancel
import org.inkstead.app.ai.AiChat
import org.inkstead.app.ai.AiFailure
import org.inkstead.app.ai.AiFeature
import org.inkstead.app.ai.AiPlan
import org.inkstead.app.ai.AiService
import org.inkstead.app.ai.RecordingQuestion
import org.inkstead.app.ai.TranscriptLine
import org.inkstead.app.ai.CardDraft
import org.inkstead.app.ai.CardDrafts
import org.inkstead.app.ai.CardsSettings
import org.inkstead.app.ai.NoteSource
import org.inkstead.app.ai.PageVersion
import org.inkstead.app.ai.SavedView
import org.inkstead.app.ai.ViewChange
import org.inkstead.app.ai.ViewCopy
import org.inkstead.app.ai.ViewSourceRef
import org.inkstead.app.ai.ViewSources
import org.inkstead.app.ai.ViewSpec
import org.inkstead.app.ai.ViewsSettings
import org.inkstead.app.ai.AiState
import org.inkstead.app.ai.AiSwitch
import org.inkstead.app.ai.AiSupport
import org.inkstead.app.ai.AiValues
import org.inkstead.app.ai.verifyStoredPrivacy
import org.inkstead.app.ai.Anchor
import org.inkstead.app.ai.AnchorKind
import org.inkstead.app.ai.AskScope
import org.inkstead.app.ai.ConsentMode
import org.inkstead.app.ai.EngineConfig
import org.inkstead.app.ai.EngineInfo
import org.inkstead.app.ai.EngineKind
import org.inkstead.app.ai.ExcludeRules
import org.inkstead.app.ai.ExcludedItem
import org.inkstead.app.ai.Finish
import org.inkstead.app.ai.LocalModel
import org.inkstead.app.ai.LocalStatus
import org.inkstead.app.ai.LogEntry
import org.inkstead.app.ai.Notice
import org.inkstead.app.ai.Outcome
import org.inkstead.app.ai.Part
import org.inkstead.app.ai.PartStyle
import org.inkstead.app.ai.Passage
import org.inkstead.app.ai.SourceKind
import org.inkstead.app.ai.SummaryFormat
import org.inkstead.app.ai.Turn
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.speech.ModelDownload
import org.inkstead.app.speech.ModelDownloadState
import org.inkstead.core.AiAnchorKind as FfiAnchorKind
import org.inkstead.core.AiAssistant as FfiAssistant
import org.inkstead.core.AiCancel as FfiCancel
import org.inkstead.core.AiChat as FfiChat
import org.inkstead.core.AiConsentMode as FfiConsent
import org.inkstead.core.AiDecision as FfiDecision
import org.inkstead.core.AiEngineConfig as FfiEngineConfig
import org.inkstead.core.AiEngineInfo as FfiEngineInfo
import org.inkstead.core.AiEngineKind as FfiEngineKind
import org.inkstead.core.AiException
import org.inkstead.core.AiExcludeRules as FfiExcludeRules
import org.inkstead.core.AiFeature as FfiFeature
import org.inkstead.core.AiFinish as FfiFinish
import org.inkstead.core.AiNotice as FfiNotice
import org.inkstead.core.AiOutcome as FfiOutcome
import org.inkstead.core.AiPartStyle as FfiPartStyle
import org.inkstead.core.AiPassage as FfiPassage
import org.inkstead.core.AiPlan as FfiPlan
import org.inkstead.core.AiScope as FfiScope
import org.inkstead.core.AiSettings as FfiSettings
import org.inkstead.core.AiSourceKind as FfiSourceKind
import org.inkstead.core.AiStreamObserver
import org.inkstead.core.AiRecordingQuestion as FfiRecordingQuestion
import org.inkstead.core.AiTranscriptLine as FfiTranscriptLine
import org.inkstead.core.AiCardDraft as FfiCardDraft
import org.inkstead.core.AiCardsSettings as FfiCardsSettings
import org.inkstead.core.AiNoteSource as FfiNoteSource
import org.inkstead.core.AiViewSpec as FfiViewSpec
import org.inkstead.core.AiViewsSettings as FfiViewsSettings
import org.inkstead.core.AiSummaryFormat as FfiFormat
import org.inkstead.core.AiSwitch as FfiSwitch
import org.inkstead.core.ModelDownloadState as FfiModelDownloadState
import org.inkstead.core.aiKeyId as ffiAiKeyId

/**
 * The M5 AI API of the bindings (AUD-15 to AUD-17, AUD-20) adapted to [AiSupport]. Compiled
 * only when the bindings have it; AiBridge loads it by name. One assistant per library.
 */
object NativeAi : AiSupport {
    private val services = ConcurrentHashMap<String, NativeAiService>()

    override fun service(library: InkLibraryHandle): AiService? {
        val lib = (library as? NativeLibrary)?.lib ?: return null
        return services.getOrPut(lib.id()) {
            NativeAiService(lib.aiAssistant(), lib).also { service ->
                // Loads the downloaded local models and brings the vectors up to date, off the
                // main thread, once the library is on screen (#258). The memory is not known here:
                // the models were checked on download.
                org.inkstead.app.perf.StartupGate.later("launch: ai models") { startModels(service) }
            }
        }
    }

    private fun startModels(service: NativeAiService) {
        thread(isDaemon = true, name = "inkstead-local-models", priority = Thread.MIN_PRIORITY) {
            runCatching {
                if (service.loadLocalModels(0).embed != null) service.updateIndex()
            }
        }
    }
}

private fun EngineKind.ffi(): FfiEngineKind = when (this) {
    EngineKind.Local -> FfiEngineKind.LOCAL
    EngineKind.System -> FfiEngineKind.SYSTEM
    EngineKind.OwnKey -> FfiEngineKind.OPENAI_COMPATIBLE
    EngineKind.OwnServer -> FfiEngineKind.OWN_SERVER
    EngineKind.Off -> FfiEngineKind.OFF
}

private fun FfiEngineKind.app(): EngineKind = when (this) {
    FfiEngineKind.LOCAL -> EngineKind.Local
    FfiEngineKind.SYSTEM -> EngineKind.System
    FfiEngineKind.OPENAI_COMPATIBLE -> EngineKind.OwnKey
    FfiEngineKind.OWN_SERVER -> EngineKind.OwnServer
    FfiEngineKind.OFF -> EngineKind.Off
}

private fun AiFeature.ffi(): FfiFeature = when (this) {
    AiFeature.Summarize -> FfiFeature.SUMMARIZE
    AiFeature.Ask -> FfiFeature.ASK
    AiFeature.Quiz -> FfiFeature.QUIZ
    AiFeature.Transcribe -> FfiFeature.TRANSCRIBE
}

private fun SummaryFormat.ffi(): FfiFormat = when (this) {
    SummaryFormat.Short -> FfiFormat.SHORT
    SummaryFormat.KeyPoints -> FfiFormat.KEY_POINTS
    SummaryFormat.Detailed -> FfiFormat.DETAILED
    SummaryFormat.ActionItems -> FfiFormat.ACTION_ITEMS
}

private fun FfiFormat.app(): SummaryFormat = when (this) {
    FfiFormat.SHORT -> SummaryFormat.Short
    FfiFormat.KEY_POINTS -> SummaryFormat.KeyPoints
    FfiFormat.DETAILED -> SummaryFormat.Detailed
    FfiFormat.ACTION_ITEMS -> SummaryFormat.ActionItems
}

private fun AskScope.ffi(): FfiScope = when (this) {
    AskScope.Note -> FfiScope.NOTE
    AskScope.Folder -> FfiScope.FOLDER
    AskScope.Library -> FfiScope.LIBRARY
}

private fun FfiScope.app(): AskScope = when (this) {
    FfiScope.NOTE -> AskScope.Note
    FfiScope.FOLDER -> AskScope.Folder
    FfiScope.LIBRARY -> AskScope.Library
}

private fun ConsentMode.ffi(): FfiConsent = when (this) {
    ConsentMode.Request -> FfiConsent.REQUEST
    ConsentMode.Session -> FfiConsent.SESSION
    ConsentMode.Note -> FfiConsent.NOTE
}

private fun FfiConsent.app(): ConsentMode = when (this) {
    FfiConsent.REQUEST -> ConsentMode.Request
    FfiConsent.SESSION -> ConsentMode.Session
    FfiConsent.NOTE -> ConsentMode.Note
}

private fun EngineConfig.ffi() = FfiEngineConfig(engine.ffi(), name, baseUrl, model, adapter, pictures)

private fun FfiEngineConfig.app() = EngineConfig(engine.app(), name, baseUrl, model, adapter, pictures)

private fun FfiEngineInfo.app() = EngineInfo(engine, name, baseUrl, model, external, contextTokens.toInt())

private fun FfiPassage.app(): Passage {
    val a = anchor
    val kind = when (a.kind) {
        FfiAnchorKind.LINE -> AnchorKind.Line
        FfiAnchorKind.PAGE -> AnchorKind.Page
        FfiAnchorKind.DOC_PAGE -> AnchorKind.DocPage
        FfiAnchorKind.TIME -> AnchorKind.Time
        FfiAnchorKind.SELECTION -> AnchorKind.Selection
    }
    val source = when (this.kind) {
        FfiSourceKind.NOTE -> SourceKind.Note
        FfiSourceKind.HANDWRITING -> SourceKind.Handwriting
        FfiSourceKind.PDF -> SourceKind.Pdf
        FfiSourceKind.OCR -> SourceKind.Ocr
        FfiSourceKind.TRANSCRIPT -> SourceKind.Transcript
        FfiSourceKind.SELECTION -> SourceKind.Selection
    }
    return Passage(
        id = id,
        n = n.toInt(),
        path = path,
        kind = source,
        anchor = Anchor(kind, a.line.toInt(), a.heading, a.pageId, a.page.toInt(), a.recording, a.atMs, a.link),
        label = label,
        text = text,
        tokens = tokens.toInt(),
        included = included,
    )
}

private fun FfiOutcome.app() = Outcome(
    text = text,
    parts = parts.map { p ->
        Part(
            text = p.text,
            style = when (p.style) {
                FfiPartStyle.PARAGRAPH -> PartStyle.Paragraph
                FfiPartStyle.HEADING -> PartStyle.Heading
                FfiPartStyle.BULLET -> PartStyle.Bullet
                FfiPartStyle.TASK -> PartStyle.Task
            },
            refs = p.refs.map { it.toInt() },
        )
    },
    sources = sources.map { it.app() },
    droppedRefs = droppedRefs.toInt(),
    notFound = notFound,
    noSource = noSource,
    finish = when (finish) {
        FfiFinish.DONE -> Finish.Done
        FfiFinish.STOPPED -> Finish.Stopped
        FfiFinish.INTERRUPTED -> Finish.Interrupted
    },
    tokensIn = tokensIn.toInt(),
    tokensOut = tokensOut.toInt(),
    engine = engine.app(),
)

/** Runs a core call and turns its error into an [AiFailure]. */
private inline fun <T> ai(body: () -> T): T =
    try {
        body()
    } catch (e: AiException) {
        throw when (e) {
            is AiException.NotAvailable -> AiFailure(AiFailure.Kind.NotAvailable, e.detail)
            is AiException.Http -> AiFailure(AiFailure.Kind.Http, e.detail, e.status.toInt())
            is AiException.Network -> AiFailure(AiFailure.Kind.Network, e.detail)
            is AiException.Blocked -> AiFailure(AiFailure.Kind.Blocked, e.detail)
            is AiException.NoConsent -> AiFailure(AiFailure.Kind.NoConsent, e.detail)
            is AiException.NoText -> AiFailure(AiFailure.Kind.NoText, e.detail)
            is AiException.BadResponse -> AiFailure(AiFailure.Kind.Other, e.detail)
            is AiException.Invalid -> AiFailure(AiFailure.Kind.Other, e.detail)
            is AiException.Library -> AiFailure(AiFailure.Kind.Other, e.detail)
        }
    }

private class NativePlan(val plan: FfiPlan) : AiPlan {
    override val engine: EngineInfo get() = plan.engine().app()
    override val needsConsent: Boolean get() = plan.needsConsent()
    override val passages: List<Passage> get() = plan.passages().map { it.app() }
    override val notices: List<Notice>
        get() = plan.notices().map { n ->
            when (n) {
                is FfiNotice.ShortText -> Notice.ShortText
                is FfiNotice.KeywordsOnly -> Notice.KeywordsOnly
                is FfiNotice.Excluded -> Notice.Excluded(n.count.toInt())
                is FfiNotice.InParts -> Notice.InParts(n.parts.toInt())
                is FfiNotice.TextOnly -> Notice.TextOnly
            }
        }
    override val excluded: List<ExcludedItem> get() = plan.excluded().map { ExcludedItem(it.path, it.tag, it.folder) }
    override val preview: String get() = plan.preview()
    override val tokensToSend: Int get() = plan.tokensToSend().toInt()

    override fun setIncluded(id: String, included: Boolean) = plan.setIncluded(id, included)
}

private class NativeChat : AiChat {
    val chat = FfiChat()

    override val turns: List<Turn> get() = chat.turns().map { Turn(it.question, it.outcome.app()) }

    override fun clear() = chat.clear()
}

private class NativeCancel : AiCancel {
    val token = FfiCancel()

    override fun cancel() = token.cancel()
}

private class Observer(val onTextBlock: (String) -> Unit, val onPhaseBlock: (Int, Int) -> Unit) : AiStreamObserver {
    override fun onText(text: String) = onTextBlock(text)

    override fun onPhase(done: UInt, total: UInt) = onPhaseBlock(done.toInt(), total.toInt())
}

private class NativeAiService(private val assistant: FfiAssistant, private val library: org.inkstead.core.InkLibrary) : AiService {
    // The assistant getters default on storage errors. Use the throwing library read first.
    private fun verifyPrivacy() {
        check(library.setting("ai.enabled") in listOf(null, "true", "false"))
        for (feature in AiSwitch.entries) {
            check(library.setting("ai.feature.${feature.key}") in listOf(null, "true", "false"))
        }
        library.setting("ai.engine")?.let {
            check(org.json.JSONObject(it).get("engine") == engineConfig(null).engine.key)
        }
        verifyStoredPrivacy(library.setting("ai.settings"), library.setting("ai.exclude"), settings, excludeRules)
    }

    private fun requireAllowed() {
        val allowed = runCatching { aiState.let { it.enabled && !it.managedOff } }.getOrDefault(false)
        if (!allowed) throw AiFailure(AiFailure.Kind.NotAvailable, "")
    }

    private inline fun prepare(body: () -> AiPlan): AiPlan = ai {
        requireAllowed()
        body()
    }

    // LRN-16 cards from a note, always a draft first.
    override fun prepareCards(path: String, key: String?): AiPlan = prepare { NativePlan(assistant.prepareCards(path, key)) }

    override fun cardDrafts(plan: AiPlan, deckFile: String?): CardDrafts = ai {
        val p = (plan as? NativePlan ?: throw AiFailure(AiFailure.Kind.Other, "not a plan of the core")).plan
        val d = assistant.cardDrafts(p, deckFile)
        CardDrafts(
            d.cards.map { CardDraft(it.cloze, it.question, it.answer, it.source, it.sourceLabel, it.alreadyInDeck, it.keep) },
            d.dropped.toInt(),
        )
    }

    override fun keepCards(deckFile: String, deckName: String, cards: List<CardDraft>): Int = ai {
        assistant.keepCards(
            deckFile,
            deckName,
            cards.map { FfiCardDraft(it.cloze, it.question, it.answer, it.source, it.sourceLabel, it.alreadyInDeck, it.keep) },
        ).toInt()
    }

    override fun cardsLeaveEncryption(deckFile: String, cards: List<CardDraft>): Boolean =
        assistant.cardsLeaveEncryption(deckFile, cards.map { it.ffi() })

    override fun keepCardsFromPrivate(deckFile: String, deckName: String, cards: List<CardDraft>): Int = ai {
        assistant.keepCardsFromPrivate(deckFile, deckName, cards.map { it.ffi() }).toInt()
    }

    private fun CardDraft.ffi() = FfiCardDraft(cloze, question, answer, source, sourceLabel, alreadyInDeck, keep)

    override val cardsSettings: CardsSettings
        get() = assistant.cardsSettings().let { CardsSettings(it.perThousandWords.toInt(), it.types) }

    override fun setCardsSettings(settings: CardsSettings) = ai {
        assistant.setCardsSettings(FfiCardsSettings(settings.perThousandWords.coerceAtLeast(1).toUInt(), settings.types))
    }

    // AUD-23 note views, made on this device only.
    override fun viewSpecs(): List<ViewSpec> = assistant.viewSpecs().map { ViewSpec(it.view, it.name, it.instruction) }

    override fun saveCustomView(name: String, instruction: String): ViewSpec = ai {
        assistant.saveCustomView(name, instruction).let { ViewSpec(it.view, it.name, it.instruction) }
    }

    override fun removeCustomView(name: String) = ai { assistant.removeCustomView(name) }

    override fun prepareView(path: String, spec: ViewSpec): AiPlan = prepare {
        NativePlan(assistant.prepareView(path, FfiViewSpec(spec.view, spec.name, spec.instruction)))
    }

    override fun saveView(plan: AiPlan): String = ai {
        assistant.saveView((plan as? NativePlan ?: throw AiFailure(AiFailure.Kind.Other, "not a plan of the core")).plan)
    }

    override fun viewsOf(path: String): List<SavedView> = ai {
        assistant.viewsOf(path).map { v ->
            SavedView(v.name, v.path, v.view, v.made, v.from, v.engine, v.outOfDate, v.pageVersions.map { PageVersion(it.pageId, it.version) })
        }
    }

    override fun updateStaleViews(path: String, quietMs: Long, charging: Boolean): Int = ai {
        requireAllowed()
        assistant.updateStaleViews(path, quietMs.coerceAtLeast(0).toULong(), charging, FfiCancel()).toInt()
    }

    override val viewsSettings: ViewsSettings
        get() = assistant.viewsSettings().let { ViewsSettings(it.keepUpToDate, it.defaults) }

    override fun setViewsSettings(settings: ViewsSettings) = ai {
        assistant.setViewsSettings(FfiViewsSettings(settings.keepUpToDate, settings.defaults))
    }

    // Flow 14.
    override fun noteSources(path: String): List<NoteSource> = ai { assistant.noteSources(path).map { it.toApp() } }

    override fun addWebSource(path: String, url: String): NoteSource = ai { assistant.addWebSource(path, url).toApp() }

    override fun removeSource(path: String, id: String) = ai { assistant.removeSource(path, id) }

    override fun viewSources(viewPath: String): ViewSources = ai {
        val s = assistant.viewSources(viewPath)
        ViewSources(
            legend = s.legend.map { ViewSourceRef(it.n.toInt(), it.title, it.path, it.pageId) },
            lines = s.lines.associate { l -> l.line.toInt() to l.refs.map { it.toInt() } },
        )
    }

    override fun copyViewToNote(viewPath: String, targetPath: String, pageId: String?, part: String?): ViewCopy? = ai {
        assistant.copyViewToNote(viewPath, targetPath, pageId, part)?.let { ViewCopy(it.pageId, it.newPage) }
    }

    override fun viewChanges(viewPath: String): List<ViewChange> = ai {
        assistant.viewChanges(viewPath).map { ViewChange(it.pageId, it.pageNumber.toInt(), it.kind) }
    }

    // AUD-22 switches.
    override val aiState: AiState
        get() {
            verifyPrivacy()
            val s = assistant.aiState()
            return AiState(
                enabled = s.enabled,
                managedOff = s.managedOff,
                features = s.features.associate { it.feature.app() to it.on },
                waitingForModel = s.waitingForModel,
                showCard = s.showCard,
            )
        }

    override fun setAiEnabled(on: Boolean) = ai { assistant.setAiEnabled(on) }

    override fun setFeatureSwitch(feature: AiSwitch, on: Boolean) = ai { assistant.setFeatureSwitch(feature.ffi(), on) }

    override fun setManagedOff(off: Boolean) = assistant.setManagedOff(off)

    override fun closeAiCard() = ai { assistant.closeAiCard() }

    override val downloadedModelsBytes: Long get() = assistant.downloadedModelsBytes().toLong()

    override fun removeDownloadedModels(): Int = ai { assistant.removeDownloadedModels().toInt() }

    override val settings: AiValues
        get() {
            val s = assistant.settings()
            return AiValues(
                consent = s.consent.app(),
                temperature = s.temperature,
                contextTokens = s.contextTokens.toInt(),
                summaryFormat = s.summaryFormat.app(),
                summaryLanguage = s.summaryLanguage,
                showSourceRefs = s.showSourceRefs,
                askScope = s.askScope.app(),
                askChunks = s.askChunks.toInt(),
                saveChats = s.saveChats,
                logContent = s.logContent,
                logDays = s.logDays.toInt(),
                privateLocal = s.privateLocal,
            )
        }

    override fun setSettings(values: AiValues) = ai {
        assistant.setSettings(
            FfiSettings(
                consent = values.consent.ffi(),
                temperature = values.temperature,
                contextTokens = values.contextTokens.toUInt(),
                summaryFormat = values.summaryFormat.ffi(),
                summaryLanguage = values.summaryLanguage,
                showSourceRefs = values.showSourceRefs,
                askScope = values.askScope.ffi(),
                askChunks = values.askChunks.toUInt(),
                saveChats = values.saveChats,
                logContent = values.logContent,
                logDays = values.logDays.toUInt(),
                privateLocal = values.privateLocal,
            ),
        )
    }

    override fun engineConfig(feature: AiFeature?): EngineConfig = assistant.engineConfig(feature?.ffi()).app()

    override fun setEngineConfig(feature: AiFeature?, config: EngineConfig?) = ai {
        assistant.setEngineConfig(feature?.ffi(), config?.ffi())
    }

    override fun adapters(): List<AdapterInfo> = assistant.adapters().map { AdapterInfo(it.name, it.label, it.custom, it.embeddings) }

    override val excludeRules: ExcludeRules
        get() = assistant.excludeRules().let { ExcludeRules(it.tags, it.folders) }

    override fun setExcludeRules(rules: ExcludeRules) = ai { assistant.setExcludeRules(FfiExcludeRules(rules.tags, rules.folders)) }

    override fun setExternalAllowed(allowed: Boolean) = assistant.setExternalAllowed(allowed)

    override val localAvailable: Boolean get() = assistant.localAvailable()

    override fun appBackgrounded() = assistant.appBackgrounded()

    override fun keyId(config: EngineConfig): String = ffiAiKeyId(config.ffi())

    override fun testConnection(config: EngineConfig, key: String?): String = ai { assistant.testConnection(config.ffi(), key) }

    override fun prepareSummary(path: String, pages: IntRange?, format: SummaryFormat?, key: String?): AiPlan = prepare {
        NativePlan(
            assistant.prepareSummary(
                path,
                pages?.first?.coerceAtLeast(0)?.toUInt(),
                pages?.last?.coerceAtLeast(0)?.toUInt(),
                format?.ffi(),
                key,
            ),
        )
    }

    override fun prepareSummaryOfSelection(path: String, text: String, format: SummaryFormat?, key: String?): AiPlan = prepare {
        NativePlan(assistant.prepareSummaryOfSelection(path, text, format?.ffi(), key))
    }

    override fun newChat(): AiChat = NativeChat()

    override fun prepareAsk(chat: AiChat, question: String, scope: AskScope, path: String, key: String?): AiPlan = prepare {
        val native = chat as? NativeChat ?: throw AiFailure(AiFailure.Kind.Other, "not a core chat")
        NativePlan(assistant.prepareAsk(native.chat, question, scope.ffi(), path, key))
    }

    // AUD-26.
    override fun listenScript(path: String): List<org.inkstead.app.listen.ListenUtterance> = ai {
        assistant.listenScript(path).map { org.inkstead.app.listen.ListenUtterance(it.text, it.lang, it.speaker.toInt(), it.heading) }
    }

    override fun prepareListenConversation(path: String, key: String?): AiPlan = prepare {
        NativePlan(assistant.prepareListenConversation(path, key))
    }

    override fun conversationScript(plan: AiPlan, noteLang: String): List<org.inkstead.app.listen.ListenUtterance> =
        (plan as? NativePlan)?.let { p ->
            assistant.conversationScript(p.plan, noteLang).map { org.inkstead.app.listen.ListenUtterance(it.text, it.lang, it.speaker.toInt(), it.heading) }
        }.orEmpty()

    override fun listenScriptOf(markdown: String, noteLang: String): List<org.inkstead.app.listen.ListenUtterance> =
        org.inkstead.core.aiListenScriptOf(markdown, noteLang).map { org.inkstead.app.listen.ListenUtterance(it.text, it.lang, it.speaker.toInt(), it.heading) }

    override fun pickVoice(lang: String, voices: List<org.inkstead.app.listen.ListenVoice>, chosen: String?, region: String): String? =
        org.inkstead.core.aiPickVoice(lang, voices.map { org.inkstead.core.AiVoice(it.id, it.lang, it.quality.toUInt()) }, chosen, region)

    override fun conversationVoices(lang: String, voices: List<org.inkstead.app.listen.ListenVoice>, region: String): List<String> =
        org.inkstead.core.aiConversationVoices(lang, voices.map { org.inkstead.core.AiVoice(it.id, it.lang, it.quality.toUInt()) }, region)

    // AUD-24 and AUD-25.
    override fun prepareAskSelection(chat: AiChat, path: String, text: String, picture: ByteArray?, question: String, key: String?): AiPlan = prepare {
        val native = chat as? NativeChat ?: throw AiFailure(AiFailure.Kind.Other, "not a core chat")
        NativePlan(assistant.prepareAskSelection(native.chat, path, text, picture, question, key))
    }

    override fun prepareAskRecording(
        chat: AiChat,
        notePath: String,
        recording: String,
        lines: List<TranscriptLine>,
        question: String,
        key: String?,
    ): AiPlan = prepare {
        val native = chat as? NativeChat ?: throw AiFailure(AiFailure.Kind.Other, "not a core chat")
        val core = lines.map { FfiTranscriptLine(it.startMs.coerceAtLeast(0).toULong(), it.endMs.coerceAtLeast(0).toULong(), it.text) }
        NativePlan(assistant.prepareAskRecording(native.chat, notePath, recording, core, question, key))
    }

    override fun prepareAskLive(chat: AiChat, notePath: String, recording: String, question: String, key: String?): AiPlan = prepare {
        val native = chat as? NativeChat ?: throw AiFailure(AiFailure.Kind.Other, "not a core chat")
        NativePlan(assistant.prepareAskLive(native.chat, notePath, recording, question, key))
    }

    override fun answerTime(plan: AiPlan): Long? = (plan as? NativePlan)?.let { assistant.answerTime(it.plan)?.toLong() }

    override fun saveRecordingQuestions(transcriptPath: String, questions: List<RecordingQuestion>) = ai {
        assistant.saveRecordingQuestions(
            transcriptPath,
            questions.map { FfiRecordingQuestion(it.question, it.answer, it.atMs?.coerceAtLeast(0)?.toULong()) },
        )
    }

    override fun recordingQuestions(transcriptPath: String): List<RecordingQuestion> =
        assistant.recordingQuestions(transcriptPath).map { RecordingQuestion(it.question, it.answer, it.atMs?.toLong()) }

    override fun newCancel(): AiCancel = NativeCancel()

    override fun run(plan: AiPlan, send: Boolean, cancel: AiCancel, onText: (String) -> Unit, onPhase: (Int, Int) -> Unit): Outcome = ai {
        if (send) requireAllowed()
        val p = plan as? NativePlan ?: throw AiFailure(AiFailure.Kind.Other, "not a core plan")
        val c = cancel as? NativeCancel ?: throw AiFailure(AiFailure.Kind.Other, "not a core cancel")
        assistant.run(p.plan, if (send) FfiDecision.SEND else FfiDecision.CANCEL, Observer(onText, onPhase), c.token).app()
    }

    override fun summaryMarkdown(plan: AiPlan, title: String, links: Boolean): String? =
        (plan as? NativePlan)?.plan?.summaryMarkdown(title, links)

    override fun insertSummary(plan: AiPlan, notePath: String, title: String) = ai {
        val p = plan as? NativePlan ?: throw AiFailure(AiFailure.Kind.Other, "not a core plan")
        assistant.insertSummary(p.plan, notePath, title)
    }

    override fun summaryNote(plan: AiPlan, sourcePath: String, title: String): String = ai {
        val p = plan as? NativePlan ?: throw AiFailure(AiFailure.Kind.Other, "not a core plan")
        assistant.summaryNote(p.plan, sourcePath, title)
    }

    override fun saveChat(chat: AiChat, title: String, notFound: String): String = ai {
        val c = chat as? NativeChat ?: throw AiFailure(AiFailure.Kind.Other, "not a core chat")
        assistant.saveChat(c.chat, title, notFound)
    }

    override fun logEntries(): List<LogEntry> = ai { assistant.tryLogEntries() }.map {
        LogEntry(
            time = it.time,
            timeMs = it.timeMs,
            connection = it.connection,
            url = it.url,
            feature = it.feature,
            tokensIn = it.tokensIn?.toInt(),
            tokensOut = it.tokensOut?.toInt(),
            audioSeconds = it.audioSeconds?.toInt(),
            bytes = it.bytes?.toLong(),
            sources = it.sources,
            status = it.status,
            model = it.model,
            content = it.content,
        )
    }

    override fun clearLog() = ai { assistant.clearLog() }

    override fun localModels(ramBytes: Long): List<LocalModel> = assistant.localModels(ramBytes.coerceAtLeast(0).toULong()).map {
        LocalModel(
            id = it.id,
            kind = it.kind,
            modelClass = it.`class`,
            version = it.version,
            size = it.size.toLong(),
            license = it.license,
            installed = it.installed,
            downloadable = it.downloadable,
            fits = it.fits,
            recommended = it.recommended,
            newerVersion = it.newerVersion,
        )
    }

    override fun refreshModelList() = ai { assistant.refreshModelList(null); Unit }

    override fun downloadLocalModel(id: String, ramBytes: Long) = ai {
        assistant.downloadLocalModel(id, ramBytes.coerceAtLeast(0).toULong(), null)
        Unit
    }

    override fun localModelDownload(id: String): ModelDownload? = assistant.localModelDownload(id)?.let {
        ModelDownload(
            id = it.id,
            bytes = it.bytes.toLong(),
            total = it.total.toLong(),
            state = when (it.state) {
                FfiModelDownloadState.DOWNLOADING -> ModelDownloadState.Downloading
                FfiModelDownloadState.VERIFYING -> ModelDownloadState.Verifying
                FfiModelDownloadState.DONE -> ModelDownloadState.Done
                FfiModelDownloadState.STOPPED -> ModelDownloadState.Stopped
                FfiModelDownloadState.FAILED -> ModelDownloadState.Failed
            },
            message = it.message,
        )
    }

    override fun stopLocalModelDownload(id: String) = assistant.stopLocalModelDownload(id)

    override fun deleteLocalModel(id: String) = ai { assistant.deleteLocalModel(id) }

    override fun loadLocalModels(ramBytes: Long): LocalStatus =
        assistant.loadLocalModels(ramBytes.coerceAtLeast(0).toULong()).let { LocalStatus(it.runtime, it.chat, it.embed, it.error) }

    override fun updateIndex() = ai { assistant.updateIndex(FfiCancel()); Unit }
}

private fun FfiSwitch.app(): AiSwitch = when (this) {
    FfiSwitch.SUMMARIES -> AiSwitch.Summaries
    FfiSwitch.ASK -> AiSwitch.Ask
    FfiSwitch.NOTE_VIEWS -> AiSwitch.NoteViews
    FfiSwitch.ASK_SELECTION -> AiSwitch.AskSelection
    FfiSwitch.ASK_RECORDING -> AiSwitch.AskRecording
    FfiSwitch.LISTEN -> AiSwitch.Listen
    FfiSwitch.GENERATE_CARDS -> AiSwitch.GenerateCards
    FfiSwitch.WRITING_TOOLS -> AiSwitch.WritingTools
}

private fun AiSwitch.ffi(): FfiSwitch = when (this) {
    AiSwitch.Summaries -> FfiSwitch.SUMMARIES
    AiSwitch.Ask -> FfiSwitch.ASK
    AiSwitch.NoteViews -> FfiSwitch.NOTE_VIEWS
    AiSwitch.AskSelection -> FfiSwitch.ASK_SELECTION
    AiSwitch.AskRecording -> FfiSwitch.ASK_RECORDING
    AiSwitch.Listen -> FfiSwitch.LISTEN
    AiSwitch.GenerateCards -> FfiSwitch.GENERATE_CARDS
    AiSwitch.WritingTools -> FfiSwitch.WRITING_TOOLS
}

private fun FfiNoteSource.toApp() = NoteSource(id, kind, title, path, pageId, url, addedMs)
