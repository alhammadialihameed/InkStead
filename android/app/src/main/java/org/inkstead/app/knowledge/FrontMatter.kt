// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.knowledge

/**
 * Sets one front matter property in Markdown text, keeping every other line as it is. The core's
 * MD-10 patcher does this for files; the stub and the open editor use this copy.
 */
object FrontMatter {
    private fun yamlValue(value: String): String {
        if (value.startsWith("[") && value.endsWith("]")) {
            val items = Regex("\"((?:[^\"\\\\]|\\\\.)*)\"").findAll(value).map { it.groupValues[1] }.toList()
            return items.joinToString(", ", "[", "]") { quote(it) }
        }
        return quote(value)
    }

    private fun quote(s: String): String {
        val plain = s.isNotEmpty() && s.none { it in ":#{}[],&*!|>'\"%@`" } && s.trim() == s
        return if (plain) s else "\"" + s.replace("\\", "\\\\").replace("\"", "\\\"") + "\""
    }

    fun set(text: String, key: String, value: String): String {
        val line = "$key: ${yamlValue(value)}"
        val nl = if ("\r\n" in text) "\r\n" else "\n"
        if (!text.startsWith("---\n") && !text.startsWith("---\r\n")) {
            return "---$nl$line$nl---$nl$text"
        }
        val lines = text.split('\n').toMutableList()
        val close = (1 until lines.size).firstOrNull { lines[it].trimEnd() == "---" || lines[it].trimEnd() == "..." }
            ?: return "---$nl$line$nl---$nl$text"
        val cr = if (lines[0].endsWith("\r")) "\r" else ""
        val keyLine = Regex("^" + Regex.escape(key) + "\\s*:")
        val at = (1 until close).firstOrNull { keyLine.containsMatchIn(lines[it]) }
        if (at == null) {
            lines.add(close, line + cr)
        } else {
            // Drop a block list that belonged to the old value.
            var end = at + 1
            while (end < close && Regex("^\\s+-\\s|^-\\s").containsMatchIn(lines[end])) end++
            repeat(end - at) { lines.removeAt(at) }
            lines.add(at, line + cr)
        }
        return lines.joinToString("\n")
    }
}
