// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.speech

/**
 * Picks the speech side of the core, like AudioBridge: the adapter in src/nativespeech when it
 * was compiled (the bindings have the M5 speech API) and the library loads. Without it Voice
 * notes shows its placeholder and the player has no transcript button.
 */
object SpeechBridge {
    internal const val NATIVE_SPEECH_CLASS = "org.inkstead.app.core.NativeSpeech"

    val support: SpeechSupport? by lazy { load(NATIVE_SPEECH_CLASS) }

    internal fun load(className: String): SpeechSupport? =
        try {
            Class.forName(className).getField("INSTANCE").get(null) as SpeechSupport
        } catch (e: ReflectiveOperationException) {
            null
        } catch (e: LinkageError) {
            null
        } catch (e: RuntimeException) {
            null
        }
}
