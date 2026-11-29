// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.listen

import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import java.io.File
import java.util.Locale
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.ai.AiConsentSheet
import org.inkstead.app.ai.AiPlan
import org.inkstead.app.ai.AiService
import org.inkstead.app.audio.AudioLibrary
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.reader.ReaderSheetOrDialog
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkPlayButton
import org.inkstead.inkdesign.InkSegmented
import kotlin.coroutines.resume

// AUD-26 (design f5-m12 "Listen to a note", "Listen as a conversation"), as Apple #868 and HarmonyOS #883: a note read
// aloud with the device's own voices, at 1×, 1.25× or 1.5×. Reading aloud is not an AI feature: the core writes the
// script (headings, lists and formulas said in words) and NoteSpeaker reads it. "As a conversation" needs AI and its
// Listen switch: the engine writes a dialogue from the notes, read with two system voices. "Save as recording" keeps
// the spoken version as a recording of the notebook (or beside a Markdown note).

/** The times and words of the Listen panel. Pure, for the tests. */
object ListenText {
    /** About 160 words a minute at 1×; the system voice gives no durations. */
    const val WORDS_PER_SECOND = 160.0 / 60.0

    val SPEEDS = listOf(1f, 1.25f, 1.5f)

    /** How long [script] takes at [speed], in seconds (an estimate from its words). */
    fun seconds(script: List<ListenUtterance>, speed: Float): Double {
        val words = script.sumOf { u -> u.text.split(Regex("\\s+")).count { it.isNotEmpty() } }
        return words / (WORDS_PER_SECOND * maxOf(speed, 0.5f))
    }

    /** "1:55". */
    fun clock(seconds: Double): String {
        val s = maxOf(0, Math.round(seconds).toInt())
        return "%d:%02d".format(Locale.ROOT, s / 60, s % 60)
    }

    /** The language to pick a voice for: the utterance's own, else the note's. */
    fun language(lang: String, note: String): String = lang.ifEmpty { note }

    /** "1.25×". */
    fun speedLabel(speed: Float): String = (if (speed == speed.toInt().toFloat()) speed.toInt().toString() else speed.toString()) + "×"
}

/**
 * Listen to a note: its script, where the voice is, play and pause, the speed, "As a conversation" and "Save as
 * recording". [markdown] is a note view to read instead of the whole note (Listen in the Views panel).
 */
class ListenModel(
    context: Context,
    val service: AiService,
    private val audio: AudioLibrary?,
    val path: String,
    val title: String,
    private val notebookId: String?,
    private val markdown: String? = null,
    viewName: String? = null,
    /** AI on and its Listen switch on, an engine chosen: "As a conversation" shows (never for a view). */
    conversationOn: Boolean = false,
    private val key: () -> String? = { null },
) {
    private val appContext = context.applicationContext
    private val main = Handler(Looper.getMainLooper())

    /** "Key points · Pendulum lab" for a view, else the note's title. */
    val subtitle: String = viewName?.let { "$it · $title" } ?: title

    /** The language of the note's own text, for pieces without one: the app's. */
    val noteLang: String = Locale.getDefault().language.ifEmpty { "en" }
    val conversationAllowed: Boolean = conversationOn && markdown == null

    var script by mutableStateOf<List<ListenUtterance>>(emptyList())
        private set

    /** The piece being read. */
    var index by mutableIntStateOf(0)
        private set
    var playing by mutableStateOf(false)
        private set
    var speed by mutableStateOf(1f)
        private set
    var conversation by mutableStateOf(false)
        private set
    var preparing by mutableStateOf(false)
        private set
    var saving by mutableStateOf(false)
        private set
    var failure by mutableStateOf<String?>(null)
    var saved by mutableStateOf<String?>(null)

    /** No voice for this language: Voice settings shows beside the failure. */
    var missingVoice by mutableStateOf(false)
        private set
    var consent by mutableStateOf<AiPlan?>(null)
        private set

    private var startIndex = 0
    private val voiceCache = HashMap<String, List<String>>()
    private val speaker = NoteSpeaker(appContext) {}.also { s ->
        s.onUtterance = { i -> main.post { index = minOf(script.size, startIndex + i) } }
        s.onFinish = {
            main.post {
                playing = false
                index = 0
            }
        }
    }

    val total: Double get() = ListenText.seconds(script, speed)
    val elapsed: Double get() = ListenText.seconds(script.take(index), speed)

    /** "System, English": the voice of the note's language. */
    val language: String get() = Locale.forLanguageTag(noteLang).getDisplayLanguage(Locale.getDefault()).ifEmpty { noteLang }

    suspend fun toggle() {
        if (playing) {
            // The system voice has no pause: Play starts again at the start of this piece.
            speaker.stop()
            playing = false
            return
        }
        if (script.isEmpty()) load()
        if (script.isEmpty()) {
            // An empty notebook or unread handwriting: say so, rather than a Play that does nothing.
            if (failure == null) failure = appContext.getString(R.string.listen_nothing)
            return
        }
        start(index)
    }

    private suspend fun load() {
        preparing = true
        try {
            script = withContext(Dispatchers.IO) {
                if (markdown != null) service.listenScriptOf(markdown, noteLang) else service.listenScript(path)
            }
            index = 0
        } catch (e: RuntimeException) {
            failure = e.message ?: e.javaClass.simpleName
        } finally {
            preparing = false
        }
    }

    private fun start(at: Int) {
        failure = null
        missingVoice = false
        startIndex = at.coerceIn(0, maxOf(0, script.size - 1))
        try {
            speaker.speak(script.drop(startIndex), speed, ::voice)
            playing = true
        } catch (e: NoteSpeaker.NoVoice) {
            playing = false
            missingVoice = true
            failure = appContext.getString(R.string.listen_no_voice, Locale.forLanguageTag(e.lang).getDisplayLanguage(Locale.getDefault()).ifEmpty { e.lang })
        }
    }

    fun changeSpeed(value: Float) {
        speed = value
        if (playing) start(index)
    }

    fun stop() {
        speaker.stop()
        playing = false
    }

    fun close() {
        stop()
        speaker.shutdown()
    }

    /** The voice for a piece: one voice for the note, two for a conversation. */
    private fun voice(lang: String, who: Int): String? {
        val l = ListenText.language(lang, noteLang)
        val voices = speaker.voices()
        val region = NoteSpeaker.regionOf()
        if (conversation) {
            val pair = voiceCache.getOrPut(l) { service.conversationVoices(l, voices, region) }
            return if (pair.isEmpty()) null else pair[who % pair.size]
        }
        return service.pickVoice(l, voices, null, region)
    }

    suspend fun makeConversation() {
        if (!conversationAllowed || preparing) return
        stop()
        preparing = true
        failure = null
        try {
            val plan = withContext(Dispatchers.IO) { service.prepareListenConversation(path, key()) }
            if (plan.needsConsent) consent = plan else write(plan)
        } catch (e: RuntimeException) {
            preparing = false
            failure = e.message ?: e.javaClass.simpleName
        }
    }

    suspend fun approve() {
        val plan = consent ?: return
        consent = null
        write(plan)
    }

    suspend fun decline() {
        val plan = consent
        consent = null
        if (plan != null) withContext(Dispatchers.IO) { runCatching { service.run(plan, false, service.newCancel(), {}, { _, _ -> }) } }
        preparing = false
    }

    private suspend fun write(plan: AiPlan) {
        try {
            val lines = withContext(Dispatchers.IO) {
                service.run(plan, true, service.newCancel(), {}, { _, _ -> })
                service.conversationScript(plan, noteLang)
            }
            preparing = false
            if (lines.isEmpty()) return
            script = lines
            conversation = true
            index = 0
            start(0)
        } catch (e: RuntimeException) {
            preparing = false
            failure = e.message ?: e.javaClass.simpleName
        }
    }

    /** "Save as recording": the spoken version as a recording of the notebook, or beside a Markdown note. */
    suspend fun saveAsRecording() {
        if (saving) return
        if (script.isEmpty()) load()
        val lib = audio ?: return
        if (script.isEmpty()) return
        stop()
        saving = true
        failure = null
        saved = null
        val spoken = script
        val dir = File(appContext.cacheDir, "listen-${System.nanoTime()}").apply { mkdirs() }
        val pieces = suspendCancellableCoroutine { cont ->
            speaker.write(spoken, speed, ::voice, dir) { result -> main.post { if (cont.isActive) cont.resume(result) } }
        }
        val target = notebookId?.let { SpokenSave.Target.Notebook(it, title) } ?: SpokenSave.Target.Note(path)
        val result = runCatching { withContext(Dispatchers.IO) { SpokenSave.save(lib, pieces.getOrThrow(), spoken, target, appContext.cacheDir) } }
        dir.deleteRecursively()
        result
            .onSuccess { saved = appContext.getString(R.string.listen_saved) }
            .onFailure { failure = appContext.getString(R.string.listen_not_saved) }
        saving = false
    }
}

/** The Listen panel (f5-m12): a dialog on tablets, a bottom sheet on phones. */
@Composable
fun ListenPanel(model: ListenModel, onClose: () -> Unit) {
    ReaderSheetOrDialog(onDismiss = onClose, tag = "listenPanel") {
        ListenContent(model, onClose)
    }
}

/** Listen itself, in a sheet ([ListenPanel]) or beside the page (NoteSidePanel, f5-m12 "Listen to a note"). */
@Composable
fun ListenContent(model: ListenModel, onClose: () -> Unit) {
    val ink = LocalInkColors.current
    val scope = rememberCoroutineScope()
    val context = LocalContext.current
    DisposableEffect(model) { onDispose { model.close() } }
    run {
        Column(
            verticalArrangement = Arrangement.spacedBy(Spacing.s3),
            modifier = Modifier.padding(horizontal = Spacing.s6).padding(bottom = Spacing.s6).verticalScroll(rememberScrollState()),
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(stringResource(R.string.listen_title), style = MaterialTheme.typography.titleLarge, color = ink.onSurface, modifier = Modifier.weight(1f).semantics { heading() })
                InkButton(stringResource(R.string.listen_close), onClose, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("listenClose"))
            }
            Text(model.subtitle, style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted, modifier = Modifier.testTag("listenSubtitle"))
            if (model.conversation) Conversation(model) else Player(model)
            model.failure?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = ink.danger, modifier = Modifier.testTag("listenFailure")) }
            if (model.missingVoice) {
                InkButton(stringResource(R.string.listen_voice_settings), {
                    runCatching { context.startActivity(Intent(NoteSpeaker.VOICE_SETTINGS_ACTION).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
                }, style = InkButtonStyle.Quiet)
            }
            model.saved?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted) }
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s3)) {
                InkButton(stringResource(R.string.listen_save), { scope.launch { model.saveAsRecording() } }, style = InkButtonStyle.Secondary, enabled = !model.saving, modifier = Modifier.testTag("listenSave"))
                if (model.saving) CircularProgressIndicator(modifier = Modifier.size(20.dp), strokeWidth = 2.dp, color = ink.accent)
            }
        }
    }
    model.consent?.let { plan ->
        AiConsentSheet(
            plan = plan,
            localAvailable = model.service.localAvailable,
            onSend = { scope.launch { model.approve() } },
            onLocal = { scope.launch { model.decline() } },
            onCancel = { scope.launch { model.decline() } },
        )
    }
}

@Composable
private fun PlayRow(model: ListenModel, trailing: @Composable () -> Unit = {}) {
    val ink = LocalInkColors.current
    val scope = rememberCoroutineScope()
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s3)) {
        InkPlayButton(
            playing = model.playing,
            playLabel = stringResource(R.string.listen_play),
            pauseLabel = stringResource(R.string.listen_pause),
            onClick = { scope.launch { model.toggle() } },
            modifier = Modifier.testTag("listenPlay"),
        )
        if (model.preparing) CircularProgressIndicator(modifier = Modifier.size(20.dp), strokeWidth = 2.dp, color = ink.accent)
        trailing()
    }
}

@Composable
private fun Speeds(model: ListenModel) {
    val label = stringResource(R.string.listen_speed)
    InkSegmented(
        options = ListenText.SPEEDS.map(ListenText::speedLabel),
        selected = ListenText.SPEEDS.indexOf(model.speed).coerceAtLeast(0),
        onSelect = { model.changeSpeed(ListenText.SPEEDS[it]) },
        modifier = Modifier.semantics { contentDescription = label }.testTag("listenSpeed"),
    )
}

@Composable
private fun Player(model: ListenModel) {
    val ink = LocalInkColors.current
    val scope = rememberCoroutineScope()
    val elapsed = ListenText.clock(model.elapsed)
    val total = ListenText.clock(model.total)
    val timesLabel = stringResource(R.string.listen_of, elapsed, total)
    // Times and progress read left to right in any app language.
    CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) {
        Column(verticalArrangement = Arrangement.spacedBy(Spacing.s1), modifier = Modifier.semantics(mergeDescendants = true) { contentDescription = timesLabel }) {
            LinearProgressIndicator(
                progress = { if (model.total > 0) (model.elapsed / model.total).toFloat().coerceIn(0f, 1f) else 0f },
                color = ink.accent,
                trackColor = ink.surfaceSunken,
                modifier = Modifier.fillMaxWidth(),
            )
            Row(Modifier.fillMaxWidth()) {
                Text(elapsed, style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted, modifier = Modifier.weight(1f))
                Text(total, style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted)
            }
        }
    }
    PlayRow(model)
    Speeds(model)
    if (model.conversationAllowed) {
        Column(
            Modifier
                .fillMaxWidth()
                .heightIn(min = 48.dp)
                .clickable(enabled = !model.preparing, role = Role.Button) { scope.launch { model.makeConversation() } }
                .padding(vertical = Spacing.s2)
                .testTag("listenConversation"),
        ) {
            Text(stringResource(R.string.listen_conversation), style = MaterialTheme.typography.bodyLarge, color = ink.onSurface)
            Text(stringResource(R.string.listen_conversation_line), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
        }
    }
    Row(Modifier.fillMaxWidth().testTag("listenVoice"), verticalAlignment = Alignment.CenterVertically) {
        Text(stringResource(R.string.listen_voice), style = MaterialTheme.typography.bodyLarge, color = ink.onSurface, modifier = Modifier.weight(1f))
        Text(stringResource(R.string.listen_system_voice, model.language), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
    }
}

@Composable
private fun Conversation(model: ListenModel) {
    val ink = LocalInkColors.current
    PlayRow(model) {
        Text(
            stringResource(R.string.listen_playing, ListenText.clock(model.elapsed), ListenText.clock(model.total)),
            style = MaterialTheme.typography.bodySmall,
            color = ink.onSurfaceMuted,
        )
    }
    Column(verticalArrangement = Arrangement.spacedBy(Spacing.s3), modifier = Modifier.testTag("listenConversationText")) {
        model.script.forEachIndexed { i, line ->
            Column(Modifier.semantics(mergeDescendants = true) {}) {
                Text(
                    stringResource(R.string.listen_voice_n, line.speaker + 1),
                    style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.SemiBold),
                    color = if (i == model.index) ink.accent else ink.onSurfaceMuted,
                )
                Text(line.text, style = MaterialTheme.typography.bodyMedium, color = ink.onSurface)
            }
        }
    }
    Text(stringResource(R.string.listen_written), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
    Speeds(model)
}
