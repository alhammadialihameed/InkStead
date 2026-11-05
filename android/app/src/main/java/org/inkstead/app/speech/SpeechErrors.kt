// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.speech

/**
 * Turns the core's speech errors into what the screens show. The core's messages carry its own
 * prefixes ("detail=", "invalid argument: transcription: "), which mean nothing to the reader;
 * the same wording as iOS.
 */
object SpeechErrors {
    enum class ModelList {
        /** The model list answered but is not there (HTTP 4xx): not published yet. */
        NotOnline,

        /** The model list could not be reached. */
        Unreachable,
    }

    /** The reason of a core error, without the prefixes, starting with a capital. */
    fun clean(message: String?): String {
        var m = message?.trim().orEmpty()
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
        return m.replaceFirstChar { it.uppercaseChar() }
    }

    /** A download failed because the core has no model list. */
    fun isMissingList(message: String?): Boolean = clean(message).startsWith("The model list is not available")

    /** Why the model list is missing, from the error of fetching it again. */
    fun modelList(refreshError: String?): ModelList =
        if (refreshError?.contains("HTTP 4") == true) ModelList.NotOnline else ModelList.Unreachable

    private val PREFIXES = listOf("detail=", "invalid argument:", "not found:", "transcription:")
}
