// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.library

/** Reads links that come from outside: another app, a web page, a scanned code. Never throws. */
object LinkQuery {
    /** Longer links are never ours. The longest carry dictated text. */
    const val MAX_LENGTH = 65_536

    /** [value] decoded, or null when its percent codes are wrong. */
    fun decode(value: String): String? = runCatching { java.net.URLDecoder.decode(value, "UTF-8") }.getOrNull()

    /** The parameters of [query] ("a=1&b=2"), or null when one can't be decoded or is there twice. */
    fun params(query: String): Map<String, String>? {
        val found = LinkedHashMap<String, String>()
        for (part in query.split('&')) {
            if ('=' !in part) continue
            val name = part.substringBefore('=')
            val value = decode(part.substringAfter('=')) ?: return null
            if (found.put(name, value) != null) return null
        }
        return found
    }
}
