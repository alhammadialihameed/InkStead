// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.core

import org.inkstead.app.audio.AudioHit
import org.inkstead.app.audio.AudioLibrary
import org.inkstead.app.audio.AudioNotebook
import org.inkstead.app.audio.AudioPage
import org.inkstead.app.audio.AudioStamp
import org.inkstead.app.audio.AudioSupport
import org.inkstead.app.audio.AudioUsage
import org.inkstead.app.audio.ItemReplay
import org.inkstead.app.audio.PageMoment
import org.inkstead.app.audio.Recording
import org.inkstead.app.audio.RecordingEvent
import org.inkstead.app.audio.RecordingSegment
import org.inkstead.app.audio.RecordingSize
import org.inkstead.app.audio.RecordingStart
import org.inkstead.app.audio.RecordingStatus
import org.inkstead.app.audio.RepairedRecording
import org.inkstead.app.audio.ReplayMode
import org.inkstead.app.audio.ReplaySettings
import org.inkstead.app.audio.StampedItem
import org.inkstead.app.audio.TimeLink
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.ink.InkNotebookHandle
import org.inkstead.app.ink.InkPageHandle
import org.inkstead.core.InkLibrary
import org.inkstead.core.InkNotebook
import org.inkstead.core.InkPage
import org.inkstead.core.audioTimeLink as ffiAudioTimeLink
import org.inkstead.core.parseAudioTimeLink as ffiParseAudioTimeLink
import org.inkstead.core.RecordingInfo as FfiRecording
import org.inkstead.core.RecordingStatus as FfiRecordingStatus
import org.inkstead.core.ReplayMode as FfiReplayMode
import org.inkstead.core.ReplaySettings as FfiReplaySettings

/**
 * The M5 audio API of the bindings (AUD-01 to AUD-06) adapted to [AudioSupport]. Compiled only
 * when the bindings have it; AudioBridge loads it by name. It works on the handles NativeCore
 * made.
 */
object NativeAudio : AudioSupport {
    override val isNative: Boolean = true

    override fun library(handle: InkLibraryHandle): AudioLibrary? = (handle as? NativeLibrary)?.let { NativeAudioLibrary(it.lib) }

    override fun notebook(handle: InkNotebookHandle): AudioNotebook? = (handle as? NativeNotebook)?.let { NativeAudioNotebook(it.nb) }

    override fun page(handle: InkPageHandle): AudioPage? = (handle as? NativePage)?.let { NativeAudioPage(it.page) }

    override fun timeLink(notebookPath: String, rec: String, ext: String, atMs: Long): String =
        ffiAudioTimeLink(notebookPath, rec, ext, atMs.coerceAtLeast(0).toULong())

    override fun parseTimeLink(link: String): TimeLink? =
        ffiParseAudioTimeLink(link)?.let { TimeLink(it.notebook, it.rec, it.ext, it.atMs.toLong(), it.filePath) }
}

private fun FfiRecording.toApp() = Recording(
    id = id,
    title = title,
    file = file,
    sha256 = sha256,
    started = started,
    durationMs = durationMs.toLong(),
    sampleRate = sampleRate.toInt(),
    channels = channels.toInt(),
    bitrate = bitrate.toInt(),
    source = source,
    originalName = originalName,
    transcript = transcript,
    segments = segments.map { RecordingSegment(it.wallStart, it.fromMs.toLong(), it.toMs.toLong()) },
    events = events.map { RecordingEvent(it.atMs.toLong(), it.kind, it.detail) },
)

private fun FfiRecordingStatus.toApp() = RecordingStatus(id, notebookId, title, elapsedMs.toLong(), paused, chunk.toInt(), chunkPath)

private fun FfiReplaySettings.toApp() = ReplaySettings(
    mode = when (mode) {
        FfiReplayMode.FOLLOW -> ReplayMode.Follow
        FfiReplayMode.DIM_FUTURE -> ReplayMode.DimFuture
        FfiReplayMode.BUILD_UP -> ReplayMode.BuildUp
        FfiReplayMode.OFF -> ReplayMode.Off
    },
    followPage = followPage,
    futureOpacity = futureOpacity,
    highlightMs = highlightMs.toLong(),
    showUntimestamped = showUntimestamped,
)

private fun ReplaySettings.toFfi() = FfiReplaySettings(
    mode = when (mode) {
        ReplayMode.Follow -> FfiReplayMode.FOLLOW
        ReplayMode.DimFuture -> FfiReplayMode.DIM_FUTURE
        ReplayMode.BuildUp -> FfiReplayMode.BUILD_UP
        ReplayMode.Off -> FfiReplayMode.OFF
    },
    followPage = followPage,
    futureOpacity = futureOpacity,
    highlightMs = highlightMs.coerceAtLeast(0).toULong(),
    showUntimestamped = showUntimestamped,
)

private fun Long.ms(): ULong = coerceAtLeast(0).toULong()

private class NativeAudioLibrary(private val lib: InkLibrary) : AudioLibrary {
    override fun startRecording(notebookId: String, title: String, bitrate: Int, pageId: String?): RecordingStart =
        lib.startRecording(notebookId, title, bitrate.toUInt(), pageId).let { RecordingStart(it.id, it.chunkPath, it.chunkMs.toLong()) }

    override fun pauseRecording(): RecordingStatus = lib.pauseRecording().toApp()
    override fun resumeRecording(): RecordingStatus = lib.resumeRecording().toApp()
    override fun recordingStatus(): RecordingStatus? = lib.recordingStatus()?.toApp()
    override fun markRecording(label: String): Long = lib.markRecording(label).toLong()
    override fun labelRecordingMark(atMs: Long, label: String) = lib.labelRecordingMark(atMs.ms(), label)
    override fun recordingPage(pageId: String): Long = lib.recordingPage(pageId).toLong()
    override fun interruptRecording(reason: String): RecordingStatus = lib.interruptRecording(reason).toApp()
    override fun recordingRouteChange(to: String): Long = lib.recordingRouteChange(to).toLong()
    override fun nextRecordingChunk(): String = lib.nextRecordingChunk()
    override fun stopRecording(): Recording = lib.stopRecording().toApp()
    override fun cancelRecording() = lib.cancelRecording()

    override fun repairRecordings(): List<RepairedRecording> =
        lib.repairRecordings().map { RepairedRecording(it.notebookId, it.notebookPath, it.recording.toApp(), it.droppedBytes.toLong()) }

    override fun audioStamp(notebookId: String, durationMs: Long): AudioStamp? =
        lib.audioStamp(notebookId, durationMs.ms())?.let { AudioStamp(it.rec, it.atMs.toLong()) }

    override fun startWriteAlong(notebookId: String, rec: String, positionMs: Long) = lib.startWriteAlong(notebookId, rec, positionMs.ms())
    override fun updateWriteAlong(positionMs: Long, playing: Boolean, rate: Float) = lib.updateWriteAlong(positionMs.ms(), playing, rate)
    override fun stopWriteAlong() = lib.stopWriteAlong()

    override fun deleteRecording(notebookId: String, rec: String, removeTimestamps: Boolean): String =
        lib.deleteRecording(notebookId, rec, removeTimestamps).id

    override fun restoreTrash(entryId: String) {
        lib.restoreTrash(entryId)
    }

    override fun importRecording(notebookId: String, path: String, title: String): Recording =
        lib.importRecording(notebookId, path, title).toApp()

    override fun importSpokenRecording(notebookId: String, path: String, title: String): Recording =
        lib.importSpokenRecording(notebookId, path, title).toApp()

    override fun saveSpokenForNote(notePath: String, path: String): String = lib.saveSpokenForNote(notePath, path)

    override fun audioUsage(): List<AudioUsage> =
        lib.audioUsage().map { AudioUsage(it.notebookId, it.path, it.recordings.toInt(), it.bytes.toLong()) }

    override fun playbackPosition(rec: String): Long? = lib.playbackPosition(rec)?.toLong()
    override fun setPlaybackPosition(rec: String, atMs: Long) = lib.setPlaybackPosition(rec, atMs.ms())
}

private class NativeAudioNotebook(private val nb: InkNotebook) : AudioNotebook {
    override fun recordings(): List<Recording> = nb.recordings().map { it.toApp() }

    override fun recordingSizes(): List<RecordingSize> =
        nb.recordingSizes().map { RecordingSize(it.recording.toApp(), it.bytes.toLong(), it.local) }

    override fun audioPath(rec: String): String = nb.audioPath(rec)
    override fun renameRecording(rec: String, title: String): Recording = nb.renameRecording(rec, title).toApp()
    override fun labelMark(rec: String, atMs: Long, label: String): Recording = nb.labelMark(rec, atMs.ms(), label).toApp()
    override fun replaySettings(): ReplaySettings = nb.audioReplay().toApp()
    override fun setReplaySettings(settings: ReplaySettings) = nb.setAudioReplay(settings.toFfi())
    override fun clearTimestamps(rec: String): Int = nb.clearAudioTimestamps(rec).toInt()
    override fun moments(rec: String): List<PageMoment> = nb.recordingMoments(rec).map { PageMoment(it.atMs.toLong(), it.pageId) }
}

private class NativeAudioPage(private val page: InkPage) : AudioPage {
    override fun stampedItems(): List<StampedItem> = page.stampedItems().map { StampedItem(it.id, it.rec, it.atMs.toLong()) }

    override fun hit(x: Float, y: Float, leadMs: Long): AudioHit? =
        page.audioHit(x, y, leadMs.ms())?.let { AudioHit(it.id, it.rec, it.atMs.toLong(), it.playFromMs.toLong()) }

    override fun replay(rec: String, tMs: Long, settings: ReplaySettings): List<ItemReplay> =
        page.audioReplay(rec, tMs.ms(), settings.toFfi()).map {
            ItemReplay(it.id, it.visible, it.opacity, it.highlight, it.outline, it.points?.toInt())
        }

    override fun partialOutline(strokeId: String, points: Int): FloatArray =
        page.partialOutline(strokeId, points.coerceAtLeast(0).toUInt()).toFloatArray()
}
