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
}
