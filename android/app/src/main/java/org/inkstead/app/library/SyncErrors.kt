// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.library

/**
 * Turns the core's sync errors into what the screens show. The core's messages are English and
 * carry wrapping ("detail=sync: ...", "(HTTP error: 429 ...)"); known ones get the app's own
 * translated text instead (the same wording as iOS).
 */
object SyncErrors {
    enum class Kind {
        /** The pairing code expired, was used, or never existed (SYN-06). */
        CodeExpired,

        /** Six words that are not the other device's (SYN-06 step 10). */
        WrongWords,

        /** No device shows these six words (the first two are off, or the tries ran out). */
        NoSuchWords,

        /** Anything else: show [clean] text. */
        Other,
    }

    fun kind(message: String?): Kind {
        val m = message?.lowercase() ?: return Kind.Other
        return when {
            "no longer valid" in m -> Kind.CodeExpired
            "words do not match" in m -> Kind.WrongWords
            "no device shows these words" in m -> Kind.NoSuchWords
            else -> Kind.Other
        }
    }

    /** The readable sentence of a core error, without the binding's and the core's prefixes. */
    fun clean(message: String?): String? {
        var m = message?.trim() ?: return null
        var changed = true
        while (changed) {
            changed = false
            for (prefix in PREFIXES) {
                if (m.startsWith(prefix, ignoreCase = true)) {
                    m = m.substring(prefix.length).trim()
                    changed = true
                }
            }
        }
        return m.ifBlank { null }
    }

    private val PREFIXES = listOf("detail=", "sync:", "sync error:")
}
