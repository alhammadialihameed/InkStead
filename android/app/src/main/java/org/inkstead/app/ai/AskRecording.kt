// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ai

import android.content.Context
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.dp
import java.io.File
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.audio.AudioRecorder
import org.inkstead.app.audio.AudioTime
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.lumen.ai.AiOutput
import org.inkstead.app.lumen.ai.lumenAiOn
import org.inkstead.app.reader.ReaderSheetOrDialog
import org.inkstead.app.speech.SpeechPrefs
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkTextField
import org.json.JSONArray
import org.json.JSONObject

// AUD-25 (design f5-m12 "Recording: Ask", "Ask during the recording"), as Apple #870 and HarmonyOS #886: while a
// notebook records, Ask in the recording card asks about what was said so far. The core reads its live transcript
// and the note (`prepareAskLive`); the answer names the moment it refers to ("at 8:12"). Without a live transcript
// the core says so, and the panel offers to turn it on. All questions are one chat. The questions are kept with the
// recording: they go into its `.vtt` once its transcript is made (PendingRecordingQuestions).

/** The words of the panel. Pure, for the tests. */
object AskRecordingText {
    /** "8:12", for "at 8:12". */
    fun clock(ms: Long): String = AudioTime.format(ms)

    /** The core's "the live transcript is off" answer: the panel offers to turn it on. */
    fun needsLiveTranscript(message: String): Boolean {
        val m = message.lowercase()
        return "live transcript is off" in m || "turn it on to ask" in m
    }
}

/** One question and its answer; [answer] is empty while it is being made. */
data class AskRecordingEntry(val question: String, val answer: String = "", val atMs: Long? = null)

class AskRecordingModel(
    val service: AiService,
    private val context: Context,
    val notePath: String,
    /** The recording the answers' moments belong to. */
    private val recording: String,
    /** The recording's id: its questions are kept with it. */
    val recordingId: String,
    /** An encrypted or locked notebook: its questions are kept in memory only. */
    private val isPrivate: Boolean,
    private val key: () -> String?,
) {
    var question by mutableStateOf("")
    val entries = mutableStateListOf<AskRecordingEntry>()
    var running by mutableStateOf(false)
        private set
    var failure by mutableStateOf<String?>(null)
        private set
    var offersLiveTranscript by mutableStateOf(false)
        private set
    var external by mutableStateOf(false)
        private set
    var engineName by mutableStateOf("")
        private set
    var consent by mutableStateOf<AiPlan?>(null)
        private set

    /** "Turn on live transcript" was tapped: the editor starts feeding it during this recording. */
    var liveTurnedOn by mutableStateOf(false)
        private set
    private val chat = service.newChat()
    private var cancel: AiCancel? = null

    init {
        PendingRecordingQuestions.init(context)
    }

    suspend fun ask() {
        val text = question.trim()
        if (text.isEmpty() || running) return
        question = ""
        failure = null
        offersLiveTranscript = false
        running = true
        entries.add(AskRecordingEntry(text))
        try {
            val plan = withContext(Dispatchers.IO) { service.prepareAskLive(chat, notePath, recording, text, key()) }
            external = plan.engine.external
            engineName = plan.engine.name
            if (plan.needsConsent) consent = plan else send(plan)
        } catch (e: RuntimeException) {
            fail(e.message ?: e.javaClass.simpleName)
        }
    }

    suspend fun approve() {
        val plan = consent ?: return
        consent = null
        send(plan)
    }

    suspend fun decline() {
        val plan = consent
        consent = null
        if (plan != null) withContext(Dispatchers.IO) { runCatching { service.run(plan, false, service.newCancel(), {}, { _, _ -> }) } }
        running = false
        if (entries.lastOrNull()?.answer?.isEmpty() == true) entries.removeAt(entries.lastIndex)
    }

    private suspend fun send(plan: AiPlan) {
        val token = service.newCancel()
        cancel = token
        try {
            val (outcome, at) = withContext(Dispatchers.IO) {
                val o = service.run(plan, true, token, {}, { _, _ -> })
                o to service.answerTime(plan)
            }
            val last = entries.lastIndex
            if (last >= 0) {
                entries[last] = entries[last].copy(
                    answer = if (outcome.notFound) context.getString(R.string.askrec_not_found) else outcome.text,
                    atMs = at,
                )
            }
            running = false
            val answered = entries.filter { it.answer.isNotEmpty() }.map { RecordingQuestion(it.question, it.answer, it.atMs) }
            withContext(Dispatchers.IO) {
                PendingRecordingQuestions.record(recordingId, notePath, answered, isPrivate)
            }
        } catch (e: RuntimeException) {
            fail(e.message ?: e.javaClass.simpleName)
        }
    }

    private fun fail(message: String) {
        running = false
        if (entries.lastOrNull()?.answer?.isEmpty() == true) entries.removeAt(entries.lastIndex)
        offersLiveTranscript = AskRecordingText.needsLiveTranscript(message)
        failure = message
    }

    /** The live transcript on (Settings › Speech), then the question can be asked again. */
    fun turnOnLiveTranscript() {
        val prefs = SpeechPrefs(context)
        prefs.save(prefs.load().copy(liveTranscript = true))
        liveTurnedOn = true
        offersLiveTranscript = false
        failure = context.getString(R.string.askrec_live_on)
    }

    fun stop() {
        cancel?.cancel()
    }
}

/**
 * "Ask during the recording": the questions and answers so far, and the field. A dialog on tablets, a bottom sheet on
 * phones. [onPlay] plays the recording from a moment once it has stopped.
 */
@Composable
fun AskRecordingPanel(model: AskRecordingModel, onClose: () -> Unit, onPlay: ((Long) -> Unit)? = null) {
    val ink = LocalInkColors.current
    val scope = rememberCoroutineScope()
    val close = {
        model.stop()
        onClose()
    }
    ReaderSheetOrDialog(onDismiss = close, tag = "askRecording") {
        Column(verticalArrangement = Arrangement.spacedBy(Spacing.s3), modifier = Modifier.padding(horizontal = Spacing.s6).padding(bottom = Spacing.s6)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(stringResource(R.string.askrec_title), style = MaterialTheme.typography.titleLarge, color = ink.onSurface, modifier = Modifier.weight(1f).semantics { heading() })
                InkButton(stringResource(R.string.askrec_close), close, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("askRecClose"))
            }
            Column(verticalArrangement = Arrangement.spacedBy(Spacing.s4), modifier = Modifier.heightIn(max = 420.dp).verticalScroll(rememberScrollState())) {
                model.entries.forEach { entry ->
                    Column(verticalArrangement = Arrangement.spacedBy(Spacing.s1), modifier = Modifier.semantics(mergeDescendants = true) {}.testTag("askRecEntry")) {
                        Text(entry.question, style = MaterialTheme.typography.bodyMedium.copy(fontWeight = FontWeight.SemiBold), color = ink.onSurface)
                        if (entry.answer.isEmpty()) {
                            CircularProgressIndicator(modifier = Modifier.size(20.dp), strokeWidth = 2.dp, color = ink.accent)
                        } else {
                            AiOutput {
                                SelectionContainer { Text(entry.answer, style = MaterialTheme.typography.bodyMedium, color = ink.onSurface) }
                            }
                        }
                        entry.atMs?.let { ms ->
                            val time = AskRecordingText.clock(ms)
                            val at = stringResource(R.string.askrec_at, if (lumenAiOn()) "\u2066$time\u2069" else time)
                            // While recording, a label; after Stop, a link that plays from there.
                            if (onPlay != null && !AudioRecorder.isRecording) {
                                Text(
                                    at,
                                    style = MaterialTheme.typography.labelMedium,
                                    color = ink.accent,
                                    modifier = Modifier.heightIn(min = 48.dp).clickable(role = Role.Button) { onPlay(ms) }.padding(vertical = Spacing.s2).testTag("askRecMoment"),
                                )
                            } else {
                                Text(at, style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted)
                            }
                        }
                    }
                }
                model.failure?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = ink.danger, modifier = Modifier.testTag("askRecFailure")) }
                if (model.offersLiveTranscript) {
                    InkButton(stringResource(R.string.askrec_turn_on_live), { model.turnOnLiveTranscript() }, style = InkButtonStyle.Secondary, modifier = Modifier.testTag("askRecTurnOnLive"))
                }
            }
            HorizontalDivider(color = ink.outline)
            Text(
                if (model.external) stringResource(R.string.askrec_footer_sent, model.engineName) else stringResource(R.string.askrec_footer_device),
                style = MaterialTheme.typography.bodySmall,
                color = ink.onSurfaceMuted,
            )
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                InkTextField(
                    value = model.question,
                    onValueChange = { model.question = it },
                    label = stringResource(R.string.askrec_field),
                    showLabel = false,
                    enabled = !model.running,
                    keyboardOptions = KeyboardOptions(imeAction = ImeAction.Send),
                    keyboardActions = KeyboardActions(onSend = { scope.launch { model.ask() } }),
                    modifier = Modifier.weight(1f).testTag("askRecField"),
                )
                InkButton(stringResource(R.string.askrec_send), { scope.launch { model.ask() } }, enabled = !model.running && model.question.isNotBlank(), modifier = Modifier.testTag("askRecSend"))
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

/**
 * Questions asked during a recording, until its transcript exists; then they go into its `.vtt`
 * (`saveRecordingQuestions`) and the waiting file is deleted. A transcript made while the app was away is caught at
 * the next launch ([flush]). Until then a plain notebook's questions wait in a small JSON file of this device
 * (no-backup storage, credential-encrypted until the first unlock); an encrypted or locked notebook's stay in memory
 * only and never reach the disk.
 */
object PendingRecordingQuestions {
    data class Pending(
        val notebookPath: String,
        val recordingId: String,
        /** The recording's audio file in the notebook's `audio/` folder, once it is saved (Stop). */
        val file: String?,
        val questions: List<RecordingQuestion>,
        val inMemoryOnly: Boolean,
    ) {
        /** `Lab.ink/audio/r_X.m4a`. */
        val audioPath: String? get() = file?.let { "$notebookPath/audio/$it" }
    }

    /** Where the files go; set at app start, and by the tests. */
    @Volatile
    var folder: File? = null
    private val memory = HashMap<String, Pending>()

    fun init(context: Context) {
        if (folder == null) folder = File(context.noBackupFilesDir, "pending-recording-questions")
    }

    /** `Lab.ink/audio/r_X.m4a` → `Lab.ink/audio/r_X.vtt` (the core's sidecar next to the audio). */
    fun transcriptPath(audioPath: String): String = audioPath.substringBeforeLast('.', audioPath) + ".vtt"

    /** Whether [pending] is the recording a finished transcript job was for. */
    fun matches(pending: Pending, audioPath: String): Boolean {
        val own = pending.audioPath ?: return false
        return own == audioPath || own.endsWith("/$audioPath") || audioPath.endsWith("/$own")
    }

    private fun file(recordingId: String): File? = folder?.let { File(it, recordingId.replace('/', '_') + ".json") }

    @Synchronized
    fun load(recordingId: String): Pending? =
        memory[recordingId] ?: file(recordingId)?.takeIf { it.exists() }?.let { runCatching { decode(it.readText()) }.getOrNull() }

    @Synchronized
    fun all(): List<Pending> {
        val onDisk = folder?.listFiles { f -> f.name.endsWith(".json") }.orEmpty().mapNotNull { runCatching { decode(it.readText()) }.getOrNull() }
        return memory.values.toList() + onDisk
    }

    @Synchronized
    private fun store(pending: Pending) {
        if (pending.inMemoryOnly) {
            memory[pending.recordingId] = pending
            // Never on disk, also when the notebook became private during the recording.
            file(pending.recordingId)?.delete()
            return
        }
        val f = file(pending.recordingId) ?: return
        f.parentFile?.mkdirs()
        val tmp = File(f.parentFile, f.name + ".new")
        tmp.writeText(encode(pending))
        if (!tmp.renameTo(f)) {
            f.delete()
            tmp.renameTo(f)
        }
    }

    @Synchronized
    fun remove(recordingId: String) {
        memory.remove(recordingId)
        file(recordingId)?.delete()
    }

    /** The session's questions so far, after each answer. [private] for an encrypted or locked notebook. */
    @Synchronized
    fun record(recordingId: String, notebookPath: String, questions: List<RecordingQuestion>, private: Boolean = false) {
        if (questions.isEmpty()) return
        val before = load(recordingId)
        store(
            Pending(
                notebookPath = before?.notebookPath ?: notebookPath,
                recordingId = recordingId,
                file = before?.file,
                questions = questions,
                inMemoryOnly = (before?.inMemoryOnly ?: false) || private,
            ),
        )
    }

    /** Stop: the recording's audio file is known. */
    @Synchronized
    fun recordingSaved(recordingId: String, file: String) {
        val pending = load(recordingId) ?: return
        store(pending.copy(file = file))
    }

    /** A transcript was made: its recording's questions go into it, after the ones it already keeps. */
    fun transcriptMade(audioPath: String, service: AiAskService?) {
        val s = service ?: return
        for (pending in all()) if (matches(pending, audioPath)) write(pending, s::recordingQuestions, s::saveRecordingQuestions)
    }

    /** At launch: questions whose transcript exists by now (a job that ended while the app was away). */
    fun flush(service: AiAskService?, exists: (String) -> Boolean) {
        val s = service ?: return
        for (pending in all()) {
            val audio = pending.audioPath ?: continue
            if (exists(transcriptPath(audio))) write(pending, s::recordingQuestions, s::saveRecordingQuestions)
        }
    }

    /** The writing itself, with the reading and saving given: for the tests. */
    fun write(pending: Pending, kept: (String) -> List<RecordingQuestion>, save: (String, List<RecordingQuestion>) -> Unit) {
        val audio = pending.audioPath ?: return
        val vtt = transcriptPath(audio)
        runCatching {
            val before = kept(vtt)
            val new = pending.questions.filter { q -> before.none { it.question == q.question && it.answer == q.answer } }
            save(vtt, before + new)
        }.onSuccess {
            // Written: nothing readable stays behind.
            remove(pending.recordingId)
        }
    }

    private fun encode(p: Pending): String = JSONObject()
        .put("notebookPath", p.notebookPath)
        .put("recordingId", p.recordingId)
        .put("file", p.file ?: JSONObject.NULL)
        .put(
            "questions",
            JSONArray(p.questions.map { q -> JSONObject().put("question", q.question).put("answer", q.answer).put("atMs", q.atMs ?: JSONObject.NULL) }),
        )
        .toString()

    private fun decode(text: String): Pending {
        val o = JSONObject(text)
        val qs = o.getJSONArray("questions")
        return Pending(
            notebookPath = o.getString("notebookPath"),
            recordingId = o.getString("recordingId"),
            file = if (o.isNull("file")) null else o.getString("file"),
            questions = (0 until qs.length()).map { i ->
                val q = qs.getJSONObject(i)
                RecordingQuestion(q.getString("question"), q.getString("answer"), if (q.isNull("atMs")) null else q.getLong("atMs"))
            },
            inMemoryOnly = false,
        )
    }
}
