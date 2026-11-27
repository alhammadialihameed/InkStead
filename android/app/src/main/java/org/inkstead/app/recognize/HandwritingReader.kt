// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.recognize

/** A point of a stroke as the core hands it to the recognizer: pt on the page, Unix milliseconds. */
data class TracePoint(val x: Float, val y: Float, val tMs: Long)

/** A word the recognizer read, with other readings best first and its confidence from 0 to 1. */
data class ReadWord(val text: String, val alt: List<String>, val conf: Double, val line: Int?)

/**
 * The platform's handwriting recognizer for the core (AUD-12): it reads strokes with their
 * timing, and the core picks it, maps the words back to the strokes and stores the result.
 * Called off the main thread; [read] may block while a language model downloads.
 */
interface HandwritingReader {
    /** Written to the page's `.text.json`, for example `mlkit-digital-ink`. */
    val id: String
    val version: String

    /** BCP 47 tags of the languages it can read. */
    fun languages(): List<String>

    /** Reads [traces] in the first of [langs] it knows. Throws when it can't (no model, engine error). */
    fun read(traces: List<List<TracePoint>>, langs: List<String>, context: String?): List<ReadWord>

    /**
     * True when [read] can start without downloading a language model first. The background
     * queue of search waits for an unmetered network otherwise. May block briefly.
     */
    fun hasModel(langs: List<String>): Boolean = true

    /** Gets the model for [langs] ready (downloads it when it is missing). Blocking; throws when it can't. */
    fun prepare(langs: List<String>) {}
}

/**
 * The recognizer's model, made ready once per run of the app before live math reads a page (Ali's beta "live rekenen
 * werkt niet", 2026-11-27): a read that starts while the model still downloads gets nothing, and nothing asked again.
 * Every read waits here; the first one downloads, the others wait for it. One try: offline, it does not loop.
 */
object HandwritingModel {
    @Volatile
    var ready = false
        private set
    private var tried = false

    fun ensure() {
        if (ready) return
        synchronized(this) {
            if (ready || tried) return
            tried = true
            val reader = HandwritingReaders.platform ?: return
            val langs = HandwritingReaders.preferredLanguages()
            if (!reader.hasModel(langs)) runCatching { reader.prepare(langs) }
            ready = reader.hasModel(langs)
        }
    }
}

/**
 * Finds the handwriting recognizer: ML Kit Digital Ink in src/mlkit, which the Play build
 * compiles and the F-Droid build (`-Pinkstead.fdroid=true`) leaves out, so null there.
 */
object HandwritingReaders {
    internal const val ML_KIT_CLASS = "org.inkstead.app.recognize.MlKitInkReader"

    val platform: HandwritingReader? by lazy { load(ML_KIT_CLASS) }

    internal fun load(className: String): HandwritingReader? =
        try {
            Class.forName(className).getField("INSTANCE").get(null) as HandwritingReader
        } catch (e: ReflectiveOperationException) {
            null
        } catch (e: LinkageError) {
            null
        } catch (e: RuntimeException) {
            null
        }

    /** The languages to read in, in order: the app's languages, then the device's (AUD-12 setting default). */
    fun preferredLanguages(): List<String> {
        val app = androidx.appcompat.app.AppCompatDelegate.getApplicationLocales()
        val device = android.os.LocaleList.getDefault()
        val tags = (0 until app.size()).mapNotNull { app[it]?.toLanguageTag() } + (0 until device.size()).map { device[it].toLanguageTag() }
        return tags.distinct().ifEmpty { listOf("en") }
    }
}

/**
 * Splits a page's strokes into lines of writing for recognizers that read one line at a time
 * (ML Kit Digital Ink): a stroke joins the line whose height takes in its middle, otherwise it
 * starts a line. Lines come top to bottom, strokes in each line in the order they were written.
 */
object InkLines {
    fun group(traces: List<List<TracePoint>>): List<List<List<TracePoint>>> {
        class Line(var top: Float, var bottom: Float) { val strokes = ArrayList<List<TracePoint>>() }
        val lines = ArrayList<Line>()
        for (t in traces) {
            if (t.isEmpty()) continue
            val top = t.minOf { it.y }
            val bottom = t.maxOf { it.y }
            val middle = (top + bottom) / 2
            val line = lines.firstOrNull { middle in it.top..it.bottom } ?: Line(top, bottom).also { lines += it }
            line.top = minOf(line.top, top)
            line.bottom = maxOf(line.bottom, bottom)
            line.strokes += t
        }
        return lines.sortedBy { it.top }.map { it.strokes }
    }

    /** The words of each line's best reading, numbered by line; other readings with as many words give the alternatives. */
    fun words(readings: List<String>, line: Int, conf: Double): List<ReadWord> {
        val best = readings.firstOrNull()?.split() ?: return emptyList()
        val others = readings.drop(1).map { it.split() }.filter { it.size == best.size }
        return best.mapIndexed { i, w ->
            ReadWord(text = w, alt = others.map { it[i] }.filter { it != w }.distinct(), conf = conf, line = line)
        }
    }

    private fun String.split(): List<String> = trim().split(Regex("\\s+")).filter { it.isNotEmpty() }
}

/**
 * Places for the words of a line of handwriting, for readers that give none (ML Kit Digital Ink):
 * the line's box, shared among its words by their length. Live math writes answers after a line
 * (AUD-21), so the core needs to know where each line is.
 */
object InkLineBoxes {
    /** x, y, width and height of [line]'s strokes. */
    fun of(line: List<List<TracePoint>>): FloatArray {
        val pts = line.flatten()
        if (pts.isEmpty()) return floatArrayOf(0f, 0f, 0f, 0f)
        val left = pts.minOf { it.x }
        val top = pts.minOf { it.y }
        return floatArrayOf(left, top, pts.maxOf { it.x } - left, pts.maxOf { it.y } - top)
    }

    /** Shares [box]'s width among [words] by their length, right to left for Arabic. */
    fun share(box: FloatArray, words: List<String>): List<FloatArray> {
        val total = words.sumOf { it.length + 1 }.coerceAtLeast(1).toFloat()
        val rtl = words.any { w -> w.any { it in '\u0600'..'\u06FF' } }
        var x = if (rtl) box[0] + box[2] else box[0]
        return words.map { w ->
            val part = box[2] * (w.length + 1) / total
            val left = if (rtl) x - part else x
            x = if (rtl) x - part else x + part
            floatArrayOf(left, box[1], part, box[3])
        }
    }
}
