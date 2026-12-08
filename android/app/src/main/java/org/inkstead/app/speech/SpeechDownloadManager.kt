// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.speech

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import org.inkstead.app.audio.StorageSpaceHelper

/** Lifecycle phase of a pausable model download (flow 5 `5:speech-models`). */
enum class SpeechDownloadPhase { Downloading, Paused, Verifying, Failed, Completed }

/** Kind of on-device model managed by [SpeechDownloadManager]. */
enum class SpeechDownloadKind { Speech, Speaker, Math }

/** Progress and pause/error state of one model download. */
data class SpeechDownloadRecord(
    val id: String,
    val kind: SpeechDownloadKind,
    val bytes: Long,
    val total: Long,
    val phase: SpeechDownloadPhase,
    val errorMessage: String? = null,
    val isStorageError: Boolean = false,
) {
    val isPaused: Boolean get() = phase == SpeechDownloadPhase.Paused
    val isActive: Boolean get() = phase == SpeechDownloadPhase.Downloading || phase == SpeechDownloadPhase.Verifying
    val progress: Float get() = if (total > 0L) (bytes.toFloat() / total.toFloat()).coerceIn(0f, 1f) else 0f
}

/**
 * Pure JVM state machine for pausable/resumable model downloads. Tracks user-initiated pauses so
 * stopping the underlying core download transitions cleanly to [SpeechDownloadPhase.Paused] instead
 * of surfacing a cancellation error.
 */
class SpeechDownloadTracker {
    private val _records = MutableStateFlow<Map<String, SpeechDownloadRecord>>(emptyMap())
    val records: StateFlow<Map<String, SpeechDownloadRecord>> = _records.asStateFlow()

    private val userPaused = mutableSetOf<String>()
    private val userStopped = mutableSetOf<String>()

    fun record(id: String): SpeechDownloadRecord? = _records.value[id]

    fun start(id: String, kind: SpeechDownloadKind, totalBytes: Long): SpeechDownloadRecord {
        userPaused.remove(id)
        userStopped.remove(id)
        val prior = _records.value[id]
        val next = SpeechDownloadRecord(
            id = id,
            kind = kind,
            bytes = prior?.bytes ?: 0L,
            total = maxOf(totalBytes, prior?.total ?: 0L),
            phase = SpeechDownloadPhase.Downloading,
        )
        _records.value = _records.value + (id to next)
        return next
    }

    fun updateProgress(id: String, bytes: Long, total: Long, verifying: Boolean = false) {
        val current = _records.value[id] ?: return
        if (current.isPaused) return
        val nextTotal = if (total > 0L) total else current.total
        val nextBytes = maxOf(bytes, current.bytes).coerceAtMost(if (nextTotal > 0L) nextTotal else Long.MAX_VALUE)
        _records.value = _records.value + (
            id to current.copy(
                bytes = nextBytes,
                total = nextTotal,
                phase = if (verifying) SpeechDownloadPhase.Verifying else SpeechDownloadPhase.Downloading,
            )
            )
    }

    fun markPaused(id: String): SpeechDownloadRecord? {
        val current = _records.value[id] ?: return null
        userPaused.add(id)
        val paused = current.copy(phase = SpeechDownloadPhase.Paused, errorMessage = null, isStorageError = false)
        _records.value = _records.value + (id to paused)
        return paused
    }

    fun markStopped(id: String) {
        userPaused.remove(id)
        userStopped.add(id)
        _records.value = _records.value - id
    }

    fun finishSuccess(id: String) {
        userPaused.remove(id)
        userStopped.remove(id)
        _records.value = _records.value - id
    }

    /** Records a failure unless the user paused or stopped this download. */
    fun finishFailure(id: String, message: String) {
        if (userPaused.contains(id)) {
            // Keep the Paused state intact so the user can Resume.
            return
        }
        if (userStopped.remove(id)) {
            _records.value = _records.value - id
            return
        }
        val current = _records.value[id] ?: return
        _records.value = _records.value + (
            id to current.copy(
                phase = SpeechDownloadPhase.Failed,
                errorMessage = message,
                isStorageError = StorageSpaceHelper.isStorageError(message),
            )
            )
    }

    fun clearError(id: String) {
        val current = _records.value[id] ?: return
        if (current.phase == SpeechDownloadPhase.Failed) {
            _records.value = _records.value - id
        }
    }
}

/** Process-wide pausable/resumable model download coordinator shared between Settings and FirstModelSheet. */
object SpeechDownloadManager {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    val tracker = SpeechDownloadTracker()
    val records: StateFlow<Map<String, SpeechDownloadRecord>> = tracker.records

    fun startOrResume(
        id: String,
        kind: SpeechDownloadKind,
        totalBytes: Long,
        lib: SpeechLibrary,
        ramMb: Long,
        formatError: suspend (Throwable) -> String = { SpeechErrors.clean(it.message) },
        onDone: (Boolean) -> Unit = {},
    ) {
        if (tracker.record(id)?.isActive == true) return
        tracker.start(id, kind, totalBytes)
        scope.launch {
            val pollJob = launch {
                while (tracker.record(id)?.isActive == true) {
                    delay(400)
                    val d = runCatching { lib.speechModelDownload(id) }.getOrNull() ?: continue
                    tracker.updateProgress(
                        id = id,
                        bytes = d.bytes,
                        total = d.total,
                        verifying = d.state == ModelDownloadState.Verifying,
                    )
                }
            }
            val result = runCatching {
                when (kind) {
                    SpeechDownloadKind.Speech -> lib.downloadSpeechModel(id, ramMb, null)
                    SpeechDownloadKind.Speaker -> lib.downloadSpeakerModel(id, null)
                    SpeechDownloadKind.Math -> lib.downloadMathModel(id, null)
                }
            }
            pollJob.cancel()
            result.onSuccess {
                tracker.finishSuccess(id)
                onDone(true)
            }.onFailure { err ->
                val msg = runCatching { formatError(err) }.getOrElse { SpeechErrors.clean(err.message) }
                tracker.finishFailure(id, msg)
                onDone(false)
            }
        }
    }

    fun pause(id: String, lib: SpeechLibrary) {
        tracker.markPaused(id)
        scope.launch { runCatching { lib.stopSpeechModelDownload(id) } }
    }

    fun stop(id: String, lib: SpeechLibrary) {
        tracker.markStopped(id)
        scope.launch { runCatching { lib.stopSpeechModelDownload(id) } }
    }
}
