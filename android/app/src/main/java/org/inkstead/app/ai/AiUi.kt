// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ai

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Checkbox
import androidx.compose.material3.CheckboxDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.launch
import org.inkstead.app.R
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkBottomSheet
import org.inkstead.app.design.InkTokens.Radius
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.lumen.ai.AiOutput
import org.inkstead.app.lumen.ai.LumenAiBadge
import org.inkstead.app.lumen.ai.LumenQuestion
import org.inkstead.app.lumen.ai.LumenReference
import org.inkstead.app.lumen.ai.isolatedReference
import org.inkstead.app.lumen.ai.lumenAiOn
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkCheckbox
import org.inkstead.inkdesign.InkSegmented
import org.inkstead.inkdesign.InkTextField
import org.inkstead.inkdesign.LumenMotionMode
import org.inkstead.inkdesign.lumenCard
import org.inkstead.inkdesign.lumenMotionMode

// The AI panel, the consent sheet and the answer (AUD-16, AUD-17, AUD-20), built from the design
// system's Sheet, Banner, ListRow, SegmentedControl, Checkbox and Button with the tokens.

/** Which AI sheet an editor shows. */
class AiSheets(val service: AiService?, private val keys: AiKeyStore, internal val library: InkLibraryHandle? = null) {
    internal var homePath by mutableStateOf<String?>(null)

    var summary by mutableStateOf<SummaryState?>(null)
    var ask by mutableStateOf<AskState?>(null)

    /** "Off" hides every AI entry point. */
    val available: Boolean get() = runCatching { service?.isOn == true }.getOrDefault(false)

    fun summarize(path: String) {
        service?.let { summary = SummaryState(it, path, keys) }
    }

    fun ask(notePath: String?, folder: String, scope: AskScope? = null) {
        service?.let { ask = AskState(it, notePath, folder, keys, scope) }
    }

    /** "Ask about the selection" (AUD-24): a chat that reads [text], the selection's recognized text and maths. */
    fun askAboutSelection(notePath: String, text: String): AskState? =
        service?.let { AskState(it, notePath, AiLogic.parent(notePath), keys, AskScope.Note, AskSelection(notePath, text)) }

    /** "Continue in Ask": the Ask sheet carries on the selection's chat (`f14_ask_the_answer`). */
    fun continueAsk(state: AskState) {
        ask = state
    }

    /** Whether Note views show (AUD-22, AUD-23: AI on, its switch on, an engine chosen). */
    val showsNoteViews: Boolean
        get() = service?.let { s ->
            AiSwitchEvents.version
            runCatching { s.aiState.shows(AiSwitch.NoteViews) && s.engineConfig(null).engine != EngineKind.Off }.getOrDefault(false)
        } == true

    /** Whether "Make cards from a note" shows (LRN-16: AI on, its card switch on, an engine chosen for cards). */
    val makesCards: Boolean
        get() = service?.let { s ->
            AiSwitchEvents.version
            runCatching { s.aiState.shows(AiSwitch.GenerateCards) && s.engineConfig(AiFeature.Quiz).engine != EngineKind.Off }.getOrDefault(false)
        } == true

    /** The key of the engine chosen for [feature] on this device, or null (the local model needs none). */
    fun keyFor(feature: AiFeature): String? =
        service?.let { s -> runCatching { keys.key(s.keyId(s.engineConfig(feature))) }.getOrNull() }

    /** Whether Ask about a selection shows (AUD-22: AI on, its switch on, an engine chosen). */
    val asksAboutSelections: Boolean
        get() = service?.let { s ->
            AiSwitchEvents.version
            runCatching { s.aiState.shows(AiSwitch.AskSelection) && s.engineConfig(AiFeature.Ask).engine != EngineKind.Off }.getOrDefault(false)
        } == true
}

@Composable
fun rememberAiSheets(library: InkLibraryHandle?): AiSheets {
    val context = LocalContext.current
    return remember(library) { createAiSheets(context, library) }
}

internal fun createAiSheets(context: Context, library: InkLibraryHandle?): AiSheets {
    val service = library?.let { lib -> runCatching { AiBridge.support?.service(lib) }.getOrNull() }
    service?.setExternalAllowed(!AiManaged.externalDisabled(context))
    return AiSheets(service, AiKeyStore(context), library)
}

/** "Summarize" and "Ask" for an editor's More menu. */
@Composable
fun AiMenuItems(sheets: AiSheets, path: String, askLabel: Int, close: () -> Unit) {
    if (lumenAiOn()) {
        HomeItem(sheets, path, close)
        return
    }
    if (!sheets.available || path.isEmpty()) return
    DropdownMenuItem(
        text = { Text(stringResource(R.string.ai_summarize)) },
        leadingIcon = { Icon(painterResource(R.drawable.ic_ai), contentDescription = null) },
        onClick = { close(); sheets.summarize(path) },
        modifier = Modifier.testTag("aiSummarize"),
    )
    DropdownMenuItem(
        text = { Text(stringResource(askLabel)) },
        onClick = { close(); sheets.ask(path, AiLogic.parent(path)) },
        modifier = Modifier.testTag("aiAsk"),
    )
}

/** One AI item for a note (Ali 2026-11-26, M12): "Summarize and ask", the summary sheet, where questions follow. */
@Composable
fun AiSummarizeAndAskItem(sheets: AiSheets, path: String, close: () -> Unit) {
    if (lumenAiOn()) {
        HomeItem(sheets, path, close)
        return
    }
    if (!sheets.available || path.isEmpty()) return
    DropdownMenuItem(
        text = { Text(stringResource(R.string.ai_summarize_and_ask)) },
        leadingIcon = { Icon(painterResource(R.drawable.ic_ai), contentDescription = null) },
        onClick = { close(); sheets.summarize(path) },
        modifier = Modifier.testTag("aiSummarizeAsk"),
    )
}

internal enum class HomeAction(val label: Int) {
    Ask(R.string.ai_ask), Summary(R.string.ai_summarize), Views(R.string.ai_feature_views),
    Cards(R.string.study_make_cards), Listen(R.string.ai_feature_listen), Recording(R.string.ai_feature_ask_recording),
    Exclusions(R.string.privacy_exclusions), Log(R.string.ai_log),
}

internal data class HomeEngine(val kind: EngineKind, val name: String)

internal data class AssistantHome(
    val actions: List<HomeAction>,
    val engines: Map<HomeAction, HomeEngine>,
    val exclusions: Int,
)

internal fun assistantHome(state: AiState?, rules: ExcludeRules, place: Boolean = false, recording: Boolean = false, config: (AiFeature?) -> EngineConfig): AssistantHome {
    if (state == null || !state.enabled || state.managedOff) return AssistantHome(emptyList(), emptyMap(), 0)
    val engines = buildMap<HomeAction, HomeEngine> {
        fun tool(action: HomeAction, switch: AiSwitch, feature: AiFeature?) {
            if (!state.shows(switch)) return
            val engine = config(feature)
            if (engine.engine != EngineKind.Off) put(action, HomeEngine(engine.engine, engine.name))
        }
        tool(HomeAction.Ask, AiSwitch.Ask, AiFeature.Ask)
        tool(HomeAction.Summary, AiSwitch.Summaries, AiFeature.Summarize)
        tool(HomeAction.Views, AiSwitch.NoteViews, null)
        if (place) {
            tool(HomeAction.Cards, AiSwitch.GenerateCards, AiFeature.Quiz)
            tool(HomeAction.Listen, AiSwitch.Listen, AiFeature.Summarize)
            if (recording) tool(HomeAction.Recording, AiSwitch.AskRecording, AiFeature.Ask)
        }
    }
    val actions = engines.keys.toList() + HomeAction.Exclusions + HomeAction.Log
    return AssistantHome(actions, engines, rules.tags.size + rules.folders.size)
}

internal fun AiService.dashboard(place: Boolean = false, recording: Boolean = false): AssistantHome? {
    AiSwitchEvents.version
    return runCatching {
        settings
        assistantHome(aiState, excludeRules, place, recording, ::engineConfig)
    }.getOrNull()
}

@Composable
private fun HomeItem(sheets: AiSheets, path: String, close: () -> Unit) {
    if (path.isBlank() || sheets.library == null || sheets.service?.dashboard()?.actions.isNullOrEmpty()) return
    DropdownMenuItem(
        text = { Text(stringResource(R.string.lumen_area_ai)) },
        leadingIcon = { Icon(painterResource(R.drawable.ic_ai), contentDescription = null) },
        onClick = { close(); sheets.homePath = path },
        modifier = Modifier.testTag("aiHome"),
    )
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun HomeLinks(home: AssistantHome, close: () -> Unit, open: (HomeAction) -> Unit) {
    InkBottomSheet(
        onDismissRequest = close,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
    ) {
        org.inkstead.app.lumen.ai.AssistantDashboard(home, open = open)
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun HomeSheet(
    sheets: AiSheets, path: String, onOpen: (Passage) -> Unit,
    initial: HomeAction? = null, close: () -> Unit = { sheets.homePath = null },
) {
    val service = sheets.service ?: return
    val library = sheets.library ?: return
    val home = service.dashboard()
    var destination by remember(path, service, initial) { mutableStateOf(initial) }
    val copied = stringResource(R.string.ai_copied)
    var notice by remember(service, path) { mutableStateOf<Pair<String, Pair<String, () -> Unit>?>?>(null) }
    if (home == null || home.actions.isEmpty() || (destination != null && destination !in home.actions)) {
        LaunchedEffect(Unit) { close() }
        return
    }
    when (destination) {
        HomeAction.Log -> AiLogDialog(service, close)
        HomeAction.Views -> NoteViewsPanel(
            remember(service, library, path) { NoteViewsState(service, library, path) },
            sheet = true, onClose = close,
            onCopied = { notice = copied to null },
            show = { text, action -> notice = text to action },
            onOpenSource = { ref ->
                close()
                val anchor = ref.pageId?.let { Anchor(AnchorKind.Page, pageId = it) } ?: Anchor(AnchorKind.Line)
                onOpen(Passage(ref.path, ref.n, ref.path, SourceKind.Note, anchor, ref.title, "", 0, true))
            },
        )
        HomeAction.Exclusions -> InkBottomSheet(onDismissRequest = close) {
            Column(Modifier.verticalScroll(rememberScrollState()).padding(Spacing.s4)) {
                val rules = remember(service) { VerifiedSettings { service.readPrivacy().rules } }
                val current = rules.value
                if (current == null) PrivacyRetry(rules::retry)
                else {
                    PrivacyFields(current) { next -> rules.write { service.setExcludeRules(next) } }
                    if (rules.failed) {
                        AiBanner(BannerTone.Danger, stringResource(R.string.privacy_failed))
                        InkButton(stringResource(R.string.library_retry), rules::retry)
                    }
                }
            }
        }
        else -> HomeLinks(home, close) { action ->
            when (action) {
                HomeAction.Ask -> { close(); sheets.ask(path, AiLogic.parent(path)) }
                HomeAction.Summary -> { close(); sheets.summarize(path) }
                else -> destination = action
            }
        }
    }
    notice?.let { (text, action) ->
        InkAlertDialog(
            onDismissRequest = { notice = null },
            title = { Text(text) },
            confirmButton = { InkButton(stringResource(R.string.ai_close), { notice = null }) },
            dismissButton = {
                action?.let { (label, run) -> InkButton(label, { notice = null; run() }) }
            },
        )
    }
}

/** Shows the open AI sheet. [insertInEditor] puts a summary into the note open in the editor. */
@Composable
fun AiSheetsHost(sheets: AiSheets, onOpen: (Passage) -> Unit, insertInEditor: ((String) -> Unit)? = null) {
    if (lumenAiOn()) sheets.homePath?.let { HomeSheet(sheets, it, onOpen) }
    sheets.summary?.let { state ->
        AiSummarySheet(state, onDismiss = { state.stop(); sheets.summary = null }, insertInEditor = insertInEditor) { passage ->
            sheets.summary = null
            onOpen(passage)
        }
    }
    sheets.ask?.let { state ->
        AiAskSheet(state, onDismiss = { state.stop(); sheets.ask = null }) { passage ->
            sheets.ask = null
            onOpen(passage)
        }
    }
}

/** The text of a failure. */
fun aiFailureText(context: Context, e: Throwable): String {
    val f = e as? AiFailure ?: return e.message ?: e.toString()
    return when (f.kind) {
        AiFailure.Kind.NotAvailable -> f.detail.ifBlank { context.getString(R.string.privacy_unavailable) }
        AiFailure.Kind.NoConsent -> context.getString(R.string.ai_nothing_sent)
        AiFailure.Kind.Http -> context.getString(R.string.ai_http_error, f.status, f.detail)
        AiFailure.Kind.Network -> context.getString(R.string.ai_cant_reach, f.detail)
        else -> f.detail
    }
}

/** "Biology › Cells", "Lab, page 2", "Lecture, 12:34". */
fun passageLabel(context: Context, p: Passage, isolateTime: Boolean = false): String {
    val name = AiLogic.stem(p.path)
    return when (p.anchor.kind) {
        AnchorKind.Line -> p.anchor.heading?.takeIf { it != name }?.let { "$name › $it" } ?: name
        AnchorKind.Page, AnchorKind.DocPage -> context.getString(R.string.ai_page_of_name, name, p.anchor.page + 1)
        AnchorKind.Time -> {
            val time = AiLogic.clock(p.anchor.atMs)
            if (isolateTime) "$name, \u2066$time\u2069" else "$name, $time"
        }
        AnchorKind.Selection -> name
    }
}

@Composable
fun engineTitle(kind: EngineKind): String = stringResource(
    when (kind) {
        EngineKind.Local -> R.string.ai_local_model
        EngineKind.System -> R.string.ai_system_model
        EngineKind.OwnKey -> R.string.ai_own_key
        EngineKind.OwnServer -> R.string.ai_own_server
        EngineKind.Off -> R.string.ai_off
    },
)

@Composable
fun formatTitle(format: SummaryFormat): String = stringResource(
    when (format) {
        SummaryFormat.Short -> R.string.ai_short
        SummaryFormat.KeyPoints -> R.string.ai_key_points
        SummaryFormat.Detailed -> R.string.ai_detailed
        SummaryFormat.ActionItems -> R.string.ai_action_items
    },
)

@Composable
fun scopeTitle(scope: AskScope): String = stringResource(
    when (scope) {
        AskScope.Note -> R.string.ai_this_note
        AskScope.Folder -> R.string.ai_this_folder
        AskScope.Library -> R.string.ai_everything
    },
)

@Composable
private fun noticeText(notice: Notice, summary: Boolean): String? = when (notice) {
    Notice.ShortText -> stringResource(R.string.ai_short_text)
    Notice.KeywordsOnly -> stringResource(R.string.ai_keywords_only)
    is Notice.Excluded -> stringResource(R.string.ai_private_left_out, notice.count)
    is Notice.InParts -> if (summary) stringResource(R.string.ai_in_parts, notice.parts) else null
    // Said by the "Ask" card on a selection (Phase 4).
    Notice.TextOnly -> null
}

/** Which engine answers, with the cloud for one that leaves the device. */
@Composable
fun AiEngineChip(engine: EngineInfo?, config: EngineConfig) {
    val ink = LocalInkColors.current
    val external = engine?.external ?: config.engine.isExternal
    val name = engine?.name?.takeIf { it.isNotEmpty() } ?: config.name.takeIf { it.isNotEmpty() } ?: engineTitle(config.engine)
    if (lumenAiOn()) {
        Column(Modifier.testTag("aiEngine"), verticalArrangement = Arrangement.spacedBy(Spacing.s1)) {
            LumenAiBadge(name)
            if (external) Text(stringResource(R.string.ai_leaves_device), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted)
        }
        return
    }
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
        modifier = Modifier
            .clip(RoundedCornerShape(Radius.full))
            .background(ink.surfaceRaised)
            .border(1.dp, ink.outline, RoundedCornerShape(Radius.full))
            .padding(horizontal = Spacing.s3, vertical = 6.dp)
            .testTag("aiEngine"),
    ) {
        Icon(
            painterResource(if (external) R.drawable.ic_cloud else R.drawable.ic_device),
            contentDescription = null,
            tint = if (external) ink.accent else ink.onSurfaceMuted,
            modifier = Modifier.size(18.dp),
        )
        Text(name, style = MaterialTheme.typography.labelLarge, color = ink.onSurface, maxLines = 1, overflow = TextOverflow.Ellipsis)
        if (external) {
            Text(stringResource(R.string.ai_leaves_device), style = MaterialTheme.typography.labelSmall, color = ink.onSurfaceMuted)
        }
    }
}

enum class BannerTone { Info, Warning, Danger }

/** The design system's Banner. */
@Composable
fun AiBanner(tone: BannerTone, text: String, action: String? = null, onAction: (() -> Unit)? = null) {
    val ink = LocalInkColors.current
    val bg = when (tone) {
        BannerTone.Info -> ink.surfaceSunken
        BannerTone.Warning -> ink.warningContainer
        BannerTone.Danger -> ink.dangerContainer
    }
    Row(
        verticalAlignment = Alignment.Top,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(Radius.l))
            .background(bg)
            .padding(horizontal = Spacing.s4, vertical = Spacing.s3),
    ) {
        Icon(
            painterResource(if (tone == BannerTone.Danger) R.drawable.ic_alert else R.drawable.ic_info),
            contentDescription = null,
            tint = when (tone) {
                BannerTone.Danger -> ink.danger
                BannerTone.Warning -> ink.warning
                BannerTone.Info -> ink.onSurfaceMuted
            },
            modifier = Modifier.size(22.dp),
        )
        Text(text, style = MaterialTheme.typography.bodyMedium, color = ink.onSurface, modifier = Modifier.weight(1f))
        if (action != null && onAction != null) {
            InkButton(action, onAction, style = InkButtonStyle.Quiet)
        }
    }
}

/** The answer: one row per line, source numbers after it, the cited passages as cards. */
@Composable
fun AiAnswer(outcome: Outcome, showRefs: Boolean, onOpen: (Passage) -> Unit) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val rtl = remember(outcome.text) { AiLogic.isMostlyRtl(outcome.text) }
    CompositionLocalProvider(LocalLayoutDirection provides if (rtl) LayoutDirection.Rtl else LayoutDirection.Ltr) {
        Column(verticalArrangement = Arrangement.spacedBy(Spacing.s3), modifier = Modifier.fillMaxWidth()) {
            outcome.parts.forEach { part ->
                Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2), verticalAlignment = Alignment.Top) {
                    when (part.style) {
                        PartStyle.Bullet -> Text("•", color = ink.onSurfaceMuted)
                        PartStyle.Task -> Text("☐", color = ink.onSurfaceMuted)
                        else -> {}
                    }
                    Column(Modifier.weight(1f)) {
                        Text(
                            part.text,
                            style = if (part.style == PartStyle.Heading) MaterialTheme.typography.titleSmall else MaterialTheme.typography.bodyLarge,
                            color = ink.onSurface,
                        )
                        if (showRefs && part.refs.isNotEmpty()) {
                            if (lumenAiOn()) {
                                FlowRow {
                                    part.refs.forEach { n ->
                                        LumenReference(n, stringResource(R.string.ai_source_n, n)) { outcome.source(n)?.let(onOpen) }
                                    }
                                }
                            } else {
                                Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s1), modifier = Modifier.padding(top = 2.dp)) {
                                    part.refs.forEach { n ->
                                        val label = stringResource(R.string.ai_source_n, n)
                                        Text(
                                            n.toString(),
                                            style = MaterialTheme.typography.labelSmall,
                                            color = ink.onAccentContainer,
                                            modifier = Modifier
                                                .clip(RoundedCornerShape(Radius.full))
                                                .background(ink.accentContainer)
                                                .clickable(role = Role.Button) { outcome.source(n)?.let(onOpen) }
                                                .semantics { contentDescription = label }
                                                .padding(horizontal = 6.dp, vertical = 2.dp),
                                        )
                                    }
                                }
                            }
                        }
                    }
                }
            }
            when (outcome.finish) {
                Finish.Interrupted -> Text(stringResource(R.string.ai_interrupted), style = MaterialTheme.typography.labelMedium, color = ink.warning)
                Finish.Stopped -> Text(stringResource(R.string.ai_stopped), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted)
                Finish.Done -> {}
            }
            if (outcome.noSource) AiBanner(BannerTone.Warning, stringResource(R.string.ai_no_source))
            if (outcome.sources.isNotEmpty()) {
                Text(
                    stringResource(R.string.ai_sources),
                    style = MaterialTheme.typography.labelMedium,
                    color = ink.onSurfaceMuted,
                    modifier = Modifier.padding(top = Spacing.s2),
                )
                outcome.sources.forEach { p ->
                    Row(
                        horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
                        modifier = Modifier
                            .fillMaxWidth()
                            .then(
                                if (lumenAiOn()) Modifier.clip(RoundedCornerShape(Radius.l)).background(ink.surfaceGrouped)
                                else Modifier.clip(RoundedCornerShape(Radius.m)).background(ink.surfaceRaised)
                                    .border(1.dp, ink.outline, RoundedCornerShape(Radius.m)),
                            )
                            .clickable(role = Role.Button) { onOpen(p) }
                            .padding(Spacing.s3),
                    ) {
                        Box(
                            contentAlignment = Alignment.Center,
                            modifier = Modifier.size(24.dp).clip(CircleShape).background(ink.accentContainer),
                        ) {
                            Text(if (lumenAiOn()) isolatedReference(p.n) else p.n.toString(), style = MaterialTheme.typography.labelSmall, color = ink.onAccentContainer)
                        }
                        Column(Modifier.weight(1f)) {
                            Text(passageLabel(context, p, isolateTime = lumenAiOn()), style = MaterialTheme.typography.titleSmall, color = ink.onSurface, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            Text(p.text, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted, maxLines = 2, overflow = TextOverflow.Ellipsis)
                        }
                    }
                }
            }
        }
    }
}

/**
 * What will be sent, before anything leaves the device (AUD-20 step 2): the connection, the text
 * with its token count, and Send, Do it locally and Cancel.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun AiConsentSheet(plan: AiPlan, localAvailable: Boolean, onSend: () -> Unit, onLocal: () -> Unit, onCancel: () -> Unit) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val sheet = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    val lumen = lumenAiOn()
    val passages = remember(plan) { plan.passages }
    val included = remember(plan) { mutableStateMapOf<String, Boolean>().apply { passages.forEach { put(it.id, it.included) } } }
    var tokens by remember(plan) { mutableIntStateOf(plan.tokensToSend) }
    var showsText by remember { mutableStateOf(false) }
    InkBottomSheet(onDismissRequest = onCancel, sheetState = sheet, modifier = Modifier.testTag("aiConsent")) {
        Column(
            verticalArrangement = Arrangement.spacedBy(Spacing.s4),
            modifier = Modifier
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = Spacing.s6)
                .padding(bottom = Spacing.s6),
        ) {
            Text(stringResource(R.string.ai_send_q), style = MaterialTheme.typography.headlineSmall, color = ink.onSurface)
            Text(stringResource(R.string.ai_consent_intro), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
                modifier = (if (lumen) Modifier.fillMaxWidth().lumenCard() else Modifier.fillMaxWidth().clip(RoundedCornerShape(Radius.l)).background(ink.surface))
                    .padding(Spacing.s3),
            ) {
                Icon(painterResource(R.drawable.ic_cloud), contentDescription = null, tint = ink.accent)
                Column {
                    Text(plan.engine.name, style = MaterialTheme.typography.titleSmall, color = ink.onSurface)
                    Text(plan.engine.baseUrl, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
            }
            Column {
                Text(stringResource(R.string.ai_about_tokens, tokens), style = MaterialTheme.typography.titleMedium, color = ink.onSurface, modifier = Modifier.testTag("aiConsentTokens"))
                Text(stringResource(R.string.ai_may_charge), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
            }
            plan.excluded.forEach { AiBanner(BannerTone.Info, stringResource(R.string.ai_pct_stays, AiLogic.stem(it.path))) }
            if (passages.size > 1) {
                Text(stringResource(R.string.ai_passages), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted)
                Column(if (lumen) Modifier.lumenCard() else Modifier.clip(RoundedCornerShape(Radius.l)).background(ink.surface)) {
                    passages.forEachIndexed { i, p ->
                        val on = included[p.id] ?: true
                        Row(
                            verticalAlignment = Alignment.Top,
                            horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable(role = Role.Checkbox) {
                                    plan.setIncluded(p.id, !on)
                                    included[p.id] = !on
                                    tokens = plan.tokensToSend
                                }
                                .padding(Spacing.s3),
                        ) {
                            InkCheckbox(checked = on, onCheckedChange = null)
                            Column(Modifier.weight(1f)) {
                                Text(passageLabel(context, p, isolateTime = lumenAiOn()), style = MaterialTheme.typography.titleSmall, color = ink.onSurface, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                Text(p.text, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted, maxLines = 2, overflow = TextOverflow.Ellipsis)
                            }
                            Text(stringResource(R.string.ai_tokens, p.tokens), style = MaterialTheme.typography.labelSmall, color = ink.onSurfaceMuted)
                        }
                        if (i < passages.lastIndex) HorizontalDivider(color = ink.outline)
                    }
                }
            }
            InkButton(stringResource(R.string.ai_show_text), { showsText = !showsText }, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("aiConsentPreview"))
            if (showsText) {
                Text(
                    plan.preview,
                    style = MaterialTheme.typography.bodySmall.copy(fontFamily = FontFamily.Monospace),
                    color = ink.onSurface,
                    modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(Radius.m)).background(ink.surfaceSunken).padding(Spacing.s3),
                )
            }
            if (AiLocalOverride.supported && !localAvailable) {
                Text(stringResource(R.string.ai_no_local), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
            }
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2), verticalAlignment = Alignment.CenterVertically) {
                InkButton(stringResource(R.string.ai_cancel), onCancel, style = InkButtonStyle.Secondary, modifier = (if (lumen) Modifier.weight(1f) else Modifier).testTag("aiConsentCancel"))
                if (!lumen) Spacer(Modifier.weight(1f))
                // R12 (Ali 2026-11-27): hidden until the core can run a plan on the local engine instead.
                if (AiLocalOverride.supported) {
                    InkButton(stringResource(R.string.ai_do_locally), onLocal, style = InkButtonStyle.Secondary, enabled = localAvailable)
                }
                InkButton(stringResource(R.string.ai_send), onSend, enabled = included.isEmpty() || included.values.any { it }, modifier = (if (lumen) Modifier.weight(1f) else Modifier).testTag("aiConsentSend"))
            }
        }
    }
}

/** "Summarize" (AUD-16): the engine, the format, the streamed summary with its sources, Insert. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun AiSummarySheet(state: SummaryState, onDismiss: () -> Unit, insertInEditor: ((String) -> Unit)?, onOpen: (Passage) -> Unit) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    val scope = rememberCoroutineScope()
    var message by remember { mutableStateOf<String?>(null) }
    val showRefs = remember { runCatching { state.service.settings.showSourceRefs }.getOrDefault(true) }
    LaunchedEffect(state) {
        if (state.config.engine != EngineKind.Off && state.stage == SummaryStage.Idle) state.start()
    }
    InkBottomSheet(onDismissRequest = onDismiss, modifier = Modifier.testTag("aiSummary")) {
        Column(
            verticalArrangement = Arrangement.spacedBy(Spacing.s4),
            modifier = Modifier
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = Spacing.s6)
                .padding(bottom = Spacing.s6),
        ) {
            Text(stringResource(R.string.ai_summary), style = MaterialTheme.typography.headlineSmall, color = ink.onSurface)
            AiEngineChip(state.engine, state.config)
            val busy = state.stage == SummaryStage.Running || state.stage == SummaryStage.Preparing
            InkSegmented(
                options = SummaryFormat.entries.map { formatTitle(it) },
                selected = SummaryFormat.entries.indexOf(state.format),
                onSelect = { i ->
                    val f = SummaryFormat.entries[i]
                    if (state.format != f) {
                        state.format = f
                        if (!busy) scope.launch { state.start() }
                    }
                },
                enabled = !busy,
            )
            state.notices.forEach { n -> noticeText(n, true)?.let { AiBanner(BannerTone.Info, it) } }
            when (val stage = state.stage) {
                SummaryStage.Idle -> if (state.config.engine == EngineKind.Off) {
                    AiBanner(BannerTone.Info, stringResource(R.string.ai_is_off))
                } else {
                    Text(stringResource(R.string.ai_nothing_sent), color = ink.onSurfaceMuted)
                }
                SummaryStage.Preparing -> Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s3), verticalAlignment = Alignment.CenterVertically) {
                    CircularProgressIndicator(Modifier.size(20.dp), strokeWidth = 2.dp, color = ink.accent)
                    Text(stringResource(R.string.ai_gathering), color = ink.onSurface)
                }
                SummaryStage.Consent -> Text(stringResource(R.string.ai_waiting), color = ink.onSurfaceMuted)
                SummaryStage.Running -> Column(verticalArrangement = Arrangement.spacedBy(Spacing.s3)) {
                    Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s3), verticalAlignment = Alignment.CenterVertically) {
                        CircularProgressIndicator(Modifier.size(20.dp), strokeWidth = 2.dp, color = ink.accent)
                        Text(
                            if (state.partsTotal > 0 && state.partsDone < state.partsTotal) {
                                stringResource(R.string.ai_part_of, state.partsDone + 1, state.partsTotal)
                            } else {
                                stringResource(R.string.ai_writing)
                            },
                            color = ink.onSurface,
                        )
                    }
                    if (state.streamed.isNotEmpty()) {
                        AiOutput { Text(state.streamed, style = MaterialTheme.typography.bodyLarge, color = ink.onSurface) }
                    }
                }
                SummaryStage.Done -> state.outcome?.let { outcome ->
                    if (outcome.notFound || outcome.parts.isEmpty()) {
                        Text(
                            stringResource(if (state.format == SummaryFormat.ActionItems) R.string.ai_no_action_items else R.string.ai_no_summary),
                            color = ink.onSurfaceMuted,
                        )
                    } else {
                        AiOutput { AiAnswer(outcome, showRefs, onOpen) }
                    }
                }
                is SummaryStage.Failed -> {
                    AiBanner(BannerTone.Danger, aiFailureText(context, stage.error), stringResource(R.string.ai_try_again)) { scope.launch { state.start() } }
                    if (AiLocalOverride.supported && state.failedExternally && state.service.localAvailable) {
                        InkButton(stringResource(R.string.ai_try_locally), { scope.launch { state.start() } }, style = InkButtonStyle.Quiet)
                    }
                }
            }
            message?.let { AiBanner(BannerTone.Info, it) }
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2), verticalAlignment = Alignment.CenterVertically) {
                val outcome = state.outcome
                when {
                    state.stage == SummaryStage.Running -> InkButton(stringResource(R.string.ai_stop), state::stop, style = InkButtonStyle.Secondary, modifier = Modifier.testTag("aiStop"))
                    state.stage == SummaryStage.Done && outcome != null && outcome.parts.isNotEmpty() -> {
                        InkButton(stringResource(R.string.ai_copy), {
                            val clip = context.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
                            clip.setPrimaryClip(ClipData.newPlainText("summary", outcome.text))
                            message = uiResources.getString(R.string.ai_copied)
                        }, style = InkButtonStyle.Secondary)
                        Spacer(Modifier.weight(1f))
                        InkButton(stringResource(R.string.ai_insert_new), {
                            scope.launch {
                                message = runCatching {
                                    val path = state.insertAsNote(uiResources.getString(R.string.ai_summary_of, AiLogic.stem(state.path)))
                                    uiResources.getString(R.string.ai_saved_as, AiLogic.stem(path))
                                }.getOrElse { aiFailureText(context, it) }
                            }
                        }, style = InkButtonStyle.Secondary)
                        if (state.isMarkdownNote) {
                            InkButton(stringResource(R.string.ai_insert), {
                                    val title = uiResources.getString(R.string.ai_summary)
                                    if (insertInEditor != null) {
                                        state.markdown(title)?.let(insertInEditor)
                                        onDismiss()
                                    } else {
                                        scope.launch {
                                            runCatching { state.insert(title) }
                                                .onSuccess { onDismiss() }
                                                .onFailure { message = aiFailureText(context, it) }
                                        }
                                    }
                                }, modifier = Modifier.testTag("aiInsert"))
                        }
                    }
                    state.stage == SummaryStage.Idle || state.stage == SummaryStage.Done -> {
                        Spacer(Modifier.weight(1f))
                        InkButton(stringResource(R.string.ai_summarize), { scope.launch { state.start() } }, enabled = state.config.engine != EngineKind.Off)
                    }
                }
            }
        }
    }
    if (state.stage == SummaryStage.Consent) {
        state.plan?.let { plan ->
            AiConsentSheet(
                plan,
                localAvailable = state.service.localAvailable,
                onSend = { scope.launch { state.send() } },
                onLocal = { scope.launch { state.decline() } },
                onCancel = { scope.launch { state.decline() } },
            )
        }
    }
}

/** "Ask" (AUD-17): questions about this note, this folder or everything, with source cards. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun AiAskSheet(state: AskState, onDismiss: () -> Unit, onOpen: (Passage) -> Unit) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    val scope = rememberCoroutineScope()
    val list = rememberLazyListState()
    val showRefs = remember { runCatching { state.service.settings.showSourceRefs }.getOrDefault(true) }
    val lumen = lumenAiOn()
    val instant = lumen && lumenMotionMode() != LumenMotionMode.Full
    LaunchedEffect(state.entries.size) {
        if (state.entries.isNotEmpty()) {
            if (instant) list.scrollToItem(state.entries.lastIndex) else list.animateScrollToItem(state.entries.lastIndex)
        }
    }
    InkBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        modifier = Modifier.testTag("aiAskSheet"),
    ) {
        Column(Modifier.fillMaxWidth().padding(horizontal = Spacing.s4)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(stringResource(R.string.ai_ask), style = MaterialTheme.typography.headlineSmall, color = ink.onSurface, modifier = Modifier.weight(1f))
                InkButton(stringResource(R.string.ai_new_chat), state::newChat, style = InkButtonStyle.Quiet)
                InkButton(stringResource(R.string.ai_save_as_note), {
                        scope.launch {
                            state.savedPath = runCatching { state.save(uiResources.getString(R.string.ai_not_in_notes)) }
                                .onFailure { state.error = it }
                                .getOrNull()
                        }
                    }, style = InkButtonStyle.Quiet, enabled = state.entries.isNotEmpty())
            }
            InkSegmented(
                options = state.scopes.map { scopeTitle(it) },
                selected = state.scopes.indexOf(state.scope),
                onSelect = { state.scope = state.scopes[it] },
                modifier = Modifier.padding(vertical = Spacing.s2),
                tags = state.scopes.map { "aiScope-${it.name}" },
            )
            // R13: the engine chip only when an own key or server is set up; the on-device model needs no label.
            if (state.config.engine.isExternal) AiEngineChip(null, state.config)
            LazyColumn(
                state = list,
                verticalArrangement = Arrangement.spacedBy(if (lumen) Spacing.s3 else Spacing.s6),
                modifier = Modifier.fillMaxWidth().then(if (lumen) Modifier.weight(1f, fill = false) else Modifier).heightIn(min = 120.dp, max = 520.dp).padding(vertical = Spacing.s3),
            ) {
                if (state.config.engine == EngineKind.Off) {
                    item { AiBanner(BannerTone.Info, stringResource(R.string.ai_is_off)) }
                } else if (state.entries.isEmpty()) {
                    item { Text(stringResource(R.string.ai_ask_intro), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted) }
                }
                items(state.notices) { n -> noticeText(n, false)?.let { t -> AiBanner(BannerTone.Info, t) } }
                itemsIndexed(state.entries) { _, entry ->
                    AiAskTurn(entry, showRefs, onOpen)
                }
                state.savedPath?.let { saved -> item { AiBanner(BannerTone.Info, stringResource(R.string.ai_saved_as, AiLogic.stem(saved))) } }
                state.error?.let { e -> item { AiBanner(BannerTone.Danger, aiFailureText(context, e)) } }
            }
            HorizontalDivider(color = ink.outline)
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
                modifier = Modifier.fillMaxWidth().padding(vertical = Spacing.s3),
            ) {
                InkTextField(state.question, { state.question = it }, stringResource(R.string.ai_ask_question), modifier = Modifier.weight(1f).testTag("aiQuestion"), lines = 2, showLabel = false, maxLines = 4)
                if (state.busy) {
                    InkButton(stringResource(R.string.ai_stop), state::stop, style = InkButtonStyle.Secondary)
                } else {
                    InkButton(stringResource(R.string.ai_ask), { scope.launch { state.ask() } }, enabled = state.question.isNotBlank() && state.config.engine != EngineKind.Off, modifier = Modifier.heightIn(min = Size.hitTarget).testTag("aiAskSend"))
                }
            }
        }
    }
    state.consentPlan?.let { plan ->
        AiConsentSheet(
            plan,
            localAvailable = state.service.localAvailable,
            onSend = { scope.launch { state.approve() } },
            onLocal = { scope.launch { state.decline() } },
            onCancel = { scope.launch { state.decline() } },
        )
    }
}

/**
 * Flow 5, R12 (Ali 2026-11-27): "Do it locally" and "Try locally?" need prepareSummary and prepareAsk to take a
 * local-engine override. Until the core has it they repeated the external request or did the same as Cancel, so both
 * stay hidden.
 */
object AiLocalOverride {
    const val supported = false
}

@Composable
internal fun AiAskTurn(entry: AskEntry, showRefs: Boolean, onOpen: (Passage) -> Unit) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val location = stringResource(if (entry.external) R.string.ai_answered_external else R.string.ai_answered_local)
    val answer: @Composable () -> Unit = {
        val outcome = entry.outcome
        when {
            entry.error != null -> AiBanner(BannerTone.Danger, aiFailureText(context, entry.error))
            outcome != null && outcome.notFound -> Text(stringResource(R.string.ai_not_in_notes), color = ink.onSurfaceMuted)
            outcome != null -> AiAnswer(outcome, showRefs, onOpen)
            entry.streamed.isNotEmpty() -> Text(entry.streamed, color = ink.onSurface)
            entry.running -> CircularProgressIndicator(Modifier.size(20.dp), strokeWidth = 2.dp, color = ink.accent)
        }
    }
    if (lumenAiOn()) {
        Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(Spacing.s3)) {
            LumenQuestion(entry.question)
            if (entry.error != null || (entry.outcome == null && entry.streamed.isEmpty())) {
                answer()
            } else {
                Box(Modifier.fillMaxWidth(0.92f)) { AiOutput(location, answer) }
            }
        }
        return
    }
    Column(verticalArrangement = Arrangement.spacedBy(Spacing.s3)) {
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
            Text(
                entry.question,
                color = ink.onAccentContainer,
                modifier = Modifier
                    .widthIn(max = 480.dp)
                    .clip(RoundedCornerShape(Radius.l))
                    .background(ink.accentContainer)
                    .padding(horizontal = Spacing.s4, vertical = Spacing.s3),
            )
        }
        Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2), verticalAlignment = Alignment.Top) {
            Icon(
                painterResource(if (entry.external) R.drawable.ic_cloud else R.drawable.ic_device),
                contentDescription = location,
                tint = if (entry.external) ink.accent else ink.onSurfaceMuted,
                modifier = Modifier.size(20.dp),
            )
            Column(Modifier.weight(1f)) { answer() }
        }
    }
}
