// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.search

import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.ink.InkPoint
import org.inkstead.app.ink.PenTool
import org.inkstead.app.ink.StrokeStyle

/**
 * A notebook with two handwritten words, never opened, for checking the background queue of
 * search on a device (debug builds, `adb shell am start … --ez demo.handwriting true`). Each
 * letter is written as block capitals, stroke by stroke with timing, as a person would, so a
 * handwriting recognizer reads it.
 */
object HandwritingDemo {
    /** Set by a debug launch; the library seeds the notebook before it is indexed. */
    @Volatile
    var requested = false

    const val TITLE = "Field notes"
    val WORDS = listOf("FOREST", "RIVERS")

    /** Adds "Field notes" with one word per page, unless the library has it already. */
    fun seed(library: InkLibraryHandle) {
        if (library.listFolder("", org.inkstead.app.library.SortOrder.Default).any { it.name == TITLE }) return
        val item = library.createNotebookIn("", TITLE)
        val notebook = library.openNotebook(item.notebookId ?: return)
        val style = StrokeStyle(PenTool.Ballpoint, "#1A1A1AFF", 2.2f)
        WORDS.forEachIndexed { index, word ->
            val pages = notebook.pages()
            val pageId = pages.getOrNull(index)?.id ?: notebook.addPage(index, "blank").id
            val page = notebook.openPage(pageId)
            strokes(word).forEach { page.addStroke(style, it) }
            page.save()
        }
    }

    /** The strokes of [word] in capitals, [unit] pt per grid step, from ([x0], [y0]). */
    fun strokes(word: String, x0: Float = 72f, y0: Float = 120f, unit: Float = 3.5f): List<List<InkPoint>> {
        val out = ArrayList<List<InkPoint>>()
        var t = 0
        var left = 0f
        for (ch in word) {
            val letter = LETTERS[ch] ?: continue
            for (stroke in letter.strokes) {
                val points = ArrayList<InkPoint>()
                for ((x, y) in densify(stroke)) {
                    points += InkPoint(x0 + (left + x) * unit, y0 + y * unit, 0.6f, 1.2f, 0f, t)
                    t += 8
                }
                out += points
                t += 120
            }
            left += letter.width + 3f
            t += 200
        }
        return out
    }

    private class Letter(val width: Float, val strokes: List<List<Pair<Float, Float>>>)

    private fun line(vararg p: Float): List<Pair<Float, Float>> = p.toList().chunked(2) { it[0] to it[1] }

    /** Points every half grid step along each segment, so a stroke has the density of a pen. */
    private fun densify(stroke: List<Pair<Float, Float>>): List<Pair<Float, Float>> {
        val out = ArrayList<Pair<Float, Float>>()
        for (i in 0 until stroke.size - 1) {
            val (ax, ay) = stroke[i]
            val (bx, by) = stroke[i + 1]
            val steps = (kotlin.math.hypot(bx - ax, by - ay) / 0.5f).toInt().coerceAtLeast(1)
            for (s in 0 until steps) out += (ax + (bx - ax) * s / steps) to (ay + (by - ay) * s / steps)
        }
        out += stroke.last()
        return out
    }

    private val oval: List<Pair<Float, Float>> = (0..32).map { i ->
        val a = i * 2 * Math.PI / 32
        (4 - 4 * kotlin.math.sin(a)).toFloat() to (7 - 7 * kotlin.math.cos(a)).toFloat()
    }

    private val LETTERS: Map<Char, Letter> = mapOf(
        'F' to Letter(7f, listOf(line(0f, 0f, 0f, 14f), line(0f, 0f, 7f, 0f), line(0f, 7f, 6f, 7f))),
        'O' to Letter(8f, listOf(oval)),
        'R' to Letter(8f, listOf(line(0f, 0f, 0f, 14f), line(0f, 0f, 5f, 0f, 7f, 1f, 8f, 3.5f, 7f, 6f, 5f, 7f, 0f, 7f), line(4f, 7f, 8f, 14f))),
        'E' to Letter(7f, listOf(line(0f, 0f, 0f, 14f), line(0f, 0f, 7f, 0f), line(0f, 7f, 6f, 7f), line(0f, 14f, 7f, 14f))),
        'S' to Letter(
            8f,
            listOf(line(7.5f, 2f, 6.5f, 0.5f, 4f, 0f, 1.5f, 0.5f, 0.5f, 2.5f, 1.5f, 5f, 4f, 6.5f, 6.5f, 8f, 7.5f, 10.5f, 6.5f, 13f, 4f, 14f, 1.5f, 13.5f, 0.3f, 12f)),
        ),
        'T' to Letter(8f, listOf(line(0f, 0f, 8f, 0f), line(4f, 0f, 4f, 14f))),
        'I' to Letter(2f, listOf(line(1f, 0f, 1f, 14f))),
        'V' to Letter(8f, listOf(line(0f, 0f, 4f, 14f, 8f, 0f))),
    )
}
