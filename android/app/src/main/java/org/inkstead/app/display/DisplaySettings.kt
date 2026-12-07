// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.display

import android.content.SharedPreferences
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue

/**
 * Settings of the screen (M9): the custom toolbar and e-ink mode stay on this device (a phone
 * and a tablet want different tools, and e-ink belongs to the display); eye comfort follows the
 * person through the synced settings (SYN-10), with the local copy as the fallback.
 */
class DisplaySettings(
    private val prefs: SharedPreferences?,
    private val rules: () -> DisplayRules = { DisplayBridge.rules },
) {
    private val memory = HashMap<String, String>()

    /** Set while a library is open: writes a synced setting (key, JSON value). */
    var syncWriter: ((String, String) -> Unit)? = null

    private fun read(key: String): String? = if (prefs != null) prefs.getString(key, null) else memory[key]

    private fun write(key: String, value: String?) {
        if (prefs != null) {
            prefs.edit().apply { if (value == null) remove(key) else putString(key, value) }.apply()
        } else if (value == null) {
            memory.remove(key)
        } else {
            memory[key] = value
        }
    }

    var toolbar: ToolbarSetup by mutableStateOf(rules().parseToolbar(read(KEY_TOOLBAR), TOOLBAR_CHOICES))
        private set

    fun updateToolbar(setup: ToolbarSetup) {
        toolbar = rules().cleanToolbar(setup, TOOLBAR_CHOICES)
        write(KEY_TOOLBAR, rules().toolbarJson(toolbar))
    }

    fun updatePlacement(placement: ToolbarPlacement) = updateToolbar(toolbar.copy(placement = placement))

    /** Moves the tool at [from] to [to], as a drag in the toolbar editor does. */
    fun moveTool(from: Int, to: Int) {
        val tools = toolbar.tools.toMutableList()
        if (from !in tools.indices) return
        val tool = tools.removeAt(from)
        tools.add(to.coerceIn(0, tools.size), tool)
        updateToolbar(toolbar.copy(tools = tools))
    }

    fun addTool(tool: String) = updateToolbar(toolbar.copy(tools = toolbar.tools + tool))

    fun removeTool(tool: String) = updateToolbar(toolbar.copy(tools = toolbar.tools - tool))

    fun resetToolbar() {
        toolbar = rules().defaultToolbar(TOOLBAR_CHOICES)
        write(KEY_TOOLBAR, null)
    }

    /** "Restore Appearance defaults": eye comfort off and e-ink mode off; the toolbar is kept. */
    fun restoreDefaults() {
        updateEyeComfort(rules().parseEyeComfort(null))
        updateEyeComfortSunset(false)
        updateEink(false)
    }

    /** E-ink mode: no animations or ripples, black on white, larger tap targets. */
    var eink: Boolean by mutableStateOf(read(KEY_EINK) == "true")
        private set

    fun updateEink(on: Boolean) {
        eink = on
        write(KEY_EINK, on.toString())
        einkOffered = true
    }

    /** Whether the app already offered e-ink mode on this device, so it asks only once. */
    var einkOffered: Boolean = read(KEY_EINK_OFFERED) == "true"
        private set(value) {
            field = value
            write(KEY_EINK_OFFERED, value.toString())
        }

    /** Offer e-ink mode once on a device the core recognises, unless it is on already. */
    fun shouldOfferEink(manufacturer: String, brand: String, model: String, device: String): Boolean =
        !eink && !einkOffered && rules().looksLikeEink(manufacturer, brand, model, device)

    fun declineEink() {
        einkOffered = true
    }

    var eyeComfort: EyeComfort by mutableStateOf(rules().parseEyeComfort(read(KEY_EYE_COMFORT)))
        private set

    /** Eye comfort schedule: Sunset to sunrise (estimated from time zone) instead of fixed times. */
    var eyeComfortSunset: Boolean by mutableStateOf(read(KEY_EYE_COMFORT_SUNSET) == "true")
        private set

    fun updateEyeComfortSunset(sunset: Boolean) {
        eyeComfortSunset = sunset
        write(KEY_EYE_COMFORT_SUNSET, sunset.toString())
    }

    /** The active eye comfort window, replacing fixed times with today's sunset to sunrise when chosen. */
    fun effectiveEyeComfort(calendar: java.util.Calendar = java.util.Calendar.getInstance()): EyeComfort {
        val c = eyeComfort
        if (!c.scheduled || !eyeComfortSunset) return c
        val sun = SunTimes.forCalendar(calendar)
        return c.copy(fromMinute = sun.sunset, toMinute = sun.sunrise)
    }

    fun updateEyeComfort(comfort: EyeComfort) {
        applyEyeComfort(comfort)
        syncWriter?.invoke(EYE_COMFORT_KEY, rules().eyeComfortJson(comfort))
    }

    private fun applyEyeComfort(comfort: EyeComfort) {
        eyeComfort = comfort
        write(KEY_EYE_COMFORT, rules().eyeComfortJson(comfort))
    }

    /** Takes in the synced eye comfort; a device that set it before sync seeds the others. */
    fun applySynced(read: (String) -> String?) {
        val synced = read(EYE_COMFORT_KEY)
        if (synced == null) {
            if (eyeComfort != EyeComfort()) syncWriter?.invoke(EYE_COMFORT_KEY, rules().eyeComfortJson(eyeComfort))
        } else {
            val comfort = rules().parseEyeComfort(synced)
            if (comfort != eyeComfort) applyEyeComfort(comfort)
        }
    }

    companion object {
        /** The synced setting key, shared with the iPad and HarmonyOS apps. */
        const val EYE_COMFORT_KEY = "eyeComfort"
        private const val KEY_TOOLBAR = "ui.toolbar"
        private const val KEY_EINK = "ui.eink"
        private const val KEY_EINK_OFFERED = "ui.einkOffered"
        private const val KEY_EYE_COMFORT = "ui.eyeComfort"
        private const val KEY_EYE_COMFORT_SUNSET = "ui.eyeComfortSunset"

        /**
         * Every tool of the Android tray. The defaults are the six pens and tools of `e2-write`; shapes and
         * text are in the title bar's insert group, the rest in More tools (#252).
         */
        val TOOLBAR_CHOICES = ToolbarChoices(
            available = listOf(
                "ballpoint", "fountain", "pencil", "highlighter", "calligraphy", "softpaint", "brush", "watercolor", "tape",
                "eraser", "lasso", "shapes", "text", "laser", "measure", "space",
            ),
            defaults = listOf("ballpoint", "fountain", "pencil", "highlighter", "eraser", "lasso"),
        )
    }
}
