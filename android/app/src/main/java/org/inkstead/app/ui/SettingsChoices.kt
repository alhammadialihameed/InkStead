// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

/*
 * The choices behind the settings of flow 8 that the app keeps itself: what opens at startup,
 * how fingers and palms count on the page, and what the finger taps do. No Android imports, so
 * the rules are tested on the JVM.
 */

/** Settings › General › Open at startup. [synced] is the value in the synced settings. */
enum class StartupChoice(val synced: String) {
    LastNotebook("lastNotebook"),
    Library("library"),
    NewNote("newNote"),
    ;

    companion object {
        fun fromSynced(value: String?): StartupChoice? = entries.firstOrNull { it.synced == value }
    }
}

/** What the app does with the saved tabs when it starts. */
data class StartupPlan(
    /** The workspace covers the library with the saved tabs. */
    val showTabs: Boolean,
    /** Tabs open on the page they were left on; otherwise on their first page. */
    val keepPages: Boolean,
    /** A new note opens in front. */
    val newNote: Boolean,
)

object Startup {
    /**
     * The plan for a start of the app. Only the first start of the process follows the setting
     * ([firstInProcess]); an activity made again (a rotation, a new theme) shows what was open.
     */
    fun plan(choice: StartupChoice, resume: Boolean, firstInProcess: Boolean): StartupPlan = when {
        !firstInProcess -> StartupPlan(showTabs = true, keepPages = true, newNote = false)
        choice == StartupChoice.LastNotebook -> StartupPlan(showTabs = true, keepPages = resume, newNote = false)
        choice == StartupChoice.Library -> StartupPlan(showTabs = false, keepPages = resume, newNote = false)
        else -> StartupPlan(showTabs = false, keepPages = resume, newNote = true)
    }
}

/** Settings › Pen and handwriting › Draw with finger (PEN-04). Stays on this device. */
enum class FingerDrawing(val stored: String) {
    /** Fingers draw until a pen has been used on this device, then only the pen writes. */
    Automatic("automatic"),
    Always("always"),
    Never("never"),
    ;

    /** Whether one finger writes on the page, given whether a pen was seen. */
    fun writes(penSeen: Boolean): Boolean = when (this) {
        Automatic -> !penSeen
        Always -> true
        Never -> false
    }

    companion object {
        fun fromStored(value: String?): FingerDrawing = entries.firstOrNull { it.stored == value } ?: Automatic
    }
}

/**
 * Settings › Pen and handwriting › Palm size (#195): how wide a touch must be to count as a
 * resting palm and be ignored. Stays on this device. The radius is the core's.
 */
enum class PalmSize(val stored: String) {
    Small("small"),
    Medium("medium"),
    Large("large"),
    ;

    /** Touches at least this wide (major radius, dp) are a palm. */
    val radius: Float get() = org.inkstead.app.editor.PageTouches.palmRadius(this)

    companion object {
        /** A stored value, also from before palm size had its name (palm sensitivity: high was the small palm). */
        fun fromStored(value: String?): PalmSize = when (value) {
            "small", "high" -> Small
            "large", "low" -> Large
            else -> Medium
        }
    }
}

/** Settings › Gestures and keyboard: a two- or three-finger tap on the page. */
enum class TapAction(val synced: String) {
    Undo("undo"),
    Redo("redo"),
    Nothing("none"),
    ;

    companion object {
        fun fromSynced(value: String?): TapAction? = entries.firstOrNull { it.synced == value }
    }
}

/** Settings › Gestures and keyboard › Tap timeout (PEN-05): how long a two- or three-finger tap may take. */
enum class TapTimeout(val ms: Int) {
    Short(200),
    Normal(250),
    Long(350),
    ;

    companion object {
        /** The nearest of the three; Normal when there is none. */
        fun fromMs(ms: Int?): TapTimeout = when {
            ms == null -> Normal
            else -> entries.minBy { kotlin.math.abs(it.ms - ms) }
        }
    }
}

/** Settings › Accessibility › Increase contrast (spec 09 UI-22): follow system, always on, or always off. */
enum class ContrastChoice(val stored: String) {
    System("system"),
    On("on"),
    Off("off"),
    ;

    /** Whether increased contrast is active given the system's own high-contrast state. */
    fun effective(systemHighContrast: Boolean): Boolean = when (this) {
        System -> systemHighContrast
        On -> true
        Off -> false
    }

    companion object {
        /** Reads the stored choice, migrating older boolean values ("true" -> On, "false" -> System). */
        fun fromStored(value: String?): ContrastChoice = when (value) {
            "on", "true" -> On
            "off" -> Off
            else -> System
        }
    }
}

/** Settings › Appearance › Text size (flow 8): percent on top of the system's font size. */
object TextScale {
    const val DEFAULT = 100

    /** The stops of the slider, from smaller to larger. */
    val STOPS = listOf(85, 100, 115, 130, 150)

    /** The stop nearest [percent]; the default for none. */
    fun clean(percent: Int?): Int = if (percent == null) DEFAULT else STOPS.minBy { kotlin.math.abs(it - percent) }

    /** The font scale to draw with: the system's times the app's. */
    fun fontScale(system: Float, percent: Int): Float = system * clean(percent) / 100f
}

/** Settings › Study › Daily reminder: a time of day, in the device's time zone. */
data class StudyReminderTime(val hour: Int, val minute: Int) {
    init {
        require(hour in 0..23 && minute in 0..59)
    }

    /** "19:00". */
    override fun toString(): String = String.format(java.util.Locale.ROOT, "%02d:%02d", hour, minute)

    /**
     * When the next reminder is due, in milliseconds since the epoch: today at this time if that
     * is still ahead of [nowMs], else tomorrow. Days are calendar days in [zone], so a change to
     * or from summer time keeps the time of day.
     */
    fun nextAfter(nowMs: Long, zone: java.time.ZoneId): Long {
        val now = java.time.Instant.ofEpochMilli(nowMs).atZone(zone)
        var at = now.toLocalDate().atTime(hour, minute).atZone(zone)
        if (!at.isAfter(now)) at = now.toLocalDate().plusDays(1).atTime(hour, minute).atZone(zone)
        return at.toInstant().toEpochMilli()
    }

    companion object {
        /** The time the row offers when the reminder is turned on, as in the design. */
        val DEFAULT = StudyReminderTime(19, 0)

        fun decode(value: String?): StudyReminderTime? {
            val parts = value?.trim()?.split(':') ?: return null
            if (parts.size != 2) return null
            val h = parts[0].toIntOrNull() ?: return null
            val m = parts[1].toIntOrNull() ?: return null
            return if (h in 0..23 && m in 0..59) StudyReminderTime(h, m) else null
        }

        /** "19:00", or "off" for no reminder. */
        fun encode(time: StudyReminderTime?): String = time?.toString() ?: "off"
    }
}
