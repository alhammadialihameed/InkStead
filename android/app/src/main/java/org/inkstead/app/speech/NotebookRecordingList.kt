// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.speech

import androidx.compose.runtime.*
import kotlinx.coroutines.CancellationException
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.encryption.LocalEncryption

internal data class RecordingList(
    val rows: List<RecordingSummary> = emptyList(),
    val offset: Long = 0,
    val total: Long = 0,
    val locked: Int = 0,
    val unreadable: Int = 0,
    val loading: Boolean = true,
    val failed: Boolean = false,
    val jobs: Map<String, SpeechJobState> = emptyMap(),
) {
    fun append(page: RecordingPage) = copy(
        rows = (rows + page.rows).distinctBy { it.owner to it.id },
        offset = offset + page.rows.size,
        total = page.total,
        locked = page.locked,
        unreadable = page.unreadable,
        loading = false,
        failed = page.rows.isEmpty() && offset < page.total,
    )
}

@Composable
internal fun rememberRecordings(repo: InkRepository, speech: SpeechLibrary, revision: Int): Pair<RecordingList, () -> Unit> =
    key(repo, speech, repo.librarySwitches, repo.encryptionRevision, LocalEncryption.current?.model?.status, repo.revision, revision) {
        var list by remember { mutableStateOf(RecordingList()) }
        var request by remember { mutableIntStateOf(0) }
        LaunchedEffect(request) {
            val previous = list
            list = previous.copy(loading = true, failed = false)
            list = try {
                repo.io {
                    val page = speech.recordingsOverview(previous.offset, 16)
                    val jobs = if (previous.offset == 0L) runCatching {
                        speech.speechJobs().associate { it.audioPath to it.state }
                    }.getOrDefault(emptyMap()) else previous.jobs
                    previous.append(page).copy(jobs = jobs)
                }
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (_: Exception) {
                previous.copy(loading = false, failed = true)
            }
        }
        list to { request += 1 }
    }

internal fun recordingIndex(days: List<Pair<java.time.LocalDate, List<VoiceMessage>>>, id: String): Int? {
    var index = 0
    for ((_, group) in days) {
        index++ // Day separator
        val position = group.indexOfFirst { it.id == id }
        if (position >= 0) return index + position
        index += group.size
    }
    return null
}
