// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.canvas

import android.content.Context

/** Keeps [CanvasPrefs] in this device's shared preferences, next to the other app settings. */
class CanvasPrefsStore(context: Context) {
    private val prefs = context.applicationContext.getSharedPreferences("inkstead", Context.MODE_PRIVATE)

    fun load(): CanvasPrefs {
        val values = prefs.all.entries
            .filter { it.key.startsWith(CanvasPrefs.KEY_PREFIX) }
            .associate { it.key.removePrefix(CanvasPrefs.KEY_PREFIX) to it.value.toString() }
        return CanvasPrefs.fromMap(values)
    }

    fun save(p: CanvasPrefs) {
        val e = prefs.edit()
        for ((k, v) in p.toMap()) e.putString(CanvasPrefs.KEY_PREFIX + k, v)
        e.apply()
    }

    companion object {
        /** Listeners of open editors, so a change in Settings reaches them at once. */
        private val listeners = java.util.concurrent.CopyOnWriteArrayList<(CanvasPrefs) -> Unit>()

        fun addListener(l: (CanvasPrefs) -> Unit) { listeners += l }
        fun removeListener(l: (CanvasPrefs) -> Unit) { listeners -= l }
        fun changed(p: CanvasPrefs) = listeners.forEach { it(p) }
    }
}
