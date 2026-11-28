// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.perf

import android.content.Context
import org.inkstead.app.audio.AudioBridge
import org.inkstead.app.audio.AudioImport
import org.inkstead.app.ink.InkLibraryHandle
import java.io.DataOutputStream
import java.io.File
import java.io.FileOutputStream

/**
 * The performance notebook (debug builds, `--ez demo.perf true`): 50 pages of handwriting, the
 * same on every device, made by the core (docs/perf/measuring.md). With a [context] it also gets
 * one recording, a quiet tone of [RECORDING_S] seconds, so playback can be measured on a fresh
 * install (Phase 5 late frames: the player at the bottom, the transcript, the mini player).
 */
object PerfDemo {
    @Volatile
    var requested = false

    const val PAGES = 50

    /** The core's PERF_NOTEBOOK_TITLE. */
    const val TITLE = "Performance notebook"
    const val RECORDING_TITLE = "Performance recording"
    const val RECORDING_S = 90

    fun seed(library: InkLibraryHandle, context: Context? = null) {
        val start = System.nanoTime()
        if (library.seedPerfNotebook(PAGES)) {
            android.util.Log.i(PerfFrames.TAG, "seed performance notebook took ${(System.nanoTime() - start) / 1_000_000} ms")
        }
        if (context != null) {
            runCatching { seedRecording(context, library) }
                .onFailure { android.util.Log.w(PerfFrames.TAG, "no performance recording", it) }
        }
    }

    /** Once: the tone as WAV, converted to AAC as an imported file is, into the performance notebook. */
    private fun seedRecording(context: Context, library: InkLibraryHandle) {
        val support = AudioBridge.support ?: return
        val audio = support.library(library) ?: return
        val info = library.listNotebooks().firstOrNull { it.title == TITLE } ?: return
        val notebook = support.notebook(library.openNotebook(info.id)) ?: return
        if (notebook.recordings().any { it.title == RECORDING_TITLE }) return
        val start = System.nanoTime()
        val dir = File(context.cacheDir, "perf-seed").apply { mkdirs() }
        try {
            val wav = File(dir, "tone.wav")
            writeTone(wav, RECORDING_S)
            val aac = File(dir, "$RECORDING_TITLE.aac")
            AudioImport.convertToAdts(wav, aac, 64_000)
            audio.importRecording(info.id, aac.absolutePath, RECORDING_TITLE)
            android.util.Log.i(PerfFrames.TAG, "seed performance recording took ${(System.nanoTime() - start) / 1_000_000} ms")
        } finally {
            dir.deleteRecursively()
        }
    }

    /** A 16-bit mono WAV of a quiet 440 Hz tone, the same on every device. */
    internal fun writeTone(file: File, seconds: Int, rate: Int = 44_100) {
        val samples = seconds * rate
        DataOutputStream(FileOutputStream(file).buffered()).use { out ->
            fun le32(v: Int) = out.writeInt(Integer.reverseBytes(v))
            fun le16(v: Int) = out.writeShort(java.lang.Short.reverseBytes(v.toShort()).toInt())
            out.writeBytes("RIFF"); le32(36 + samples * 2); out.writeBytes("WAVE")
            out.writeBytes("fmt "); le32(16); le16(1); le16(1); le32(rate); le32(rate * 2); le16(2); le16(16)
            out.writeBytes("data"); le32(samples * 2)
            for (i in 0 until samples) {
                le16((kotlin.math.sin(2.0 * Math.PI * 440.0 * i / rate) * 2000).toInt())
            }
        }
    }
}
