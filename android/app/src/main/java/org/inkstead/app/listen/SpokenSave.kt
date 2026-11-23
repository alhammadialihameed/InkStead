// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.listen

import java.io.File
import org.inkstead.app.audio.AudioImport
import org.inkstead.app.audio.AudioLibrary

/**
 * "Save as recording" on Android (AUD-26): the WAV pieces NoteSpeaker.write made are joined,
 * encoded to AAC-LC with AudioImport, and handed to the core, which keeps them as an M4A: a
 * recording with `spoken: true` in a notebook, or `<Note> (spoken).m4a` embedded at the end of a
 * Markdown note. Blocking: call it off the main thread.
 */
object SpokenSave {
    sealed interface Target {
        data class Notebook(val id: String, val title: String) : Target

        data class Note(val path: String) : Target
    }

    /** Returns the recording's id or the audio file's path. The pieces are deleted. */
    fun save(lib: AudioLibrary, pieces: List<File>, script: List<ListenUtterance>, target: Target, cacheDir: File): String {
        val dir = File(cacheDir, "spoken-${System.nanoTime()}").apply { mkdirs() }
        try {
            val wav = File(dir, "spoken.wav")
            wav.writeBytes(WavJoin.join(pieces.map { it.readBytes() }, script.map(ListenMath::pauseMs)))
            val aac = File(dir, "spoken.aac")
            AudioImport.convertToAdts(wav, aac, 64_000)
            return when (target) {
                is Target.Notebook -> lib.importSpokenRecording(target.id, aac.path, target.title).id
                is Target.Note -> lib.saveSpokenForNote(target.path, aac.path)
            }
        } finally {
            pieces.forEach { it.delete() }
            dir.deleteRecursively()
        }
    }
}
