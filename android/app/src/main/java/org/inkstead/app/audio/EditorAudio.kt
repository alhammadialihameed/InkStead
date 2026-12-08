// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.audio

import org.inkstead.inkdesign.InkTextField
import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.core.content.ContextCompat
import org.inkstead.app.R
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.PopsIn
import org.inkstead.app.editor.InkSurfaceView
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.ViewTransform
import java.io.File
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle

/** A time link tapped in a note (AUD-02): the notebook it opens plays from there. */
object PendingPlayback {
    @Volatile
    var link: TimeLink? = null
}

/**
 * The audio of the notebook in [controller], or null when the core has no audio (the stub).
 * [show] puts a short message on screen, with an optional action.
 */
@Composable
fun rememberNotebookAudio(controller: EditorController, show: (String, Pair<String, () -> Unit>?) -> Unit): NotebookAudio? {
    val context = LocalContext.current
    val audio = remember(controller) {
        val support = AudioBridge.support ?: return@remember null
        runCatching {
            val lib = support.library(controller.library) ?: return@runCatching null
            val nb = support.notebook(controller.notebookHandle) ?: return@runCatching null
            NotebookAudio(context.applicationContext, controller, lib, nb, support, show)
        }.onFailure { android.util.Log.w("NotebookAudio", "No audio for this notebook", it) }.getOrNull()
    }
    if (audio == null) return null
    DisposableEffect(audio) {
        // Page turns while recording go to the recording (AUD-01 point 5).
        controller.onPageTurned = { pageId -> AudioRecorder.pageShown(controller.notebookId, pageId) }
        onDispose {
            controller.onPageTurned = {}
            // R11: with "Keep playing" off, leaving the notebook pauses its recording; on, the library's mini player has it.
            if (!audio.settings.keepPlaying && AudioPlayer.state.value?.notebookId == controller.notebookId) AudioPlayer.pause()
            audio.dispose()
        }
    }
    LaunchedEffect(audio) {
        PendingPlayback.link?.let { link ->
            if (link.notebook == controller.notebookPath) {
                PendingPlayback.link = null
                audio.recordingOf(link.rec)?.let { audio.panelOpen = true; audio.load(it, link.atMs, play = true) }
            }
        }
    }
    val stopped by AudioRecorder.stopped.collectAsState()
    LaunchedEffect(stopped) {
        val s = stopped ?: return@LaunchedEffect
        if (s.notebookId == controller.notebookId) {
            AudioRecorder.consumeStopped()
            audio.stopped(s)
        }
    }
    return audio
}

/**
 * The title bar's capsule (A3, flow 5 R3): red while recording, a tap opens the recording card; on tablets, while the
 * player is tucked away, the playback capsule with the time, a tap brings the player back. Phones keep the pill.
 */
@Composable
fun AudioCapsuleItem(audio: NotebookAudio, compact: Boolean = false) {
    val live by AudioRecorder.live.collectAsState()
    val level by AudioRecorder.level.collectAsState()
    val l = live
    if (l != null) {
        // It pops in when a recording starts, like the iPad's capsule slides into the title bar.
        PopsIn { RecordingCapsule(l, level, audio::time) { audio.recCardOpen = !audio.recCardOpen } }
        return
    }
    if (compact || audio.panelOpen) return
    // Whole seconds are all it shows (Phase 5 late frames).
    val seconds by PlayerReaders.state(1000)
    val rec = audio.ownPlayer(seconds)?.recording ?: audio.selected ?: return
    PopsIn { PlaybackCapsule(rec, audio.ownPlayer(seconds), audio::time) { audio.panelOpen = true } }
}

/** The microphone button for the title bar. */
@Composable
fun AudioMicItem(audio: NotebookAudio) {
    val live by AudioRecorder.live.collectAsState()
    MicButton(recordingHere = live?.notebookId == audio.controller.notebookId) { audio.onMic() }
}

/** The height of the long-press menu: its title and 48 dp per row. */
private fun menuHeight(rows: Int) = (46 + 48 * rows).dp

private sealed interface AudioDialog {
    data object Notice : AudioDialog
    data object MicDenied : AudioDialog
    data class OtherRecording(val title: String) : AudioDialog
    data class LowStorage(val freeMb: Long) : AudioDialog
    data class LongRecording(val recordingId: String, val elapsedMs: Long) : AudioDialog
    data class NameMark(val atMs: Long) : AudioDialog
    data class Rename(val rec: Recording) : AudioDialog
    data class Delete(val rec: Recording) : AudioDialog
}

private fun Context.activity(): Activity? {
    var c: Context? = this
    while (c is ContextWrapper) {
        if (c is Activity) return c
        c = c.baseContext
    }
    return null
}

/**
 * Everything audio over the page (flow 5): the audio capsule under the title bar, the mini pill,
 * the recording card, the options and recordings popovers, the long-press menu and the dialogs.
 * Also hands the canvas its replay frame and tappable marks, and the editor its taps.
 */
@Composable
fun BoxScope.AudioOverlays(
    audio: NotebookAudio,
    view: InkSurfaceView?,
    transform: ViewTransform?,
    compact: Boolean,
    /** The editor's selection, read from its state so the bar follows the lasso. */
    selection: org.inkstead.app.ink.Selection? = null,
    /** Where the find bar's words were said (flow 5, Ink and audio); empty when find is closed. */
    findHits: List<org.inkstead.app.search.SpokenMatch> = emptyList(),
    /** Flow 5 R3: the player is in the transcript panel's foot (AudioPlayerFoot) while that panel lies over the page. */
    playerInPanel: Boolean = false,
    /** How far above the bottom the phone recording bar sits: clear of the pens. */
    bottomInset: androidx.compose.ui.unit.Dp = Spacing.s4,
) {
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    val ink = LocalInkColors.current
    val prefs = remember { AudioPrefs(context) }
    val live by AudioRecorder.live.collectAsState()
    val stopping by AudioRecorder.stopping.collectAsState()
    // Phase 5 (late frames): the overlay itself follows which recording plays, not its position; the canvas effect,
    // the player capsule and the pill read the position each on its own (perf.playerEveryFrame turns this off).
    val player by PlayerReaders.state(0)
    var dialog by remember { mutableStateOf<AudioDialog?>(null) }
    var exporting by remember { mutableStateOf<Recording?>(null) }
    var exportingBundle by remember { mutableStateOf<Recording?>(null) }
    val longGuard = remember { LongRecordingGuard() }
    LaunchedEffect(live?.id, live?.paused) {
        val current = live
        if (current == null) {
            longGuard.reset()
            return@LaunchedEffect
        }
        while (!current.paused) {
            val elapsed = current.elapsedAt(AudioRecorder.now())
            if (longGuard.shouldPrompt(current.id, elapsed, current.paused)) {
                dialog = AudioDialog.LongRecording(current.id, elapsed)
                break
            }
            kotlinx.coroutines.delay(1_000L)
        }
    }

    fun start() {
        if (audio.startRecording()) {
            val first = !prefs.noticeShown
            prefs.noticeShown = true
            audio.show(uiResources.getString(if (first) R.string.audio_started_first else R.string.audio_started_toast))
        }
    }

    val notifications = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { }

    fun proceed() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            // The ongoing notification (AUD-04); recording works without it.
            notifications.launch(Manifest.permission.POST_NOTIFICATIONS)
        }
        val free = File(context.filesDir.absolutePath).usableSpace
        when {
            audio.settings.notice && !prefs.noticeShown -> dialog = AudioDialog.Notice
            free < AudioChoices.WARN_FREE_BYTES -> dialog = AudioDialog.LowStorage(free / (1024 * 1024))
            else -> start()
        }
    }

    val micPermission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        if (granted) proceed() else dialog = AudioDialog.MicDenied
    }

    audio.onMic = {
        val l = AudioRecorder.live.value
        when {
            l != null && l.notebookId == audio.controller.notebookId -> audio.recCardOpen = !audio.recCardOpen
            l != null -> dialog = AudioDialog.OtherRecording(l.title)
            AudioRecorder.stopping.value -> Unit
            ContextCompat.checkSelfPermission(context, Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED -> proceed()
            prefs.micAsked && context.activity()?.shouldShowRequestPermissionRationale(Manifest.permission.RECORD_AUDIO) == false -> dialog = AudioDialog.MicDenied
            else -> {
                prefs.micAsked = true
                micPermission.launch(Manifest.permission.RECORD_AUDIO)
            }
        }
    }

    val importer = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri: Uri? -> uri?.let { audio.import(it) } }
    val exporter = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("audio/mp4")) { uri: Uri? ->
        val rec = exporting
        exporting = null
        if (uri != null && rec != null) audio.export(rec, uri)
    }
    val bundleExporter = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("application/zip")) { uri: Uri? ->
        val rec = exportingBundle
        exportingBundle = null
        if (uri != null && rec != null) audio.exportWithTranscript(rec, uri)
    }
    audio.onImport = { importer.launch(arrayOf("audio/*")) }

    // The canvas follows the player: replay frame, Follow page, write-along, and the dotted marks.
    val accent = ink.accent.toArgb()
    LaunchedEffect(player, audio.panelOpen, audio.replaySettings, live, view) {
        // Every position, without recomposing the overlay for it.
        AudioPlayer.state.collect { now ->
            val frame = audio.replayFrame(now, accent)
            view?.replay = frame
            view?.tapMarks = audio.tapMarks(accent, frame)
            audio.followPage(now)
            audio.writeAlongTick(now)
        }
    }
    val sceneVersion = remember { mutableStateOf(0) }
    DisposableEffect(audio.controller) {
        val l: () -> Unit = { sceneVersion.value++ }
        audio.controller.addSceneListener(l)
        onDispose { audio.controller.removeSceneListener(l) }
    }
    LaunchedEffect(sceneVersion.value, audio.panelOpen, audio.recordings, audio.settings.tapMarks, live, view) {
        val frame = audio.replayFrame(AudioPlayer.state.value, accent)
        view?.replay = frame
        view?.tapMarks = audio.tapMarks(accent, frame)
    }
    DisposableEffect(view) {
        onDispose {
            view?.replay = null
            view?.tapMarks = null
        }
    }

    // The recording on a phone (R1): a bar above the pens while this notebook records.
    val here = live?.takeIf { it.notebookId == audio.controller.notebookId }
    if (compact && here != null) {
        PhoneRecordingBar(
            live = here,
            time = audio::time,
            onMark = { AudioRecorder.mark()?.let { at -> audio.show(uiResources.getString(R.string.audio_marked, audio.time(at))) } },
            onNameMark = {
                val at = AudioRecorder.mark()
                if (at != null) dialog = AudioDialog.NameMark(at)
            },
            onPause = { AudioRecorder.togglePause() },
            onStop = { AudioRecorder.stop() },
            stopping = stopping,
            onAsk = audio.onAsk,
            modifier = Modifier
                .align(Alignment.BottomCenter)
                .fillMaxWidth()
                .padding(horizontal = Spacing.s4)
                .padding(bottom = bottomInset),
        )
    }

    // The player sits at the bottom of the page, above the pens (flow 5, Ali 2026-11-27 R3); its options and the
    // recordings list open above it.
    val playing = audio.ownPlayer(player)?.recording ?: audio.selected
    if (live == null && playing != null && audio.panelOpen && !playerInPanel) {
        val rec = playing
        Column(
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(Spacing.s2),
            modifier = Modifier.align(Alignment.BottomCenter).fillMaxWidth().padding(horizontal = Spacing.s4).padding(bottom = bottomInset),
        ) {
            val speech = audio.speech
            // On a tablet the transcript is a panel beside the page (TranscriptPanel in the editor).
            if (compact && audio.transcriptOpen && speech != null) {
                org.inkstead.app.speech.TranscriptSheet(
                    controller = audio.controller,
                    lib = speech,
                    recording = rec,
                    onPlayFrom = { ms -> audio.load(rec, ms, play = true) },
                    onDismiss = { audio.transcriptOpen = false },
                    show = { audio.show(it) },
                    recordings = audio.recordings,
                    onPick = { r -> audio.load(r, null, play = false) },
                )
            }
            if (audio.optionsOpen) {
                PlaybackOptions(
                    settings = audio.replaySettings,
                    leadInS = audio.settings.leadInS,
                    onMode = { audio.setMode(it) },
                    onFollowPage = { audio.setReplay(audio.replaySettings.copy(followPage = it)) },
                    onLeadIn = { audio.setLeadIn(it) },
                    skipSilence = audio.settings.skipSilence,
                    onSkipSilence = { audio.setSkipSilence(it) },
                    modifier = Modifier.align(if (compact) Alignment.CenterHorizontally else Alignment.End).padding(end = if (compact) 0.dp else 40.dp),
                )
            }
            if (audio.listOpen) {
                RecordingsPanel(
                    recordings = audio.recordings,
                    selectedId = rec.id,
                    sizes = audio.sizes,
                    writeAlong = audio.writeAlong,
                    time = audio::time,
                    onPick = { r -> audio.listOpen = false; audio.load(r, null, play = false) },
                    onImport = { audio.onImport() },
                    onRename = { r -> dialog = AudioDialog.Rename(r) },
                    onExport = { r -> exporting = r; exporter.launch(r.title.replace(Regex("[\\\\/:*?\"<>|]"), " ").trim() + "." + r.ext) },
                    onExportWithTranscript = if (audio.speech != null) {
                        { r ->
                            exportingBundle = r
                            val safe = r.title.replace(Regex("[\\\\/:*?\"<>|]"), " ").trim().ifEmpty { "Recording" }
                            bundleExporter.launch("$safe.zip")
                        }
                    } else {
                        null
                    },
                    onWriteAlong = { r -> if (audio.writeAlong == r.id) audio.stopWriteAlong() else audio.startWriteAlong(r) },
                    onDelete = { r -> dialog = AudioDialog.Delete(r) },
                    onClose = { audio.listOpen = false },
                )
            }
            // The capsule's timeline moves with every position; only this part recomposes for it.
            val fine by PlayerReaders.state(1)
            PlayerCapsule(
                rec = rec,
                state = audio.ownPlayer(fine),
                speed = audio.ownPlayer(fine)?.speed ?: audio.settings.defaultSpeed,
                skipS = audio.settings.skipS,
                time = audio::time,
                optionsOpen = audio.optionsOpen,
                compact = compact,
                onBack = { audio.skip(back = true) },
                onPlayPause = { audio.playPause() },
                onForward = { audio.skip(back = false) },
                onTitle = { audio.listOpen = !audio.listOpen; audio.optionsOpen = false },
                onSeek = { audio.seek(it) },
                onSpeed = { audio.cycleSpeed() },
                onOptions = { audio.optionsOpen = !audio.optionsOpen; audio.listOpen = false },
                onHide = { audio.panelOpen = false; audio.optionsOpen = false; audio.listOpen = false },
                onTranscript = if (audio.speech != null) ({ audio.transcriptOpen = !audio.transcriptOpen }) else null,
                transcriptOpen = audio.transcriptOpen,
                hits = findHits.filter { it.rec == rec.id }.map { it.atMs },
            )
        }
    }

    // Under the title bar: the recording card, or the audio capsule, or its pill.
    val rec = audio.ownPlayer(player)?.recording ?: audio.selected
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(Spacing.s2),
        modifier = Modifier.align(Alignment.TopCenter).fillMaxWidth().padding(horizontal = Spacing.s4).padding(top = 8.dp),
    ) {
        val l = live
        // Phones get the recording bar at the bottom instead (R1); tablets keep the card under the capsule.
        if (l != null && audio.recCardOpen && !compact) {
            RecordingCard(
                live = l,
                route = AudioRecorder.route,
                time = audio::time,
                onMark = {
                    AudioRecorder.mark()?.let { at -> audio.show(uiResources.getString(R.string.audio_marked, audio.time(at))) }
                },
                onNameMark = {
                    val at = AudioRecorder.mark()
                    if (at != null) dialog = AudioDialog.NameMark(at)
                },
                onPause = { AudioRecorder.togglePause() },
                onStop = {
                    audio.recCardOpen = false
                    AudioRecorder.stop()
                },
                onAsk = audio.onAsk?.let { ask ->
                    {
                        audio.recCardOpen = false
                        ask()
                    }
                },
                onClose = { audio.recCardOpen = false },
                stopping = stopping,
                modifier = Modifier.align(if (compact) Alignment.CenterHorizontally else Alignment.End).widthIn(max = 380.dp),
            )
        } else if (l == null && rec != null && !audio.panelOpen) {
            run {
                // With the player hidden, a find's spoken hits stand in for the pill (Main).
                val saidRec = findHits.firstOrNull()?.let { audio.recordingOf(it.rec) }
                val said = findHits.filter { it.rec == saidRec?.id }
                if (saidRec != null) {
                    SaidStrip(saidRec, said.map { it.atMs }, audio::time, onPlay = { at ->
                        audio.panelOpen = true
                        audio.load(saidRec, AudioTimeline.playFrom(at, org.inkstead.app.search.SearchTarget.LEAD_MS), play = true)
                    })
                } else if (compact) {
                    // Tablets show it in the title bar's capsule instead (R3, AudioCapsuleItem).
                    val seconds by PlayerReaders.state(1000)
                    MiniPlayerPill(rec, audio.ownPlayer(seconds), audio::time) { audio.panelOpen = true }
                }
            }
        }
        // Lassoed ink that was written while recording (flow 5): when it was said or written, Play
        // this part, the transcript and a card.
        val sel = selection
        val moment = if (l == null && sel != null) audio.selectionMoment(sel.ids + sel.objects) else null
        if (moment != null) {
            val recOf = audio.recordingOf(moment.rec)
            if (recOf != null) {
                val ids = sel?.let { it.ids + it.objects }.orEmpty()
                val said by androidx.compose.runtime.produceState(emptyList<Long>(), ids, recOf.id, audio.transcriptOpen) {
                    value = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) { audio.saidAt(ids, recOf) }
                }
                SelectionAudioBar(
                    label = if (said.isEmpty()) {
                        stringResource(R.string.audio_written_chip, audio.time(moment.atMs))
                    } else {
                        stringResource(R.string.audio_said_at_chip, said.joinToString(", ") { audio.time(it) })
                    },
                    onPlay = {
                        audio.panelOpen = true
                        audio.load(recOf, said.firstOrNull() ?: (moment.atMs - audio.settings.leadInS * 1000L).coerceAtLeast(0), play = true)
                    },
                    onTranscript = if (audio.speech != null) ({ audio.panelOpen = true; audio.selectedId = recOf.id; audio.transcriptOpen = true }) else null,
                    transcriptOpen = audio.transcriptOpen,
                    onClear = { audio.controller.clearSelection() },
                    onMakeCard = audio.makeCard,
                )
            }
        }
    }

    // The long-press menu next to the ink it belongs to.
    audio.menu?.let { m ->
        val t = transform
        val x = t?.toScreenX(m.x) ?: 0f
        val y = t?.toScreenY(m.y) ?: 0f
        val title = audio.recordingOf(m.hit.rec)?.title.orEmpty()
        androidx.compose.foundation.layout.BoxWithConstraints(Modifier.matchParentSize()) {
            val density = LocalDensity.current
            val w = with(density) { maxWidth.toPx() }
            val h = with(density) { maxHeight.toPx() }
            val menuW = with(density) { 280.dp.toPx() }
            val showTranscript = audio.speech != null
            val canSelect = true
            val card = audio.makeCard != null
            val menuH = with(density) { menuHeight(strokeMenuRows(showTranscript, canSelect, card)).toPx() }
            val gap = with(density) { 16.dp.toPx() }
            // Under the ink, or above it when there is no room below (the pen tray).
            val top = if (y + gap + menuH > h - with(density) { 110.dp.toPx() }) y - gap - menuH else y + gap
            val left = (x - menuW / 2).coerceIn(8f, (w - menuW - 8f).coerceAtLeast(8f))
            Box(Modifier.offset { IntOffset(left.toInt(), top.toInt().coerceAtLeast(8)) }) {
                StrokeMenuCard(
                    m,
                    title,
                    audio::time,
                    onPlay = { audio.play(m.hit) },
                    onCopyLink = { audio.copyTimeLink(m.hit) },
                    onShowTranscript = if (showTranscript) ({ audio.showInTranscript(m.hit) }) else null,
                    onSelect = { audio.selectStrokes(m.hit) },
                    onMakeCard = audio.makeCard?.let { make -> { if (audio.selectStrokes(m.hit)) make() } },
                )
            }
        }
    }

    when (val d = dialog) {
        null -> Unit
        AudioDialog.Notice -> InkAlertDialog(
            onDismissRequest = { dialog = null },
            title = { Text(stringResource(R.string.audio_notice_title)) },
            // `f5_rec_first_notice`: the law line, with tablet or phone in the words.
            text = { Text(stringResource(R.string.audio_notice_text_device, org.inkstead.app.ai.thisDevice())) },
            confirmButton = { InkButton(stringResource(R.string.audio_start_recording), { dialog = null; start() }, modifier = Modifier.testTag("noticeStart")) },
            dismissButton = { InkButton(stringResource(R.string.cancel), { dialog = null }, style = InkButtonStyle.Quiet) },
        )
        AudioDialog.MicDenied -> InkAlertDialog(
            onDismissRequest = { dialog = null },
            title = { Text(stringResource(R.string.audio_mic_denied_title)) },
            text = { Text(stringResource(R.string.audio_mic_denied_text)) },
            confirmButton = {
                InkButton(stringResource(R.string.audio_open_settings), {
                    dialog = null
                    runCatching {
                        context.startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", context.packageName, null)))
                    }
                })
            },
            dismissButton = { InkButton(stringResource(R.string.cancel), { dialog = null }, style = InkButtonStyle.Quiet) },
        )
        is AudioDialog.OtherRecording -> InkAlertDialog(
            onDismissRequest = { dialog = null },
            title = { Text(stringResource(R.string.audio_other_title)) },
            text = { Text(stringResource(R.string.audio_other_text, d.title)) },
            confirmButton = {
                InkButton(stringResource(R.string.audio_stop_and_record), {
                    dialog = null
                    AudioRecorder.stop { proceed() }
                }, style = InkButtonStyle.Quiet)
            },
            dismissButton = { InkButton(stringResource(R.string.cancel), { dialog = null }, style = InkButtonStyle.Quiet) },
        )
        is AudioDialog.LowStorage -> InkAlertDialog(
            onDismissRequest = { dialog = null },
            title = { Text(stringResource(R.string.audio_low_storage_title)) },
            text = { Text(stringResource(R.string.audio_low_storage_text, d.freeMb)) },
            confirmButton = {
                Column(horizontalAlignment = Alignment.End) {
                    InkButton(
                        stringResource(R.string.storage_free_up_space),
                        {
                            dialog = null
                            val freed = StorageSpaceHelper.clearSafeCaches(context.cacheDir)
                            if (freed > 0L) {
                                audio.show(uiResources.getString(R.string.storage_freed_toast, android.text.format.Formatter.formatShortFileSize(context, freed)))
                            }
                            org.inkstead.app.ui.SettingsRequests.openPage(org.inkstead.app.ui.SettingsRequests.TRASH)
                        },
                        modifier = Modifier.testTag("lowStorageFreeSpace"),
                    )
                    InkButton(stringResource(R.string.audio_record_anyway), { dialog = null; start() }, style = InkButtonStyle.Quiet)
                    InkButton(stringResource(R.string.cancel), { dialog = null }, style = InkButtonStyle.Quiet)
                }
            },
        )
        is AudioDialog.LongRecording -> InkAlertDialog(
            onDismissRequest = {
                longGuard.keepGoing(d.recordingId)
                dialog = null
            },
            title = { Text(stringResource(R.string.audio_long_recording_title)) },
            text = { Text(stringResource(R.string.audio_long_recording_text, audio.time(d.elapsedMs))) },
            confirmButton = {
                InkButton(
                    stringResource(R.string.audio_keep_going),
                    {
                        longGuard.keepGoing(d.recordingId)
                        dialog = null
                    },
                    modifier = Modifier.testTag("longRecordingKeepGoing"),
                )
            },
            dismissButton = {
                InkButton(
                    stringResource(R.string.audio_stop_recording),
                    {
                        dialog = null
                        audio.recCardOpen = false
                        AudioRecorder.stop()
                    },
                    style = InkButtonStyle.Danger,
                    modifier = Modifier.testTag("longRecordingStop"),
                )
            },
        )
        // `f5_rec_name_mark`: "Marked at 12:48", a Name field, Rename (off while empty).
        is AudioDialog.NameMark -> TextDialog(
            title = stringResource(R.string.audio_name_mark),
            body = stringResource(R.string.audio_marked_at, audio.time(d.atMs)),
            label = stringResource(R.string.audio_field_name),
            placeholder = stringResource(R.string.audio_moment_name),
            initial = "",
            confirm = stringResource(R.string.audio_rename_action),
            onDismiss = { dialog = null },
            onConfirm = { text -> dialog = null; audio.nameMark(d.atMs, text) },
        )
        // `f5_recordings_rename`.
        is AudioDialog.Rename -> TextDialog(
            title = stringResource(R.string.audio_rename_recording),
            body = null,
            label = stringResource(R.string.audio_field_name),
            placeholder = stringResource(R.string.audio_recording_name),
            initial = d.rec.title,
            confirm = stringResource(R.string.audio_rename_action),
            onDismiss = { dialog = null },
            onConfirm = { text -> dialog = null; audio.rename(d.rec, text) },
        )
        is AudioDialog.Delete -> InkAlertDialog(
            onDismissRequest = { dialog = null },
            // `f5_recordings_delete`: the full delete first (danger), keeping the timestamps second (secondary).
            title = { Text(stringResource(R.string.audio_delete_this)) },
            text = { Text(stringResource(R.string.audio_delete_body, d.rec.title)) },
            confirmButton = {
                Column(horizontalAlignment = Alignment.End) {
                    InkButton(stringResource(R.string.audio_delete_with), { dialog = null; audio.delete(d.rec, removeTimestamps = true) }, style = InkButtonStyle.Danger, modifier = Modifier.testTag("deleteWithStamps"))
                    InkButton(stringResource(R.string.audio_delete_keep), { dialog = null; audio.delete(d.rec, removeTimestamps = false) }, style = InkButtonStyle.Secondary, modifier = Modifier.testTag("deleteKeepStamps"))
                    InkButton(stringResource(R.string.cancel), { dialog = null }, style = InkButtonStyle.Quiet)
                }
            },
        )
    }
}

@Composable
private fun TextDialog(
    title: String,
    body: String?,
    label: String,
    placeholder: String,
    initial: String,
    confirm: String,
    onDismiss: () -> Unit,
    onConfirm: (String) -> Unit,
) {
    var text by remember { mutableStateOf(initial) }
    InkAlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(title) },
        text = {
            Column(verticalArrangement = androidx.compose.foundation.layout.Arrangement.spacedBy(org.inkstead.app.design.InkTokens.Spacing.s3)) {
                if (body != null) Text(body)
                InkTextField(
                    text,
                    { text = it },
                    label,
                    modifier = Modifier.fillMaxWidth().testTag("audioTextField"),
                    placeholder = placeholder,
                    clearLabel = stringResource(R.string.audio_clear_name),
                )
            }
        },
        // The name can't be empty: Rename stays off until there is one.
        confirmButton = { InkButton(confirm, { onConfirm(text.trim()) }, enabled = text.isNotBlank(), modifier = Modifier.testTag("audioTextConfirm")) },
        dismissButton = { InkButton(stringResource(R.string.cancel), onDismiss, style = InkButtonStyle.Quiet) },
    )
}
