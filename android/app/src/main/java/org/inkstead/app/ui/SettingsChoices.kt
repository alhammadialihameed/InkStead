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
 * Settings › Pen and handwriting › Palm sensitivity: how large a touch must be to count as a
 * resting palm and be ignored. High ignores smaller touches. Stays on this device.
 */
enum class PalmSensitivity(val stored: String, val majorDp: Float) {
    Low("low", 56f),
    Normal("normal", 40f),
    High("high", 28f),
    ;

    companion object {
        fun fromStored(value: String?): PalmSensitivity = entries.firstOrNull { it.stored == value } ?: Normal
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
