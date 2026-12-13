// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.library

import androidx.compose.runtime.Composable
import androidx.compose.runtime.key
import androidx.compose.runtime.remember
import androidx.compose.runtime.produceState
import org.inkstead.app.audio.AudioBridge
import org.inkstead.app.audio.AudioUsage
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.encryption.AppLockBridge
import org.inkstead.app.encryption.LocalEncryption

/** Core counts local audio files without opening notebooks. Never expose a locked book through a filter or title. */
@Composable
internal fun rememberAudioUsage(repository: InkRepository): List<AudioUsage> {
    val locked = LocalEncryption.current?.model?.status?.lockedNotebooks.orEmpty()
    val usage = key(repository, repository.libraryRoot) {
        produceState<List<AudioUsage>>(emptyList(), repository.revision) {
            value = runCatching {
                repository.io {
                    val audio = AudioBridge.support?.library(this) ?: return@io emptyList<AudioUsage>()
                    // A library may still be loading its lock state when Voice opens.
                    val lockedPaths = AppLockBridge.support?.locks(this)?.lockedPaths()?.toSet() ?: return@io emptyList<AudioUsage>()
                    audio.audioUsage().filter { it.recordings > 0 && it.path !in lockedPaths }
                }
            }.getOrDefault(emptyList())
        }.value
    }
    return remember(usage, locked) { usage.filterNot { it.path in locked } }
}
