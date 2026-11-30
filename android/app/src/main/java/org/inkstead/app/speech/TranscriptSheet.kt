// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.speech

import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.distinctUntilChanged
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Intent
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.IconButtonDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.FileProvider
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.audio.AudioPlayer
import org.inkstead.app.audio.AudioTime
import org.inkstead.app.audio.AudioTimeline
import org.inkstead.app.audio.Recording
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkBottomSheet
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.ReadingFont
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.Json
import org.inkstead.app.ink.PageChange
import org.inkstead.app.ink.Selection
import org.inkstead.app.ui.SettingsRequests
import java.io.File
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkIconButton
import org.inkstead.inkdesign.InkTextField
import org.inkstead.inkdesign.TranscriptTokens

/**
 * The transcript of a notebook's recording (AUD-08 to AUD-11, flow 5): a 420 dp panel beside the
 * page on a tablet ([TranscriptPanel]) and a sheet over it on a phone ([TranscriptSheet]). It
 * follows playback (the paragraph being spoken is raised, the word on the accent), a tap on a
 * word plays from it, speakers are named from the chips at the top, a word held down edits its
 * cue or gives it to a speaker, and the text can be searched and shared. With ink lassoed it
 * marks the passages spoken while that ink was written and inserts, copies or plays them.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun TranscriptSheet(
    controller: EditorController,
    lib: SpeechLibrary,
    recording: Recording,
    onPlayFrom: (Long) -> Unit,
    onDismiss: () -> Unit,
    show: (String) -> Unit,
    selection: Selection? = controller.state.selection,
    /** The notebook's recordings for the recording chip, and what picking one does (flow 5). */
    recordings: List<Recording> = emptyList(),
    onPick: ((Recording) -> Unit)? = null,
) {
    val sheet = rememberModalBottomSheetState(skipPartiallyExpanded = false)
    InkBottomSheet(onDismissRequest = onDismiss, sheetState = sheet, modifier = Modifier.testTag("transcriptSheet")) {
        Column(Modifier.heightIn(max = 640.dp)) {
            TranscriptBody(controller, lib, recording, selection, onPlayFrom, onDismiss, show, panel = false, recordings = recordings, onPick = onPick)
        }
    }
}

/** The transcript beside the page on a tablet (flow 5, Transcript A1): [modifier] gives its width. */
@Composable
fun TranscriptPanel(
    controller: EditorController,
    lib: SpeechLibrary,
    recording: Recording,
    selection: Selection?,
    onPlayFrom: (Long) -> Unit,
    onDismiss: () -> Unit,
    show: (String) -> Unit,
    modifier: Modifier = Modifier,
    recordings: List<Recording> = emptyList(),
    onPick: ((Recording) -> Unit)? = null,
    /** Flow 5 R3: the player, in the panel's foot while the panel lies over the page. */
    foot: (@Composable () -> Unit)? = null,
) {
    val ink = LocalInkColors.current
    Column(modifier.fillMaxHeight().background(ink.surface).testTag("transcriptPanel")) {
        TranscriptBody(controller, lib, recording, selection, onPlayFrom, onDismiss, show, panel = true, recordings = recordings, onPick = onPick)
        foot?.invoke()
    }
}

/** The speaker colors in order: the accent, then the warning hue (the prototype's brown), then the rest. */
@Composable
private fun speakerColor(index: Int): Color {
    val ink = LocalInkColors.current
    return when (index % 4) {
        0 -> ink.accent
        1 -> ink.warning
        2 -> ink.success
        else -> ink.danger
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun ColumnScope.TranscriptBody(
    controller: EditorController,
    lib: SpeechLibrary,
    recording: Recording,
    selection: Selection?,
    onPlayFrom: (Long) -> Unit,
    onDismiss: () -> Unit,
    show: (String) -> Unit,
    panel: Boolean,
    recordings: List<Recording> = emptyList(),
    onPick: ((Recording) -> Unit)? = null,
) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    val scope = rememberCoroutineScope()
    val settings = remember { SpeechPrefs(context).load() }
    val audio = remember(recording.id, controller.notebookPath) { audioLibraryPath(controller.notebookPath, recording) }
    // The models by id, so the subline names the model as Settings does ("English, standard"), not by its file id.
    var models by remember { mutableStateOf<Map<String, SpeechModel>>(emptyMap()) }
    LaunchedEffect(lib) {
        models = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
            runCatching { lib.speechModels(deviceRamMb(context)) }.getOrDefault(emptyList())
        }.associateBy { it.id }
    }
    val revision by SpeechQueue.revision.collectAsState()
    val heldBack by SpeechQueue.heldBack.collectAsState()
    // Phase 5 (late frames): which recording plays, without the position; the word being said comes from nowWord below.
    val player by org.inkstead.app.audio.PlayerReaders.state(0)
    var transcript by remember { mutableStateOf<Transcript?>(null) }
    var job by remember { mutableStateOf<SpeechJob?>(null) }
    var query by remember { mutableStateOf("") }
    var hits by remember { mutableStateOf<Set<Int>>(emptySet()) }
    // The matches in order, and which one is shown ("1 of 3", flow 5).
    var matches by remember { mutableStateOf<List<TranscriptMatch>>(emptyList()) }
    var matchAt by remember { mutableStateOf(0) }
    var editing by remember { mutableStateOf<TranscriptCue?>(null) }
    var naming by remember { mutableStateOf<TranscriptSpeaker?>(null) }
    var cueMenu by remember { mutableStateOf<TranscriptCue?>(null) }
    var exportMenu by remember { mutableStateOf(false) }
    var speakerLabels by remember { mutableStateOf(false) }
    LaunchedEffect(lib) { speakerLabels = withContext(Dispatchers.IO) { runCatching { lib.speakerLabelsAvailable }.getOrDefault(false) } }

    suspend fun reload() {
        val (t, j) = withContext(Dispatchers.IO) {
            runCatching { lib.transcript(audio, settings.pauseMs) }.getOrNull() to runCatching { lib.speechJobFor(audio) }.getOrNull()
        }
        transcript = t
        job = j
    }
    LaunchedEffect(audio, revision) { reload() }
    var wasRunning by remember { mutableStateOf(false) }
    LaunchedEffect(job?.state) {
        // A running job writes the transcript as it goes.
        if (job?.state == SpeechJobState.Running) wasRunning = true
        while (job?.state == SpeechJobState.Running) {
            delay(2_000)
            reload()
        }
        if (wasRunning && job?.state != SpeechJobState.Running && transcript?.complete == true) {
            wasRunning = false
            show(uiResources.getString(R.string.transcript_ready))
        }
    }
    LaunchedEffect(query) {
        matches = if (query.isBlank()) emptyList() else withContext(Dispatchers.IO) {
            runCatching { lib.searchTranscript(audio, query) }.getOrDefault(emptyList())
        }
        matchAt = 0
        matches.firstOrNull()?.let { onPlayFrom(it.atMs) }
        hits = matches.map { it.cue }.toSet()
    }

    fun update(block: SpeechLibrary.() -> Transcript, done: (Transcript) -> Unit = {}) {
        scope.launch {
            withContext(Dispatchers.IO) { runCatching { lib.block() } }
                .onSuccess { transcript = it; done(it) }
                .onFailure { show(it.message ?: uiResources.getString(R.string.toast_action_failed)) }
        }
    }

    fun insert(text: String, fromMs: Long, toMs: Long) {
        val page = controller.canvasPage ?: return show(uiResources.getString(R.string.transcript_no_canvas))
        val x = controller.state.currentPage.width / 2 - 160f
        val json = Json.write(
            linkedMapOf(
                "type" to "text", "x" to x, "y" to 80f, "w" to 320f, "h" to null, "rot" to 0, "md" to text,
                "style" to linkedMapOf("font" to "system", "size" to 14, "color" to "#1A1A1AFF", "align" to "start", "dir" to "auto"),
                "source" to linkedMapOf("rec" to recording.id, "fromMs" to fromMs, "toMs" to toMs),
            ),
        )
        runCatching { page.addObject(json) }
            .onSuccess { controller.applyChange(PageChange(emptyList(), emptyList(), addedObjects = listOf(it))); show(uiResources.getString(R.string.transcript_inserted)) }
            .onFailure { show(it.message ?: uiResources.getString(R.string.toast_action_failed)) }
    }

    fun queue(again: Boolean) = SpeechQueue.queue(audio, settings.jobOptions(again = again), user = true)

    // Change language or model (flow 5): the choice is for this transcript only; Settings keeps its own.
    var changing by remember { mutableStateOf(false) }
    if (changing) {
        RetranscribeDialog(
            language = settings.language,
            model = settings.model,
            models = models.values.filter { it.installed },
            onDismiss = { changing = false },
        ) { lang, model ->
            changing = false
            SpeechQueue.queue(audio, settings.copy(model = model).jobOptions(again = true, lang = lang), user = true)
        }
    }

    val t = transcript
    val running = job?.state in setOf(SpeechJobState.Queued, SpeechJobState.Running, SpeechJobState.Paused)
    val percent = job?.takeIf { running && it.durationMs > 0 }?.let { ((it.doneMs * 100) / it.durationMs).toInt().coerceIn(0, 100) }
        ?: t?.takeIf { !it.complete && it.durationMs > 0 }?.let { ((it.doneMs * 100) / it.durationMs).toInt().coerceIn(0, 99) }

    // Header: "Transcript", where and how it was made, then search, share and close.
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(2.dp),
        modifier = Modifier.fillMaxWidth().heightIn(min = 56.dp).padding(start = 18.dp, end = 6.dp, top = 6.dp, bottom = 6.dp),
    ) {
        Column(Modifier.weight(1f)) {
            Text(
                stringResource(R.string.transcript_title),
                style = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.SemiBold),
                color = ink.onSurface,
                modifier = Modifier.semantics { heading() },
            )
            val sub = when {
                running && percent != null -> stringResource(R.string.transcript_still, percent)
                // "On this tablet · English, standard" (flow 5).
                t != null -> buildList {
                    add(stringResource(if (phoneScreen()) R.string.transcript_on_phone else R.string.transcript_on_tablet))
                    if (t.model.isNotEmpty()) add(models[t.model]?.let { tierLabel(it) } ?: t.model)
                    add(languageName(t.lang))
                }.joinToString(" · ")
                else -> recording.title
            }
            Text(sub, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted, maxLines = 2)
        }
        // Flow 5: one "Transcript options" menu: Copy text, Export (the four formats), Transcribe again, Identify speakers.
        if (t != null) {
            var formats by remember { mutableStateOf(false) }
            Box {
                InkIconButton(painterResource(R.drawable.ic_more), stringResource(R.string.transcript_options), { exportMenu = true }, modifier = Modifier.testTag("transcriptOptions"), tint = ink.onSurface)
                InkDropdownMenu(expanded = exportMenu, onDismissRequest = { exportMenu = false }) {
                    if (t.cues.isNotEmpty()) {
                        DropdownMenuItem(text = { Text(stringResource(R.string.transcript_copy_text)) }, onClick = {
                            exportMenu = false
                            val parts = SpeechLogic.paragraphs(t.cues)
                            clipboardText(context, parts.joinToString("\n\n") { r -> r.joinToString(" ") { i -> t.cues[i].text.trim() } })
                            show(context.resources.getQuantityString(R.plurals.transcript_copied, parts.size, parts.size))
                        })
                    }
                    DropdownMenuItem(
                        text = {
                            Column {
                                Text(stringResource(R.string.transcript_export_menu))
                                Text(stringResource(R.string.transcript_export_formats), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                            }
                        },
                        onClick = { exportMenu = false; formats = true },
                        modifier = Modifier.testTag("transcriptExport"),
                    )
                    androidx.compose.material3.HorizontalDivider(color = ink.outline)
                    DropdownMenuItem(text = { Text(stringResource(R.string.voice_transcribe_again)) }, onClick = { exportMenu = false; queue(again = true) })
                    // Owner-kept rows (flow 5, `5:transcript`): again with another language or model.
                    DropdownMenuItem(
                        text = { Text(stringResource(R.string.transcript_change_language_model)) },
                        onClick = { exportMenu = false; changing = true },
                        modifier = Modifier.testTag("transcriptChange"),
                    )
                    if (speakerLabels) {
                        DropdownMenuItem(
                            text = { Text(stringResource(R.string.speech_set_speakers)) },
                            onClick = {
                                exportMenu = false
                                SpeechQueue.queue(audio, settings.jobOptions(speakersOnly = true), user = true)
                            },
                            modifier = Modifier.testTag("transcriptSpeakers"),
                        )
                    }
                }
                InkDropdownMenu(expanded = formats, onDismissRequest = { formats = false }) {
                    TranscriptFormat.entries.forEach { f ->
                        DropdownMenuItem(text = { Text(formatLabel(f)) }, onClick = {
                            formats = false
                            scope.launch {
                                val file = withContext(Dispatchers.IO) {
                                    runCatching {
                                        val dir = File(context.cacheDir, "export").apply { mkdirs() }
                                        File(dir, SpeechLogic.exportName(recording.title, f)).apply { writeText(lib.exportTranscript(audio, f, settings.pauseMs)) }
                                    }.getOrNull()
                                } ?: return@launch show(uiResources.getString(R.string.toast_action_failed))
                                val uri = FileProvider.getUriForFile(context, context.packageName + ".files", file)
                                val send = Intent(Intent.ACTION_SEND).setType(f.mime).putExtra(Intent.EXTRA_STREAM, uri).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                context.startActivity(Intent.createChooser(send, null))
                            }
                        })
                    }
                }
            }
        }
        InkIconButton(painterResource(R.drawable.ic_close), stringResource(R.string.transcript_close), onDismiss, modifier = Modifier.testTag("closeTranscript"), tint = ink.onSurface)
    }
    HorizontalDivider(color = ink.outline)

    // "Recording 3" (Choose recording): the notebook's recordings with their state (flow 5).
    if (onPick != null && recordings.size > 1) {
        var pick by remember { mutableStateOf(false) }
        Box(Modifier.padding(start = 16.dp, top = Spacing.s2)) {
            org.inkstead.inkdesign.InkFilterChip(
                recording.title,
                false,
                { pick = true },
                modifier = Modifier.heightIn(min = 48.dp).semantics { contentDescription = uiResources.getString(R.string.transcript_choose_recording) + ", " + recording.title }.testTag("transcriptRecording"),
            )
            InkDropdownMenu(expanded = pick, onDismissRequest = { pick = false }) {
                recordings.forEach { r ->
                    DropdownMenuItem(
                        text = {
                            Column {
                                Text(r.title, maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
                                Text(
                                    recordingDay(r) + " · " + stringResource(if (r.transcript != null) R.string.transcript_state_ready else R.string.transcript_state_none),
                                    style = MaterialTheme.typography.bodySmall,
                                    color = ink.onSurfaceMuted,
                                )
                            }
                        },
                        trailingIcon = { if (r.id == recording.id) Icon(painterResource(R.drawable.ic_check), contentDescription = null) },
                        onClick = {
                            pick = false
                            onPick(r)
                        },
                    )
                }
            }
        }
    }

    Status(job, t, percent, heldBack, onTranscribe = { queue(again = it) }, onStop = { j -> SpeechQueue.cancel(j) })

    // The search field stays under the head while there are passages (flow 5).
    if (t != null && t.cues.isNotEmpty()) {
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth().padding(start = 16.dp, end = 8.dp, top = Spacing.s2, bottom = Spacing.s2)) {
            org.inkstead.inkdesign.InkSearchField(
                query,
                { query = it },
                stringResource(R.string.transcript_search),
                stringResource(R.string.clear_search),
                modifier = Modifier.weight(1f),
                fieldModifier = Modifier.testTag("transcriptSearch"),
            )
            if (matches.isNotEmpty()) {
                fun go(step: Int) {
                    matchAt = (matchAt + step).mod(matches.size)
                    onPlayFrom(matches[matchAt].atMs)
                }
                Text(
                    stringResource(R.string.find_position, matchAt + 1, matches.size),
                    style = MaterialTheme.typography.labelLarge,
                    color = ink.onSurfaceMuted,
                    modifier = Modifier.padding(horizontal = Spacing.s2).testTag("transcriptSearchCount"),
                )
                InkIconButton(painterResource(R.drawable.ic_chevron_up), stringResource(R.string.find_previous), { go(-1) }, tint = ink.onSurface)
                InkIconButton(painterResource(R.drawable.ic_chevron_down), stringResource(R.string.find_next), { go(1) }, tint = ink.onSurface)
            }
        }
    }

    // Speakers: a filter chip each with how many passages are theirs ("Dr. Lewis 14"); a tap names it (flow 5).
    if (t != null && t.speakers.isNotEmpty()) {
        val counts = remember(t) {
            SpeechLogic.paragraphs(t.cues).groupingBy { r -> t.cues[r.first].speaker }.eachCount()
        }
        Row(
            horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
            modifier = Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).padding(start = 18.dp, end = 18.dp, top = 6.dp, bottom = 2.dp),
        ) {
            t.speakers.forEach { sp ->
                org.inkstead.inkdesign.InkFilterChip(
                    sp.name,
                    naming == sp,
                    { naming = sp },
                    count = counts[sp.key]?.toString(),
                    modifier = Modifier.heightIn(min = 48.dp).testTag("speakerChip"),
                )
            }
        }
    }

    // The lasso's stretch (AUD-11 point 4).
    val range = remember(selection, recording.id) {
        selection?.let { s -> runCatching { SpeechBridge.support?.page(controller.pageHandle)?.transcriptRange(s.ids + s.objects, recording.id) }.getOrNull() }
    }

    if (t != null && t.cues.isNotEmpty()) {
        val paragraphs = remember(t) { SpeechLogic.paragraphs(t.cues) }
        val playing = player?.recording?.id == recording.id
        // The word being said, which changes a few times a second, not with every position tick.
        val cues by androidx.compose.runtime.rememberUpdatedState(t.cues)
        val nowWord by remember(recording.id) {
            AudioPlayer.state
                .map { s -> s?.takeIf { it.recording.id == recording.id }?.positionMs?.let { SpeechLogic.position(cues, it) } }
                .distinctUntilChanged()
        }.collectAsState(null)
        val now = if (playing) nowWord else null
        val nowCue = now?.first
        val nowPara = nowCue?.let { c -> paragraphs.indexOfFirst { c in it } }?.takeIf { it >= 0 }
        val selected = range?.let { r -> SpeechLogic.passagesIn(t.cues, paragraphs, r) }.orEmpty()
        val list = rememberLazyListState()
        val focus = selected.firstOrNull() ?: nowPara
        LaunchedEffect(focus) { focus?.let { list.animateScrollToItem((it - 1).coerceAtLeast(0)) } }
        val speakerIndex = t.speakers.withIndex().associate { (i, sp) -> sp.key to i }
        LazyColumn(state = list, modifier = Modifier.weight(1f).fillMaxWidth(), contentPadding = androidx.compose.foundation.layout.PaddingValues(start = 12.dp, end = 12.dp, top = 6.dp, bottom = 24.dp)) {
            itemsIndexed(paragraphs, key = { _, r -> r.first }) { p, r ->
                val first = t.cues[r.first]
                Paragraph(
                    cues = t.cues,
                    range = r,
                    speaker = first.speakerName,
                    speakerColor = first.speaker?.let { speakerIndex[it] }?.let { speakerColor(it) } ?: ink.accent,
                    time = AudioTime.format(first.startMs),
                    otherLang = first.lang?.takeIf { it != t.lang },
                    current = p == nowPara,
                    future = nowPara != null && p > nowPara,
                    inSelection = p in selected,
                    hit = r.any { it in hits },
                    now = now?.takeIf { it.first in r },
                    onSeek = onPlayFrom,
                    onCueMenu = { cueMenu = it },
                    menuCue = cueMenu?.takeIf { it.index in r },
                    editingCue = editing?.takeIf { it.index in r },
                    onSaveEdit = { text ->
                        val cue = editing
                        editing = null
                        if (cue != null) update({ editTranscriptCue(audio, cue.index, text, settings.pauseMs) })
                    },
                    onCancelEdit = { editing = null },
                    marks = AudioTimeline.marksBetween(
                        recording,
                        if (p == 0) 0 else first.startMs,
                        paragraphs.getOrNull(p + 1)?.let { t.cues[it.first].startMs } ?: Long.MAX_VALUE,
                    ).map { (n, e) -> n to e.atMs },
                    menu = {
                        val cue = cueMenu
                        if (cue != null) InkDropdownMenu(expanded = true, onDismissRequest = { cueMenu = null }) {
                            // Flow 5: Copy text, Insert as text box, Edit cue, then the speakers by name (the current one ticked).
                            DropdownMenuItem(text = { Text(stringResource(R.string.voice_copy)) }, onClick = {
                                cueMenu = null
                                clipboardText(context, cue.text)
                            })
                            DropdownMenuItem(text = { Text(stringResource(R.string.transcript_insert)) }, onClick = { cueMenu = null; insert(cue.text, cue.startMs, cue.endMs) })
                            DropdownMenuItem(text = { Text(stringResource(R.string.voice_edit)) }, onClick = { cueMenu = null; editing = cue })
                            if (t.speakers.isNotEmpty()) androidx.compose.material3.HorizontalDivider(color = ink.outline)
                            t.speakers.forEach { sp ->
                                DropdownMenuItem(
                                    text = { Text(sp.name) },
                                    trailingIcon = { if (t.cues.getOrNull(cue.index)?.speaker == sp.key) Icon(painterResource(R.drawable.ic_check), contentDescription = null) },
                                    onClick = {
                                    cueMenu = null
                                    update({ assignTranscriptSpeaker(audio, cue.index, sp.key, settings.pauseMs) })
                                },
                                )
                            }
                            DropdownMenuItem(text = { Text(stringResource(R.string.transcript_new_speaker)) }, onClick = {
                                cueMenu = null
                                update({ assignTranscriptSpeaker(audio, cue.index, "", settings.pauseMs) })
                            })
                        }
                    },
                )
            }
            if (!t.complete) {
                item(key = "pending") { Pending() }
            }
        }
        if (range != null) {
            SelectionFooter(
                passages = selected.size,
                onInsert = {
                    val words = SpeechLogic.wordsBetween(t.cues, range.first, range.last).joinToString(" ") { it.text }
                    if (words.isNotEmpty()) insert(words, range.first, range.last) else show(uiResources.getString(R.string.transcript_nothing_said))
                },
                onCopy = {
                    val text = selected.joinToString("\n\n") { p -> paragraphs[p].joinToString(" ") { t.cues[it].text } }
                    context.getSystemService(ClipboardManager::class.java)?.setPrimaryClip(ClipData.newPlainText(recording.title, text))
                    show(context.resources.getQuantityString(R.plurals.transcript_copied, selected.size, selected.size))
                },
                onPlay = { onPlayFrom(selected.firstOrNull()?.let { t.cues[paragraphs[it].first].startMs } ?: range.first) },
            )
        }
    } else if (range != null) {
        Spacer(Modifier.weight(1f))
        SelectionFooter(passages = 0, onInsert = null, onCopy = null, onPlay = { onPlayFrom(range.first) })
    } else {
        Spacer(Modifier.weight(1f))
    }

    naming?.let { sp ->
        val parts = t?.let { tr -> SpeechLogic.paragraphs(tr.cues).count { r -> tr.cues[r.first].speaker == sp.key } } ?: 0
        NameSpeakerDialog(sp, parts, onDismiss = { naming = null }) { name ->
            naming = null
            update({ renameTranscriptSpeaker(audio, sp.key, name, settings.pauseMs) }) {
                show(context.resources.getQuantityString(R.plurals.transcript_renamed, parts, parts))
            }
        }
    }
}

/** One paragraph: the speaker's dot and name, its time, then its words in the reading face. */
@OptIn(ExperimentalLayoutApi::class, ExperimentalFoundationApi::class)
@Composable
private fun Paragraph(
    cues: List<TranscriptCue>,
    range: IntRange,
    speaker: String?,
    speakerColor: Color,
    time: String,
    otherLang: String?,
    current: Boolean,
    future: Boolean,
    inSelection: Boolean,
    hit: Boolean,
    /** The cue and word being said, when they are in this paragraph. */
    now: Pair<Int, Int>?,
    onSeek: (Long) -> Unit,
    onCueMenu: (TranscriptCue) -> Unit,
    menuCue: TranscriptCue?,
    menu: @Composable () -> Unit,
    /** The marked moments said in this paragraph, numbered as on the waveform (flow 5). */
    marks: List<Pair<Int, Long>> = emptyList(),
    /** The cue being edited in place (flow 5: the passage becomes a field with Cancel and Save). */
    editingCue: TranscriptCue? = null,
    onSaveEdit: (String) -> Unit = {},
    onCancelEdit: () -> Unit = {},
) {
    val ink = LocalInkColors.current
    val rtlUi = LocalLayoutDirection.current == LayoutDirection.Rtl
    val shape = RoundedCornerShape(12.dp)
    val accent = ink.accent
    Column(
        Modifier
            .fillMaxWidth()
            .padding(bottom = 4.dp)
            .clip(shape)
            .background(
                when {
                    inSelection -> ink.accentContainer
                    hit -> ink.warningContainer
                    current -> TranscriptTokens.current(ink)
                    else -> Color.Transparent
                },
            )
            .then(if (current && !inSelection) Modifier.border(1.dp, ink.accentContainer, shape) else Modifier)
            .then(
                if (inSelection) {
                    Modifier.drawBehind {
                        val x = if (rtlUi) size.width - 1.5.dp.toPx() else 1.5.dp.toPx()
                        drawLine(accent, Offset(x, 0f), Offset(x, size.height), strokeWidth = 3.dp.toPx())
                    }
                } else {
                    Modifier
                },
            )
            .clickable(role = Role.Button) { onSeek(cues[range.first].startMs) }
            .padding(horizontal = 12.dp, vertical = 10.dp)
            .testTag("transcriptParagraph"),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.padding(bottom = 4.dp)) {
            if (speaker != null) {
                Box(Modifier.size(8.dp).clip(CircleShape).background(speakerColor))
                Text(speaker, style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.SemiBold), color = speakerColor, maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
            }
            if (otherLang != null) Text(languageName(otherLang), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted)
            for ((n, at) in marks) {
                val spoken = stringResource(R.string.audio_mark_at, n, AudioTime.format(at))
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(3.dp),
                    modifier = Modifier
                        .clip(RoundedCornerShape(7.dp))
                        .background(ink.dangerContainer)
                        .clickable(role = Role.Button) { onSeek(at) }
                        .semantics(mergeDescendants = true) { contentDescription = spoken }
                        .padding(start = 4.dp, end = 6.dp, top = 1.dp, bottom = 1.dp)
                        .testTag("transcriptMark-$n"),
                ) {
                    Icon(painterResource(R.drawable.ic_flag), contentDescription = null, tint = ink.danger, modifier = Modifier.size(12.dp))
                    Text(n.toString(), style = MaterialTheme.typography.labelSmall.copy(fontWeight = FontWeight.Bold), color = ink.danger)
                }
            }
            Spacer(Modifier.weight(1f))
            Text(time, style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted)
        }
        if (editingCue != null) {
            var text by remember(editingCue.index) { mutableStateOf(editingCue.text) }
            Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                InkTextField(
                    text,
                    { text = it },
                    stringResource(R.string.transcript_edit_cue),
                    showLabel = false,
                    lines = 3,
                    modifier = Modifier.fillMaxWidth().testTag("transcriptEditField"),
                )
                Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                    InkButton(stringResource(R.string.cancel), onCancelEdit, style = InkButtonStyle.Quiet)
                    InkButton(stringResource(R.string.voice_save), { onSaveEdit(text.trim()) }, enabled = text.isNotBlank(), modifier = Modifier.testTag("transcriptEditSave"))
                }
            }
            return@Column
        }
        Box {
            val rtl = SpeechLogic.isRtl(cues[range.first].text)
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                FlowRow(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    for (c in range) {
                        cues[c].words.forEachIndexed { w, word ->
                            val here = now?.first == c && now.second == w
                            Text(
                                word.text,
                                style = MaterialTheme.typography.bodyLarge.copy(
                                    fontFamily = ReadingFont,
                                    fontSize = 16.sp,
                                    lineHeight = 26.sp,
                                    textDecoration = if (word.lowConfidence && !here) TextDecoration.Underline else null,
                                ),
                                color = when {
                                    here -> ink.onAccent
                                    future -> ink.onSurfaceMuted
                                    else -> ink.onSurface
                                },
                                modifier = Modifier
                                    .clip(RoundedCornerShape(5.dp))
                                    .background(if (here) ink.accent else Color.Transparent)
                                    .combinedClickable(role = Role.Button, onClick = { onSeek(word.atMs) }, onLongClick = { onCueMenu(cues[c]) })
                                    .padding(horizontal = if (here) 3.dp else 0.dp),
                            )
                        }
                    }
                }
            }
            if (menuCue != null) menu()
        }
    }
}

/** What is not transcribed yet: two grey lines. */
@Composable
private fun Pending() {
    val ink = LocalInkColors.current
    Column(Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 10.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Box(Modifier.fillMaxWidth(0.92f).height(13.dp).clip(RoundedCornerShape(7.dp)).background(ink.surfaceSunken))
        Box(Modifier.fillMaxWidth(0.64f).height(13.dp).clip(RoundedCornerShape(7.dp)).background(ink.surfaceSunken))
    }
}

/** Under the paragraphs while ink is lassoed: what was said, Insert as text box, Copy and Play. */
@Composable
private fun SelectionFooter(passages: Int, onInsert: (() -> Unit)?, onCopy: (() -> Unit)?, onPlay: () -> Unit) {
    val ink = LocalInkColors.current
    HorizontalDivider(color = ink.outline)
    Column(Modifier.fillMaxWidth().background(ink.surfaceRaised).padding(start = 16.dp, end = 16.dp, top = 12.dp, bottom = 16.dp).testTag("transcriptSelection")) {
        Text(
            if (passages > 0) pluralStringResource(R.plurals.transcript_passages, passages, passages) else stringResource(R.string.transcript_nothing_said),
            style = MaterialTheme.typography.bodySmall,
            color = ink.onSurfaceMuted,
            modifier = Modifier.padding(bottom = 10.dp),
        )
        androidx.compose.foundation.layout.FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            if (onInsert != null) {
                InkButton(stringResource(R.string.transcript_insert), onInsert, icon = painterResource(R.drawable.ic_text), modifier = Modifier.heightIn(min = 38.dp).testTag("transcriptInsert"))
            }
            if (onCopy != null) {
                InkButton(stringResource(R.string.transcript_copy), onCopy, style = InkButtonStyle.Secondary, icon = painterResource(R.drawable.ic_copy), modifier = Modifier.heightIn(min = 38.dp))
            }
            InkButton(stringResource(R.string.transcript_play), onPlay, style = InkButtonStyle.Secondary, icon = painterResource(R.drawable.ic_play), modifier = Modifier.heightIn(min = 38.dp))
        }
    }
}

@Composable
private fun Status(job: SpeechJob?, transcript: Transcript?, percent: Int?, heldBack: Boolean, onTranscribe: (again: Boolean) -> Unit, onStop: (SpeechJob) -> Unit) {
    val ink = LocalInkColors.current
    val card = Modifier.fillMaxWidth().padding(start = 16.dp, end = 16.dp, top = 12.dp, bottom = 2.dp).clip(RoundedCornerShape(14.dp))
    when {
        job != null && job.state in setOf(SpeechJobState.Queued, SpeechJobState.Running, SpeechJobState.Paused) -> Column(
            card.background(TranscriptTokens.card(ink)).padding(horizontal = 14.dp, vertical = 12.dp).testTag("transcribingCard"),
        ) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.padding(bottom = 10.dp)) {
                Icon(painterResource(R.drawable.ic_waveform), contentDescription = null, tint = ink.accent, modifier = Modifier.size(18.dp))
                // Flow 5: "Still transcribing, 62% ready" with where it is made.
                Text(
                    when {
                        job.state == SpeechJobState.Paused -> stringResource(R.string.transcript_paused)
                        percent != null -> stringResource(R.string.transcript_still, percent)
                        else -> stringResource(R.string.transcript_transcribing_here)
                    },
                    style = MaterialTheme.typography.bodyMedium.copy(fontWeight = FontWeight.SemiBold),
                    color = ink.onAccentContainer,
                    modifier = Modifier.weight(1f),
                )
                Text(stringResource(if (phoneScreen()) R.string.transcript_on_phone else R.string.transcript_on_tablet), style = MaterialTheme.typography.labelMedium, color = ink.onAccentContainer)
            }
            val f = (percent ?: 0) / 100f
            Box(Modifier.fillMaxWidth().height(6.dp).clip(RoundedCornerShape(99.dp)).background(ink.accentContainer)) {
                Box(Modifier.fillMaxWidth(f).height(6.dp).clip(RoundedCornerShape(99.dp)).background(ink.accent))
            }
            Text(
                stringResource(if (heldBack) R.string.transcript_held_back else R.string.transcript_read_ready),
                style = MaterialTheme.typography.bodySmall,
                color = ink.onAccentContainer,
                modifier = Modifier.padding(top = 8.dp),
            )
            InkButton(stringResource(R.string.transcript_stop), { onStop(job) }, style = InkButtonStyle.QuietDanger, modifier = Modifier.padding(top = 2.dp))
        }
        job?.state == SpeechJobState.WaitingModel -> WaitingForModel(card)
        job?.state == SpeechJobState.NoSpeech -> org.inkstead.inkdesign.InkEmptyState(
            title = stringResource(R.string.transcript_no_speech_title),
            text = stringResource(R.string.transcript_no_speech_body),
            primaryLabel = stringResource(R.string.voice_transcribe_again),
            onPrimary = { onTranscribe(true) },
            quietLabel = stringResource(R.string.transcript_change_model),
            onQuiet = { SettingsRequests.open() },
            modifier = Modifier.testTag("transcriptNoSpeech"),
        )
        job != null && job.state == SpeechJobState.Failed -> Column(Modifier.padding(horizontal = 18.dp, vertical = Spacing.s2)) {
            Text(
                job.message.let { m -> if (m.isEmpty()) stringResource(R.string.speech_failed) else stringResource(R.string.speech_failed_reason, SpeechErrors.clean(m)) },
                style = MaterialTheme.typography.bodyMedium,
                color = ink.danger,
            )
            InkButton(stringResource(R.string.voice_transcribe_again), { onTranscribe(true) }, style = InkButtonStyle.Quiet)
        }
        transcript == null -> Column(Modifier.fillMaxWidth()) {
            Text(
                stringResource(R.string.transcript_none_title),
                style = MaterialTheme.typography.titleMedium,
                color = ink.onSurface,
                modifier = Modifier.padding(start = 18.dp, end = 18.dp, top = Spacing.s4),
            )
            Text(stringResource(R.string.transcript_none), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted, modifier = Modifier.padding(horizontal = 18.dp, vertical = Spacing.s2))
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2), modifier = Modifier.padding(horizontal = 18.dp)) {
                InkButton(stringResource(R.string.transcript_transcribe), { onTranscribe(false) }, modifier = Modifier.testTag("transcribe"))
                InkButton(stringResource(R.string.transcript_change_model), { SettingsRequests.open() }, style = InkButtonStyle.Secondary)
            }
        }
        transcript != null && transcript.filtered > 0 -> Text(
            pluralStringResource(R.plurals.transcript_filtered, transcript.filtered, transcript.filtered),
            style = MaterialTheme.typography.bodySmall,
            color = ink.onSurfaceMuted,
            modifier = Modifier.padding(horizontal = 18.dp, vertical = Spacing.s1),
        )
    }
}

/**
 * "Transcription is waiting for a speech model" on the warning container (flow 5, Voice A4): the
 * audio is kept, and Open settings leads to the model list. Shared with the voice notes.
 */
@Composable
fun WaitingForModel(modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Row(
        horizontalArrangement = Arrangement.spacedBy(10.dp),
        modifier = modifier.background(ink.warningContainer).padding(horizontal = 14.dp, vertical = 12.dp).testTag("waitingModel"),
    ) {
        Icon(painterResource(R.drawable.ic_info), contentDescription = null, tint = ink.onSurface, modifier = Modifier.size(18.dp).padding(top = 1.dp))
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(stringResource(R.string.voice_waiting_title), style = MaterialTheme.typography.bodyMedium.copy(fontWeight = FontWeight.SemiBold), color = ink.onSurface)
            Text(stringResource(if (phoneScreen()) R.string.voice_waiting_body_phone else R.string.voice_waiting_body_tablet), style = MaterialTheme.typography.bodySmall, color = ink.onSurface)
            // Flow 5: "Download a model" opens the first-model sheet; without the speech core, Settings.
            val repository = org.inkstead.app.editor.LocalInkRepository.current
            val lib = remember(repository) { repository?.let { r -> runCatching { SpeechBridge.support?.library(r.library) }.getOrNull() } }
            var choose by remember { mutableStateOf(false) }
            InkButton(
                stringResource(R.string.speech_download_model),
                { if (lib != null) choose = true else SettingsRequests.open() },
                modifier = Modifier.padding(top = 6.dp).heightIn(min = 40.dp).testTag("transcriptOpenSettings"),
            )
            InkButton(stringResource(R.string.speech_open_settings), { SettingsRequests.open() }, style = InkButtonStyle.Secondary, modifier = Modifier.heightIn(min = 40.dp))
            if (choose && lib != null) FirstModelSheet(lib, onDismiss = { choose = false })
        }
    }
}

/** "Name this speaker" (flow 5): who it is, a field, Teacher, Me and Guest, and Rename all N. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun NameSpeakerDialog(speaker: TranscriptSpeaker, parts: Int, onDismiss: () -> Unit, onSave: (String) -> Unit) {
    val ink = LocalInkColors.current
    var value by remember { mutableStateOf(speaker.name) }
    InkAlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.transcript_name_speaker)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Text(pluralStringResource(R.plurals.transcript_speaker_parts, parts, speaker.name, parts), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
                InkTextField(value, { value = it }, stringResource(R.string.transcript_speaker_name), modifier = Modifier.fillMaxWidth().testTag("speakerName"))
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    listOf(R.string.transcript_suggest_teacher, R.string.transcript_suggest_me, R.string.transcript_suggest_guest).forEach { id ->
                        val s = stringResource(id)
                        org.inkstead.inkdesign.InkFilterChip(s, value == s, { value = s }, modifier = Modifier.heightIn(min = 48.dp))
                    }
                }
                // R6: the name goes to every cue of this speaker; one cue alone gets a new speaker from its passage menu.
                Text(stringResource(R.string.transcript_rename_all_detail), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
            }
        },
        confirmButton = {
            InkButton(
                pluralStringResource(R.plurals.transcript_rename_all, parts, parts),
                { onSave(value.trim()) },
                enabled = value.isNotBlank(),
                modifier = Modifier.testTag("renameSpeaker"),
            )
        },
        dismissButton = { InkButton(stringResource(R.string.cancel), onDismiss, style = InkButtonStyle.Quiet) },
    )
}

@Composable
private fun formatLabel(f: TranscriptFormat): String = stringResource(
    when (f) {
        TranscriptFormat.Markdown -> R.string.transcript_format_markdown
        TranscriptFormat.Text -> R.string.transcript_format_text
        TranscriptFormat.WebVtt -> R.string.transcript_format_vtt
        TranscriptFormat.Srt -> R.string.transcript_format_srt
    },
)

/** The window is a phone's (the words say "this phone" there, "this tablet" otherwise). */
@Composable
internal fun phoneScreen(): Boolean = androidx.compose.ui.platform.LocalConfiguration.current.screenWidthDp < 600

/** Copies [text] (a passage's words) to the clipboard. */
private fun clipboardText(context: android.content.Context, text: String) {
    val clipboard = context.getSystemService(android.content.ClipboardManager::class.java) ?: return
    clipboard.setPrimaryClip(android.content.ClipData.newPlainText(context.getString(R.string.transcript_title), text))
}

/** "Today", or the day a recording was made ("6 Nov"). */
@Composable
private fun recordingDay(r: Recording): String {
    val day = runCatching { java.time.OffsetDateTime.parse(r.started).atZoneSameInstant(java.time.ZoneId.systemDefault()).toLocalDate() }.getOrNull()
        ?: return ""
    if (day == java.time.LocalDate.now()) return stringResource(R.string.kb_today)
    return java.time.format.DateTimeFormatter.ofPattern(android.text.format.DateFormat.getBestDateTimePattern(androidx.compose.ui.platform.LocalConfiguration.current.locales[0], "dMMM")).format(day)
}

/**
 * Transcribe again with another language or model (owner-kept rows, flow 5, `5:transcript`, `5:voice-retranscribe`):
 * the languages Settings offers and the models on this device, the current ones picked.
 */
@Composable
internal fun RetranscribeDialog(
    language: String,
    model: String,
    models: List<SpeechModel>,
    onDismiss: () -> Unit,
    onGo: (lang: String, model: String) -> Unit,
) {
    var lang by remember { mutableStateOf(language) }
    var chosen by remember { mutableStateOf(model) }
    org.inkstead.app.design.InkAlertDialog(
        onDismissRequest = onDismiss,
        modifier = Modifier.testTag("retranscribe"),
        title = { Text(stringResource(R.string.transcript_change_language_model)) },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState())) {
                Text(stringResource(R.string.transcript_language), style = MaterialTheme.typography.labelLarge, modifier = Modifier.padding(vertical = Spacing.s2))
                SpeechSettings.languages.forEach { code ->
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp).selectable(selected = lang == code, role = Role.RadioButton) { lang = code }.testTag("retranscribeLang-$code"),
                    ) {
                        org.inkstead.inkdesign.InkRadio(selected = lang == code, onClick = null)
                        Text(languageName(code), modifier = Modifier.padding(start = Spacing.s2))
                    }
                }
                if (models.isNotEmpty()) {
                    Text(stringResource(R.string.transcript_model), style = MaterialTheme.typography.labelLarge, modifier = Modifier.padding(vertical = Spacing.s2))
                    models.forEach { m ->
                        val picked = chosen == m.id || (chosen.isEmpty() && m.recommended)
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp).selectable(selected = picked, role = Role.RadioButton) { chosen = m.id }.testTag("retranscribeModel-${m.id}"),
                        ) {
                            org.inkstead.inkdesign.InkRadio(selected = picked, onClick = null)
                            Text(tierLabel(m), modifier = Modifier.padding(start = Spacing.s2))
                        }
                    }
                }
            }
        },
        confirmButton = {
            org.inkstead.inkdesign.InkButton(stringResource(R.string.voice_transcribe_again), { onGo(lang, chosen) }, style = org.inkstead.inkdesign.InkButtonStyle.Quiet, modifier = Modifier.testTag("retranscribeGo"))
        },
        dismissButton = { org.inkstead.inkdesign.InkButton(stringResource(R.string.cancel), onDismiss, style = org.inkstead.inkdesign.InkButtonStyle.Quiet) },
    )
}
