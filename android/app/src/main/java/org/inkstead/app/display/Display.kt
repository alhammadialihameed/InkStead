// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.display

import org.inkstead.app.core.CoreBridge
import org.json.JSONArray
import org.json.JSONObject

/** Where the toolbar sits (M9). [stored] is the name in the core's toolbar JSON. */
enum class ToolbarPlacement(val stored: String) {
    Top("top"),
    Left("left"),
    Right("right"),
    /** The pen tray at the bottom centre. */
    Floating("floating"),
    ;

    val vertical: Boolean get() = this == Left || this == Right

    companion object {
        fun fromStored(value: String?): ToolbarPlacement = entries.firstOrNull { it.stored == value } ?: Floating
    }
}

/** The tools on this device's toolbar, by the core's tool ids, in order, and where it sits. */
data class ToolbarSetup(val tools: List<String>, val placement: ToolbarPlacement)

/** The tools the app has, the ones it starts with, and the ones that cannot be taken off. */
data class ToolbarChoices(val available: List<String>, val defaults: List<String>, val required: List<String> = emptyList())

/** Eye comfort (synced): a warm tint with less blue light. Minutes count from midnight. */
data class EyeComfort(
    val on: Boolean = false,
    val strength: Double = 0.5,
    val scheduled: Boolean = false,
    val fromMinute: Int = 21 * 60,
    val toMinute: Int = 7 * 60,
)

/** An overlay color, each part 0 to 1. */
data class ComfortTint(val red: Double, val green: Double, val blue: Double, val alpha: Double)

/**
 * The toolbar and eye comfort rules. With the core's bindings these are NativeDisplay, so the
 * three apps read and write the same JSON; [PlainDisplayRules] stands in without them.
 */
interface DisplayRules {
    fun parseToolbar(json: String?, choices: ToolbarChoices): ToolbarSetup
    fun defaultToolbar(choices: ToolbarChoices): ToolbarSetup
    fun cleanToolbar(setup: ToolbarSetup, choices: ToolbarChoices): ToolbarSetup
    fun toolbarJson(setup: ToolbarSetup): String
    fun parseEyeComfort(json: String?): EyeComfort
    fun eyeComfortJson(comfort: EyeComfort): String
    /** The overlay at [minute] after midnight; clear when off or outside the schedule. */
    fun tint(comfort: EyeComfort, minute: Int): ComfortTint
    /** Minutes until the schedule starts or ends, or null. */
    fun minutesToChange(comfort: EyeComfort, minute: Int): Int?
    /** Whether these build names belong to a known e-ink device. */
    fun looksLikeEink(manufacturer: String, brand: String, model: String, device: String): Boolean
    /** The pressure curve's card: `light`, `default`, `firm` or `custom` (PEN-03). */
    fun pressureCurveName(curve: String?): String
    /** [n] points along the pressure curve as x, y pairs from 0 to 1. */
    fun pressureCurveSamples(curve: String?, n: Int): FloatArray
}

/** The rules without the core: the same JSON, and no e-ink guess. */
object PlainDisplayRules : DisplayRules {
    private const val DAY = 24 * 60

    override fun parseToolbar(json: String?, choices: ToolbarChoices): ToolbarSetup {
        val obj = runCatching { JSONObject(json ?: "") }.getOrNull() ?: return defaultToolbar(choices)
        val tools = obj.optJSONArray("tools")?.let { a -> (0 until a.length()).mapNotNull { a.opt(it) as? String } } ?: choices.defaults
        return cleanToolbar(ToolbarSetup(tools, ToolbarPlacement.fromStored(obj.optString("position"))), choices)
    }

    override fun defaultToolbar(choices: ToolbarChoices) = cleanToolbar(ToolbarSetup(choices.defaults, ToolbarPlacement.Floating), choices)

    override fun cleanToolbar(setup: ToolbarSetup, choices: ToolbarChoices): ToolbarSetup {
        var tools = setup.tools.filter { it in choices.available }.distinct()
        if (tools.all { it in choices.required }) tools = choices.defaults.filter { it in choices.available }.distinct()
        return ToolbarSetup(tools + choices.required.filter { it in choices.available && it !in tools }, setup.placement)
    }

    override fun toolbarJson(setup: ToolbarSetup): String =
        JSONObject().put("v", 1).put("tools", JSONArray(setup.tools)).put("position", setup.placement.stored).toString()

    override fun parseEyeComfort(json: String?): EyeComfort {
        val obj = runCatching { JSONObject(json ?: "") }.getOrNull() ?: return EyeComfort()
        val defaults = EyeComfort()
        fun minute(key: String, fallback: Int) = obj.optInt(key, -1).takeIf { it in 0 until DAY } ?: fallback
        return EyeComfort(
            on = obj.optBoolean("on", false),
            strength = obj.optDouble("strength", defaults.strength).takeIf { it.isFinite() }?.coerceIn(0.0, 1.0) ?: defaults.strength,
            scheduled = obj.optBoolean("scheduled", false),
            fromMinute = minute("from", defaults.fromMinute),
            toMinute = minute("to", defaults.toMinute),
        )
    }

    override fun eyeComfortJson(comfort: EyeComfort): String = JSONObject()
        .put("on", comfort.on)
        .put("strength", Math.round(comfort.strength.coerceIn(0.0, 1.0) * 100) / 100.0)
        .put("scheduled", comfort.scheduled)
        .put("from", comfort.fromMinute % DAY)
        .put("to", comfort.toMinute % DAY)
        .toString()

    private fun inWindow(c: EyeComfort, minute: Int): Boolean {
        val (from, to, m) = Triple(c.fromMinute % DAY, c.toMinute % DAY, minute % DAY)
        return when {
            from == to -> true
            from < to -> m in from until to
            else -> m >= from || m < to
        }
    }

    override fun tint(comfort: EyeComfort, minute: Int): ComfortTint {
        val level = if (comfort.on && (!comfort.scheduled || inWindow(comfort, minute))) comfort.strength.coerceIn(0.0, 1.0) else 0.0
        return ComfortTint(1.0, 0.58, 0.16, level * 0.4)
    }

    override fun minutesToChange(comfort: EyeComfort, minute: Int): Int? {
        val (from, to) = comfort.fromMinute % DAY to comfort.toMinute % DAY
        if (!comfort.on || !comfort.scheduled || from == to) return null
        val m = minute % DAY
        fun until(edge: Int) = (edge + DAY - m - 1) % DAY + 1
        return minOf(until(from), until(to))
    }

    override fun looksLikeEink(manufacturer: String, brand: String, model: String, device: String) = false

    override fun pressureCurveName(curve: String?): String {
        val c = curve?.trim()?.lowercase().orEmpty()
        return when {
            c == "light" || c == "soft" -> "light"
            c == "firm" -> "firm"
            c.startsWith("custom:") -> "custom"
            else -> "default"
        }
    }

    /** The presets only; a custom curve reads as the pen measures without the core. */
    override fun pressureCurveSamples(curve: String?, n: Int): FloatArray {
        val name = pressureCurveName(curve)
        val count = n.coerceAtLeast(2)
        val out = FloatArray(count * 2)
        for (i in 0 until count) {
            val x = i.toFloat() / (count - 1)
            out[2 * i] = x
            out[2 * i + 1] = when (name) {
                "light" -> kotlin.math.sqrt(x)
                "firm" -> x * x
                else -> x
            }
        }
        return out
    }
}

/** Loads NativeDisplay by name when the bindings have the M9 display API. */
object DisplayBridge {
    internal const val NATIVE_DISPLAY_CLASS = "org.inkstead.app.core.NativeDisplay"

    val rules: DisplayRules by lazy { (if (CoreBridge.core.isNative) load(NATIVE_DISPLAY_CLASS) else null) ?: PlainDisplayRules }

    internal fun load(className: String): DisplayRules? =
        try {
            Class.forName(className).getField("INSTANCE").get(null) as DisplayRules
        } catch (e: ReflectiveOperationException) {
            null
        } catch (e: LinkageError) {
            null
        } catch (e: RuntimeException) {
            null
        }
}
