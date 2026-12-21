// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import android.content.Context
import android.content.SharedPreferences
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.lumen.LumenFlags
import androidx.appcompat.app.AppCompatDelegate
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.core.os.LocaleListCompat
import org.inkstead.app.display.DisplaySettings
import org.inkstead.app.document.DarkPages
import org.inkstead.app.ink.PenPressure
import org.inkstead.app.ink.PressureCurveChoice
import org.inkstead.app.library.FolderView
import org.inkstead.app.library.NoteView
import org.inkstead.app.library.SyncedSettings

/**
 * Settings › Appearance › Theme (UI-07, flow 8). Paper is a light theme with its own warm colors,
 * as on the iPad. [synced] is the value in synced settings.
 */
enum class ThemeChoice(val nightMode: Int, val synced: String) {
    System(AppCompatDelegate.MODE_NIGHT_FOLLOW_SYSTEM, "system"),
    Light(AppCompatDelegate.MODE_NIGHT_NO, "light"),
    Paper(AppCompatDelegate.MODE_NIGHT_NO, "paper"),
    Dark(AppCompatDelegate.MODE_NIGHT_YES, "dark"),
    ;

    companion object {
        fun fromSynced(value: String?): ThemeChoice? = entries.firstOrNull { it.synced == value }
    }
}

/** Settings › General › Language (UI-08). [tag] is null for the system language. */
enum class LanguageChoice(val tag: String?) {
    System(null),
    English("en"),
    Dutch("nl"),
    Arabic("ar"),
    ;

    /** The value in synced settings: the language tag, or "system". */
    val synced: String get() = tag ?: "system"

    companion object {
        fun fromSynced(value: String?): LanguageChoice? = when (value) {
            null -> null
            "system" -> System
            else -> entries.firstOrNull { it.tag == value.substringBefore('-').lowercase() }
        }

        fun fromTag(tag: String?): LanguageChoice {
            if (tag.isNullOrEmpty()) return System
            val language = tag.substringBefore('-').substringBefore('_').lowercase()
            return entries.firstOrNull { it.tag == language } ?: System
        }

        /** The welcome names the language shown, including when the app follows the device. */
        fun forWelcome(localeTag: String?): LanguageChoice =
            fromTag(localeTag).takeUnless { it == System } ?: English
    }
}

/**
 * App settings: theme, view and sort per folder, and the view per note. The language is kept by
 * the system (per-app language on Android 13 and later, AppCompat's own storage before that).
 *
 * Theme and language also go to the synced settings when sync is on (SYN-10): [syncWriter]
 * passes them on, and [applySynced] takes in what other devices set. The local copy stays, so
 * the app looks the same with sync off. Views per folder and note stay on this device.
 */
class AppSettings(private val prefs: SharedPreferences?) {

    private val memory = HashMap<String, String>()

    /** Set by the app frame while a library is open: writes a synced setting (key, JSON value). */
    var syncWriter: ((String, String) -> Unit)? = null
        set(value) {
            field = value
            display.syncWriter = value
        }

    /** The toolbar, eye comfort and e-ink mode (M9). */
    val display = DisplaySettings(prefs)

    /** Settings › PDF and ePub (flow 8): new book text size, page turn, page strip, scan prompt, two-finger tap. */
    val documents = org.inkstead.app.reader.DocumentSettings(prefs)

    private fun read(key: String): String? = if (prefs != null) prefs.getString(key, null) else memory[key]

    private fun write(key: String, value: String) {
        if (prefs != null) prefs.edit().putString(key, value).apply() else memory[key] = value
    }

    private fun remove(key: String) {
        if (prefs != null) prefs.edit().remove(key).apply() else memory.remove(key)
    }

    /** Simple or Advanced in the Markdown editor, per note and for this device (#184). */
    val editorModes = org.inkstead.app.markdown.MarkdownEditorModeStore(
        ::read,
        { key, value -> if (value == null) remove(key) else write(key, value) },
        lumenOn = { lumen.markdown },
    )

    // Retire only rollout switches. Other lumen.* keys can contain personal editor choices.
    // Debug switches now last only for this settings instance.
    val lumen = run {
        if (prefs != null && LumenArea.entries.any { prefs.contains(it.key) }) {
            val edit = prefs.edit()
            LumenArea.entries.forEach { edit.remove(it.key) }
            edit.apply()
        }
        LumenFlags()
    }

    var theme: ThemeChoice by mutableStateOf(ThemeChoice.entries.firstOrNull { it.name == read(KEY_THEME) } ?: ThemeChoice.System)
        private set

    fun updateTheme(choice: ThemeChoice) {
        applyTheme(choice)
        syncWriter?.invoke(SyncedSettings.THEME, SyncedSettings.jsonString(choice.synced))
    }

    private fun applyTheme(choice: ThemeChoice) {
        if (choice == theme) return
        theme = choice
        write(KEY_THEME, choice.name)
        AppCompatDelegate.setDefaultNightMode(choice.nightMode)
    }

    /**
     * Settings › Appearance › Pages in dark theme (design/dark-pages.md). Stored on this device
     * only; it has no effect in the light theme.
     */
    var darkPages: DarkPages by mutableStateOf(DarkPages.fromStored(read(KEY_DARK_PAGES)))
        private set

    fun updateDarkPages(choice: DarkPages) {
        darkPages = choice
        write(KEY_DARK_PAGES, choice.stored)
    }

    /** Where the app's language is kept; tests swap it for one that does not touch the system. */
    internal var appLocales: AppLocales = AppLocales.System

    val language: LanguageChoice
        get() = LanguageChoice.fromTag(appLocales.tag())

    /** Applies the language; AppCompat recreates the activity so every screen picks it up. */
    fun updateLanguage(choice: LanguageChoice) {
        pushLanguage(choice)
        applyLanguage(choice)
    }

    private fun applyLanguage(choice: LanguageChoice) {
        if (choice == language) return
        appLocales.set(choice.tag)
    }

    private fun pushLanguage(choice: LanguageChoice) {
        val writer = syncWriter ?: return
        // Remembered, so the value coming back is known as this device's own and not another device's choice.
        write(KEY_LANGUAGE_SYNCED_SENT, choice.synced)
        writer(SyncedSettings.LANGUAGE, SyncedSettings.jsonString(choice.synced))
    }

    /**
     * Takes in the synced language. The language is mostly picked outside the app: the Settings row
     * opens the system's per-app language page, and that page never calls [updateLanguage]. So a
     * synced value that differs from this device's language does not by itself mean another device
     * chose it. Only a value that changed since this device last read it is applied; when it did not
     * change, this device's language was picked here and goes out to the other devices instead.
     * What this device sends is remembered apart: a read from before the write lands must not undo
     * the choice, and the value coming back is this device's own, also when the language changed
     * again in between (Dutch, then System default, before a round read the Dutch back).
     */
    private fun applySyncedLanguage(json: String) {
        val synced = SyncedSettings.parseString(json) ?: return
        val choice = LanguageChoice.fromSynced(synced) ?: return
        val seen = read(KEY_LANGUAGE_SYNCED_SEEN)
        val own = read(KEY_LANGUAGE_SYNCED_SENT) == choice.synced
        if (own || (seen != null && seen == choice.synced)) {
            if (own) write(KEY_LANGUAGE_SYNCED_SEEN, choice.synced)
            val local = language
            if (local != choice) pushLanguage(local)
            return
        }
        write(KEY_LANGUAGE_SYNCED_SEEN, choice.synced)
        // Another device's choice: what this one sent before is no longer what comes back.
        remove(KEY_LANGUAGE_SYNCED_SENT)
        applyLanguage(choice)
    }

    /**
     * Takes in the synced theme and language, read through [read] (key to JSON). A setting that
     * was never synced gets this device's value, so the first device seeds the others. [library]
     * names the library they belong to: what was read in one says nothing about another, so after
     * a join the device takes the joined library's language in.
     */
    fun applySynced(library: String? = null, read: (String) -> String?) {
        // [read] here is the synced settings; this device's own values are read with this.read.
        if (library != null && this.read(KEY_LANGUAGE_SYNCED_LIBRARY) != library) {
            remove(KEY_LANGUAGE_SYNCED_SEEN)
            remove(KEY_LANGUAGE_SYNCED_SENT)
            write(KEY_LANGUAGE_SYNCED_LIBRARY, library)
        }
        val theme = read(SyncedSettings.THEME)
        if (theme == null) {
            syncWriter?.invoke(SyncedSettings.THEME, SyncedSettings.jsonString(this.theme.synced))
        } else {
            ThemeChoice.fromSynced(SyncedSettings.parseString(theme))?.let(::applyTheme)
        }
        val language = read(SyncedSettings.LANGUAGE)
        if (language == null) {
            // This device seeds the value, so it counts as read: the next round must not take it
            // for another device's choice and undo a language picked here in between.
            pushLanguage(this.language)
            write(KEY_LANGUAGE_SYNCED_SEEN, this.language.synced)
        } else {
            applySyncedLanguage(language)
        }
        display.applySynced(read)
        applySyncedChoices(read)
    }

    /** Takes in the synced settings of this round of flow 8 (text size, tap timeout, motion, study); see [applySynced]. */
    private fun applySyncedMore(read: (String) -> String?) {
        applySyncedChoice(read, KEY_TEXT_SCALE_SYNCED, textScale.toString()) { v -> v.toIntOrNull()?.let(::applyTextScale) }
        applySyncedChoice(read, KEY_TAP_TIMEOUT_SYNCED, tapTimeout.ms.toString()) { v -> v.toIntOrNull()?.let { applyTapTimeout(TapTimeout.fromMs(it)) } }
        applySyncedChoice(read, KEY_REDUCE_MOTION_SYNCED, reduceMotion.toString()) { v -> v.toBooleanStrictOrNull()?.let(::applyReduceMotion) }
        applySyncedChoice(read, KEY_REDUCE_MOTION_OFF, reduceMotionOff.toString()) { v -> v.toBooleanStrictOrNull()?.let(::applyReduceMotionOff) }
        applySyncedChoice(read, KEY_STREAK_SYNCED, showStreak.toString()) { v -> v.toBooleanStrictOrNull()?.let(::applyShowStreak) }
        applySyncedChoice(read, KEY_ANNOUNCE_TOOL, announceToolChanges.toString()) { v -> v.toBooleanStrictOrNull()?.let(::applyAnnounceTool) }
        applySyncedChoice(read, KEY_ANNOUNCE_REMOTE, announceRemoteChanges.toString()) { v -> v.toBooleanStrictOrNull()?.let(::applyAnnounceRemote) }
        applySyncedChoice(read, KEY_READ_HANDWRITING_SYNCED, readHandwritingAloud.toString()) { v -> v.toBooleanStrictOrNull()?.let(::applyReadHandwritingAloud) }
        applySyncedChoice(read, KEY_REMINDER_SYNCED, StudyReminderTime.encode(studyReminder)) { v -> applyStudyReminder(StudyReminderTime.decode(v)) }
    }

    /** Takes in the synced choices of flow 8 (startup, resume, finger taps); see [applySynced]. */
    fun applySyncedChoices(read: (String) -> String?) {
        applySyncedChoice(read, KEY_STARTUP_SYNCED, startup.synced) { StartupChoice.fromSynced(it)?.let(::applyStartup) }
        applySyncedChoice(read, KEY_RESUME_SYNCED, resume.toString()) { v -> v.toBooleanStrictOrNull()?.let(::applyResume) }
        // The finger taps are JSON true (undo, redo) or false (nothing), as on the iPad.
        applySyncedChoice(read, KEY_TWO_TAP_SYNCED, (twoFingerTap != TapAction.Nothing).toString()) { v ->
            v.toBooleanStrictOrNull()?.let { applyTwoFingerTap(if (it) TapAction.Undo else TapAction.Nothing) }
        }
        applySyncedChoice(read, KEY_THREE_TAP_SYNCED, (threeFingerTap != TapAction.Nothing).toString()) { v ->
            v.toBooleanStrictOrNull()?.let { applyThreeFingerTap(if (it) TapAction.Redo else TapAction.Nothing) }
        }
        applySyncedMore(read)
    }

    /** Booleans are JSON true or false, the other choices JSON strings. */
    private fun applySyncedChoice(read: (String) -> String?, key: String, current: String, apply: (String) -> Unit) {
        val json = read(key)
        if (json == null) {
            syncWriter?.invoke(key, syncedJson(current))
        } else {
            (SyncedSettings.parseString(json) ?: json.trim()).let(apply)
        }
    }

    private fun syncedJson(value: String): String =
        if (value == "true" || value == "false" || value.toIntOrNull() != null) value else SyncedSettings.jsonString(value)

    private fun writeSynced(key: String, value: String) = syncWriter?.invoke(key, syncedJson(value))

    /** Settings › General › Open at startup (flow 8). Follows you. */
    var startup: StartupChoice by mutableStateOf(StartupChoice.fromSynced(read(KEY_STARTUP)) ?: StartupChoice.LastNotebook)
        private set

    fun updateStartup(choice: StartupChoice) {
        applyStartup(choice)
        writeSynced(KEY_STARTUP_SYNCED, choice.synced)
    }

    private fun applyStartup(choice: StartupChoice) {
        startup = choice
        write(KEY_STARTUP, choice.synced)
    }

    /** Settings › General › Resume where you left off: tabs open on the page they were left on. Follows you. */
    var resume: Boolean by mutableStateOf(read(KEY_RESUME) != "false")
        private set

    fun updateResume(on: Boolean) {
        applyResume(on)
        writeSynced(KEY_RESUME_SYNCED, on.toString())
    }

    private fun applyResume(on: Boolean) {
        resume = on
        write(KEY_RESUME, on.toString())
    }

    /** Settings › Pen and handwriting › Draw with finger. This device only. */
    var fingerDrawing: FingerDrawing by mutableStateOf(FingerDrawing.fromStored(read(KEY_FINGER)))
        private set

    fun updateFingerDrawing(choice: FingerDrawing) {
        fingerDrawing = choice
        write(KEY_FINGER, choice.stored)
    }

    /** Settings › Pen and handwriting › Palm size. This device only. */
    var palm: PalmSize by mutableStateOf(PalmSize.fromStored(read(KEY_PALM)))
        private set

    fun updatePalm(choice: PalmSize) {
        palm = choice
        write(KEY_PALM, choice.stored)
    }

    /** Settings › Pen and handwriting › Stroke prediction (PEN-02). This device only. */
    var strokePrediction: Boolean by mutableStateOf(strokePredictionEnabled(read(KEY_STROKE_PREDICTION)))
        private set

    fun updateStrokePrediction(enabled: Boolean) {
        strokePrediction = enabled
        write(KEY_STROKE_PREDICTION, enabled.toString())
    }

    /**
     * Settings › Pen and handwriting › Pressure (PEN-03): `light`, `default`, `firm` or a custom
     * curve as the core stores it. This device only; the canvas reads it through [PenPressure].
     */
    var pressureCurve: String by mutableStateOf(read(PenPressure.KEY) ?: PressureCurveChoice.Default.stored)
        private set

    fun updatePressureCurve(choice: PressureCurveChoice) {
        pressureCurve = choice.stored
        write(PenPressure.KEY, choice.stored)
        PenPressure.use(choice.stored)
    }

    /**
     * Settings › Pen and handwriting › Writing hand (UI-06, flow 11): what opens beside the page
     * moves away from the hand. Null is not set, which counts as right. This device only.
     */
    var writingHand: WritingHand? by mutableStateOf(WritingHand.fromStored(read(KEY_HAND)))
        private set

    fun updateWritingHand(hand: WritingHand?) {
        writingHand = hand
        write(KEY_HAND, hand?.stored ?: "")
    }

    /** The contextual tips (flow 11): Settings › General › Show tips and Reset tips. This device only. */
    val tips = Tips(::read, ::write)

    /**
     * Flow 11: "Write anywhere on the page. It saves as you go." on the first new notebook, until
     * its first stroke. This device only.
     */
    var firstNotebookHint: Boolean by mutableStateOf(read(KEY_FIRST_HINT) != "done")
        private set

    fun finishFirstNotebookHint() {
        if (!firstNotebookHint) return
        firstNotebookHint = false
        write(KEY_FIRST_HINT, "done")
    }

    /** Flow 11: "Indexing runs here. You can use the library now." shows once on this device. */
    val indexHintShown: Boolean get() = read(KEY_INDEX_HINT) == "true"

    fun markIndexHintShown() = write(KEY_INDEX_HINT, "true")

    /** Settings › Gestures and keyboard › Two-finger tap: Undo or nothing. Follows you. */
    var twoFingerTap: TapAction by mutableStateOf(TapAction.fromSynced(read(KEY_TWO_TAP)) ?: TapAction.Undo)
        private set

    fun updateTwoFingerTap(action: TapAction) {
        applyTwoFingerTap(action)
        writeSynced(KEY_TWO_TAP_SYNCED, (action != TapAction.Nothing).toString())
    }

    private fun applyTwoFingerTap(action: TapAction) {
        twoFingerTap = action
        write(KEY_TWO_TAP, action.synced)
    }

    /** Settings › Gestures and keyboard › Three-finger tap: Redo or nothing. Follows you. */
    var threeFingerTap: TapAction by mutableStateOf(TapAction.fromSynced(read(KEY_THREE_TAP)) ?: TapAction.Redo)
        private set

    fun updateThreeFingerTap(action: TapAction) {
        applyThreeFingerTap(action)
        writeSynced(KEY_THREE_TAP_SYNCED, (action != TapAction.Nothing).toString())
    }

    private fun applyThreeFingerTap(action: TapAction) {
        threeFingerTap = action
        write(KEY_THREE_TAP, action.synced)
    }

    /** Settings › Accessibility › Increase contrast (spec 09 UI-22): System / On / Off. This device only. */
    var contrastChoice: ContrastChoice by mutableStateOf(ContrastChoice.fromStored(read(KEY_CONTRAST)))
        private set

    fun updateContrastChoice(choice: ContrastChoice) {
        contrastChoice = choice
        write(KEY_CONTRAST, choice.stored)
    }

    /** True when increased contrast is forced on; use [effectiveContrast] with the system setting. */
    val contrast: Boolean get() = contrastChoice == ContrastChoice.On

    fun updateContrast(on: Boolean) = updateContrastChoice(if (on) ContrastChoice.On else ContrastChoice.System)

    /** Whether increased contrast applies right now given [systemHighContrast]. */
    fun effectiveContrast(systemHighContrast: Boolean): Boolean = contrastChoice.effective(systemHighContrast)

    /**
     * Settings › Appearance › Text size (flow 8): interface and Markdown text, in percent on top of
     * the system's font size. Follows you (`md.fontScale`).
     */
    var textScale: Int by mutableStateOf(TextScale.clean(read(KEY_TEXT_SCALE)?.toIntOrNull()))
        private set

    fun updateTextScale(percent: Int) {
        applyTextScale(percent)
        writeSynced(KEY_TEXT_SCALE_SYNCED, textScale.toString())
    }

    private fun applyTextScale(percent: Int) {
        textScale = TextScale.clean(percent)
        write(KEY_TEXT_SCALE, textScale.toString())
    }

    /** Settings › Gestures and keyboard › Tap timeout: how long a finger tap may take. Follows you. */
    var tapTimeout: TapTimeout by mutableStateOf(TapTimeout.fromMs(read(KEY_TAP_TIMEOUT)?.toIntOrNull()))
        private set

    fun updateTapTimeout(choice: TapTimeout) {
        applyTapTimeout(choice)
        writeSynced(KEY_TAP_TIMEOUT_SYNCED, choice.ms.toString())
    }

    private fun applyTapTimeout(choice: TapTimeout) {
        tapTimeout = choice
        write(KEY_TAP_TIMEOUT, choice.ms.toString())
    }

    /** Settings › Accessibility › Reduce motion: on top of the system's "Remove animations". Follows you. */
    var reduceMotion: Boolean by mutableStateOf(read(KEY_REDUCE_MOTION) == "true")
        private set

    fun updateReduceMotion(on: Boolean) {
        applyReduceMotion(on)
        writeSynced(KEY_REDUCE_MOTION_SYNCED, on.toString())
    }

    /**
     * Reduce motion "Off" (flow 8, synced `a11y.reduceMotionOff`, as on the iPad): animations stay even when the
     * system's "Remove animations" is on. With [reduceMotion] this makes Motion System / On / Off.
     */
    var reduceMotionOff: Boolean by mutableStateOf(read(KEY_REDUCE_MOTION_OFF) == "true")
        private set

    /** 0 System, 1 On (reduce), 2 Off (always animate). */
    val motionChoice: Int get() = when {
        reduceMotion -> 1
        reduceMotionOff -> 2
        else -> 0
    }

    fun updateMotion(choice: Int) {
        updateReduceMotion(choice == 1)
        applyReduceMotionOff(choice == 2)
        writeSynced(KEY_REDUCE_MOTION_OFF, (choice == 2).toString())
    }

    private fun applyReduceMotionOff(on: Boolean) {
        reduceMotionOff = on
        write(KEY_REDUCE_MOTION_OFF, on.toString())
    }

    private fun applyReduceMotion(on: Boolean) {
        reduceMotion = on
        write(KEY_REDUCE_MOTION, on.toString())
    }

    /** Settings › Accessibility › TalkBack: say the tool when it changes (UI-20 item 11). Follows you. */
    var announceToolChanges: Boolean by mutableStateOf(read(KEY_ANNOUNCE_TOOL) != "false")
        private set

    fun updateAnnounceToolChanges(on: Boolean) {
        applyAnnounceTool(on)
        writeSynced(KEY_ANNOUNCE_TOOL, on.toString())
    }

    private fun applyAnnounceTool(on: Boolean) {
        announceToolChanges = on
        write(KEY_ANNOUNCE_TOOL, on.toString())
    }

    /** Settings › Accessibility › TalkBack: "New content from …" (UI-20). Follows you. */
    var announceRemoteChanges: Boolean by mutableStateOf(read(KEY_ANNOUNCE_REMOTE) != "false")
        private set

    fun updateAnnounceRemoteChanges(on: Boolean) {
        applyAnnounceRemote(on)
        writeSynced(KEY_ANNOUNCE_REMOTE, on.toString())
    }

    private fun applyAnnounceRemote(on: Boolean) {
        announceRemoteChanges = on
        write(KEY_ANNOUNCE_REMOTE, on.toString())
    }

    /** Settings › Accessibility › TalkBack: read recognized handwriting aloud (spec 09 UI-20). Follows you. */
    var readHandwritingAloud: Boolean by mutableStateOf(read(KEY_READ_HANDWRITING) != "false")
        private set

    fun updateReadHandwritingAloud(on: Boolean) {
        applyReadHandwritingAloud(on)
        writeSynced(KEY_READ_HANDWRITING_SYNCED, on.toString())
    }

    private fun applyReadHandwritingAloud(on: Boolean) {
        readHandwritingAloud = on
        write(KEY_READ_HANDWRITING, on.toString())
    }

    /** Settings › Study › Show streak: in Study and after a review. Follows you. */
    var showStreak: Boolean by mutableStateOf(read(KEY_STREAK) != "false")
        private set

    fun updateShowStreak(on: Boolean) {
        applyShowStreak(on)
        writeSynced(KEY_STREAK_SYNCED, on.toString())
    }

    private fun applyShowStreak(on: Boolean) {
        showStreak = on
        write(KEY_STREAK, on.toString())
    }

    /**
     * Settings › Study › Daily reminder: the time of day a notification asks to study, or null
     * for off. Follows you; each device schedules its own notification.
     */
    var studyReminder: StudyReminderTime? by mutableStateOf(StudyReminderTime.decode(read(KEY_REMINDER)))
        private set

    fun updateStudyReminder(time: StudyReminderTime?) {
        applyStudyReminder(time)
        writeSynced(KEY_REMINDER_SYNCED, StudyReminderTime.encode(time))
    }

    private fun applyStudyReminder(time: StudyReminderTime?) {
        studyReminder = time
        write(KEY_REMINDER, StudyReminderTime.encode(time))
    }

    /**
     * "Restore <group> defaults" (flow 8): puts the settings of [group] that this class keeps back
     * to their defaults. Returns false for a group without such settings; the groups whose
     * settings live elsewhere are in SettingsRestore.
     */
    fun restoreDefaults(group: SettingsGroup): Boolean {
        when (group) {
            SettingsGroup.General -> {
                updateStartup(StartupChoice.LastNotebook)
                updateResume(true)
                tips.updateOn(true)
            }
            SettingsGroup.Appearance -> {
                updateTheme(ThemeChoice.System)
                updateDarkPages(DarkPages.Paper)
                updateTextScale(TextScale.DEFAULT)
                display.restoreDefaults()
            }
            SettingsGroup.Pen -> {
                updateFingerDrawing(FingerDrawing.Automatic)
                updatePalm(PalmSize.Medium)
                updateStrokePrediction(true)
                updatePressureCurve(PressureCurveChoice.Default)
                updateWritingHand(null)
            }
            SettingsGroup.Toolbar -> display.resetToolbar()
            SettingsGroup.Gestures -> {
                updateTwoFingerTap(TapAction.Undo)
                updateThreeFingerTap(TapAction.Redo)
                updateTapTimeout(TapTimeout.Normal)
            }
            SettingsGroup.Sync -> updateSyncStopAlert(true)
            SettingsGroup.Documents -> documents.restoreDefaults()
            SettingsGroup.Accessibility -> {
                updateContrastChoice(ContrastChoice.System)
                updateMotion(0)
                updateAnnounceToolChanges(true)
                updateAnnounceRemoteChanges(true)
                updateReadHandwritingAloud(true)
            }
            else -> return false
        }
        return true
    }

    /** UI-15: whether the first run was finished or skipped on this device. */
    var onboardingCompleted: Boolean by mutableStateOf(read(KEY_ONBOARDING) == "true")
        private set

    fun updateOnboardingCompleted(done: Boolean) {
        onboardingCompleted = done
        write(KEY_ONBOARDING, done.toString())
    }

    /**
     * Flow 11: the library's "Your library is ready" card, after a first run that made a new library
     * on this device; it stays until it is hidden.
     */
    var readyCard: Boolean by mutableStateOf(read(KEY_READY_CARD) == "true")
        private set

    fun updateReadyCard(on: Boolean) {
        readyCard = on
        write(KEY_READY_CARD, on.toString())
    }

    /** Flow 7, Options: "Tell me when sync stops" (after a day offline with unsent changes). On by default. */
    var syncStopAlert: Boolean by mutableStateOf(read(KEY_SYNC_STOP_ALERT) != "false")
        private set

    fun updateSyncStopAlert(on: Boolean) {
        syncStopAlert = on
        write(KEY_SYNC_STOP_ALERT, on.toString())
    }

    /** The last sync time a "sync stopped" notification was posted for, so each stop is told once. */
    var syncStopNotifiedFor: Long
        get() = read(KEY_SYNC_STOP_NOTIFIED)?.toLongOrNull() ?: 0L
        set(value) = write(KEY_SYNC_STOP_NOTIFIED, value.toString())

    /** The folder of the sample notebook in this device's library, if it was put there. */
    val sampleFolder: String? get() = read(KEY_SAMPLE)

    /** The phone tab last shown (a [PhoneTab] name), where the app opens next time unless the library is empty. */
    var phoneTab: String?
        get() = read(KEY_PHONE_TAB)
        set(value) = write(KEY_PHONE_TAB, value.orEmpty())

    fun folderView(path: String): FolderView = FolderView.decode(read(KEY_FOLDER + path))

    fun setFolderView(path: String, view: FolderView) = write(KEY_FOLDER + path, view.encode())

    fun noteView(path: String): NoteView = NoteView.decode(read(KEY_NOTE_VIEW + path))

    fun setNoteView(path: String, view: NoteView) = write(KEY_NOTE_VIEW + path, view.name)

    companion object {
        private const val PREFS = "inkstead.settings"
        private const val KEY_THEME = "theme"

        /** The synced language this device last read, to tell another device's choice from a local one. */
        private const val KEY_LANGUAGE_SYNCED_SEEN = "ui.language.syncedSeen"

        /** The language this device last sent, to know it when it comes back. */
        private const val KEY_LANGUAGE_SYNCED_SENT = "ui.language.syncedSent"

        /** The library [KEY_LANGUAGE_SYNCED_SEEN] and [KEY_LANGUAGE_SYNCED_SENT] belong to. */
        private const val KEY_LANGUAGE_SYNCED_LIBRARY = "ui.language.syncedLibrary"
        private const val KEY_DARK_PAGES = "ui.theme.darkPages"
        private const val KEY_ONBOARDING = "ui.onboarding.completed"
        private const val KEY_READY_CARD = "library.readyCard"
        private const val KEY_SYNC_STOP_ALERT = "sync.stopAlert"
        private const val KEY_SYNC_STOP_NOTIFIED = "sync.stopNotified"
        private const val KEY_SAMPLE = "library.sample"
        private const val KEY_FOLDER = "folderView:"
        private const val KEY_PHONE_TAB = "phone.lastTab"
        private const val KEY_STARTUP = "general.openAtStartup"
        private const val KEY_RESUME = "general.resume"
        const val KEY_FINGER = "pen.fingerDrawing"
        const val KEY_PALM = "pen.palmSensitivity"
        const val KEY_STROKE_PREDICTION = "pen.strokePrediction"
        internal fun strokePredictionEnabled(stored: String?): Boolean = stored != "false"
        const val KEY_HAND = "pen.writingHand"
        private const val KEY_FIRST_HINT = "ui.hint.firstNotebook"
        private const val KEY_INDEX_HINT = "library.indexHint"
        const val KEY_TWO_TAP = "gestures.twoFingerTap"
        const val KEY_THREE_TAP = "gestures.threeFingerTap"
        private const val KEY_CONTRAST = "a11y.increaseContrast"
        private const val KEY_TEXT_SCALE = "ui.textScale"
        const val KEY_TAP_TIMEOUT = "gestures.tapTimeout"
        private const val KEY_REDUCE_MOTION = "a11y.reduceMotion"
        private const val KEY_STREAK = "study.showStreak"
        const val KEY_REMINDER = "study.dailyReminder"

        /** The keys in the synced settings (SYN-10), platform-neutral. */
        const val KEY_STARTUP_SYNCED = "ui.startup"
        const val KEY_RESUME_SYNCED = "ui.resumeLastNote"
        const val KEY_TWO_TAP_SYNCED = "gestures.twoFingerTap"
        const val KEY_THREE_TAP_SYNCED = "gestures.threeFingerTap"

        /** Text size on top of the system's, in percent (docs/spec UI-21 `md.fontScale`). */
        const val KEY_TEXT_SCALE_SYNCED = "md.fontScale"

        /** 200, 250 or 350 (docs/spec PEN-05 `ui.gestures.tapTimeout`). */
        const val KEY_TAP_TIMEOUT_SYNCED = "ui.gestures.tapTimeout"

        /** true or false, as on the iPad. */
        const val KEY_REDUCE_MOTION_SYNCED = "a11y.reduceMotion"

        /** true when Motion is "Off": animate even when the system removes animations (synced, the same key here). */
        const val KEY_REDUCE_MOTION_OFF = "a11y.reduceMotionOff"
        const val KEY_STREAK_SYNCED = "study.showStreak"

        /** true or false, as on the iPad (docs/spec UI-20 `a11y.announceToolChanges`); the same key on this device. */
        const val KEY_ANNOUNCE_TOOL = "a11y.announceToolChanges"

        /** true or false: TalkBack's "New content from …" (UI-20); the same key on this device. */
        const val KEY_ANNOUNCE_REMOTE = "a11y.announceRemoteChanges"

        /** true or false: TalkBack reads recognized handwriting on ink pages (UI-20). This device's own copy. */
        const val KEY_READ_HANDWRITING = "a11y.readHandwritingAloud"

        /** The same choice in the library: the key the iPad and HarmonyOS apps use, so it follows between them. */
        const val KEY_READ_HANDWRITING_SYNCED = "a11y.readHandwriting"

        /** "19:00", or "off" (docs/spec LRN-05: off, or a daily time). */
        const val KEY_REMINDER_SYNCED = "study.dailyReminder"

        /** The synced keys the app frame reads when they change. */
        val SYNCED_KEYS = listOf(
            KEY_STARTUP_SYNCED, KEY_RESUME_SYNCED, KEY_TWO_TAP_SYNCED, KEY_THREE_TAP_SYNCED,
            KEY_TEXT_SCALE_SYNCED, KEY_TAP_TIMEOUT_SYNCED, KEY_REDUCE_MOTION_SYNCED, KEY_REDUCE_MOTION_OFF, KEY_STREAK_SYNCED,
            KEY_REMINDER_SYNCED, KEY_ANNOUNCE_TOOL, KEY_ANNOUNCE_REMOTE, KEY_READ_HANDWRITING_SYNCED,
        )

        /** Every synced key [applySynced] reads. The app frame fetches exactly these, so none is read without being fetched. */
        val READ_SYNCED_KEYS: List<String>
            get() = listOf(SyncedSettings.THEME, SyncedSettings.LANGUAGE, org.inkstead.app.display.DisplaySettings.EYE_COMFORT_KEY) + SYNCED_KEYS

        /** This device's settings file, for readers outside Compose such as the page's touch input. */
        fun prefs(context: Context): SharedPreferences = context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

        /** Whether TalkBack should read recognized handwriting on an ink page (for views outside Compose). */
        fun readsHandwritingAloud(context: Context): Boolean = prefs(context).getString(KEY_READ_HANDWRITING, null) != "false"
        private const val KEY_NOTE_VIEW = "noteView:"

        /** Remembers where [SampleNotebook][org.inkstead.app.library.SampleNotebook] put the sample. */
        fun rememberSample(context: Context, folder: String) {
            context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putString(KEY_SAMPLE, folder).apply()
        }

        /** The app's settings; the canvas starts with the stored pressure curve (PEN-03). */
        fun forApp(context: Context) =
            AppSettings(context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)).also {
                PenPressure.use(it.pressureCurve)
            }

        /** For previews and UI tests: nothing is stored. */
        fun inMemory() = AppSettings(null)

        /** Call before the first activity draws, so a forced theme does not flash. */
        fun applyTheme(context: Context) {
            AppCompatDelegate.setDefaultNightMode(forApp(context).theme.nightMode)
        }
    }
}

/** The app's per-app language: a BCP 47 tag, or null to follow the system. */
interface AppLocales {
    fun tag(): String?

    fun set(tag: String?)

    /** AppCompat's per-app language: the system's on Android 13 and later, AppCompat's own storage before. */
    object System : AppLocales {
        override fun tag(): String? = AppCompatDelegate.getApplicationLocales().get(0)?.toLanguageTag()

        override fun set(tag: String?) {
            AppCompatDelegate.setApplicationLocales(tag?.let { LocaleListCompat.forLanguageTags(it) } ?: LocaleListCompat.getEmptyLocaleList())
        }
    }
}

val LocalAppSettings = staticCompositionLocalOf<AppSettings?> { null }
