// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

/**
 * A small JSON reader and writer for canvas objects and merge patches. Objects come out as
 * [LinkedHashMap] (key order kept), arrays as [List], numbers as [Double], and null as null.
 * No Android imports, so it runs in JVM tests; the objects are small, so speed does not matter.
 */
object Json {

    fun parse(text: String): Any? {
        val p = Parser(text)
        p.ws()
        val v = p.value()
        p.ws()
        require(p.i == text.length) { "Trailing characters at ${p.i}" }
        return v
    }

    /** Parses an object, or an empty map when [text] is not a JSON object. */
    @Suppress("UNCHECKED_CAST")
    fun obj(text: String): Map<String, Any?> = runCatching { parse(text) as? Map<String, Any?> }.getOrNull() ?: emptyMap()

    fun write(value: Any?): String = StringBuilder().also { write(it, value) }.toString()

    private fun write(out: StringBuilder, v: Any?) {
        when (v) {
            null -> out.append("null")
            is String -> quote(out, v)
            is Boolean -> out.append(v)
            is Int, is Long, is Short, is Byte -> out.append(v.toString())
            is Number -> number(out, v.toDouble())
            is Map<*, *> -> {
                out.append('{')
                var first = true
                for ((k, value) in v) {
                    if (!first) out.append(',')
                    first = false
                    quote(out, k.toString())
                    out.append(':')
                    write(out, value)
                }
                out.append('}')
            }
            is Iterable<*> -> {
                out.append('[')
                var first = true
                for (value in v) {
                    if (!first) out.append(',')
                    first = false
                    write(out, value)
                }
                out.append(']')
            }
            is FloatArray -> write(out, v.toList())
            else -> quote(out, v.toString())
        }
    }

    private fun number(out: StringBuilder, d: Double) {
        if (d.isNaN() || d.isInfinite()) {
            out.append("null")
        } else if (d == Math.rint(d) && kotlin.math.abs(d) < 1e15) {
            out.append(d.toLong())
        } else {
            out.append(d.toString())
        }
    }

    fun quote(text: String): String = StringBuilder().also { quote(it, text) }.toString()

    private fun quote(out: StringBuilder, s: String) {
        out.append('"')
        for (c in s) {
            when (c) {
                '"' -> out.append("\\\"")
                '\\' -> out.append("\\\\")
                '\n' -> out.append("\\n")
                '\r' -> out.append("\\r")
                '\t' -> out.append("\\t")
                '\b' -> out.append("\\b")
                '\u000C' -> out.append("\\f")
                else -> if (c < ' ') out.append("\\u%04x".format(c.code)) else out.append(c)
            }
        }
        out.append('"')
    }

    /**
     * Applies an RFC 7386 merge patch: objects merge key by key, null removes a key, anything
     * else replaces.
     */
    @Suppress("UNCHECKED_CAST")
    fun mergePatch(target: Any?, patch: Any?): Any? {
        if (patch !is Map<*, *>) return patch
        val result = LinkedHashMap<String, Any?>()
        if (target is Map<*, *>) (target as Map<String, Any?>).forEach { (k, v) -> result[k] = v }
        for ((k, v) in patch as Map<String, Any?>) {
            if (v == null) result.remove(k) else result[k] = mergePatch(result[k], v)
        }
        return result
    }

    /** Builds a patch object from pairs, for example `patch("checked" to true)`. */
    fun patch(vararg fields: Pair<String, Any?>): String = write(linkedMapOf(*fields))

    // Typed readers for parsed maps.

    fun Map<String, Any?>.str(key: String): String? = this[key] as? String
    fun Map<String, Any?>.num(key: String): Float? = (this[key] as? Number)?.toFloat()
    fun Map<String, Any?>.bool(key: String): Boolean? = this[key] as? Boolean

    @Suppress("UNCHECKED_CAST")
    fun Map<String, Any?>.map(key: String): Map<String, Any?>? = this[key] as? Map<String, Any?>

    fun Map<String, Any?>.list(key: String): List<Any?>? = this[key] as? List<Any?>

    private class Parser(val s: String) {
        var i = 0

        fun ws() {
            while (i < s.length && s[i].isWhitespace()) i++
        }

        fun value(): Any? {
            require(i < s.length) { "Unexpected end" }
            return when (val c = s[i]) {
                '{' -> obj()
                '[' -> arr()
                '"' -> str()
                't' -> lit("true", true)
                'f' -> lit("false", false)
                'n' -> lit("null", null)
                else -> if (c == '-' || c.isDigit()) num() else throw IllegalArgumentException("Unexpected '$c' at $i")
            }
        }

        private fun lit(word: String, v: Any?): Any? {
            require(s.startsWith(word, i)) { "Expected $word at $i" }
            i += word.length
            return v
        }

        private fun num(): Double {
            val start = i
            if (s[i] == '-') i++
            while (i < s.length && (s[i].isDigit() || s[i] in ".eE+-")) i++
            return s.substring(start, i).toDouble()
        }

        private fun str(): String {
            i++
            val sb = StringBuilder()
            while (true) {
                require(i < s.length) { "Unterminated string" }
                val c = s[i++]
                when (c) {
                    '"' -> return sb.toString()
                    '\\' -> {
                        val e = s[i++]
                        when (e) {
                            'n' -> sb.append('\n')
                            'r' -> sb.append('\r')
                            't' -> sb.append('\t')
                            'b' -> sb.append('\b')
                            'f' -> sb.append('\u000C')
                            'u' -> {
                                sb.append(s.substring(i, i + 4).toInt(16).toChar())
                                i += 4
                            }
                            else -> sb.append(e)
                        }
                    }
                    else -> sb.append(c)
                }
            }
        }

        private fun arr(): List<Any?> {
            i++
            val out = ArrayList<Any?>()
            ws()
            if (s[i] == ']') {
                i++
                return out
            }
            while (true) {
                ws()
                out += value()
                ws()
                when (s[i++]) {
                    ',' -> continue
                    ']' -> return out
                    else -> throw IllegalArgumentException("Expected , or ] at ${i - 1}")
                }
            }
        }

        private fun obj(): Map<String, Any?> {
            i++
            val out = LinkedHashMap<String, Any?>()
            ws()
            if (s[i] == '}') {
                i++
                return out
            }
            while (true) {
                ws()
                val k = str()
                ws()
                require(s[i++] == ':') { "Expected : at ${i - 1}" }
                ws()
                out[k] = value()
                ws()
                when (s[i++]) {
                    ',' -> continue
                    '}' -> return out
                    else -> throw IllegalArgumentException("Expected , or } at ${i - 1}")
                }
            }
        }
    }
}
