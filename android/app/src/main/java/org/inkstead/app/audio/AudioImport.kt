// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.audio

import android.content.Context
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaExtractor
import android.media.MediaFormat
import android.net.Uri
import android.provider.OpenableColumns
import java.io.File
import java.io.FileOutputStream

/**
 * Import and export of recordings (AUD-06). M4A with AAC-LC and ADTS-AAC go to the core as
 * they are; every other format the device can decode (MP3, WAV, FLAC, OGG/Opus, ...) is first
 * decoded with MediaExtractor and MediaCodec and encoded to AAC-LC in an ADTS file.
 */
object AudioImport {
    /** The import failed; [reason] is the core's or the decoder's message. */
    class ImportException(val reason: String, cause: Throwable? = null) : Exception(reason, cause)

    /** Copies a picked file into the app's cache; returns it and its display name. */
    fun copyIn(context: Context, uri: Uri): Pair<File, String> {
        val name = displayName(context, uri)?.replace(Regex("[/\\\\\\u0000]"), "_")?.ifBlank { null } ?: "audio"
        // A folder per import, so the file keeps its own name: the core records it as originalName.
        val dir = File(context.cacheDir, "audio-import/${System.currentTimeMillis()}").apply { mkdirs() }
        val file = File(dir, name)
        context.contentResolver.openInputStream(uri)?.use { input ->
            FileOutputStream(file).use { input.copyTo(it, 1 shl 16) }
        } ?: throw ImportException("Cannot read $name")
        return file to name
    }

    /**
     * Adds a picked file to a notebook: as it is when the core takes it, converted otherwise.
     * Runs for a while on long files; call it off the main thread.
     */
    fun import(context: Context, lib: AudioLibrary, notebookId: String, uri: Uri, bitrate: Int): Recording {
        val (file, name) = copyIn(context, uri)
        val title = name.substringBeforeLast('.').ifBlank { name }
        // The converted ADTS file keeps the picked name too; the core reads the format from the bytes.
        val converted = File(File(file.parentFile, "converted").apply { mkdirs() }, file.name)
        try {
            val ext = name.substringAfterLast('.', "").lowercase()
            if (ext in KEPT) {
                runCatching { return lib.importRecording(notebookId, file.absolutePath, title) }
            }
            convertToAdts(file, converted, bitrate)
            return lib.importRecording(notebookId, converted.absolutePath, title)
        } finally {
            file.parentFile?.deleteRecursively()
        }
    }

    /** Decodes [input] and writes AAC-LC frames with ADTS headers to [output]. */
    fun convertToAdts(input: File, output: File, bitrate: Int) {
        val extractor = MediaExtractor()
        var decoder: MediaCodec? = null
        var encoder: MediaCodec? = null
        try {
            extractor.setDataSource(input.absolutePath)
            val track = (0 until extractor.trackCount).firstOrNull {
                extractor.getTrackFormat(it).getString(MediaFormat.KEY_MIME)?.startsWith("audio/") == true
            } ?: throw ImportException("No sound in this file")
            extractor.selectTrack(track)
            val inFormat = extractor.getTrackFormat(track)
            val mime = inFormat.getString(MediaFormat.KEY_MIME)!!
            val rate = inFormat.getInteger(MediaFormat.KEY_SAMPLE_RATE)
            val channels = inFormat.getInteger(MediaFormat.KEY_CHANNEL_COUNT).coerceIn(1, 2)
            runCatching { Adts.frequencyIndex(rate) }.onFailure { throw ImportException("Sample rate $rate Hz is not supported") }
            decoder = try {
                MediaCodec.createDecoderByType(mime).apply { configure(inFormat, null, null, 0); start() }
            } catch (e: Exception) {
                throw ImportException("This kind of audio cannot be read on this device", e)
            }
            val outFormat = MediaFormat.createAudioFormat(MediaFormat.MIMETYPE_AUDIO_AAC, rate, channels).apply {
                setInteger(MediaFormat.KEY_AAC_PROFILE, MediaCodecInfo.CodecProfileLevel.AACObjectLC)
                setInteger(MediaFormat.KEY_BIT_RATE, if (channels == 2) bitrate * 2 else bitrate)
                setInteger(MediaFormat.KEY_MAX_INPUT_SIZE, 1 shl 16)
            }
            encoder = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_AUDIO_AAC).apply {
                configure(outFormat, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
                start()
            }
            FileOutputStream(output).use { out ->
                pump(extractor, decoder, encoder, rate, channels, out)
            }
        } finally {
            runCatching { decoder?.stop() }
            decoder?.release()
            runCatching { encoder?.stop() }
            encoder?.release()
            extractor.release()
        }
    }

    private fun pump(extractor: MediaExtractor, dec: MediaCodec, enc: MediaCodec, rate: Int, channels: Int, out: FileOutputStream) {
        val info = MediaCodec.BufferInfo()
        val encInfo = MediaCodec.BufferInfo()
        var inputDone = false
        var decodeDone = false
        var encodeDone = false
        var eosSent = false
        var samples = 0L
        var pending: ByteArray? = null
        var pendingOff = 0
        var frame = ByteArray(4096)
        while (!encodeDone) {
            if (!inputDone) {
                val i = dec.dequeueInputBuffer(WAIT_US)
                if (i >= 0) {
                    val buf = dec.getInputBuffer(i)!!
                    val n = extractor.readSampleData(buf, 0)
                    if (n < 0) {
                        dec.queueInputBuffer(i, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                        inputDone = true
                    } else {
                        dec.queueInputBuffer(i, 0, n, extractor.sampleTime, 0)
                        extractor.advance()
                    }
                }
            }
            // Decoded PCM goes to the encoder, split to fit its input buffers.
            if (pending == null && !decodeDone) {
                val o = dec.dequeueOutputBuffer(info, WAIT_US)
                if (o >= 0) {
                    if (info.size > 0) {
                        val buf = dec.getOutputBuffer(o)!!
                        buf.position(info.offset)
                        buf.limit(info.offset + info.size)
                        pending = ByteArray(info.size).also { buf.get(it) }
                        pendingOff = 0
                    }
                    if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) decodeDone = true
                    dec.releaseOutputBuffer(o, false)
                }
            }
            val data = pending
            if (!eosSent && (data != null || decodeDone)) {
                val i = enc.dequeueInputBuffer(WAIT_US)
                if (i >= 0) {
                    val buf = enc.getInputBuffer(i)!!
                    buf.clear()
                    val pts = samples * 1_000_000L / rate
                    if (data != null) {
                        val n = minOf(buf.remaining(), data.size - pendingOff)
                        buf.put(data, pendingOff, n)
                        pendingOff += n
                        samples += n / (2 * channels)
                        enc.queueInputBuffer(i, 0, n, pts, 0)
                        if (pendingOff >= data.size) pending = null
                    } else {
                        enc.queueInputBuffer(i, 0, 0, pts, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                        eosSent = true
                    }
                }
            }
            while (true) {
                val o = enc.dequeueOutputBuffer(encInfo, if (eosSent) WAIT_US else 0)
                if (o == MediaCodec.INFO_TRY_AGAIN_LATER) break
                if (o < 0) continue
                frame = write(enc, o, encInfo, rate, channels, out, frame)
                if (encInfo.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) {
                    encodeDone = true
                    break
                }
            }
        }
    }

    private fun write(enc: MediaCodec, o: Int, info: MediaCodec.BufferInfo, rate: Int, channels: Int, out: FileOutputStream, scratch: ByteArray): ByteArray {
        var frame = scratch
        if (info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG == 0 && info.size > 0) {
            val buf = enc.getOutputBuffer(o)!!
            buf.position(info.offset)
            buf.limit(info.offset + info.size)
            val total = info.size + Adts.HEADER_SIZE
            if (frame.size < total) frame = ByteArray(total)
            Adts.header(info.size, rate, channels).copyInto(frame)
            buf.get(frame, Adts.HEADER_SIZE, info.size)
            out.write(frame, 0, total)
        }
        enc.releaseOutputBuffer(o, false)
        return frame
    }

    /** Copies a recording's file to a picked document (Export audio). */
    fun export(context: Context, path: String, uri: Uri) {
        val file = File(path)
        if (!file.isFile) throw ImportException("The recording is not on this device")
        context.contentResolver.openOutputStream(uri, "w")?.use { out -> file.inputStream().use { it.copyTo(out, 1 shl 16) } }
            ?: throw ImportException("Cannot write the file")
    }

    /** Writes a ZIP bundle containing the audio file and its transcript text (flow 5 `5:transcript-export`). */
    fun writeTranscriptBundle(
        audioFile: File,
        audioEntryName: String,
        transcriptText: String,
        transcriptEntryName: String,
        out: java.io.OutputStream,
    ) {
        if (!audioFile.isFile) throw ImportException("The recording is not on this device")
        java.util.zip.ZipOutputStream(out).use { zip ->
            zip.putNextEntry(java.util.zip.ZipEntry(audioEntryName))
            audioFile.inputStream().use { it.copyTo(zip, 1 shl 16) }
            zip.closeEntry()
            zip.putNextEntry(java.util.zip.ZipEntry(transcriptEntryName))
            zip.write(transcriptText.toByteArray(Charsets.UTF_8))
            zip.closeEntry()
        }
    }

    /** Exports a recording together with its transcript as one ZIP archive to [uri]. */
    fun exportWithTranscript(
        context: Context,
        audioPath: String,
        audioEntryName: String,
        transcriptText: String,
        transcriptEntryName: String,
        uri: Uri,
    ) {
        val file = File(audioPath)
        context.contentResolver.openOutputStream(uri, "w")?.use { out ->
            writeTranscriptBundle(file, audioEntryName, transcriptText, transcriptEntryName, out)
        } ?: throw ImportException("Cannot write the file")
    }

    private fun displayName(context: Context, uri: Uri): String? =
        runCatching {
            context.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
                if (c.moveToFirst()) c.getString(0) else null
            }
        }.getOrNull() ?: uri.lastPathSegment?.substringAfterLast('/')

    /** Formats the core keeps as they are when they hold AAC-LC. */
    private val KEPT = setOf("m4a", "aac", "mp4", "m4b")
    private const val WAIT_US = 10_000L
}
