// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.audio

/**
 * Picks the audio side of the core, like CanvasBridge does for the canvas: the adapter in
 * src/nativeaudio when it was compiled (the bindings have the M5 API) and the library loads.
 * Without it there is no audio: the stub core keeps nothing on disk, so the microphone button
 * and the player stay hidden.
 */
object AudioBridge {
    internal const val NATIVE_AUDIO_CLASS = "org.inkstead.app.core.NativeAudio"

    val support: AudioSupport? by lazy { load(NATIVE_AUDIO_CLASS) }

    internal fun load(className: String): AudioSupport? =
        try {
            Class.forName(className).getField("INSTANCE").get(null) as AudioSupport
        } catch (e: ReflectiveOperationException) {
            null
        } catch (e: LinkageError) {
            null
        } catch (e: RuntimeException) {
            null
        }
}
