// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.library

import java.text.Normalizer

/** Helpers for library paths: relative to the root, "/" separators, NFC, "" for the root. */
object LibraryPaths {
    const val ROOT = ""

    fun nfc(s: String): String = Normalizer.normalize(s, Normalizer.Form.NFC)

    fun join(parent: String, name: String): String = if (parent.isEmpty()) name else "$parent/$name"

    fun parentOf(path: String): String = path.substringBeforeLast('/', missingDelimiterValue = "")

    fun fileName(path: String): String = path.substringAfterLast('/')

    /** The file name without its last extension: "Lab notes/Pendulum.md" gives "Pendulum". */
    fun stem(path: String): String {
        val name = fileName(path)
        val dot = name.lastIndexOf('.')
        return if (dot > 0) name.substring(0, dot) else name
    }

    /** True when [path] is [folder] itself or lies inside it. */
    fun isInside(path: String, folder: String): Boolean =
        folder.isEmpty() || path == folder || path.startsWith("$folder/")

    /**
     * The folders from the root down to [path], for the breadcrumb: "" first, then "A",
     * "A/B" and so on.
     */
    fun ancestry(path: String): List<String> {
        if (path.isEmpty()) return listOf(ROOT)
        val parts = path.split('/')
        return listOf(ROOT) + parts.indices.map { i -> parts.subList(0, i + 1).joinToString("/") }
    }

    /** A name the user typed, made safe to be one path segment. Null when nothing is left. */
    fun cleanName(input: String): String? {
        val cleaned = nfc(input)
            .replace(Regex("[/\\\\:\\u0000-\\u001F]"), " ")
            .replace(Regex("\\s+"), " ")
            .trim()
            .trimStart('.')
            .trim()
        return cleaned.ifEmpty { null }
    }
}

/**
 * Natural, case-insensitive order: "Lesson 2" before "Lesson 10". The core sorts the real
 * library; this is for the stub and for lists the app sorts itself (tags).
 */
object NaturalOrder : Comparator<String> {
    override fun compare(a: String, b: String): Int {
        var i = 0
        var j = 0
        while (i < a.length && j < b.length) {
            val ca = a[i]
            val cb = b[j]
            if (ca.isDigit() && cb.isDigit()) {
                val si = i
                val sj = j
                while (i < a.length && a[i].isDigit()) i++
                while (j < b.length && b[j].isDigit()) j++
                val na = a.substring(si, i).trimStart('0')
                val nb = b.substring(sj, j).trimStart('0')
                if (na.length != nb.length) return na.length - nb.length
                val c = na.compareTo(nb)
                if (c != 0) return c
            } else {
                val c = ca.lowercaseChar().compareTo(cb.lowercaseChar())
                if (c != 0) return c
                i++
                j++
            }
        }
        val rest = (a.length - i) - (b.length - j)
        return if (rest != 0) rest else a.compareTo(b)
    }
}
