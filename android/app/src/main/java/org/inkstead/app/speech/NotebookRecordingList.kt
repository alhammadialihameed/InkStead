// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.speech

import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import kotlinx.coroutines.ensureActive
import org.inkstead.app.audio.AudioBridge
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.encryption.EncryptionText
import org.inkstead.app.encryption.LocalEncryption
import org.inkstead.app.lumen.library.rememberAudioUsage
import org.inkstead.app.lumen.voice.VoiceRecording

@Composable
internal fun rememberRecordings(repo: InkRepository, speech: SpeechLibrary, revision: Int): List<VoiceRecording> {
    val audio = AudioBridge.support ?: return emptyList()
    val usage = rememberAudioUsage(repo)
    val status = LocalEncryption.current?.model?.status
    return key(repo, repo.libraryRoot, status, usage) {
        // Queue progress changes more often than notebook contents. Read jobs once, newest per path,
        // without reopening any books on a transcription update.
        val jobs by produceState<Map<String, SpeechJobState>>(emptyMap(), revision) {
            value = runCatching {
                repo.io { speech.speechJobs().associate { it.audioPath to it.state } }
            }.getOrDefault(emptyMap())
        }
        val rows by produceState<List<VoiceRecording>>(emptyList(), repo.revision) {
            value = repo.io {
                usage.flatMap { entry ->
                    coroutineContext.ensureActive()
                    runCatching {
                        val item = item(entry.path)
                        if (item.titleHidden || item.encrypted || item.notebookId != entry.notebookId ||
                            status != null && EncryptionText.keepsTextOnDevice(status, item)
                        ) return@runCatching emptyList()
                        val book = audio.notebook(openNotebook(entry.notebookId)) ?: return@runCatching emptyList()
                        book.recordingSizes().filter { it.local }.map { size ->
                            VoiceRecording(entry.path, item.name, size.recording, null)
                        }
                    }.getOrDefault(emptyList())
                }.sortedByDescending { it.recording.started }
            }
        }
        remember(rows, jobs) {
            rows.map { it.copy(job = jobs[audioLibraryPath(it.path, it.recording)]) }
        }
    }
}
