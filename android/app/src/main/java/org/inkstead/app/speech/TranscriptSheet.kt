// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.speech

import android.content.Intent
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.core.content.FileProvider
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.audio.AudioPlayer
import org.inkstead.app.audio.AudioTime
import org.inkstead.app.audio.Recording
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkBottomSheet
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.Json
import org.inkstead.app.ink.PageChange
import org.inkstead.app.ui.SettingsRequests
import java.io.File

/**
 * The transcript of a notebook's recording, as a sheet over the page (AUD-08 to AUD-11): it
 * follows playback, a tap on a word plays from it, a cue can be edited and given to a speaker,
 * speakers renamed, the text searched and shared. With ink lassoed it shows when that ink was
 * written and inserts those words as a text box linked to the stretch.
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
) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val settings = remember { SpeechPrefs(context).load() }
    val audio = remember(recording.id, controller.notebookPath) { audioLibraryPath(controller.notebookPath, recording) }
    val revision by SpeechQueue.revision.collectAsState()
    val heldBack by SpeechQueue.heldBack.collectAsState()
    val player by AudioPlayer.state.collectAsState()
    var transcript by remember { mutableStateOf<Transcript?>(null) }
    var job by remember { mutableStateOf<SpeechJob?>(null) }
    var query by remember { mutableStateOf("") }
    var hits by remember { mutableStateOf<Set<Int>>(emptySet()) }
    var editing by remember { mutableStateOf<TranscriptCue?>(null) }
    var renaming by remember { mutableStateOf<TranscriptSpeaker?>(null) }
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
    LaunchedEffect(job?.state) {
        // A running job writes the transcript as it goes.
        while (job?.state == SpeechJobState.Running) {
            delay(2_000)
            reload()
        }
    }
    LaunchedEffect(query) {
        hits = if (query.isBlank()) emptySet() else withContext(Dispatchers.IO) {
            runCatching { lib.searchTranscript(audio, query) }.getOrDefault(emptyList())
        }.also { list -> list.firstOrNull()?.let { onPlayFrom(it.atMs) } }.map { it.cue }.toSet()
    }

    fun update(block: SpeechLibrary.() -> Transcript) {
        scope.launch {
            withContext(Dispatchers.IO) { runCatching { lib.block() } }
                .onSuccess { transcript = it }
                .onFailure { show(it.message ?: context.getString(R.string.toast_action_failed)) }
        }
    }

    fun insert(text: String, fromMs: Long, toMs: Long) {
        val page = controller.canvasPage ?: return show(context.getString(R.string.transcript_no_canvas))
        val x = controller.state.currentPage.width / 2 - 160f
        val json = Json.write(
            linkedMapOf(
                "type" to "text", "x" to x, "y" to 80f, "w" to 320f, "h" to null, "rot" to 0, "md" to text,
                "style" to linkedMapOf("font" to "system", "size" to 14, "color" to "#1A1A1AFF", "align" to "start", "dir" to "auto"),
                "source" to linkedMapOf("rec" to recording.id, "fromMs" to fromMs, "toMs" to toMs),
            ),
        )
        runCatching { page.addObject(json) }
            .onSuccess { controller.applyChange(PageChange(emptyList(), emptyList(), addedObjects = listOf(it))); show(context.getString(R.string.transcript_inserted)) }
            .onFailure { show(it.message ?: context.getString(R.string.toast_action_failed)) }
    }

    fun queue(again: Boolean) = SpeechQueue.queue(audio, settings.jobOptions(again = again), user = true)

    val sheet = rememberModalBottomSheetState(skipPartiallyExpanded = false)
    InkBottomSheet(onDismissRequest = onDismiss, sheetState = sheet, modifier = Modifier.testTag("transcriptSheet")) {
        Column(Modifier.padding(horizontal = Spacing.s4)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text(stringResource(R.string.transcript_title), style = MaterialTheme.typography.titleMedium, color = ink.onSurface)
                    Text(recording.title, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted, maxLines = 1)
                }
                if (transcript != null) {
                    IconButton(onClick = { exportMenu = true }) {
                        Icon(painterResource(R.drawable.ic_share), contentDescription = stringResource(R.string.transcript_export), tint = ink.onSurface)
                    }
                    InkDropdownMenu(expanded = exportMenu, onDismissRequest = { exportMenu = false }) {
                        TranscriptFormat.entries.forEach { f ->
                            DropdownMenuItem(text = { Text(formatLabel(f)) }, onClick = {
                                exportMenu = false
                                scope.launch {
                                    val file = withContext(Dispatchers.IO) {
                                        runCatching {
                                            val dir = File(context.cacheDir, "export").apply { mkdirs() }
                                            File(dir, SpeechLogic.exportName(recording.title, f)).apply { writeText(lib.exportTranscript(audio, f, settings.pauseMs)) }
                                        }.getOrNull()
                                    } ?: return@launch show(context.getString(R.string.toast_action_failed))
                                    val uri = FileProvider.getUriForFile(context, context.packageName + ".files", file)
                                    val send = Intent(Intent.ACTION_SEND).setType(f.mime).putExtra(Intent.EXTRA_STREAM, uri).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                    context.startActivity(Intent.createChooser(send, null))
                                }
                            })
                        }
                        DropdownMenuItem(text = { Text(stringResource(R.string.voice_transcribe_again)) }, onClick = { exportMenu = false; queue(again = true) })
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
                }
            }
            Status(job, transcript, heldBack, onTranscribe = { queue(again = it) }, onStop = { j -> SpeechQueue.cancel(j) })
            // The lasso's stretch (AUD-11 point 4).
            val sel = controller.state.selection
            val range = remember(sel, recording.id) {
                sel?.let { s -> runCatching { SpeechBridge.support?.page(controller.pageHandle)?.transcriptRange(s.ids + s.objects, recording.id) }.getOrNull() }
            }
            if (range != null) {
                val words = transcript?.let { SpeechLogic.wordsBetween(it.cues, range.first, range.last) }.orEmpty().joinToString(" ") { it.text }
                Column(Modifier.fillMaxWidth().padding(vertical = Spacing.s2).background(ink.surfaceRaised).padding(Spacing.s3), verticalArrangement = Arrangement.spacedBy(Spacing.s1)) {
                    Text(stringResource(R.string.transcript_written, AudioTime.format(range.first), AudioTime.format(range.last)), style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.SemiBold), color = ink.onSurface)
                    if (words.isNotEmpty()) Text(words, style = MaterialTheme.typography.bodyMedium, color = ink.onSurface, maxLines = 6)
                    Row {
                        TextButton(onClick = { onPlayFrom(range.first) }) { Text(stringResource(R.string.voice_play)) }
                        Spacer(Modifier.weight(1f))
                        if (words.isNotEmpty()) TextButton(onClick = { insert(words, range.first, range.last) }) { Text(stringResource(R.string.transcript_insert)) }
                    }
                }
            }
            val t = transcript
            if (t != null && t.cues.isNotEmpty()) {
                OutlinedTextField(
                    value = query,
                    onValueChange = { query = it },
                    placeholder = { Text(stringResource(R.string.transcript_search)) },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth().padding(vertical = Spacing.s2).testTag("transcriptSearch"),
                )
                if (t.speakers.isNotEmpty()) {
                    Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2), modifier = Modifier.padding(bottom = Spacing.s2)) {
                        t.speakers.forEach { sp ->
                            TextButton(onClick = { renaming = sp }) { Text(sp.name) }
                        }
                    }
                }
                val playing = player?.recording?.id == recording.id
                LazyColumn(Modifier.fillMaxWidth().heightIn(max = 520.dp)) {
                    items(t.cues, key = { it.index }) { cue ->
                        CueRow(
                            cue = cue,
                            transcriptLang = t.lang,
                            speakers = t.speakers,
                            showTime = settings.showTimes || cue.newParagraph,
                            hit = cue.index in hits,
                            positionMs = player?.positionMs?.takeIf { playing && it >= cue.startMs && it <= cue.endMs + 400 },
                            onSeek = onPlayFrom,
                            onEdit = { editing = cue },
                            onInsert = { insert(cue.text, cue.startMs, cue.endMs) },
                            onSpeaker = { key -> update { assignTranscriptSpeaker(audio, cue.index, key, settings.pauseMs) } },
                        )
                    }
                }
                Text(footer(t), style = MaterialTheme.typography.labelSmall, color = ink.onSurfaceMuted, modifier = Modifier.padding(vertical = Spacing.s3))
            }
        }
    }
    editing?.let { cue ->
        EditDialog(stringResource(R.string.transcript_edit_cue), cue.text, onDismiss = { editing = null }) { text ->
            editing = null
            update { editTranscriptCue(audio, cue.index, text, settings.pauseMs) }
        }
    }
    renaming?.let { sp ->
        EditDialog(stringResource(R.string.transcript_rename_speaker), sp.name, onDismiss = { renaming = null }) { name ->
            renaming = null
            update { renameTranscriptSpeaker(audio, sp.key, name, settings.pauseMs) }
        }
    }
}

@Composable
private fun Status(job: SpeechJob?, transcript: Transcript?, heldBack: Boolean, onTranscribe: (again: Boolean) -> Unit, onStop: (SpeechJob) -> Unit) {
    val ink = LocalInkColors.current
    when {
        job != null && job.state in setOf(SpeechJobState.Queued, SpeechJobState.Running, SpeechJobState.Paused) -> Column(Modifier.padding(vertical = Spacing.s2), verticalArrangement = Arrangement.spacedBy(Spacing.s1)) {
            Text(stringResource(if (job.state == SpeechJobState.Paused) R.string.transcript_paused else R.string.voice_transcribing), style = MaterialTheme.typography.bodyMedium, color = ink.onSurface)
            if (job.durationMs > 0) {
                LinearProgressIndicator(progress = { (job.doneMs.toFloat() / job.durationMs).coerceIn(0f, 1f) }, color = ink.accent, modifier = Modifier.fillMaxWidth())
            } else {
                LinearProgressIndicator(color = ink.accent, modifier = Modifier.fillMaxWidth())
            }
            if (heldBack) Text(stringResource(R.string.transcript_held_back), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
            TextButton(onClick = { onStop(job) }) { Text(stringResource(R.string.transcript_stop), color = ink.danger) }
        }
        job?.state == SpeechJobState.WaitingModel -> Column(Modifier.padding(vertical = Spacing.s2)) {
            Text(stringResource(R.string.speech_waiting_model_settings), style = MaterialTheme.typography.bodyMedium, color = ink.onSurface)
            TextButton(onClick = { SettingsRequests.open() }, modifier = Modifier.testTag("transcriptOpenSettings")) {
                Text(stringResource(R.string.speech_open_settings))
            }
        }
        job?.state == SpeechJobState.NoSpeech -> Text(stringResource(R.string.transcript_no_speech), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted, modifier = Modifier.padding(vertical = Spacing.s2))
        job != null && job.state == SpeechJobState.Failed -> Column(Modifier.padding(vertical = Spacing.s2)) {
            Text(
                job.message.let { m -> if (m.isEmpty()) stringResource(R.string.speech_failed) else stringResource(R.string.speech_failed_reason, m) },
                style = MaterialTheme.typography.bodyMedium,
                color = ink.danger,
            )
            TextButton(onClick = { onTranscribe(true) }) { Text(stringResource(R.string.voice_transcribe_again)) }
        }
        transcript == null -> Column(Modifier.padding(vertical = Spacing.s2)) {
            Text(stringResource(R.string.transcript_none), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
            TextButton(onClick = { onTranscribe(false) }, modifier = Modifier.testTag("transcribe")) { Text(stringResource(R.string.transcript_transcribe)) }
        }
        transcript != null && transcript.filtered > 0 -> Text(
            pluralStringResource(R.plurals.transcript_filtered, transcript.filtered, transcript.filtered),
            style = MaterialTheme.typography.bodySmall,
            color = ink.onSurfaceMuted,
            modifier = Modifier.padding(vertical = Spacing.s1),
        )
    }
}

@Composable
private fun CueRow(
    cue: TranscriptCue,
    transcriptLang: String,
    speakers: List<TranscriptSpeaker>,
    showTime: Boolean,
    hit: Boolean,
    positionMs: Long?,
    onSeek: (Long) -> Unit,
    onEdit: () -> Unit,
    onInsert: () -> Unit,
    onSpeaker: (String) -> Unit,
) {
    val ink = LocalInkColors.current
    var menu by remember { mutableStateOf(false) }
    Column(
        Modifier
            .fillMaxWidth()
            .background(if (hit) ink.warningContainer else androidx.compose.ui.graphics.Color.Transparent)
            .padding(vertical = Spacing.s2),
    ) {
        if (showTime) {
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2), verticalAlignment = Alignment.CenterVertically) {
                cue.speakerName?.let { Text(it, style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.SemiBold), color = ink.accent) }
                Text(AudioTime.format(cue.startMs), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted)
                cue.lang?.takeIf { it != transcriptLang }?.let { Text(languageName(it), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted) }
                Spacer(Modifier.weight(1f))
                IconButton(onClick = { menu = true }, modifier = Modifier.width(Size.hitTarget)) {
                    Icon(painterResource(R.drawable.ic_more), contentDescription = stringResource(R.string.voice_more), tint = ink.onSurfaceMuted)
                }
            }
        }
        Row {
            Column(Modifier.weight(1f)) { TranscriptWords(listOf(cue), positionMs, onSeek) }
            if (!showTime) {
                IconButton(onClick = { menu = true }, modifier = Modifier.width(Size.hitTarget)) {
                    Icon(painterResource(R.drawable.ic_more), contentDescription = stringResource(R.string.voice_more), tint = ink.onSurfaceMuted)
                }
            }
        }
        InkDropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
            DropdownMenuItem(text = { Text(stringResource(R.string.voice_edit)) }, onClick = { menu = false; onEdit() })
            DropdownMenuItem(text = { Text(stringResource(R.string.transcript_insert)) }, onClick = { menu = false; onInsert() })
            speakers.forEach { sp ->
                DropdownMenuItem(text = { Text(stringResource(R.string.transcript_assign, sp.name)) }, onClick = { menu = false; onSpeaker(sp.key) })
            }
            DropdownMenuItem(text = { Text(stringResource(R.string.transcript_new_speaker)) }, onClick = { menu = false; onSpeaker("") })
        }
    }
    HorizontalDivider(color = ink.outline)
}

@Composable
private fun EditDialog(title: String, initial: String, onDismiss: () -> Unit, onSave: (String) -> Unit) {
    var value by remember { mutableStateOf(initial) }
    InkAlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(title) },
        text = { OutlinedTextField(value = value, onValueChange = { value = it }, modifier = Modifier.fillMaxWidth()) },
        confirmButton = { TextButton(onClick = { onSave(value) }) { Text(stringResource(R.string.voice_save)) } },
        dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.cancel)) } },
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

@Composable
private fun footer(t: Transcript): String = buildList {
    if (t.model.isNotEmpty()) add(t.model)
    add(stringResource(R.string.voice_meta_on_device))
    if (!t.complete) add(stringResource(R.string.transcript_so_far, AudioTime.format(t.doneMs), AudioTime.format(t.durationMs)))
}.joinToString(" · ")
