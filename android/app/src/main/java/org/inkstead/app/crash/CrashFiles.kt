// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.crash

import java.io.File

/**
 * A crash caught while the process dies, as a small file in the crash folder
 * (`pending-<ms>.txt`), until the next launch hands it to the core, which cleans it. The handler
 * writes it without the core: the core may be what crashed, or not loaded yet. No Android
 * imports, so it is tested on the JVM.
 *
 * Lines: kind, type, message (newlines as spaces), created ms, early (`1`/`0`), then one frame
 * per line, at most [MAX_FRAMES].
 */
object PendingCrashes {
    const val MAX_FRAMES = 120
    private const val PREFIX = "pending-"

    fun encode(crash: CaughtCrash): String = buildString {
        fun line(s: String) = append(s.replace('\n', ' ').replace('\r', ' ')).append('\n')
        line(crash.kind)
        line(crash.type)
        line(crash.message.take(2_000))
        line(crash.createdMs.toString())
        line(if (crash.early) "1" else "0")
        crash.frames.take(MAX_FRAMES).forEach { line(it.take(500)) }
    }

    fun decode(text: String): CaughtCrash? {
        val lines = text.split('\n')
        if (lines.size < 5) return null
        val created = lines[3].toLongOrNull() ?: return null
        return CaughtCrash(
            kind = lines[0],
            type = lines[1],
            message = lines[2],
            frames = lines.drop(5).filter { it.isNotBlank() },
            createdMs = created,
            early = lines[4] == "1",
        )
    }

    /** Frames of a Throwable and its causes, newest first, as `Class.method(File.kt:12)`. */
    fun frames(t: Throwable): List<String> {
        val out = mutableListOf<String>()
        var e: Throwable? = t
        var depth = 0
        while (e != null && depth < 5 && out.size < MAX_FRAMES) {
            if (depth > 0) out += "Caused by: ${e.javaClass.name}"
            e.stackTrace.forEach { out += it.toString() }
            e = e.cause.takeIf { it !== e }
            depth++
        }
        return out.take(MAX_FRAMES)
    }

    /** Writes it right away (we are dying); a failure is ignored. */
    fun write(dir: File, crash: CaughtCrash) {
        runCatching {
            dir.mkdirs()
            File(dir, "$PREFIX${crash.createdMs}.txt").writeText(encode(crash))
        }
    }

    /** The waiting files, oldest first, each removed once [take] returns true for it. */
    fun drain(dir: File, take: (CaughtCrash) -> Boolean) {
        val files = dir.listFiles { f -> f.name.startsWith(PREFIX) && f.name.endsWith(".txt") }.orEmpty()
        for (f in files.sortedBy { it.name }) {
            val crash = runCatching { decode(f.readText()) }.getOrNull()
            if (crash == null || take(crash)) f.delete()
        }
    }
}

/** The ANR trace Android keeps (ApplicationExitInfo.getTraceInputStream): the main thread only. */
object AnrTrace {
    private const val MAX_BYTES = 256 * 1024

    /** The first 256 KB; the main thread comes first in the trace. */
    fun readStart(input: java.io.InputStream): String {
        val buf = ByteArray(MAX_BYTES)
        var n = 0
        while (n < MAX_BYTES) {
            val got = input.read(buf, n, MAX_BYTES - n)
            if (got <= 0) break
            n += got
        }
        return String(buf, 0, n, Charsets.UTF_8)
    }

    /** The frames of the `"main"` thread: the `at …` and `native: …` lines. */
    fun mainFrames(trace: String): List<String> {
        val lines = trace.lines()
        val start = lines.indexOfFirst { it.startsWith("\"main\"") }
        if (start < 0) return emptyList()
        return lines.drop(start + 1)
            .takeWhile { it.isNotBlank() }
            .map { it.trim() }
            .filter { it.startsWith("at ") || it.startsWith("native: ") }
            .take(PendingCrashes.MAX_FRAMES)
    }
}

/**
 * The image lines a Kotlin report carries for the server (debug_meta, see the core's
 * crash/images.rs): R8's mapping by its UUID, which the release build puts into the APK as
 * [PROGUARD_ASSET] (app/build.gradle.kts, the UUID sentry-cli and tools/symbols derive from the
 * mapping's content). A debug build has no mapping and no line.
 */
object CrashImages {
    const val PROGUARD_ASSET = "inkstead/proguard-uuid.txt"

    private val UUID = Regex("[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}")

    fun proguardLines(uuid: String?): List<String> {
        val id = uuid?.trim().orEmpty()
        return if (UUID.matches(id)) listOf("image type=proguard uuid=$id") else emptyList()
    }
}
