// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import android.content.Context
import org.inkstead.app.canvas.CanvasPrefs
import org.inkstead.app.ui.AppSettings

/**
 * Every setting the ink surface reads at a touch, as on a new device that has seen a pen: a test
 * never depends on what another test, or an earlier run, left on the emulator. The finger
 * modifiers need nothing here: on the stub core every library gets fresh ones in memory.
 */
object TouchTestSettings {
    /** The touch settings in Settings › Pen and handwriting and Gestures and keyboard. */
    private val appKeys = listOf(
        AppSettings.KEY_FINGER,
        AppSettings.KEY_PALM,
        AppSettings.KEY_STROKE_PREDICTION,
        AppSettings.KEY_HAND,
        AppSettings.KEY_TWO_TAP,
        AppSettings.KEY_THREE_TAP,
        AppSettings.KEY_TAP_TIMEOUT,
    )

    /**
     * The defaults, with a pen seen (Draw with finger: Automatic, so one finger scrolls and a held
     * finger gives the second behavior), and the canvas settings (snap angles, lasso shape, hold to
     * shape, tape …) at theirs.
     */
    fun reset(context: Context) {
        val editor = context.getSharedPreferences("inkstead", Context.MODE_PRIVATE)
        editor.edit().apply {
            editor.all.keys.filter { it.startsWith(CanvasPrefs.KEY_PREFIX) }.forEach { remove(it) }
            putBoolean("penSeen", true)
        }.commit()
        AppSettings.prefs(context).edit().apply { appKeys.forEach { remove(it) } }.commit()
    }

    /**
     * Every setting of the app back to a new device's, not only the touch ones: each preferences file the app
     * keeps is emptied, then a pen counts as seen. For the tests whose result depends on more than the touch
     * settings (a held finger, PEN-31), so no setting another test leaves behind (a study focus mode, a
     * display choice) can change what a touch means.
     */
    fun resetAll(context: Context) {
        val dir = java.io.File(context.applicationInfo.dataDir, "shared_prefs")
        dir.listFiles { f -> f.name.endsWith(".xml") }?.forEach { f ->
            context.getSharedPreferences(f.name.removeSuffix(".xml"), Context.MODE_PRIVATE).edit().clear().commit()
        }
        reset(context)
    }

    /** The app's preferences that aren't at their defaults, for a failure message. */
    fun leftovers(context: Context): String {
        val dir = java.io.File(context.applicationInfo.dataDir, "shared_prefs")
        return dir.listFiles { f -> f.name.endsWith(".xml") }.orEmpty().sortedBy { it.name }.joinToString("; ") { f ->
            val name = f.name.removeSuffix(".xml")
            name + ": " + context.getSharedPreferences(name, Context.MODE_PRIVATE).all.entries.joinToString(", ") { "${it.key}=${it.value}" }
        }
    }
}
