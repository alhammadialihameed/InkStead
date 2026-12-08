// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.math

import org.inkstead.app.ink.Json
import org.inkstead.app.inktools.LiveMathLine
import org.inkstead.app.inktools.LiveMathPage

/** A variable on a live-math page whose recognized value can be corrected by the user (flow 12). */
data class EditableMathValue(
    val symbol: String,
    val currentValue: String,
    val isCorrected: Boolean,
)

/**
 * Applies user corrections to recognized live-math variable values (e.g. "Value of t") and
 * re-evaluates dependent lines through the math engine. Pure Kotlin so JVM tests cover it directly.
 */
object LiveMathCorrection {
    /** Variables referenced or defined by [line] that can be corrected from its card. */
    fun editableValues(
        line: LiveMathLine,
        lines: List<LiveMathLine>,
        corrections: Map<String, String>,
    ): List<EditableMathValue> {
        val symbols = ArrayList<String>()
        for (used in line.uses) {
            if (used !in symbols) symbols += used
        }
        val name = line.name
        if (name != null && name !in symbols && (line.uses.isEmpty() || !line.showsAnswer)) {
            symbols += name
        }
        return symbols.mapNotNull { symbol ->
            val corrected = corrections[symbol]
            val value = corrected ?: initialValue(symbol, lines)
            if (value.isNullOrEmpty()) null else EditableMathValue(symbol, value, corrected != null)
        }
    }

    /**
     * Returns a new [LiveMathPage] with [corrections] applied and all dependent lines re-evaluated
     * in page order using [evaluate] and [displayText].
     */
    fun apply(
        corrections: Map<String, String>,
        page: LiveMathPage,
        evaluate: (String) -> String?,
        displayText: (String) -> String? = { it },
    ): LiveMathPage {
        if (corrections.isEmpty()) return page
        val values = LinkedHashMap<String, String>()
        for (line in page.lines) {
            val name = line.name ?: continue
            initialValue(name, page.lines)?.let { values[name] = it }
        }
        for ((symbol, raw) in corrections) {
            val trimmed = raw.trim()
            if (trimmed.isEmpty()) continue
            values[symbol] = evaluate(trimmed) ?: trimmed
        }

        val affected = corrections.keys.toMutableSet()
        val changed = ArrayList<String>()
        val updated = ArrayList<Int>()
        val resultLines = ArrayList<LiveMathLine>(page.lines.size)

        for (line in page.lines) {
            val name = line.name
            val raw = if (name != null) corrections[name] else null
            if (name != null && raw != null) {
                val trimmed = raw.trim()
                if (trimmed.isNotEmpty()) {
                    val formatted = values[name] ?: trimmed
                    if (name !in changed) changed += name
                    updated += line.line
                    resultLines += line.copy(
                        answer = formatted,
                        text = "$name = $formatted",
                        latex = "$name = $formatted",
                        filled = "$name = $formatted",
                        status = "ok",
                    )
                    continue
                }
            }

            if (line.uses.any { it in affected }) {
                val expr = extractExpression(line.text)
                if (expr != null) {
                    val substituted = substitute(values, expr)
                    val evaluated = evaluate(substituted)
                    if (evaluated != null) {
                        val filled = displayText(substituted) ?: substituted
                        if (name != null) {
                            values[name] = evaluated
                            affected += name
                        }
                        updated += line.line
                        resultLines += line.copy(
                            answer = evaluated,
                            status = "ok",
                            filled = filled,
                        )
                        continue
                    }
                }
            }
            resultLines += line
        }

        return page.copy(
            lines = resultLines,
            changed = changed,
            updated = updated,
        )
    }

    internal fun initialValue(symbol: String, lines: List<LiveMathLine>): String? {
        val defining = lines.lastOrNull { it.name == symbol } ?: return null
        if (defining.answer.isNotEmpty()) return defining.answer
        return extractExpression(defining.text)?.takeIf { it.isNotEmpty() }
    }

    /** Extracts the evaluable expression from `"g = 4*pi^2*L/t^2 ="`, `"2 + t ="`, or `"t = 1.4"`. */
    fun extractExpression(text: String): String? {
        var body = text.trim()
        if (body.isEmpty()) return null
        if (body.endsWith("=")) body = body.dropLast(1).trim()
        val eq = body.indexOf('=')
        if (eq >= 0) body = body.substring(eq + 1).trim()
        return body.ifEmpty { null }
    }

    /** Replaces standalone variable identifiers without corrupting longer names like `t` inside `tan`. */
    fun substitute(values: Map<String, String>, expression: String): String {
        var output = expression
        val sortedKeys = values.keys.sortedByDescending { it.length }
        for (key in sortedKeys) {
            val rawValue = values[key] ?: continue
            if (rawValue.isEmpty()) continue
            val escaped = Regex.escape(key)
            val regex = Regex("(?<![A-Za-z0-9_\\\\])$escaped(?![A-Za-z0-9_])")
            output = regex.replace(output) { "($rawValue)" }
        }
        return output
    }
}

/**
 * Pure formatting and color helpers for inserting a solved result onto the page (flow 12: Solve ›
 * Insert result) using the configured answer pen color.
 */
object SolveResultInsert {
    const val DEFAULT_ANSWER_BLUE_HEX = "#1F5FBF"

    /** Formats a solved result for page insertion, e.g. `"x = 4"` or `"x = -2, 2"`. */
    fun formatResult(variable: String, solutions: List<String>): String? {
        val clean = solutions.map { it.trim() }.filter { it.isNotEmpty() }
        if (clean.isEmpty()) return null
        return "$variable = ${clean.joinToString(", ")}"
    }

    /** Resolves the hex color used to paint the inserted solved result on the page. */
    fun resolveAnswerColorHex(penColorHex: String?, usePenColor: Boolean): String {
        if (usePenColor && !penColorHex.isNullOrBlank()) return penColorHex.trim()
        return DEFAULT_ANSWER_BLUE_HEX
    }

    /** Adds `"color"` to a formula object JSON so [org.inkstead.app.editor.MathPainter] renders it in that color. */
    fun withAnswerColorJson(objectJson: String, colorHex: String): String {
        val map = LinkedHashMap(Json.obj(objectJson))
        map["color"] = colorHex
        return Json.write(map)
    }
}
