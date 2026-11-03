// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import android.content.Context
import android.content.SharedPreferences
import androidx.appcompat.app.AppCompatDelegate
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.core.os.LocaleListCompat
import org.inkstead.app.display.DisplaySettings
import org.inkstead.app.document.DarkPages
import org.inkstead.app.library.FolderView
import org.inkstead.app.library.NoteView
import org.inkstead.app.library.SyncedSettings

/** Settings › Appearance › Theme (UI-07). Paper comes in M9. [synced] is the value in synced settings. */
enum class ThemeChoice(val nightMode: Int, val synced: String) {
    System(AppCompatDelegate.MODE_NIGHT_FOLLOW_SYSTEM, "system"),
    Light(AppCompatDelegate.MODE_NIGHT_NO, "light"),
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

    private fun read(key: String): String? = if (prefs != null) prefs.getString(key, null) else memory[key]

    private fun write(key: String, value: String) {
        if (prefs != null) prefs.edit().putString(key, value).apply() else memory[key] = value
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

    val language: LanguageChoice
        get() = LanguageChoice.fromTag(AppCompatDelegate.getApplicationLocales().get(0)?.toLanguageTag())

    /** Applies the language; AppCompat recreates the activity so every screen picks it up. */
    fun updateLanguage(choice: LanguageChoice) {
        syncWriter?.invoke(SyncedSettings.LANGUAGE, SyncedSettings.jsonString(choice.synced))
        applyLanguage(choice)
    }

    private fun applyLanguage(choice: LanguageChoice) {
        if (choice == language) return
        val locales = choice.tag?.let { LocaleListCompat.forLanguageTags(it) } ?: LocaleListCompat.getEmptyLocaleList()
        AppCompatDelegate.setApplicationLocales(locales)
    }

    /**
     * Takes in the synced theme and language, read through [read] (key to JSON). A setting that
     * was never synced gets this device's value, so the first device seeds the others.
     */
    fun applySynced(read: (String) -> String?) {
        val theme = read(SyncedSettings.THEME)
        if (theme == null) {
            syncWriter?.invoke(SyncedSettings.THEME, SyncedSettings.jsonString(this.theme.synced))
        } else {
            ThemeChoice.fromSynced(SyncedSettings.parseString(theme))?.let(::applyTheme)
        }
        val language = read(SyncedSettings.LANGUAGE)
        if (language == null) {
            syncWriter?.invoke(SyncedSettings.LANGUAGE, SyncedSettings.jsonString(this.language.synced))
        } else {
            LanguageChoice.fromSynced(SyncedSettings.parseString(language))?.let(::applyLanguage)
        }
        display.applySynced(read)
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

    /** The folder of the sample notebook in this device's library, if it was put there. */
    val sampleFolder: String? get() = read(KEY_SAMPLE)

    fun folderView(path: String): FolderView = FolderView.decode(read(KEY_FOLDER + path))

    fun setFolderView(path: String, view: FolderView) = write(KEY_FOLDER + path, view.encode())

    fun noteView(path: String): NoteView = NoteView.decode(read(KEY_NOTE_VIEW + path))

    fun setNoteView(path: String, view: NoteView) = write(KEY_NOTE_VIEW + path, view.name)

    companion object {
        private const val PREFS = "inkstead.settings"
        private const val KEY_THEME = "theme"
        private const val KEY_DARK_PAGES = "ui.theme.darkPages"
        private const val KEY_ONBOARDING = "ui.onboarding.completed"
        private const val KEY_READY_CARD = "library.readyCard"
        private const val KEY_SAMPLE = "library.sample"
        private const val KEY_FOLDER = "folderView:"
        private const val KEY_NOTE_VIEW = "noteView:"

        /** Remembers where [SampleNotebook][org.inkstead.app.library.SampleNotebook] put the sample. */
        fun rememberSample(context: Context, folder: String) {
            context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putString(KEY_SAMPLE, folder).apply()
        }

        fun forApp(context: Context) =
            AppSettings(context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE))

        /** For previews and UI tests: nothing is stored. */
        fun inMemory() = AppSettings(null)

        /** Call before the first activity draws, so a forced theme does not flash. */
        fun applyTheme(context: Context) {
            AppCompatDelegate.setDefaultNightMode(forApp(context).theme.nightMode)
        }
    }
}

val LocalAppSettings = staticCompositionLocalOf<AppSettings?> { null }
