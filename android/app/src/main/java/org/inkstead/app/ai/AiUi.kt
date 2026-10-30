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
import androidx.compose.material3.ModalBottomSheet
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
import org.inkstead.app.design.InkTokens.Radius
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.ink.InkLibraryHandle

// The AI panel, the consent sheet and the answer (AUD-16, AUD-17, AUD-20), built from the design
// system's Sheet, Banner, ListRow, SegmentedControl, Checkbox and Button with the tokens.

/** Which AI sheet an editor shows. */
class AiSheets(val service: AiService?, private val keys: AiKeyStore) {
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
}

@Composable
fun rememberAiSheets(library: InkLibraryHandle?): AiSheets {
    val context = LocalContext.current
    return remember(library) {
        val service = library?.let { lib -> runCatching { AiBridge.support?.service(lib) }.getOrNull() }
        service?.setExternalAllowed(!AiManaged.externalDisabled(context))
        AiSheets(service, AiKeyStore(context))
    }
}

/** "Summarize" and "Ask" for an editor's More menu. */
@Composable
fun AiMenuItems(sheets: AiSheets, path: String, askLabel: Int, close: () -> Unit) {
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

/** Shows the open AI sheet. [insertInEditor] puts a summary into the note open in the editor. */
@Composable
fun AiSheetsHost(sheets: AiSheets, onOpen: (Passage) -> Unit, insertInEditor: ((String) -> Unit)? = null) {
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
        AiFailure.Kind.NoConsent -> context.getString(R.string.ai_nothing_sent)
        AiFailure.Kind.Http -> context.getString(R.string.ai_http_error, f.status, f.detail)
        AiFailure.Kind.Network -> context.getString(R.string.ai_cant_reach, f.detail)
        else -> f.detail
    }
}

/** "Biology › Cells", "Lab, page 2", "Lecture, 12:34". */
fun passageLabel(context: Context, p: Passage): String {
    val name = AiLogic.stem(p.path)
    return when (p.anchor.kind) {
        AnchorKind.Line -> p.anchor.heading?.takeIf { it != name }?.let { "$name › $it" } ?: name
        AnchorKind.Page, AnchorKind.DocPage -> context.getString(R.string.ai_page_of_name, name, p.anchor.page + 1)
        AnchorKind.Time -> "$name, ${AiLogic.clock(p.anchor.atMs)}"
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
}

/** Which engine answers, with the cloud for one that leaves the device. */
@Composable
fun AiEngineChip(engine: EngineInfo?, config: EngineConfig) {
    val ink = LocalInkColors.current
    val external = engine?.external ?: config.engine.isExternal
    val name = engine?.name?.takeIf { it.isNotEmpty() } ?: config.name.takeIf { it.isNotEmpty() } ?: engineTitle(config.engine)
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
            TextButton(onClick = onAction) { Text(action, fontWeight = FontWeight.SemiBold, color = ink.onSurface) }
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
                            .clip(RoundedCornerShape(Radius.m))
                            .background(ink.surfaceRaised)
                            .border(1.dp, ink.outline, RoundedCornerShape(Radius.m))
                            .clickable(role = Role.Button) { onOpen(p) }
                            .padding(Spacing.s3),
                    ) {
                        Box(
                            contentAlignment = Alignment.Center,
                            modifier = Modifier.size(24.dp).clip(CircleShape).background(ink.accentContainer),
                        ) {
                            Text(p.n.toString(), style = MaterialTheme.typography.labelSmall, color = ink.onAccentContainer)
                        }
                        Column(Modifier.weight(1f)) {
                            Text(passageLabel(context, p), style = MaterialTheme.typography.titleSmall, color = ink.onSurface, maxLines = 1, overflow = TextOverflow.Ellipsis)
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
    val passages = remember(plan) { plan.passages }
    val included = remember(plan) { mutableStateMapOf<String, Boolean>().apply { passages.forEach { put(it.id, it.included) } } }
    var tokens by remember(plan) { mutableIntStateOf(plan.tokensToSend) }
    var showsText by remember { mutableStateOf(false) }
    ModalBottomSheet(onDismissRequest = onCancel, sheetState = sheet, containerColor = ink.surfaceRaised, modifier = Modifier.testTag("aiConsent")) {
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
                modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(Radius.l)).background(ink.surface).padding(Spacing.s3),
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
                Column(Modifier.clip(RoundedCornerShape(Radius.l)).background(ink.surface)) {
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
                            Checkbox(checked = on, onCheckedChange = null, colors = CheckboxDefaults.colors(checkedColor = ink.accent, uncheckedColor = ink.outlineStrong))
                            Column(Modifier.weight(1f)) {
                                Text(passageLabel(context, p), style = MaterialTheme.typography.titleSmall, color = ink.onSurface, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                Text(p.text, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted, maxLines = 2, overflow = TextOverflow.Ellipsis)
                            }
                            Text(stringResource(R.string.ai_tokens, p.tokens), style = MaterialTheme.typography.labelSmall, color = ink.onSurfaceMuted)
                        }
                        if (i < passages.lastIndex) HorizontalDivider(color = ink.outline)
                    }
                }
            }
            TextButton(onClick = { showsText = !showsText }, modifier = Modifier.testTag("aiConsentPreview")) {
                Text(stringResource(R.string.ai_show_text))
            }
            if (showsText) {
                Text(
                    plan.preview,
                    style = MaterialTheme.typography.bodySmall.copy(fontFamily = FontFamily.Monospace),
                    color = ink.onSurface,
                    modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(Radius.m)).background(ink.surfaceSunken).padding(Spacing.s3),
                )
            }
            if (!localAvailable) {
                Text(stringResource(R.string.ai_no_local), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
            }
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2), verticalAlignment = Alignment.CenterVertically) {
                OutlinedButton(onClick = onCancel, modifier = Modifier.testTag("aiConsentCancel")) { Text(stringResource(R.string.ai_cancel)) }
                Spacer(Modifier.weight(1f))
                OutlinedButton(onClick = onLocal, enabled = localAvailable) { Text(stringResource(R.string.ai_do_locally)) }
                Button(
                    onClick = onSend,
                    enabled = included.isEmpty() || included.values.any { it },
                    colors = ButtonDefaults.buttonColors(containerColor = ink.accent, contentColor = ink.onAccent),
                    modifier = Modifier.testTag("aiConsentSend"),
                ) { Text(stringResource(R.string.ai_send)) }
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
    val scope = rememberCoroutineScope()
    var message by remember { mutableStateOf<String?>(null) }
    val showRefs = remember { runCatching { state.service.settings.showSourceRefs }.getOrDefault(true) }
    LaunchedEffect(state) {
        if (state.config.engine != EngineKind.Off && state.stage == SummaryStage.Idle) state.start()
    }
    ModalBottomSheet(onDismissRequest = onDismiss, containerColor = ink.surfaceRaised, modifier = Modifier.testTag("aiSummary")) {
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
            SingleChoiceSegmentedButtonRow(Modifier.fillMaxWidth()) {
                SummaryFormat.entries.forEachIndexed { i, f ->
                    SegmentedButton(
                        selected = state.format == f,
                        onClick = {
                            if (state.format != f) {
                                state.format = f
                                if (!busy) scope.launch { state.start() }
                            }
                        },
                        enabled = !busy,
                        shape = SegmentedButtonDefaults.itemShape(i, SummaryFormat.entries.size),
                    ) { Text(formatTitle(f), maxLines = 1) }
                }
            }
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
                    if (state.streamed.isNotEmpty()) Text(state.streamed, style = MaterialTheme.typography.bodyLarge, color = ink.onSurface)
                }
                SummaryStage.Done -> state.outcome?.let { outcome ->
                    if (outcome.notFound || outcome.parts.isEmpty()) {
                        Text(
                            stringResource(if (state.format == SummaryFormat.ActionItems) R.string.ai_no_action_items else R.string.ai_no_summary),
                            color = ink.onSurfaceMuted,
                        )
                    } else {
                        AiAnswer(outcome, showRefs, onOpen)
                    }
                }
                is SummaryStage.Failed -> {
                    AiBanner(BannerTone.Danger, aiFailureText(context, stage.error), stringResource(R.string.ai_try_again)) { scope.launch { state.start() } }
                    if (state.failedExternally && state.service.localAvailable) {
                        TextButton(onClick = { scope.launch { state.start() } }) { Text(stringResource(R.string.ai_try_locally)) }
                    }
                }
            }
            message?.let { AiBanner(BannerTone.Info, it) }
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2), verticalAlignment = Alignment.CenterVertically) {
                val outcome = state.outcome
                when {
                    state.stage == SummaryStage.Running -> OutlinedButton(onClick = state::stop, modifier = Modifier.testTag("aiStop")) { Text(stringResource(R.string.ai_stop)) }
                    state.stage == SummaryStage.Done && outcome != null && outcome.parts.isNotEmpty() -> {
                        OutlinedButton(onClick = {
                            val clip = context.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
                            clip.setPrimaryClip(ClipData.newPlainText("summary", outcome.text))
                            message = context.getString(R.string.ai_copied)
                        }) { Text(stringResource(R.string.ai_copy)) }
                        Spacer(Modifier.weight(1f))
                        OutlinedButton(onClick = {
                            scope.launch {
                                message = runCatching {
                                    val path = state.insertAsNote(context.getString(R.string.ai_summary_of, AiLogic.stem(state.path)))
                                    context.getString(R.string.ai_saved_as, AiLogic.stem(path))
                                }.getOrElse { aiFailureText(context, it) }
                            }
                        }) { Text(stringResource(R.string.ai_insert_new)) }
                        if (state.isMarkdownNote) {
                            Button(
                                onClick = {
                                    val title = context.getString(R.string.ai_summary)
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
                                },
                                colors = ButtonDefaults.buttonColors(containerColor = ink.accent, contentColor = ink.onAccent),
                                modifier = Modifier.testTag("aiInsert"),
                            ) { Text(stringResource(R.string.ai_insert)) }
                        }
                    }
                    state.stage == SummaryStage.Idle || state.stage == SummaryStage.Done -> {
                        Spacer(Modifier.weight(1f))
                        Button(
                            onClick = { scope.launch { state.start() } },
                            enabled = state.config.engine != EngineKind.Off,
                            colors = ButtonDefaults.buttonColors(containerColor = ink.accent, contentColor = ink.onAccent),
                        ) { Text(stringResource(R.string.ai_summarize)) }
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
    val scope = rememberCoroutineScope()
    val list = rememberLazyListState()
    val showRefs = remember { runCatching { state.service.settings.showSourceRefs }.getOrDefault(true) }
    LaunchedEffect(state.entries.size) {
        if (state.entries.isNotEmpty()) list.animateScrollToItem(state.entries.lastIndex)
    }
    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = ink.surfaceRaised,
        modifier = Modifier.testTag("aiAskSheet"),
    ) {
        Column(Modifier.fillMaxWidth().padding(horizontal = Spacing.s4)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(stringResource(R.string.ai_ask), style = MaterialTheme.typography.headlineSmall, color = ink.onSurface, modifier = Modifier.weight(1f))
                TextButton(onClick = state::newChat) { Text(stringResource(R.string.ai_new_chat)) }
                TextButton(
                    onClick = {
                        scope.launch {
                            state.savedPath = runCatching { state.save(context.getString(R.string.ai_not_in_notes)) }
                                .onFailure { state.error = it }
                                .getOrNull()
                        }
                    },
                    enabled = state.entries.isNotEmpty(),
                ) { Text(stringResource(R.string.ai_save_as_note)) }
            }
            SingleChoiceSegmentedButtonRow(Modifier.fillMaxWidth().padding(vertical = Spacing.s2)) {
                state.scopes.forEachIndexed { i, s ->
                    SegmentedButton(
                        selected = state.scope == s,
                        onClick = { state.scope = s },
                        shape = SegmentedButtonDefaults.itemShape(i, state.scopes.size),
                        modifier = Modifier.testTag("aiScope-${s.name}"),
                    ) { Text(scopeTitle(s), maxLines = 1) }
                }
            }
            AiEngineChip(null, state.config)
            LazyColumn(
                state = list,
                verticalArrangement = Arrangement.spacedBy(Spacing.s6),
                modifier = Modifier.fillMaxWidth().heightIn(min = 120.dp, max = 520.dp).padding(vertical = Spacing.s3),
            ) {
                if (state.config.engine == EngineKind.Off) {
                    item { AiBanner(BannerTone.Info, stringResource(R.string.ai_is_off)) }
                } else if (state.entries.isEmpty()) {
                    item { Text(stringResource(R.string.ai_ask_intro), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted) }
                }
                items(state.notices) { n -> noticeText(n, false)?.let { t -> AiBanner(BannerTone.Info, t) } }
                itemsIndexed(state.entries) { _, entry ->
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
                                contentDescription = stringResource(if (entry.external) R.string.ai_answered_external else R.string.ai_answered_local),
                                tint = if (entry.external) ink.accent else ink.onSurfaceMuted,
                                modifier = Modifier.size(20.dp),
                            )
                            Column(Modifier.weight(1f)) {
                                val outcome = entry.outcome
                                when {
                                    entry.error != null -> AiBanner(BannerTone.Danger, aiFailureText(context, entry.error))
                                    outcome != null && outcome.notFound -> Text(stringResource(R.string.ai_not_in_notes), color = ink.onSurfaceMuted)
                                    outcome != null -> AiAnswer(outcome, showRefs, onOpen)
                                    entry.streamed.isNotEmpty() -> Text(entry.streamed, color = ink.onSurface)
                                    entry.running -> CircularProgressIndicator(Modifier.size(20.dp), strokeWidth = 2.dp, color = ink.accent)
                                }
                            }
                        }
                    }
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
                OutlinedTextField(
                    value = state.question,
                    onValueChange = { state.question = it },
                    placeholder = { Text(stringResource(R.string.ai_ask_question)) },
                    maxLines = 4,
                    modifier = Modifier.weight(1f).testTag("aiQuestion"),
                )
                if (state.busy) {
                    OutlinedButton(onClick = state::stop) { Text(stringResource(R.string.ai_stop)) }
                } else {
                    Button(
                        onClick = { scope.launch { state.ask() } },
                        enabled = state.question.isNotBlank() && state.config.engine != EngineKind.Off,
                        colors = ButtonDefaults.buttonColors(containerColor = ink.accent, contentColor = ink.onAccent),
                        modifier = Modifier.heightIn(min = Size.hitTarget).testTag("aiAskSend"),
                    ) { Text(stringResource(R.string.ai_ask)) }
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
