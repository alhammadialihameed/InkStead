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
import org.inkstead.app.library.FolderView
import org.inkstead.app.library.NoteView

/** Settings › Appearance › Theme (UI-07). Paper comes in M9. */
enum class ThemeChoice(val nightMode: Int) {
    System(AppCompatDelegate.MODE_NIGHT_FOLLOW_SYSTEM),
    Light(AppCompatDelegate.MODE_NIGHT_NO),
    Dark(AppCompatDelegate.MODE_NIGHT_YES),
}

/** Settings › General › Language (UI-08). [tag] is null for the system language. */
enum class LanguageChoice(val tag: String?) {
    System(null),
    English("en"),
    Dutch("nl"),
    Arabic("ar"),
    ;

    companion object {
        fun fromTag(tag: String?): LanguageChoice {
            if (tag.isNullOrEmpty()) return System
            val language = tag.substringBefore('-').substringBefore('_').lowercase()
            return entries.firstOrNull { it.tag == language } ?: System
        }
    }
}

/**
 * App-local settings: theme, view and sort per folder, and the view per note. All of it stays on
 * this device until settings sync arrives (SYN-10). The language is kept by the system
 * (per-app language on Android 13 and later, AppCompat's own storage before that).
 */
class AppSettings(private val prefs: SharedPreferences?) {

    private val memory = HashMap<String, String>()

    private fun read(key: String): String? = if (prefs != null) prefs.getString(key, null) else memory[key]

    private fun write(key: String, value: String) {
        if (prefs != null) prefs.edit().putString(key, value).apply() else memory[key] = value
    }

    var theme: ThemeChoice by mutableStateOf(ThemeChoice.entries.firstOrNull { it.name == read(KEY_THEME) } ?: ThemeChoice.System)
        private set

    fun updateTheme(choice: ThemeChoice) {
        theme = choice
        write(KEY_THEME, choice.name)
        AppCompatDelegate.setDefaultNightMode(choice.nightMode)
    }

    val language: LanguageChoice
        get() = LanguageChoice.fromTag(AppCompatDelegate.getApplicationLocales().get(0)?.toLanguageTag())

    /** Applies the language; AppCompat recreates the activity so every screen picks it up. */
    fun updateLanguage(choice: LanguageChoice) {
        val locales = choice.tag?.let { LocaleListCompat.forLanguageTags(it) } ?: LocaleListCompat.getEmptyLocaleList()
        AppCompatDelegate.setApplicationLocales(locales)
    }

    fun folderView(path: String): FolderView = FolderView.decode(read(KEY_FOLDER + path))

    fun setFolderView(path: String, view: FolderView) = write(KEY_FOLDER + path, view.encode())

    fun noteView(path: String): NoteView = NoteView.decode(read(KEY_NOTE_VIEW + path))

    fun setNoteView(path: String, view: NoteView) = write(KEY_NOTE_VIEW + path, view.name)

    companion object {
        private const val PREFS = "inkstead.settings"
        private const val KEY_THEME = "theme"
        private const val KEY_FOLDER = "folderView:"
        private const val KEY_NOTE_VIEW = "noteView:"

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
