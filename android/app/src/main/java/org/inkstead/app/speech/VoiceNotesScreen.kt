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
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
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
import androidx.compose.ui.semantics.role
import androidx.compose.ui.draw.alpha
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
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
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
import org.inkstead.app.lumen.voice.*
import org.inkstead.inkdesign.lumenCard
import org.inkstead.app.design.ReadingFont
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.knowledge.KnowledgeBridge
import java.io.File
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.Locale
import org.inkstead.inkdesign.AssistantMessagesTokens
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkIconButton
import org.inkstead.inkdesign.InkTextField
import org.inkstead.inkdesign.RecordingBarTokens

/**
 * Voice notes (AUD-07): the conversations of `Voice notes/` as a chat of voice, text and photo
 * messages. The sidebar place on tablets and the Voice tab on phones. Without the native core's
 * speech API it shows the placeholder.
 */
@Composable
fun VoiceNotesScreen(repository: InkRepository, show: (String) -> Unit) {
    val lumen = voiceEnabled()
    if (lumen && org.inkstead.app.design.LocalAppLocked.current) return
    val switches = if (lumen) repository.librarySwitches else null
    val protection = if (lumen) repository.encryptionRevision else null
    val lib = remember(repository, switches, protection) {
        runCatching { SpeechBridge.support?.library(repository.library) }.getOrNull()
    }
    if (lib == null) {
        org.inkstead.app.ui.PlaceholderScreen(text = stringResource(R.string.voice_unavailable))
        return
    }
    val context = LocalContext.current
    val state = remember(lib, switches, protection) { VoiceNotesState(lib, repository, context.applicationContext) }
    val revision by SpeechQueue.revision.collectAsState()
    val notice by SpeechQueue.notice.collectAsState()
    LaunchedEffect(lib) { SpeechQueue.attach(context, lib) }
    // A library change can add a recording to the open conversation without a speech job.
    val libraryRevision = if (lumen) repository.revision else null
    LaunchedEffect(state, revision, libraryRevision, state.current, state.retryCount) { state.load(lumen) }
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
    DisposableEffect(state) { onDispose { VoicePlayer.stop() } }
    androidx.compose.runtime.key(state) { ConversationScreen(state, show, revision) }
}

/** What the library asked Voice notes to do when it opens (flow 1: Record starts a recording). */
object VoiceNotesRequest {
    @Volatile
    var recordOnOpen = false
}

internal val VOICE_FOLDER: String = VoiceConversation.INBOX.substringBefore('/')

/** Creates the Inbox on disk only when the writer actually records or sends something into it. */
internal fun SpeechLibrary.ensureConversation(conversation: String): String =
    if (conversation == VoiceConversation.INBOX) voiceInbox() else conversation

/**
 * Loads voice conversations without creating the "Voice notes" folder on disk: opening Voice for
 * the first time shows an empty Inbox until something is actually recorded or sent.
 */
internal fun loadVoiceConversations(
    lib: SpeechLibrary,
    libraryRoot: File,
    wanted: String,
): Triple<List<VoiceConversation>, String, List<VoiceMessage>> {
    if (!File(libraryRoot, VOICE_FOLDER).isDirectory) {
        val inbox = VoiceConversation(VoiceConversation.INBOX, "Inbox", messages = 0, lastMs = 0L)
        return Triple(listOf(inbox), VoiceConversation.INBOX, emptyList())
    }
    val inbox = lib.voiceInbox()
    val list = lib.voiceConversations()
    val path = if (list.any { it.path == wanted }) wanted else inbox
    return Triple(list, path, lib.voiceMessages(path))
}

internal enum class VoiceRead {
    Loading, Failed, Loaded;

    fun afterFailure() = if (this == Loaded) Loaded else Failed
}

@Composable
internal fun VoiceReadStatus(read: VoiceRead, retry: () -> Unit, modifier: Modifier = Modifier) {
    Column(modifier.padding(Spacing.s4), horizontalAlignment = Alignment.CenterHorizontally) {
        if (read == VoiceRead.Failed) {
            Text(stringResource(R.string.voice_read_failed))
            InkButton(stringResource(R.string.library_retry), retry, modifier = Modifier.testTag("voiceRetry"))
        } else if (read == VoiceRead.Loading) {
            Text(stringResource(R.string.voice_reading), modifier = Modifier.testTag("voiceLoading"))
        }
    }
}

/** The conversations, the messages of the open one and the transcripts loaded for playback. */
class VoiceNotesState(val lib: SpeechLibrary, val repository: InkRepository, private val app: Context) {
    var conversations by mutableStateOf<List<VoiceConversation>>(emptyList())
        private set
    var current by mutableStateOf(VoiceConversation.INBOX)
    val drafts = androidx.compose.runtime.mutableStateMapOf<String, String>()
    var loadedOwner by mutableStateOf<String?>(null)
        private set
    var messages by mutableStateOf<List<VoiceMessage>>(emptyList())
        private set
    var transcripts by mutableStateOf<Map<String, Transcript>>(emptyMap())
        private set
    internal var firstRead by mutableStateOf(VoiceRead.Loading)
        private set
    val loaded get() = firstRead == VoiceRead.Loaded
    var retryCount by mutableStateOf(0)
        private set

    fun retry() {
        firstRead = VoiceRead.Loading
        retryCount++
    }

    var notice by mutableStateOf<String?>(null)

    suspend fun load(lumen: Boolean = false) {
        val wanted = current
        val result = withContext(Dispatchers.IO) {
            runCatching { loadVoiceConversations(lib, File(repository.libraryRoot), wanted) }
        }
        if (wanted != current) return
        result.onSuccess { (list, path, items) ->
            conversations = list
            current = path
            loadedOwner = path
            messages = items
            firstRead = VoiceRead.Loaded
        }.onFailure {
            if (loaded || !lumen) notice = it.message
            firstRead = firstRead.afterFailure()
        }
        transcripts.keys.toList().forEach { reloadTranscript(it) }
    }

    /** Only materialize one conversation at a time, and discard its messages after matching. */
    internal suspend fun search(conversations: List<VoiceConversation>, query: String): Set<String> {
        val owner = loadedOwner
        val currentMessages = messages
        return withContext(Dispatchers.IO) {
            val result = mutableSetOf<String>()
            for (conversation in conversations) {
                kotlinx.coroutines.yield()
                if (conversation.messages == 0) continue
                val items = if (conversation.path == owner) currentMessages
                    else runCatching { lib.voiceMessages(conversation.path) }.getOrNull() ?: continue
                if (SpeechLogic.filterVoiceMessages(items, query, conversation.title).isNotEmpty()) {
                    result.add(conversation.path)
                }
            }
            result
        }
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
private fun ConversationScreen(state: VoiceNotesState, show: (String) -> Unit, revision: Int) {
    val ink = LocalInkColors.current
    val scope = rememberCoroutineScope()
    var newConversation by remember { mutableStateOf(false) }
    var editing by remember { mutableStateOf<VoiceMessage?>(null) }
    var moving by remember { mutableStateOf<VoiceMessage?>(null) }
    var deleting by remember { mutableStateOf<VoiceMessage?>(null) }
    var retranscribing by remember { mutableStateOf<VoiceMessage?>(null) }
    var searchQuery by remember { mutableStateOf("") }
    val listState = rememberLazyListState()
    val lumen = voiceEnabled()
    val conv = state.conversations.firstOrNull { it.path == state.current }
    val convTitle = if (conv == null || conv.isInbox) stringResource(R.string.voice_inbox) else conv.title
    val filteredMessages = remember(state.messages, state.loadedOwner, state.current, searchQuery, convTitle) {
        if (lumen && state.loadedOwner != state.current) return@remember emptyList<VoiceMessage>()
        SpeechLogic.filterVoiceMessages(state.messages, searchQuery, convTitle)
    }
    val days = remember(filteredMessages) { SpeechLogic.days(filteredMessages) }
    val live by VoiceNoteRecorder.live.collectAsState()
    val liveText by VoiceNoteRecorder.transcript.collectAsState()
    var thread by remember(state) { mutableStateOf(VoiceNotesRequest.recordOnOpen || live != null) }
    LaunchedEffect(live?.conversation) {
        if (lumen) live?.conversation?.let { state.current = it; thread = true }
    }
    val recordingHere = live?.conversation == state.current
    val rows = days.sumOf { it.second.size + 1 } + if (recordingHere) 1 else 0
    var target by remember { mutableStateOf<RecordingSummary?>(null) }
    val failed = stringResource(R.string.toast_action_failed)
    LaunchedEffect(rows, state.current, thread) {
        if (target == null && rows > 0 && searchQuery.isBlank()) listState.scrollToItem(rows - 1)
    }
    LaunchedEffect(target, state.current, state.loadedOwner, state.messages, state.firstRead) {
        val wanted = target ?: return@LaunchedEffect
        if (state.firstRead == VoiceRead.Loading) return@LaunchedEffect
        if (state.loadedOwner == state.current) {
            val index = if (wanted.owner == state.current) recordingIndex(days, wanted.id) else null
            if (index == null) show(failed) else listState.scrollToItem(index)
            target = null
        }
    }

    val conversation: @Composable androidx.compose.foundation.layout.ColumnScope.() -> Unit = {
        Box(Modifier.weight(1f).fillMaxWidth().background(if (lumen) ink.surface else ink.surfaceSunken)) {
            if (lumen && !state.loaded && !recordingHere) {
                VoiceReadStatus(state.firstRead, state::retry, Modifier.align(Alignment.Center))
            } else if (state.loaded && searchQuery.isNotBlank() && filteredMessages.isEmpty()) {
                org.inkstead.inkdesign.InkEmptyState(
                    title = stringResource(R.string.voice_search_empty_title),
                    text = stringResource(R.string.voice_search_empty_body, searchQuery.trim()),
                    primaryLabel = stringResource(R.string.clear_search),
                    onPrimary = { searchQuery = "" },
                    modifier = Modifier.align(Alignment.Center).testTag("voiceSearchEmpty"),
                )
            } else if (state.loaded && state.messages.isEmpty() && !recordingHere) {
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
                            onRetranscribe = { retranscribing = m },
                            show = show,
                        )
                    }
                }
                // The live transcript while a voice note records here (flow 5).
                if (recordingHere) {
                    item(key = "live") { LiveCard(liveText) }
                }
            }
        }
        Composer(state, show)
    }

    Column(Modifier.fillMaxSize().background(ink.surface).imePadding().testTag("voiceNotes")) {
        if (lumen) {
            val openRecording = org.inkstead.app.lumen.voice.LocalOpenRecording.current
            val (recordings, more) = rememberRecordings(state.repository, state.lib, revision)
            val preview: suspend (String) -> String? = remember(state, revision, state.messages) {
                { path ->
                    val messages = if (state.loadedOwner == path) state.messages else withContext(Dispatchers.IO) {
                        runCatching { state.lib.voiceMessages(path) }.getOrNull()
                    }
                    messages?.lastOrNull()?.text?.trim()?.takeIf { it.isNotEmpty() }?.take(240)
                }
            }
            val waveforms = remember(recordings.rows) {
                recordings.rows.mapNotNull { r -> r.waveform?.takeIf { it.isNotEmpty() }?.let { r.path to it } }.toMap()
            }
            androidx.compose.runtime.CompositionLocalProvider(org.inkstead.app.lumen.voice.LocalVoiceWaveforms provides waveforms) {
                LumenVoice(
                    state.conversations, state.current, convTitle, searchQuery,
                    onQuery = { target = null; searchQuery = it },
                    onNew = { newConversation = true },
                    onPick = { path, match ->
                        VoicePlayer.stop()
                        target = null
                        searchQuery = match
                        state.current = path
                        thread = true
                    },
                    read = state.firstRead, retry = state::retry, thread = thread, recording = live != null,
                    back = { VoicePlayer.stop(); searchQuery = ""; target = null; thread = false },
                    preview = preview, search = state::search,
                    recordings = recordings,
                    more = more,
                    open = { row ->
                        VoicePlayer.stop()
                        if (row.owner.endsWith(".md", ignoreCase = true)) {
                            searchQuery = ""
                            thread = true
                            state.current = row.owner
                            // The overview can finish before the conversation query. Wait for
                            // fresh messages before deciding that the target disappeared.
                            if (state.loadedOwner == row.owner && state.messages.none { it.id == row.id }) state.retry()
                            target = row
                        } else if (openRecording != null) {
                            openRecording(org.inkstead.app.audio.TimeLink(row.owner, row.id, row.path.substringAfterLast('.'), 0L, row.path))
                        } else show(failed)
                    },
                    conversation = conversation,
                )
            }
        } else {
            // Header: the conversation and what it is.
            Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth().padding(start = Spacing.s4, end = Spacing.s2, top = Spacing.s2)) {
                Column(Modifier.weight(1f)) {
                    val conv = state.conversations.firstOrNull { it.path == state.current }
                    Text(
                        if (conv == null || conv.isInbox) stringResource(R.string.voice_inbox) else conv.title,
                        style = MaterialTheme.typography.titleLarge.copy(fontWeight = FontWeight.Bold, fontSize = 22.sp, letterSpacing = (-0.3).sp),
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
                InkIconButton(painterResource(R.drawable.ic_plus), stringResource(R.string.voice_new_conversation), { newConversation = true }, modifier = Modifier.testTag("voiceNewConversation"), tint = ink.onSurface)
            }
            // Conversation chips, Inbox first.
            Row(
                horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
                modifier = Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).padding(horizontal = Spacing.s4, vertical = Spacing.s2),
            ) {
                // Flow 5: each conversation a pill with its icon, name and count; the open one raised
                // and ringed in the accent.
                state.conversations.forEach { c ->
                    val selected = c.path == state.current
                    Surface(
                        onClick = { if (!selected) { VoicePlayer.stop(); state.current = c.path } },
                        shape = RoundedCornerShape(Radius.full),
                        color = if (selected) ink.surfaceRaised else Color.Transparent,
                        border = androidx.compose.foundation.BorderStroke(if (selected) 1.5.dp else 1.dp, if (selected) ink.accent else ink.outline),
                        modifier = Modifier.heightIn(min = 34.dp).semantics { this.selected = selected }.testTag("voiceConversation"),
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(7.dp), modifier = Modifier.padding(start = 10.dp, end = 12.dp, top = 6.dp, bottom = 6.dp)) {
                            Icon(
                                painterResource(if (c.isInbox) R.drawable.ic_kb_inbox else R.drawable.ic_waveform),
                                contentDescription = null,
                                tint = if (selected) ink.accent else ink.onSurface,
                                modifier = Modifier.size(16.dp),
                            )
                            Text(
                                if (c.isInbox) stringResource(R.string.voice_inbox) else c.title,
                                style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.SemiBold),
                                color = if (selected) ink.accent else ink.onSurface,
                            )
                            Text(c.messages.toString(), style = MaterialTheme.typography.labelLarge, color = ink.onSurfaceMuted)
                        }
                    }
                }
            }
            // Search voice notes (flow 5 `5:voice`): live filter on transcript, date/heading, and conversation.
            org.inkstead.inkdesign.InkSearchField(
                searchQuery,
                { searchQuery = it },
                stringResource(R.string.voice_search_placeholder),
                stringResource(R.string.clear_search),
                modifier = Modifier.fillMaxWidth().padding(horizontal = Spacing.s4).padding(bottom = Spacing.s2),
                fieldModifier = Modifier.testTag("voiceSearchField"),
            )
            androidx.compose.material3.HorizontalDivider(color = ink.outline)
            conversation()
        }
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
                state.io { createVoiceConversation(name) }?.let {
                    if (lumen) {
                        VoicePlayer.stop()
                        searchQuery = ""
                        thread = true
                    }
                    state.current = it.path
                }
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
                InkButton(stringResource(R.string.voice_delete), {
                    deleting = null
                    if (VoicePlayer.state.value?.messageId == m.id) VoicePlayer.stop()
                    scope.launch {
                        state.io { deleteVoiceMessage(state.current, m.id) }
                        state.load()
                    }
                }, style = InkButtonStyle.QuietDanger)
            },
            dismissButton = { InkButton(stringResource(R.string.cancel), { deleting = null }, style = InkButtonStyle.Quiet) },
        )
    }
    retranscribing?.let { m ->
        val audioPath = m.audioPath
        if (audioPath != null) {
            val ctx = LocalContext.current
            RetranscribeDialog(
                lib = state.lib,
                initialModel = m.model.ifEmpty { SpeechPrefs(ctx).load().model },
                initialLanguage = m.lang.ifEmpty { SpeechPrefs(ctx).load().language },
                onDismiss = { retranscribing = null },
                onConfirm = { chosenModel, chosenLang ->
                    retranscribing = null
                    SpeechQueue.queue(
                        audioPath,
                        SpeechPrefs(ctx).load().jobOptions(again = true, lang = chosenLang, model = chosenModel),
                        user = true,
                    )
                },
            )
        }
    }
}

@Composable
private fun voiceBodyStyle() = if (voiceEnabled()) MaterialTheme.typography.bodyLarge
    else MaterialTheme.typography.bodyLarge.copy(fontFamily = ReadingFont, fontSize = 17.sp, lineHeight = 27.sp)

@Composable
private fun DaySeparator(day: LocalDate) {
    val ink = LocalInkColors.current
    val today = LocalDate.now()
    val text = when (day) {
        today -> stringResource(R.string.voice_today)
        today.minusDays(1) -> stringResource(R.string.voice_yesterday)
        else -> day.format(DateTimeFormatter.ofLocalizedDate(FormatStyle.LONG).withLocale(androidx.compose.ui.platform.LocalConfiguration.current.locales[0]))
    }
    // A rule either side of the day, as in the prototype.
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp), modifier = Modifier.fillMaxWidth().padding(vertical = 4.dp)) {
        Box(Modifier.weight(1f).height(1.dp).background(ink.outline))
        Text(text, style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.SemiBold), color = ink.onSurfaceMuted)
        Box(Modifier.weight(1f).height(1.dp).background(ink.outline))
    }
}

private fun timeOf(ms: Long): String =
    java.time.Instant.ofEpochMilli(ms).atZone(ZoneId.systemDefault()).toLocalTime()
        .format(DateTimeFormatter.ofLocalizedTime(FormatStyle.SHORT).withLocale(Locale.getDefault()))

@OptIn(ExperimentalFoundationApi::class, androidx.compose.material3.ExperimentalMaterial3Api::class)
@Composable
private fun MessageRow(
    state: VoiceNotesState,
    message: VoiceMessage,
    onEdit: () -> Unit,
    onMove: () -> Unit,
    onDelete: () -> Unit,
    onRetranscribe: () -> Unit,
    show: (String) -> Unit,
) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    val clipboard = LocalClipboardManager.current
    val scope = rememberCoroutineScope()
    var menu by remember { mutableStateOf(false) }
    // Flow 5: every message starts at the leading edge, as in the prototype; voice notes are
    // 520 wide cards, typed ones a tinted bubble with the time after the text.
    val lumen = voiceEnabled()
    Row(Modifier.fillMaxWidth(), horizontalArrangement = if (lumen) Arrangement.End else Arrangement.Start) {
        Box {
            val shape = RoundedCornerShape(18.dp)
            val voice = message.kind == VoiceMessageKind.Voice
            Column(
                verticalArrangement = Arrangement.spacedBy(Spacing.s2),
                modifier = Modifier
                    .then(if (lumen) {
                        Modifier.widthIn(max = 440.dp).fillMaxWidth(0.86f).lumenCard()
                    } else {
                        Modifier
                            .then(if (voice) Modifier.widthIn(max = 520.dp).fillMaxWidth() else Modifier.widthIn(max = 520.dp))
                            .clip(shape)
                            .background(if (message.kind == VoiceMessageKind.Text) AssistantMessagesTokens.mine(ink) else ink.surfaceRaised)
                            .then(if (message.kind == VoiceMessageKind.Text) Modifier else Modifier.border(1.dp, ink.outline, shape))
                    })
                    .combinedClickable(onClick = {}, onLongClick = { menu = true }, onLongClickLabel = stringResource(R.string.voice_more))
                    .padding(start = if (voice) 12.dp else 16.dp, end = 16.dp, top = if (voice) 12.dp else 10.dp, bottom = if (voice) 12.dp else 10.dp)
                    .testTag("voiceMessage"),
            ) {
                when (message.kind) {
                    VoiceMessageKind.Text -> {
                        val time = voiceTime(timeOf(message.atMs))
                        Text(
                            buildAnnotatedString {
                                append(message.text)
                                withStyle(SpanStyle(color = ink.onSurfaceMuted, fontFamily = androidx.compose.ui.text.font.FontFamily.Default, fontSize = 12.sp)) { append("   $time") }
                            },
                            style = voiceBodyStyle(),
                            color = ink.onSurface,
                        )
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
                        Text(voiceTime(timeOf(message.atMs)), style = MaterialTheme.typography.labelSmall, color = ink.onSurfaceMuted)
                    }
                    VoiceMessageKind.Voice -> VoiceBubble(state, message, onMore = { menu = true })
                }
            }
            // The message's actions: an M3 menu on tablets, one sheet on phones with the message first (R15).
            val actions = buildList<MessageAction> {
                if (message.text.isNotEmpty()) {
                    add(MessageAction(stringResource(R.string.voice_copy), R.drawable.ic_copy) { clipboard.setText(AnnotatedString(message.text)) })
                }
                add(MessageAction(stringResource(if (message.kind == VoiceMessageKind.Voice) R.string.voice_edit_transcript else R.string.voice_edit), R.drawable.ic_text) { onEdit() })
                if (message.kind == VoiceMessageKind.Voice && message.audioPath != null) {
                    add(
                        MessageAction(stringResource(R.string.voice_transcribe_again), R.drawable.ic_kb_repeat, trailing = stringResource(R.string.voice_accurate)) {
                            SpeechQueue.queue(message.audioPath, SpeechPrefs(context).load().jobOptions(again = true), user = true)
                        },
                    )
                    add(
                        MessageAction(stringResource(R.string.speech_retranscribe_with_options), R.drawable.ic_settings) {
                            onRetranscribe()
                        },
                    )
                    // Another language for a message the detection got wrong (AUD-07 point 7).
                    SpeechSettings.languages.filter { it != "auto" && it != message.lang }.take(3).forEach { code ->
                        add(
                            MessageAction(stringResource(R.string.voice_transcribe_in, languageName(code)), null) {
                                SpeechQueue.queue(message.audioPath, SpeechPrefs(context).load().jobOptions(again = true, lang = code), user = true)
                            },
                        )
                    }
                }
                add(MessageAction(stringResource(R.string.voice_move_to_note), R.drawable.ic_note) { onMove() })
                if (message.text.isNotEmpty()) {
                    add(
                        MessageAction(stringResource(R.string.voice_make_task), R.drawable.ic_tasks) {
                            scope.launch {
                                val ok = withContext(Dispatchers.IO) {
                                    runCatching { KnowledgeBridge.library(state.repository.library).todoAdd("todo.txt", SpeechLogic.taskText(message)) }.isSuccess
                                }
                                show(uiResources.getString(if (ok) R.string.voice_task_added else R.string.toast_action_failed))
                            }
                        },
                    )
                }
                add(MessageAction(stringResource(R.string.voice_delete), R.drawable.ic_trash, danger = true) { onDelete() })
            }
            if (!org.inkstead.app.ui.currentWidthClass().isCompact) {
                InkDropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                    actions.forEach { a ->
                        DropdownMenuItem(
                            text = { Text(a.label, color = if (a.danger) ink.danger else ink.onSurface) },
                            leadingIcon = if (a.icon != null) {
                                { Icon(painterResource(a.icon), null, tint = if (a.danger) ink.danger else ink.onSurfaceMuted) }
                            } else {
                                null
                            },
                            trailingIcon = if (a.trailing != null) {
                                { Text(a.trailing, style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted) }
                            } else {
                                null
                            },
                            onClick = { menu = false; a.onClick() },
                        )
                    }
                }
            } else if (menu) {
                org.inkstead.app.design.InkBottomSheet(onDismissRequest = { menu = false }, modifier = Modifier.testTag("voiceMessageSheet")) {
                    Column(Modifier.padding(horizontal = Spacing.s4).padding(bottom = Spacing.s2)) {
                        when (message.kind) {
                            VoiceMessageKind.Voice -> VoiceBubble(state, message, onMore = {})
                            else -> Text(
                                message.text,
                                style = MaterialTheme.typography.bodyLarge.copy(fontFamily = ReadingFont),
                                color = ink.onSurface,
                                maxLines = 6,
                                overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis,
                            )
                        }
                    }
                    androidx.compose.material3.HorizontalDivider(color = ink.outline)
                    Column(Modifier.verticalScroll(rememberScrollState()).padding(bottom = Spacing.s4)) {
                        actions.forEach { a ->
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(Spacing.s4),
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .heightIn(min = 52.dp)
                                    .clickable(role = androidx.compose.ui.semantics.Role.Button) { menu = false; a.onClick() }
                                    .padding(horizontal = Spacing.s6),
                            ) {
                                if (a.icon != null) {
                                    Icon(painterResource(a.icon), null, tint = if (a.danger) ink.danger else ink.onSurfaceMuted, modifier = Modifier.size(22.dp))
                                } else {
                                    Spacer(Modifier.size(22.dp))
                                }
                                Text(a.label, style = MaterialTheme.typography.bodyLarge, color = if (a.danger) ink.danger else ink.onSurface, modifier = Modifier.weight(1f))
                                a.trailing?.let { Text(it, style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted) }
                            }
                        }
                    }
                }
            }
        }
    }
}

/**
 * A voice note (flow 5): the play button on the accent container (the accent while it plays), the
 * waveform, the time ("0:05 / 0:12" while playing) and More; then the transcript or its state; then
 * the time, the language and "On device".
 */
@Composable
private fun VoiceBubble(state: VoiceNotesState, message: VoiceMessage, onMore: () -> Unit) {
    val ink = LocalInkColors.current
    val scope = rememberCoroutineScope()
    val player by VoicePlayer.state.collectAsState()
    val file = state.file(message.audioPath)
    val current = player?.messageId == message.id
    val playing = current && player?.playing == true
    val position = if (current) player?.positionMs ?: 0 else 0
    val toggle: () -> Unit = {
        file?.let { f ->
            message.audioPath?.let { scope.launch { state.reloadTranscript(it) } }
            VoicePlayer.toggle(message.id, f.path)
        }
    }
    val time = if (current && position > 0) "${AudioTime.format(position)} / ${AudioTime.format(message.durationMs)}" else AudioTime.format(message.durationMs)
    if (voiceEnabled()) {
        val levels = message.audioPath?.let(org.inkstead.app.lumen.voice.LocalVoiceWaveforms.current::get)
        LumenVoicePlayback(playing, file != null, org.inkstead.app.audio.AudioTimeline.fraction(position, message.durationMs), time, toggle, onMore, levels = levels)
    } else {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Surface(
                onClick = toggle,
                enabled = file != null,
                shape = CircleShape,
                color = when {
                    file == null -> ink.surfaceSunken
                    playing -> ink.accent
                    else -> AssistantMessagesTokens.mine(ink)
                },
                contentColor = if (playing) ink.onAccent else if (file != null) ink.accent else ink.onSurfaceMuted,
                modifier = Modifier.size(Size.hitTarget).padding(5.dp).testTag("voicePlay"),
            ) {
                Box(contentAlignment = Alignment.Center) {
                    Icon(
                        painterResource(if (playing) R.drawable.ic_pause else R.drawable.ic_play),
                        contentDescription = stringResource(if (playing) R.string.voice_pause else R.string.voice_play),
                        modifier = Modifier.size(18.dp),
                    )
                }
            }
            Bars(progress = if (current && message.durationMs > 0) position.toFloat() / message.durationMs else 0f, seed = message.id.hashCode(), modifier = Modifier.weight(1f, fill = false))
            Spacer(Modifier.weight(1f))
            Text(
                time,
                style = MaterialTheme.typography.labelLarge,
                color = ink.onSurfaceMuted,
            )
            InkIconButton(painterResource(R.drawable.ic_more), stringResource(R.string.voice_more), onMore, modifier = Modifier.size(Size.hitTarget).testTag("voiceMore"), tint = ink.onSurfaceMuted, iconModifier = Modifier.size(20.dp))
        }
    }
    val waiting = message.transcript == TranscriptState.WaitingModel
    when (message.transcript) {
        TranscriptState.Queued, TranscriptState.Running, TranscriptState.Paused -> Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            modifier = Modifier.padding(start = 4.dp),
        ) {
            PulseDot(ink.accent)
            Text(stringResource(R.string.voice_transcribing), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
        }
        TranscriptState.WaitingModel -> WaitingForModel(Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)))
        TranscriptState.NoSpeech -> Text(stringResource(R.string.voice_no_speech), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted, modifier = Modifier.padding(start = 4.dp))
        TranscriptState.Failed -> Text(
            if (message.message.isEmpty()) stringResource(R.string.speech_failed) else stringResource(R.string.speech_failed_reason, SpeechErrors.clean(message.message)),
            style = MaterialTheme.typography.bodyMedium,
            color = ink.danger,
            modifier = Modifier.padding(start = 4.dp),
        )
        TranscriptState.Done, TranscriptState.NotStarted -> {
            val t = message.audioPath?.let { state.transcripts[it] }
            Box(Modifier.padding(start = 4.dp)) {
                if (t != null && t.cues.isNotEmpty()) {
                    TranscriptWords(t.cues, if (current) position else null) { ms -> file?.let { VoicePlayer.play(message.id, it.path, ms) } }
                } else if (message.text.isNotEmpty()) {
                    Text(message.text, style = voiceBodyStyle(), color = ink.onSurface)
                }
            }
        }
    }
    val meta = buildList {
        add(voiceTime(timeOf(message.atMs)))
        if (waiting) add(stringResource(R.string.voice_not_transcribed)) else if (message.lang.isNotEmpty()) add(languageName(message.lang))
        add(stringResource(R.string.voice_meta_on_device))
    }
    Text(meta.joinToString(" · "), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted, modifier = Modifier.padding(start = 4.dp))
}

/** A small dot that fades in and out while something runs; still when animations are off. */
@Composable
private fun PulseDot(color: Color, size: androidx.compose.ui.unit.Dp = 8.dp) {
    val pulse = !voiceStill() && org.inkstead.app.display.EinkMotion.scaleFactor > 0f
    var on by remember { mutableStateOf(true) }
    LaunchedEffect(pulse) {
        while (pulse) {
            delay(600)
            on = !on
        }
    }
    Box(Modifier.size(size).clip(CircleShape).alpha(if (on || !pulse) 1f else 0.35f).background(color))
}

/** Waveform bars, 3 wide; the played part in the accent. Heights come from the id, not the audio. */
@Composable
private fun Bars(progress: Float, seed: Int, modifier: Modifier) {
    val ink = LocalInkColors.current
    val heights = remember(seed) { org.inkstead.app.audio.waveform(seed, 50) }
    val muted = AssistantMessagesTokens.wave(ink)
    val accent = ink.accent
    androidx.compose.foundation.Canvas(modifier.width(248.dp).height(26.dp).clearAndSetSemantics { }) {
        val w = 3.dp.toPx()
        val gap = 2.dp.toPx()
        val n = ((size.width + gap) / (w + gap)).toInt().coerceAtMost(heights.size)
        val rtl = layoutDirection == LayoutDirection.Rtl
        for (i in 0 until n) {
            val h = (size.height * heights[i]).coerceAtLeast(4.dp.toPx())
            val x = if (rtl) size.width - (i + 1) * w - i * gap else i * (w + gap)
            drawRoundRect(
                if (i.toFloat() / n < progress) accent else muted,
                androidx.compose.ui.geometry.Offset(x, (size.height - h) / 2),
                androidx.compose.ui.geometry.Size(w, h),
                androidx.compose.ui.geometry.CornerRadius(w / 2),
            )
        }
    }
}

/** The live transcript as the newest message while a voice note records (flow 5). */
@Composable
private fun LiveCard(live: LiveTranscript?) {
    val ink = LocalInkColors.current
    // Flow 5: "Live transcript · 0:08", the time recorded so far.
    val recording by VoiceNoteRecorder.live.collectAsState()
    var now by remember { mutableStateOf(android.os.SystemClock.elapsedRealtime()) }
    LaunchedEffect(recording?.startedAt) {
        while (recording != null) {
            now = android.os.SystemClock.elapsedRealtime()
            kotlinx.coroutines.delay(500)
        }
    }
    val elapsed = recording?.let { (now - it.startedAt).coerceAtLeast(0) } ?: 0L
    val clock = org.inkstead.app.audio.AudioTime.format(elapsed, org.inkstead.app.audio.AudioTime.wantsArabicDigits(androidx.compose.ui.platform.LocalConfiguration.current.locales[0]))
    val shape = RoundedCornerShape(18.dp)
    val label = stringResource(R.string.voice_live_label)
    Column(
        verticalArrangement = Arrangement.spacedBy(6.dp),
        modifier = Modifier
            .widthIn(max = 520.dp)
            .fillMaxWidth()
            .clip(shape)
            .background(ink.surfaceRaised)
            .then(if (voiceEnabled()) Modifier else Modifier.border(1.5.dp, ink.accent, shape))
            .padding(horizontal = 16.dp, vertical = 12.dp)
            .semantics(mergeDescendants = true) { contentDescription = label }
            .testTag("voiceLive"),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            PulseDot(ink.accent)
            Text(stringResource(R.string.voice_live_header, voiceTime(clock)), style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.SemiBold), color = ink.accent)
        }
        if (live != null) LiveTranscriptText(live) else Text(stringResource(R.string.voice_live_listening), style = MaterialTheme.typography.bodyLarge.copy(fontFamily = ReadingFont, fontSize = 17.sp), color = ink.onSurfaceMuted)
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
            val words: @Composable () -> Unit = {
                androidx.compose.runtime.CompositionLocalProvider(LocalLayoutDirection provides if (rtl) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                    FlowRow(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        for (c in range) {
                            cues[c].words.forEachIndexed { w, word ->
                                val here = now?.first == c && now.second == w
                                Text(
                                    word.text,
                                    style = MaterialTheme.typography.bodyLarge.copy(
                                        fontFamily = ReadingFont,
                                        fontSize = 17.sp,
                                        lineHeight = 27.sp,
                                        textDecoration = if (word.lowConfidence) TextDecoration.Underline else null,
                                    ),
                                    color = if (here) ink.onAccent else ink.onSurface,
                                    modifier = Modifier
                                        .clip(RoundedCornerShape(5.dp))
                                        .background(if (here) ink.accent else Color.Transparent)
                                        .clickable(role = Role.Button) { onSeek(word.atMs) }
                                        .padding(horizontal = if (here) 3.dp else 1.dp),
                                )
                            }
                        }
                    }
                }
            }
            if (voiceEnabled()) {
                val start = cues[range.first].startMs
                LumenCue(AudioTime.format(start), now?.first?.let { it in range } == true, { onSeek(start) }, words)
            } else {
                words()
            }
        }
    }
}

// Composer

@Composable
private fun Composer(state: VoiceNotesState, show: (String) -> Unit) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    val scope = rememberCoroutineScope()
    val live by VoiceNoteRecorder.live.collectAsState()
    val level by VoiceNoteRecorder.level.collectAsState()
    var classicDraft by remember { mutableStateOf("") }
    val lumen = voiceEnabled()
    val path = state.current
    val text = if (lumen) state.drafts[path].orEmpty() else classicDraft
    fun updateDraft(value: String) {
        if (!lumen) classicDraft = value
        else if (value.isEmpty()) state.drafts.remove(path)
        else state.drafts[path] = value
    }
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
            state.io { addVoicePhoto(ensureConversation(state.current), tmp.path, "") }
            tmp.delete()
            state.load()
        }
    }
    // Flow 1: the library's Record starts a locked recording once the microphone may be used.
    var startWhenAllowed by remember { mutableStateOf(false) }
    val permission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        if (!granted) askMic = true
        if (granted && startWhenAllowed) {
            startWhenAllowed = false
            if (VoiceNoteRecorder.live.value == null) {
                VoiceNoteRecorder.start(context, state.lib, state.current, true)?.let {
                    show(uiResources.getString(if (org.inkstead.app.audio.AudioRecorder.isRecording) R.string.voice_notebook_recording else R.string.toast_action_failed))
                }
            }
        } else if (!granted) {
            startWhenAllowed = false
        }
    }

    fun start(locked: Boolean): Boolean {
        if (ContextCompat.checkSelfPermission(context, Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
            permission.launch(Manifest.permission.RECORD_AUDIO)
            return false
        }
        val failure = VoiceNoteRecorder.start(context, state.lib, state.current, locked)
        if (failure != null) {
            show(uiResources.getString(if (org.inkstead.app.audio.AudioRecorder.isRecording) R.string.voice_notebook_recording else R.string.toast_action_failed))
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
                VoiceNoteRecorder.Result.TooShort -> show(uiResources.getString(R.string.voice_too_short))
                is VoiceNoteRecorder.Result.Failed -> show(result.error.message ?: uiResources.getString(R.string.toast_action_failed))
            }
        }
    }

    LaunchedEffect(state.loaded) {
        if (!state.loaded || !VoiceNotesRequest.recordOnOpen) return@LaunchedEffect
        VoiceNotesRequest.recordOnOpen = false
        // Into the inbox: a new voice note, as the prototype's Record does.
        state.current = VoiceConversation.INBOX
        if (live != null) return@LaunchedEffect
        if (ContextCompat.checkSelfPermission(context, Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
            startWhenAllowed = true
        }
        start(locked = true)
    }

    fun sendText() {
        val t = text.trim()
        if (t.isEmpty()) return
        updateDraft("")
        scope.launch {
            state.io { addVoiceText(ensureConversation(path), t) }
            state.load()
        }
    }

    // Flow 5: the field and the 64 dp microphone in one row, "Hold to talk · tap to lock" over the
    // microphone. While a note records the row becomes the recording bar; the microphone stays in
    // the same place in the tree, so the finger that holds it keeps its gesture.
    val locked = live?.locked == true
    Box(Modifier.fillMaxWidth()) {
        Column(Modifier.fillMaxWidth().background(if (recordingHere) ink.surfaceRaised else if (lumen) ink.surface else ink.surfaceSunken)) {
            if (recordingHere) HorizontalRule()
            if (!recordingHere) {
                Text(
                    stringResource(if (settings.recordMode == RecordMode.Hold) R.string.voice_hold_hint else R.string.voice_tap_hint),
                    style = MaterialTheme.typography.labelMedium,
                    color = ink.onSurfaceMuted,
                    modifier = Modifier.align(Alignment.End).padding(end = if (lumen) 12.dp else 24.dp, top = 6.dp),
                )
            }
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(if (lumen) 8.dp else 14.dp),
                modifier = Modifier.fillMaxWidth().heightIn(min = if (recordingHere) 96.dp else 0.dp).padding(
                    start = if (lumen) 12.dp else 24.dp,
                    end = if (lumen) 12.dp else 24.dp,
                    top = if (recordingHere) 12.dp else 4.dp,
                    bottom = if (recordingHere) 12.dp else if (lumen) 16.dp else 18.dp,
                ),
            ) {
                if (lumen && !recordingHere) {
                    InkIconButton(
                        painterResource(R.drawable.ic_image),
                        stringResource(R.string.voice_add_photo),
                        { photo.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)) },
                        tint = ink.onSurfaceMuted,
                    )
                }
                Box(Modifier.weight(1f)) {
                    if (recordingHere) {
                        RecordingBar(live!!, level, onCancel = { VoiceNoteRecorder.cancel(); show(uiResources.getString(R.string.voice_discarded)) })
                    } else {
                        org.inkstead.inkdesign.InkComposer(
                            text = text,
                            onTextChange = ::updateDraft,
                            placeholder = stringResource(R.string.voice_type_hint),
                            sendLabel = stringResource(R.string.voice_send),
                            onSend = { sendText() },
                            maxLines = 4,
                            filled = lumen,
                            accessory = if (lumen) {
                                if (text.isBlank()) ({}) else null
                            } else {
                                {
                                    InkIconButton(painterResource(R.drawable.ic_image), stringResource(R.string.voice_add_photo), { photo.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)) }, tint = ink.onSurface)
                                }
                            },
                            modifier = Modifier
                                .fillMaxWidth()
                                // A hardware Enter adds the note, as the hint says; Shift+Enter starts a
                                // new line. Both halves of the key press stay in the field.
                                .onPreviewKeyEvent { e ->
                                    if ((e.key != Key.Enter && e.key != Key.NumPadEnter) || e.isShiftPressed) return@onPreviewKeyEvent false
                                    if (e.type == KeyEventType.KeyDown) sendText()
                                    true
                                }
                                .testTag("voiceText"),
                        )
                    }
                }
                MicButton(
                    recording = recordingHere,
                    locked = locked,
                    mode = settings.recordMode,
                    onStart = ::start,
                    onFinish = ::finish,
                    onCancel = { VoiceNoteRecorder.cancel(); show(uiResources.getString(R.string.voice_discarded)) },
                    onLock = { VoiceNoteRecorder.lock(); show(uiResources.getString(R.string.voice_locked_toast)) },
                )
            }
        }
        // While held: the Lock pill above the microphone; a tap there locks too.
        if (recordingHere && !locked) {
            Surface(
                onClick = { VoiceNoteRecorder.lock(); show(uiResources.getString(R.string.voice_locked_toast)) },
                shape = RoundedCornerShape(29.dp),
                color = ink.surfaceRaised,
                border = androidx.compose.foundation.BorderStroke(1.dp, ink.outline),
                shadowElevation = if (voiceEnabled()) voiceShadow() else 6.dp,
                modifier = Modifier.align(Alignment.TopEnd).padding(end = 27.dp).offset(y = (-116).dp).width(58.dp).heightIn(min = 108.dp).testTag("voiceLock"),
            ) {
                Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp), modifier = Modifier.padding(top = 12.dp, bottom = 12.dp)) {
                    Icon(painterResource(R.drawable.ic_chevron_up), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(18.dp))
                    Icon(painterResource(R.drawable.ic_lock), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(18.dp))
                    Text(stringResource(R.string.voice_slide_lock), style = MaterialTheme.typography.labelSmall, color = ink.onSurfaceMuted)
                }
            }
        }
    }
    if (askMic) {
        InkAlertDialog(
            onDismissRequest = { askMic = false },
            title = { Text(stringResource(R.string.audio_mic_denied_title)) },
            text = { Text(stringResource(R.string.voice_mic_off_body)) },
            // Flow 5: Open Settings, where the microphone is turned on, and Cancel.
            confirmButton = {
                InkButton(stringResource(R.string.speech_open_settings), {
                        askMic = false
                        val intent = android.content.Intent(android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS, android.net.Uri.fromParts("package", context.packageName, null))
                        runCatching { context.startActivity(intent.addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK)) }
                    }, style = InkButtonStyle.Quiet)
            },
            dismissButton = { InkButton(stringResource(R.string.cancel), { askMic = false }, style = InkButtonStyle.Quiet) },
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
    Column(verticalArrangement = Arrangement.spacedBy(Spacing.s1), modifier = Modifier.fillMaxWidth()) {
        // The last lines: older text scrolls off the top.
        Text(
            text.subSequence((text.length - LIVE_CHARS).coerceAtLeast(0), text.length),
            style = voiceBodyStyle(),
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
private fun HorizontalRule() {
    Box(Modifier.fillMaxWidth().height(1.dp).background(LocalInkColors.current.outline))
}

/** While a voice note records (flow 5): the red dot, the time, the level and the way to cancel. */
@Composable
private fun RecordingBar(live: VoiceNoteRecorder.Live, level: Float, onCancel: () -> Unit) {
    val ink = LocalInkColors.current
    val rtl = LocalLayoutDirection.current == LayoutDirection.Rtl
    var elapsed by remember { mutableStateOf(0L) }
    LaunchedEffect(live) {
        while (true) {
            elapsed = VoiceNoteRecorder.elapsedMs()
            delay(200)
        }
    }
    val lumen = voiceEnabled()
    val levels = remember { mutableStateOf(if (lumen) emptyList<Float>() else List(48) { 0f }) }
    LaunchedEffect(level) { levels.value = levels.value.takeLast(47) + level }
    if (lumen) {
        LumenRecordingBar(AudioTime.format(elapsed), levels.value, live.locked, onCancel)
        return
    }
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(16.dp),
        modifier = Modifier.fillMaxWidth().testTag("voiceRecordingBar"),
    ) {
        PulseDot(ink.danger, 12.dp)
        Text(AudioTime.format(elapsed), style = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.SemiBold), color = ink.onSurface, modifier = Modifier.widthIn(min = 44.dp))
        Row(horizontalArrangement = Arrangement.spacedBy(3.dp), verticalAlignment = Alignment.CenterVertically, modifier = Modifier.weight(1f).height(34.dp).clearAndSetSemantics { }) {
            levels.value.forEach { v -> Box(Modifier.width(3.dp).height((6 + 28 * v).dp).clip(RoundedCornerShape(2.dp)).background(RecordingBarTokens.recorded(ink))) }
        }
        if (live.locked) {
            InkButton(stringResource(R.string.cancel), onCancel, style = InkButtonStyle.Quiet, icon = painterResource(R.drawable.ic_chevron_left), modifier = Modifier.testTag("voiceCancel"))
        } else {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                Icon(painterResource(R.drawable.ic_chevron_left), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(16.dp))
                Text(stringResource(R.string.voice_release_cancel), style = MaterialTheme.typography.labelLarge, color = ink.onSurfaceMuted)
            }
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
    // Flow 5: while a held recording runs, letting go sends it ("Release to send").
    val label = stringResource(
        when {
            recording && mode == RecordMode.Hold && !locked -> R.string.voice_release_send
            recording -> R.string.voice_send
            else -> R.string.voice_record
        },
    )
    // The gesture outlives a recomposition (a hold starts the recording), so it reads the latest
    // values instead of restarting with them.
    val isRecording by androidx.compose.runtime.rememberUpdatedState(recording)
    val isLocked by androidx.compose.runtime.rememberUpdatedState(locked)
    val start by androidx.compose.runtime.rememberUpdatedState(onStart)
    val finish by androidx.compose.runtime.rememberUpdatedState(onFinish)
    val cancel by androidx.compose.runtime.rememberUpdatedState(onCancel)
    val lock by androidx.compose.runtime.rememberUpdatedState(onLock)
    val lumen = voiceEnabled()
    val micBg = when {
        lumen && recording -> ink.danger
        lumen -> ink.accentContainer
        else -> ink.accent
    }
    val micTint = when {
        lumen && recording -> ink.onDanger
        lumen -> ink.onAccentContainer
        else -> ink.onAccent
    }
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            .size(if (lumen) 56.dp else 64.dp)
            .recordingLight(lumen && recording)
            .clip(if (lumen) RoundedCornerShape(16.dp) else CircleShape)
            .background(micBg)
            .semantics {
                role = Role.Button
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
            painterResource(if (recording && locked) R.drawable.ic_send else R.drawable.ic_mic),
            contentDescription = null,
            tint = micTint,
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
                InkTextField(value, { value = it }, title, modifier = Modifier.testTag("voiceDialogText"), showLabel = false)
            }
        },
        confirmButton = { InkButton(confirm, { onConfirm(value.trim()) }, style = InkButtonStyle.Quiet, enabled = value.isNotBlank()) },
        dismissButton = { InkButton(stringResource(R.string.cancel), onDismiss, style = InkButtonStyle.Quiet) },
    )
}

@Composable
private fun MoveDialog(state: VoiceNotesState, message: VoiceMessage, onDismiss: () -> Unit, show: (String) -> Unit) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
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
            if (note != null) show(uiResources.getString(R.string.voice_moved, note.substringAfterLast('/').removeSuffix(".md")))
            state.load()
        }
    }
    InkAlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.voice_move_to_note)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                InkTextField(title, { title = it }, stringResource(R.string.voice_new_note_name), modifier = Modifier.fillMaxWidth(), lines = 2)
                InkButton(stringResource(R.string.voice_move_new_note), { move(null) }, style = InkButtonStyle.Quiet, enabled = title.isNotBlank())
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
        dismissButton = { InkButton(stringResource(R.string.cancel), onDismiss, style = InkButtonStyle.Quiet) },
    )
}

/** One action on a voice note, shared by the tablet menu and the phone sheet (R15). */
private class MessageAction(val label: String, val icon: Int?, val danger: Boolean = false, val trailing: String? = null, val onClick: () -> Unit)
