// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.speech

import android.Manifest
import android.content.ClipData
import android.content.Context
import android.content.pm.PackageManager
import android.graphics.BitmapFactory
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.isShiftPressed
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChange
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.core.content.ContextCompat
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.audio.AudioTime
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.design.InkTokens.Radius
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.ReadingFont
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.knowledge.KnowledgeBridge
import java.io.File
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.Locale

/**
 * Voice notes (AUD-07): the conversations of `Voice notes/` as a chat of voice, text and photo
 * messages. The sidebar place on tablets and the Voice tab on phones. Without the native core's
 * speech API it shows the placeholder.
 */
@Composable
fun VoiceNotesScreen(repository: InkRepository, show: (String) -> Unit) {
    val lib = remember(repository) {
        runCatching { SpeechBridge.support?.library(repository.library) }.getOrNull()
    }
    if (lib == null) {
        org.inkstead.app.ui.PlaceholderScreen(text = stringResource(R.string.voice_unavailable))
        return
    }
    val context = LocalContext.current
    val state = remember(lib) { VoiceNotesState(lib, repository, context.applicationContext) }
    val revision by SpeechQueue.revision.collectAsState()
    val notice by SpeechQueue.notice.collectAsState()
    LaunchedEffect(lib) { SpeechQueue.attach(context, lib) }
    LaunchedEffect(revision, state.current) { state.load() }
    LaunchedEffect(notice) {
        notice?.let {
            SpeechQueue.consumeNotice()
            show(it)
        }
    }
    LaunchedEffect(state.notice) {
        state.notice?.let {
            state.notice = null
            show(it)
        }
    }
    DisposableEffect(Unit) { onDispose { VoicePlayer.stop() } }
    ConversationScreen(state, show)
}

/** The conversations, the messages of the open one and the transcripts loaded for playback. */
class VoiceNotesState(val lib: SpeechLibrary, val repository: InkRepository, private val app: Context) {
    var conversations by mutableStateOf<List<VoiceConversation>>(emptyList())
        private set
    var current by mutableStateOf(VoiceConversation.INBOX)
    var messages by mutableStateOf<List<VoiceMessage>>(emptyList())
        private set
    var transcripts by mutableStateOf<Map<String, Transcript>>(emptyMap())
        private set
    var loaded by mutableStateOf(false)
        private set
    var notice by mutableStateOf<String?>(null)

    suspend fun load() {
        val wanted = current
        val result = withContext(Dispatchers.IO) {
            runCatching {
                val inbox = lib.voiceInbox()
                val list = lib.voiceConversations()
                val path = if (list.any { it.path == wanted }) wanted else inbox
                Triple(list, path, lib.voiceMessages(path))
            }
        }
        result.onSuccess { (list, path, items) ->
            conversations = list
            current = path
            messages = items
            loaded = true
        }.onFailure { notice = it.message }
        transcripts.keys.toList().forEach { reloadTranscript(it) }
    }

    suspend fun reloadTranscript(audioPath: String) {
        val pause = SpeechPrefs(app).load().pauseMs
        val t = withContext(Dispatchers.IO) { runCatching { lib.transcript(audioPath, pause) }.getOrNull() }
        transcripts = if (t == null) transcripts - audioPath else transcripts + (audioPath to t)
    }

    fun file(path: String?): File? = path?.let { repository.fileOf(it) }?.takeIf { it.exists() }

    suspend fun <T> io(block: SpeechLibrary.() -> T): T? = withContext(Dispatchers.IO) {
        runCatching { lib.block() }.onFailure { notice = it.message }.getOrNull()
    }
}

@Composable
private fun ConversationScreen(state: VoiceNotesState, show: (String) -> Unit) {
    val ink = LocalInkColors.current
    val scope = rememberCoroutineScope()
    var newConversation by remember { mutableStateOf(false) }
    var editing by remember { mutableStateOf<VoiceMessage?>(null) }
    var moving by remember { mutableStateOf<VoiceMessage?>(null) }
    var deleting by remember { mutableStateOf<VoiceMessage?>(null) }
    val listState = rememberLazyListState()
    val days = remember(state.messages) { SpeechLogic.days(state.messages) }
    val rows = days.sumOf { it.second.size + 1 }
    LaunchedEffect(rows, state.current) { if (rows > 0) listState.scrollToItem(rows - 1) }

    Column(Modifier.fillMaxSize().background(ink.surface).imePadding().testTag("voiceNotes")) {
        // Header: the conversation and what it is.
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth().padding(start = Spacing.s4, end = Spacing.s2, top = Spacing.s2)) {
            Column(Modifier.weight(1f)) {
                val conv = state.conversations.firstOrNull { it.path == state.current }
                Text(
                    if (conv == null || conv.isInbox) stringResource(R.string.voice_inbox) else conv.title,
                    style = MaterialTheme.typography.titleLarge.copy(fontFamily = ReadingFont, fontWeight = FontWeight.SemiBold),
                    color = ink.onSurface,
                )
                Text(
                    listOf(
                        pluralStringResource(R.plurals.voice_message_count, state.messages.size, state.messages.size),
                        stringResource(R.string.voice_markdown_file),
                        stringResource(R.string.voice_on_device),
                    ).joinToString(" · "),
                    style = MaterialTheme.typography.bodySmall,
                    color = ink.onSurfaceMuted,
                )
            }
            IconButton(onClick = { newConversation = true }, modifier = Modifier.testTag("voiceNewConversation")) {
                Icon(painterResource(R.drawable.ic_plus), contentDescription = stringResource(R.string.voice_new_conversation), tint = ink.onSurface)
            }
        }
        // Conversation chips, Inbox first.
        Row(
            horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
            modifier = Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).padding(horizontal = Spacing.s4, vertical = Spacing.s2),
        ) {
            state.conversations.forEach { c ->
                val selected = c.path == state.current
                Surface(
                    onClick = { if (!selected) { VoicePlayer.stop(); state.current = c.path } },
                    shape = RoundedCornerShape(Radius.full),
                    color = if (selected) ink.accentContainer else ink.surfaceRaised,
                    border = if (selected) null else androidx.compose.foundation.BorderStroke(1.dp, ink.outline),
                    modifier = Modifier.heightIn(min = 32.dp).testTag("voiceConversation"),
                ) {
                    Text(
                        if (c.isInbox) stringResource(R.string.voice_inbox) else c.title,
                        style = MaterialTheme.typography.labelLarge.copy(fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal),
                        color = if (selected) ink.onAccentContainer else ink.onSurface,
                        modifier = Modifier.padding(horizontal = Spacing.s3, vertical = 6.dp),
                    )
                }
            }
        }
        androidx.compose.material3.HorizontalDivider(color = ink.outline)
        Box(Modifier.weight(1f).fillMaxWidth()) {
            if (state.loaded && state.messages.isEmpty()) {
                Column(
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(Spacing.s2),
                    modifier = Modifier.align(Alignment.Center).widthIn(max = 360.dp).padding(Spacing.s8),
                ) {
                    Icon(painterResource(R.drawable.ic_mic), contentDescription = null, tint = ink.accent, modifier = Modifier.size(36.dp))
                    Text(stringResource(R.string.voice_empty_title), style = MaterialTheme.typography.titleMedium.copy(fontFamily = ReadingFont), color = ink.onSurface)
                    Text(stringResource(R.string.voice_empty_body), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
                }
            }
            LazyColumn(
                state = listState,
                verticalArrangement = Arrangement.spacedBy(Spacing.s3),
                modifier = Modifier.fillMaxSize().padding(horizontal = Spacing.s4),
                contentPadding = androidx.compose.foundation.layout.PaddingValues(vertical = Spacing.s3),
            ) {
                days.forEach { (day, group) ->
                    item(key = "day-$day") { DaySeparator(day) }
                    items(group, key = { it.id }) { m ->
                        MessageRow(
                            state = state,
                            message = m,
                            onEdit = { editing = m },
                            onMove = { moving = m },
                            onDelete = { deleting = m },
                            show = show,
                        )
                    }
                }
            }
        }
        Composer(state, show)
    }

    if (newConversation) {
        TextDialog(
            title = stringResource(R.string.voice_new_conversation),
            hint = stringResource(R.string.voice_new_conversation_hint),
            initial = "",
            confirm = stringResource(R.string.voice_create),
            onDismiss = { newConversation = false },
        ) { name ->
            newConversation = false
            scope.launch {
                state.io { createVoiceConversation(name) }?.let { state.current = it.path }
                state.load()
            }
        }
    }
    editing?.let { m ->
        TextDialog(
            title = stringResource(if (m.kind == VoiceMessageKind.Voice) R.string.voice_edit_transcript else R.string.voice_edit),
            hint = null,
            initial = m.text,
            confirm = stringResource(R.string.voice_save),
            onDismiss = { editing = null },
        ) { text ->
            editing = null
            scope.launch {
                state.io { editVoiceMessage(state.current, m.id, text) }
                state.load()
                m.audioPath?.let { state.reloadTranscript(it) }
            }
        }
    }
    moving?.let { m -> MoveDialog(state, m, onDismiss = { moving = null }, show = show) }
    deleting?.let { m ->
        InkAlertDialog(
            onDismissRequest = { deleting = null },
            title = { Text(stringResource(R.string.voice_delete_title)) },
            text = { Text(stringResource(R.string.voice_delete_body)) },
            confirmButton = {
                TextButton(onClick = {
                    deleting = null
                    if (VoicePlayer.state.value?.messageId == m.id) VoicePlayer.stop()
                    scope.launch {
                        state.io { deleteVoiceMessage(state.current, m.id) }
                        state.load()
                    }
                }) { Text(stringResource(R.string.voice_delete), color = ink.danger) }
            },
            dismissButton = { TextButton(onClick = { deleting = null }) { Text(stringResource(R.string.cancel)) } },
        )
    }
}

@Composable
private fun DaySeparator(day: LocalDate) {
    val ink = LocalInkColors.current
    val today = LocalDate.now()
    val text = when (day) {
        today -> stringResource(R.string.voice_today)
        today.minusDays(1) -> stringResource(R.string.voice_yesterday)
        else -> day.format(DateTimeFormatter.ofLocalizedDate(FormatStyle.LONG).withLocale(Locale.getDefault()))
    }
    Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
        Text(
            text,
            style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.SemiBold),
            color = ink.onSurfaceMuted,
            modifier = Modifier.clip(RoundedCornerShape(Radius.full)).background(ink.surfaceSunken).padding(horizontal = Spacing.s3, vertical = Spacing.s1),
        )
    }
}

private fun timeOf(ms: Long): String =
    java.time.Instant.ofEpochMilli(ms).atZone(ZoneId.systemDefault()).toLocalTime()
        .format(DateTimeFormatter.ofLocalizedTime(FormatStyle.SHORT).withLocale(Locale.getDefault()))

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun MessageRow(
    state: VoiceNotesState,
    message: VoiceMessage,
    onEdit: () -> Unit,
    onMove: () -> Unit,
    onDelete: () -> Unit,
    show: (String) -> Unit,
) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val clipboard = LocalClipboardManager.current
    val scope = rememberCoroutineScope()
    var menu by remember { mutableStateOf(false) }
    val mine = message.kind != VoiceMessageKind.Voice
    Row(Modifier.fillMaxWidth(), horizontalArrangement = if (mine) Arrangement.End else Arrangement.Start) {
        Box {
            val shape = RoundedCornerShape(Radius.l)
            Column(
                verticalArrangement = Arrangement.spacedBy(Spacing.s2),
                modifier = Modifier
                    .widthIn(max = 520.dp)
                    .clip(shape)
                    .background(if (message.kind == VoiceMessageKind.Text) ink.accentContainer else ink.surfaceRaised)
                    .then(if (message.kind == VoiceMessageKind.Text) Modifier else Modifier.border(1.dp, ink.outline, shape))
                    .combinedClickable(onClick = {}, onLongClick = { menu = true }, onLongClickLabel = stringResource(R.string.voice_more))
                    .padding(Spacing.s3)
                    .testTag("voiceMessage"),
            ) {
                when (message.kind) {
                    VoiceMessageKind.Text -> {
                        Text(message.text, style = MaterialTheme.typography.bodyLarge.copy(fontFamily = ReadingFont), color = ink.onAccentContainer)
                        Text(timeOf(message.atMs), style = MaterialTheme.typography.labelSmall, color = ink.onAccentContainer.copy(alpha = 0.7f), modifier = Modifier.align(Alignment.End))
                    }
                    VoiceMessageKind.Photo -> {
                        val file = state.file(message.photoPath)
                        val bitmap = remember(file) { file?.let { runCatching { BitmapFactory.decodeFile(it.path) }.getOrNull() } }
                        if (bitmap != null) {
                            Image(
                                bitmap.asImageBitmap(),
                                contentDescription = stringResource(R.string.voice_photo),
                                modifier = Modifier.widthIn(max = 280.dp).heightIn(max = 280.dp).clip(RoundedCornerShape(Radius.m)),
                            )
                        } else {
                            Text(stringResource(R.string.voice_photo_missing), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                        }
                        if (message.text.isNotEmpty()) Text(message.text, style = MaterialTheme.typography.bodyLarge.copy(fontFamily = ReadingFont), color = ink.onSurface)
                        Text(timeOf(message.atMs), style = MaterialTheme.typography.labelSmall, color = ink.onSurfaceMuted)
                    }
                    VoiceMessageKind.Voice -> VoiceBubble(state, message)
                }
            }
            InkDropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                if (message.text.isNotEmpty()) {
                    DropdownMenuItem(
                        text = { Text(stringResource(R.string.voice_copy)) },
                        leadingIcon = { Icon(painterResource(R.drawable.ic_copy), null) },
                        onClick = { menu = false; clipboard.setText(AnnotatedString(message.text)) },
                    )
                }
                DropdownMenuItem(
                    text = { Text(stringResource(if (message.kind == VoiceMessageKind.Voice) R.string.voice_edit_transcript else R.string.voice_edit)) },
                    leadingIcon = { Icon(painterResource(R.drawable.ic_text), null) },
                    onClick = { menu = false; onEdit() },
                )
                if (message.kind == VoiceMessageKind.Voice && message.audioPath != null) {
                    DropdownMenuItem(
                        text = { Text(stringResource(R.string.voice_transcribe_again)) },
                        leadingIcon = { Icon(painterResource(R.drawable.ic_kb_repeat), null) },
                        onClick = {
                            menu = false
                            SpeechQueue.queue(message.audioPath, SpeechPrefs(context).load().jobOptions(again = true), user = true)
                        },
                    )
                    // Another language for a message the detection got wrong (AUD-07 point 7).
                    SpeechSettings.languages.filter { it != "auto" && it != message.lang }.take(3).forEach { code ->
                        DropdownMenuItem(
                            text = { Text(stringResource(R.string.voice_transcribe_in, languageName(code))) },
                            onClick = {
                                menu = false
                                SpeechQueue.queue(message.audioPath, SpeechPrefs(context).load().jobOptions(again = true, lang = code), user = true)
                            },
                        )
                    }
                }
                DropdownMenuItem(
                    text = { Text(stringResource(R.string.voice_move_to_note)) },
                    leadingIcon = { Icon(painterResource(R.drawable.ic_note), null) },
                    onClick = { menu = false; onMove() },
                )
                if (message.text.isNotEmpty()) {
                    DropdownMenuItem(
                        text = { Text(stringResource(R.string.voice_make_task)) },
                        leadingIcon = { Icon(painterResource(R.drawable.ic_tasks), null) },
                        onClick = {
                            menu = false
                            scope.launch {
                                val ok = withContext(Dispatchers.IO) {
                                    runCatching { KnowledgeBridge.library(state.repository.library).todoAdd("todo.txt", SpeechLogic.taskText(message)) }.isSuccess
                                }
                                show(context.getString(if (ok) R.string.voice_task_added else R.string.toast_action_failed))
                            }
                        },
                    )
                }
                DropdownMenuItem(
                    text = { Text(stringResource(R.string.voice_delete), color = ink.danger) },
                    leadingIcon = { Icon(painterResource(R.drawable.ic_trash), null, tint = ink.danger) },
                    onClick = { menu = false; onDelete() },
                )
            }
        }
    }
}

@Composable
private fun VoiceBubble(state: VoiceNotesState, message: VoiceMessage) {
    val ink = LocalInkColors.current
    val scope = rememberCoroutineScope()
    val player by VoicePlayer.state.collectAsState()
    val file = state.file(message.audioPath)
    val current = player?.messageId == message.id
    val playing = current && player?.playing == true
    val position = if (current) player?.positionMs ?: 0 else 0
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s3)) {
        Surface(
            onClick = {
                val f = file ?: return@Surface
                message.audioPath?.let { scope.launch { state.reloadTranscript(it) } }
                VoicePlayer.toggle(message.id, f.path)
            },
            enabled = file != null,
            shape = CircleShape,
            color = if (file != null) ink.accent else ink.outlineStrong,
            contentColor = ink.onAccent,
            modifier = Modifier.size(40.dp).testTag("voicePlay"),
        ) {
            Box(contentAlignment = Alignment.Center) {
                Icon(
                    painterResource(if (playing) R.drawable.ic_pause else R.drawable.ic_play),
                    contentDescription = stringResource(if (playing) R.string.voice_pause else R.string.voice_play),
                    modifier = Modifier.size(18.dp),
                )
            }
        }
        Bars(progress = if (current && message.durationMs > 0) position.toFloat() / message.durationMs else 0f, seed = message.id.hashCode(), modifier = Modifier.weight(1f, fill = false).width(180.dp))
        Text(AudioTime.format(if (current && position > 0) position else message.durationMs), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted)
    }
    when (message.transcript) {
        TranscriptState.Queued, TranscriptState.Running, TranscriptState.Paused -> Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
            CircularProgressIndicator(strokeWidth = 2.dp, color = ink.accent, modifier = Modifier.size(14.dp))
            Text(stringResource(R.string.voice_transcribing), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
        }
        TranscriptState.WaitingModel -> Text(stringResource(R.string.speech_waiting_model), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
        TranscriptState.NoSpeech -> Text(stringResource(R.string.voice_no_speech), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
        TranscriptState.Failed -> Text(
            if (message.message.isEmpty()) stringResource(R.string.speech_failed) else stringResource(R.string.speech_failed_reason, message.message),
            style = MaterialTheme.typography.bodySmall,
            color = ink.danger,
        )
        TranscriptState.Done, TranscriptState.NotStarted -> {
            val t = message.audioPath?.let { state.transcripts[it] }
            if (t != null && t.cues.isNotEmpty()) {
                TranscriptWords(t.cues, if (current) position else null) { ms -> file?.let { VoicePlayer.play(message.id, it.path, ms) } }
            } else if (message.text.isNotEmpty()) {
                Text(message.text, style = MaterialTheme.typography.bodyLarge.copy(fontFamily = ReadingFont), color = ink.onSurface)
            }
        }
    }
    val meta = buildList {
        add(timeOf(message.atMs))
        if (message.lang.isNotEmpty()) add(languageName(message.lang))
        if (message.transcript == TranscriptState.Done) add(stringResource(R.string.voice_meta_on_device))
    }
    Text(meta.joinToString(" · "), style = MaterialTheme.typography.labelSmall, color = ink.onSurfaceMuted)
}

/** Waveform bars; the played part in the accent. Heights come from the id, not the audio. */
@Composable
private fun Bars(progress: Float, seed: Int, modifier: Modifier) {
    val ink = LocalInkColors.current
    val heights = remember(seed) {
        val r = java.util.Random(seed.toLong())
        List(28) { 0.25f + r.nextFloat() * 0.75f }
    }
    Row(horizontalArrangement = Arrangement.spacedBy(2.dp), verticalAlignment = Alignment.CenterVertically, modifier = modifier.height(28.dp).clearAndSetSemantics { }) {
        heights.forEachIndexed { i, h ->
            Box(
                Modifier
                    .width(3.dp)
                    .height(28.dp * h)
                    .clip(RoundedCornerShape(2.dp))
                    .background(if (i.toFloat() / heights.size < progress) ink.accent else ink.outlineStrong.copy(alpha = 0.5f)),
            )
        }
    }
}

/**
 * A transcript's words that follow playback: the word spoken now is highlighted, words under 0.5
 * confidence get a dotted line (an underline here), a tap on a word plays from it. Each
 * paragraph takes the direction of its first strong character.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun TranscriptWords(cues: List<TranscriptCue>, positionMs: Long?, onSeek: (Long) -> Unit) {
    val ink = LocalInkColors.current
    val now = positionMs?.let { SpeechLogic.position(cues, it) }
    Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
        SpeechLogic.paragraphs(cues).forEach { range ->
            val rtl = SpeechLogic.isRtl(cues[range.first].text)
            androidx.compose.runtime.CompositionLocalProvider(LocalLayoutDirection provides if (rtl) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                FlowRow(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    for (c in range) {
                        cues[c].words.forEachIndexed { w, word ->
                            val here = now?.first == c && now.second == w
                            Text(
                                word.text,
                                style = MaterialTheme.typography.bodyLarge.copy(
                                    fontFamily = ReadingFont,
                                    textDecoration = if (word.lowConfidence) TextDecoration.Underline else null,
                                ),
                                color = if (here) ink.onAccentContainer else ink.onSurface,
                                modifier = Modifier
                                    .clip(RoundedCornerShape(3.dp))
                                    .background(if (here) ink.accentContainer else Color.Transparent)
                                    .clickable(role = Role.Button) { onSeek(word.atMs) }
                                    .padding(horizontal = 1.dp),
                            )
                        }
                    }
                }
            }
        }
    }
}

// Composer

@Composable
private fun Composer(state: VoiceNotesState, show: (String) -> Unit) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val live by VoiceNoteRecorder.live.collectAsState()
    val level by VoiceNoteRecorder.level.collectAsState()
    val liveText by VoiceNoteRecorder.transcript.collectAsState()
    var text by remember { mutableStateOf("") }
    var askMic by remember { mutableStateOf(false) }
    val settings = remember { SpeechPrefs(context).load() }
    val recordingHere = live?.conversation == state.current

    val photo = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri: Uri? ->
        uri ?: return@rememberLauncherForActivityResult
        scope.launch {
            val tmp = withContext(Dispatchers.IO) {
                runCatching {
                    val ext = context.contentResolver.getType(uri)?.substringAfter('/')?.let { if (it == "jpeg") "jpg" else it } ?: "jpg"
                    File(context.cacheDir, "voice-photo-${System.currentTimeMillis()}.$ext").also { f ->
                        context.contentResolver.openInputStream(uri)!!.use { input -> f.outputStream().use { input.copyTo(it) } }
                    }
                }.getOrNull()
            } ?: return@launch
            state.io { addVoicePhoto(state.current, tmp.path, "") }
            tmp.delete()
            state.load()
        }
    }
    val permission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        if (!granted) askMic = true
    }

    fun start(locked: Boolean): Boolean {
        if (ContextCompat.checkSelfPermission(context, Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
            permission.launch(Manifest.permission.RECORD_AUDIO)
            return false
        }
        val failure = VoiceNoteRecorder.start(context, state.lib, state.current, locked)
        if (failure != null) {
            show(context.getString(if (org.inkstead.app.audio.AudioRecorder.isRecording) R.string.voice_notebook_recording else R.string.toast_action_failed))
            return false
        }
        return true
    }

    fun finish() {
        VoiceNoteRecorder.finish { result ->
            when (result) {
                is VoiceNoteRecorder.Result.Sent -> {
                    val audio = result.message.audioPath
                    val s = SpeechPrefs(context).load()
                    if (audio != null && s.whenToRun != TranscribeWhen.Manual) SpeechQueue.queue(audio, s.jobOptions(), user = false)
                    scope.launch { state.load() }
                }
                VoiceNoteRecorder.Result.TooShort -> show(context.getString(R.string.voice_too_short))
                is VoiceNoteRecorder.Result.Failed -> show(result.error.message ?: context.getString(R.string.toast_action_failed))
            }
        }
    }

    fun sendText() {
        val t = text.trim()
        if (t.isEmpty()) return
        text = ""
        scope.launch { state.io { addVoiceText(state.current, t) }; state.load() }
    }

    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(Spacing.s2),
        modifier = Modifier.fillMaxWidth().background(ink.surface).padding(horizontal = Spacing.s4, vertical = Spacing.s2),
    ) {
        if (recordingHere) {
            liveText?.let { LiveTranscriptText(it) }
            RecordingBar(live!!, level, onCancel = { VoiceNoteRecorder.cancel() })
        } else {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                OutlinedTextField(
                    value = text,
                    onValueChange = { text = it },
                    placeholder = { Text(stringResource(R.string.voice_type_hint)) },
                    maxLines = 4,
                    keyboardOptions = KeyboardOptions(imeAction = ImeAction.Send),
                    keyboardActions = KeyboardActions(onSend = { sendText() }),
                    modifier = Modifier
                        .weight(1f)
                        // A hardware Enter adds the note, as the hint says; Shift+Enter starts a
                        // new line. Both halves of the key press stay in the field.
                        .onPreviewKeyEvent { e ->
                            if ((e.key != Key.Enter && e.key != Key.NumPadEnter) || e.isShiftPressed) return@onPreviewKeyEvent false
                            if (e.type == KeyEventType.KeyDown) sendText()
                            true
                        }
                        .testTag("voiceText"),
                )
                IconButton(onClick = { photo.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)) }) {
                    Icon(painterResource(R.drawable.ic_image), contentDescription = stringResource(R.string.voice_add_photo), tint = ink.onSurface)
                }
            }
        }
        MicButton(
            recording = recordingHere,
            locked = live?.locked == true,
            mode = settings.recordMode,
            onStart = ::start,
            onFinish = ::finish,
            onCancel = { VoiceNoteRecorder.cancel() },
            onLock = { VoiceNoteRecorder.lock() },
        )
        Text(
            stringResource(if (settings.recordMode == RecordMode.Hold) R.string.voice_hold_hint else R.string.voice_tap_hint),
            style = MaterialTheme.typography.labelSmall,
            color = ink.onSurfaceMuted,
        )
    }
    if (askMic) {
        InkAlertDialog(
            onDismissRequest = { askMic = false },
            title = { Text(stringResource(R.string.audio_mic_denied_title)) },
            text = { Text(stringResource(R.string.voice_mic_denied)) },
            confirmButton = { TextButton(onClick = { askMic = false }) { Text(stringResource(R.string.done)) } },
        )
    }
}

/** The live transcript: stable text, then the text that may still change, lighter. */
@Composable
private fun LiveTranscriptText(live: LiveTranscript) {
    val ink = LocalInkColors.current
    val listening = stringResource(R.string.voice_live_listening)
    val text = buildAnnotatedString {
        if (live.stable.isEmpty() && live.tentative.isEmpty()) {
            withStyle(SpanStyle(color = ink.onSurfaceMuted)) { append(listening) }
        } else {
            withStyle(SpanStyle(color = ink.onSurface)) { append(live.stable) }
            withStyle(SpanStyle(color = ink.onSurfaceMuted)) {
                if (live.stable.isNotEmpty() && live.tentative.isNotEmpty()) append(' ')
                append(live.tentative)
            }
        }
    }
    val label = stringResource(R.string.voice_live_label)
    Column(
        verticalArrangement = Arrangement.spacedBy(Spacing.s1),
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = Spacing.s3)
            .semantics(mergeDescendants = true) { contentDescription = label }
            .testTag("voiceLive"),
    ) {
        // The last lines: older text scrolls off the top.
        Text(
            text.subSequence((text.length - LIVE_CHARS).coerceAtLeast(0), text.length),
            style = MaterialTheme.typography.bodyMedium,
            maxLines = 3,
        )
        if (live.paused) {
            Text(stringResource(R.string.voice_live_paused), style = MaterialTheme.typography.labelSmall, color = ink.onSurfaceMuted)
        }
    }
}

/** About three lines of live text on a tablet. */
private const val LIVE_CHARS = 240

@Composable
private fun RecordingBar(live: VoiceNoteRecorder.Live, level: Float, onCancel: () -> Unit) {
    val ink = LocalInkColors.current
    var elapsed by remember { mutableStateOf(0L) }
    LaunchedEffect(live) {
        while (true) {
            elapsed = VoiceNoteRecorder.elapsedMs()
            delay(200)
        }
    }
    val levels = remember { mutableStateOf(List(24) { 0f }) }
    LaunchedEffect(level) { levels.value = levels.value.drop(1) + level }
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 44.dp)
            .clip(RoundedCornerShape(Radius.l))
            .background(ink.surfaceRaised)
            .border(1.dp, ink.outline, RoundedCornerShape(Radius.l))
            .padding(horizontal = Spacing.s3)
            .testTag("voiceRecordingBar"),
    ) {
        Box(Modifier.size(10.dp).clip(CircleShape).background(ink.danger))
        Text(AudioTime.format(elapsed), style = MaterialTheme.typography.titleSmall, color = ink.onSurface)
        Row(horizontalArrangement = Arrangement.spacedBy(2.dp), verticalAlignment = Alignment.CenterVertically, modifier = Modifier.weight(1f)) {
            levels.value.forEach { v -> Box(Modifier.width(3.dp).height((3 + 21 * v).dp).clip(RoundedCornerShape(2.dp)).background(ink.accent)) }
        }
        if (live.locked) {
            TextButton(onClick = onCancel, modifier = Modifier.testTag("voiceCancel")) { Text(stringResource(R.string.cancel), color = ink.danger) }
        } else {
            Text(stringResource(R.string.voice_slide_cancel), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted)
            Icon(painterResource(R.drawable.ic_lock), contentDescription = stringResource(R.string.voice_slide_lock), tint = ink.onSurfaceMuted, modifier = Modifier.size(18.dp))
        }
    }
}

/** The 64 dp microphone: hold to talk, slide to cancel or lock, tap for a locked recording (AUD-07). */
@Composable
private fun MicButton(
    recording: Boolean,
    locked: Boolean,
    mode: RecordMode,
    onStart: (locked: Boolean) -> Boolean,
    onFinish: () -> Unit,
    onCancel: () -> Unit,
    onLock: () -> Unit,
) {
    val ink = LocalInkColors.current
    val density = LocalDensity.current
    val rtl = LocalLayoutDirection.current == LayoutDirection.Rtl
    val label = stringResource(if (recording) R.string.voice_send else R.string.voice_record)
    // The gesture outlives a recomposition (a hold starts the recording), so it reads the latest
    // values instead of restarting with them.
    val isRecording by androidx.compose.runtime.rememberUpdatedState(recording)
    val isLocked by androidx.compose.runtime.rememberUpdatedState(locked)
    val start by androidx.compose.runtime.rememberUpdatedState(onStart)
    val finish by androidx.compose.runtime.rememberUpdatedState(onFinish)
    val cancel by androidx.compose.runtime.rememberUpdatedState(onCancel)
    val lock by androidx.compose.runtime.rememberUpdatedState(onLock)
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            .size(64.dp)
            .clip(CircleShape)
            .background(if (recording) ink.danger else ink.accent)
            .semantics {
                contentDescription = label
                onClick { if (recording) onFinish() else onStart(true); true }
            }
            .pointerInput(mode, rtl) {
                awaitEachGesture {
                    val down = awaitFirstDown()
                    val startedAt = System.currentTimeMillis()
                    if (isRecording) {
                        // A tap on the button of a locked recording sends it.
                        val up = waitUp()
                        if (up && isLocked) finish()
                        return@awaitEachGesture
                    }
                    val holding = mode == RecordMode.Hold
                    if (!start(!holding)) return@awaitEachGesture
                    if (!holding) return@awaitEachGesture
                    var dx = 0f
                    var dy = 0f
                    var done = false
                    while (!done) {
                        val event = awaitPointerEvent()
                        val change = event.changes.firstOrNull { it.id == down.id } ?: break
                        val delta = change.positionChange()
                        dx += with(density) { delta.x.toDp().value }
                        dy += with(density) { delta.y.toDp().value }
                        when (SpeechLogic.press(dx, dy, rtl)) {
                            SpeechLogic.Press.Cancel -> { cancel(); done = true }
                            SpeechLogic.Press.Lock -> { lock(); done = true }
                            SpeechLogic.Press.Keep -> if (!change.pressed) {
                                if (System.currentTimeMillis() - startedAt < SpeechLogic.TAP_MS) lock() else finish()
                                done = true
                            }
                        }
                    }
                }
            }
            .testTag("voiceMic"),
    ) {
        Icon(
            painterResource(if (recording && locked) R.drawable.ic_check else R.drawable.ic_mic),
            contentDescription = null,
            tint = if (recording) ink.onDanger else ink.onAccent,
            modifier = Modifier.size(28.dp),
        )
    }
}

/** Waits for the finger to come up; false when the gesture went elsewhere. */
private suspend fun androidx.compose.ui.input.pointer.AwaitPointerEventScope.waitUp(): Boolean {
    while (true) {
        val event = awaitPointerEvent()
        if (event.changes.all { !it.pressed }) return true
    }
}

// Dialogs

@Composable
private fun TextDialog(title: String, hint: String?, initial: String, confirm: String, onDismiss: () -> Unit, onConfirm: (String) -> Unit) {
    var value by remember { mutableStateOf(initial) }
    InkAlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(title) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                if (hint != null) Text(hint, style = MaterialTheme.typography.bodySmall)
                OutlinedTextField(value = value, onValueChange = { value = it }, modifier = Modifier.fillMaxWidth().testTag("voiceDialogText"))
            }
        },
        confirmButton = { TextButton(onClick = { onConfirm(value.trim()) }, enabled = value.isNotBlank()) { Text(confirm) } },
        dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.cancel)) } },
    )
}

@Composable
private fun MoveDialog(state: VoiceNotesState, message: VoiceMessage, onDismiss: () -> Unit, show: (String) -> Unit) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var title by remember { mutableStateOf(message.heading) }
    var notes by remember { mutableStateOf<List<org.inkstead.app.library.LibraryItem>>(emptyList()) }
    LaunchedEffect(Unit) {
        notes = withContext(Dispatchers.IO) {
            runCatching { state.repository.library.recent(30) }.getOrDefault(emptyList())
                .filter { it.kind == org.inkstead.app.library.ItemKind.Note && !it.path.startsWith("Voice notes/") }
        }
    }
    fun move(path: String?) {
        onDismiss()
        if (VoicePlayer.state.value?.messageId == message.id) VoicePlayer.stop()
        scope.launch {
            val note = state.io { moveVoiceMessage(state.current, message.id, path, title) }
            if (note != null) show(context.getString(R.string.voice_moved, note.substringAfterLast('/').removeSuffix(".md")))
            state.load()
        }
    }
    InkAlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.voice_move_to_note)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                OutlinedTextField(value = title, onValueChange = { title = it }, label = { Text(stringResource(R.string.voice_new_note_name)) }, modifier = Modifier.fillMaxWidth())
                TextButton(onClick = { move(null) }, enabled = title.isNotBlank()) { Text(stringResource(R.string.voice_move_new_note)) }
                if (notes.isNotEmpty()) {
                    Text(stringResource(R.string.voice_recent_notes), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted)
                    notes.take(8).forEach { n ->
                        Text(
                            n.name,
                            style = MaterialTheme.typography.bodyLarge,
                            color = ink.onSurface,
                            modifier = Modifier.fillMaxWidth().heightIn(min = Size.hitTarget).clickable(role = Role.Button) { move(n.path) }.padding(vertical = Spacing.s2),
                        )
                    }
                    Text(stringResource(R.string.voice_move_footer), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                }
            }
        },
        confirmButton = {},
        dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.cancel)) } },
    )
}
