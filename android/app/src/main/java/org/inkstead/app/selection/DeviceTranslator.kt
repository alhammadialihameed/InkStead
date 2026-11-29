// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.selection

/**
 * Translation on the device (UI-28). The Play build has one (MlKitTranslator, ML Kit in `src/mlkit`); the F-Droid
 * build has none and hands the text to the person's own translation app (ACTION_PROCESS_TEXT).
 */
interface DeviceTranslator {
    /** A translation and the language it was found to be in (BCP 47). */
    data class Translated(val text: String, val source: String)

    /** The languages are not on the device yet; they download once, after the person agreed. */
    class NeedsDownload(val source: String, val target: String) : Exception("The language needs downloading first.")

    /** The text's language, or [language], can't be translated on the device. */
    class Unsupported(val language: String) : Exception("This language can't be translated on the device.")

    /** Translates [text] into [targetTag] (BCP 47); [done] gets the translation or the failure, on the main thread. */
    fun translate(text: String, targetTag: String, allowDownload: Boolean, done: (Result<Translated>) -> Unit)

    companion object {
        /** This build's translator, or null (F-Droid). */
        val onDevice: DeviceTranslator? by lazy {
            runCatching {
                Class.forName("org.inkstead.app.selection.MlKitTranslator").getField("INSTANCE").get(null) as DeviceTranslator
            }.getOrNull()
        }
    }
}
