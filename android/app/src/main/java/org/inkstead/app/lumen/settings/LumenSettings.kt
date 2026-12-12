// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.settings

import androidx.annotation.StringRes
import org.inkstead.app.R
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.ui.SettingsGroup
import org.inkstead.app.ui.ThemeChoice
import org.inkstead.inkdesign.LumenTileHue

// Settings in the Lumen design (board lumen-android settings.js, Apple Lumen #1115), behind LumenArea.Settings, off by
// default. The Lumen rows show the same settings through the same calls as the classic ones: they change how a row
// looks, never what it saves. The pure parts below are what the unit tests check against the classic rows.

/** The groups as the Lumen list shows them: in six cards, each group with its coloured tile. */
object LumenSettingsRoot {
    /** The cards of the list, top to bottom: every group once, in the classic order (as Apple Lumen). */
    val sections: List<List<SettingsGroup>> = listOf(
        listOf(SettingsGroup.General),
        listOf(SettingsGroup.Appearance, SettingsGroup.Pen),
        listOf(SettingsGroup.Toolbar, SettingsGroup.Gestures, SettingsGroup.Markdown, SettingsGroup.Documents),
        listOf(SettingsGroup.Audio, SettingsGroup.Study),
        listOf(SettingsGroup.Sync, SettingsGroup.Backup, SettingsGroup.Privacy),
        listOf(SettingsGroup.Accessibility, SettingsGroup.About),
    )

    /** Settings › Developer: only in a debug build, never in one for testers or the stores. */
    fun showsDeveloper(debugBuild: Boolean): Boolean = debugBuild
}

/** The group's tile hue on the Lumen list, the same as on Apple Lumen, so a group has one colour everywhere. */
val SettingsGroup.lumenHue: LumenTileHue
    get() = when (this) {
        SettingsGroup.General -> LumenTileHue.Gray
        SettingsGroup.Appearance -> LumenTileHue.Blue
        SettingsGroup.Pen -> LumenTileHue.Orange
        SettingsGroup.Toolbar -> LumenTileHue.Slate
        SettingsGroup.Gestures -> LumenTileHue.Teal
        SettingsGroup.Markdown -> LumenTileHue.Green
        SettingsGroup.Documents -> LumenTileHue.Red
        SettingsGroup.Audio -> LumenTileHue.Pink
        SettingsGroup.Study -> LumenTileHue.Yellow
        SettingsGroup.Sync -> LumenTileHue.Cobalt
        SettingsGroup.Backup -> LumenTileHue.Brown
        SettingsGroup.Privacy -> LumenTileHue.Navy
        SettingsGroup.Accessibility -> LumenTileHue.Blue
        SettingsGroup.About -> LumenTileHue.Gray
    }

/**
 * The Lumen theme card's three choices (board: Light, Dark and Automatic), with Paper as Light's warm look behind its
 * own switch. Every choice is one AppSettings.updateTheme, the call the classic theme cards make, through the same
 * theme crossfade.
 */
enum class LumenThemeSegment(@param:StringRes val label: Int, val preview: ThemeChoice) {
    Light(R.string.theme_light, ThemeChoice.Light),
    Dark(R.string.theme_dark, ThemeChoice.Dark),
    Automatic(R.string.lumen_settings_automatic, ThemeChoice.System),
    ;

    /** The theme this choice saves; Light keeps Paper while the warm look is on. */
    fun theme(paper: Boolean): ThemeChoice = when (this) {
        Light -> if (paper) ThemeChoice.Paper else ThemeChoice.Light
        Dark -> ThemeChoice.Dark
        Automatic -> ThemeChoice.System
    }

    companion object {
        /** The choice that shows [theme]: Paper is Light. */
        fun of(theme: ThemeChoice): LumenThemeSegment = when (theme) {
            ThemeChoice.Light, ThemeChoice.Paper -> Light
            ThemeChoice.Dark -> Dark
            ThemeChoice.System -> Automatic
        }

        /** The theme the warm paper switch saves from [theme]: only Light turns warm; Dark and Automatic stay. */
        fun withPaper(theme: ThemeChoice, paper: Boolean): ThemeChoice = if (of(theme) == Light) Light.theme(paper) else theme
    }
}

/** Settings › Developer: one switch per Lumen area, Extra places last. */
object LumenDeveloper {
    val areas: List<LumenArea> = LumenArea.entries.toList()

    @StringRes
    fun title(area: LumenArea): Int = when (area) {
        LumenArea.Shell -> R.string.lumen_area_shell
        LumenArea.FirstRun -> R.string.lumen_area_first_run
        LumenArea.Library -> R.string.lumen_area_library
        LumenArea.Today -> R.string.lumen_area_today
        LumenArea.Search -> R.string.lumen_area_search
        LumenArea.Markdown -> R.string.lumen_area_markdown
        LumenArea.Settings -> R.string.lumen_area_settings
        LumenArea.Notebook -> R.string.lumen_area_notebook
        LumenArea.Pdf -> R.string.lumen_area_pdf
        LumenArea.Share -> R.string.lumen_area_share
        LumenArea.Sync -> R.string.lumen_area_sync
        LumenArea.Tasks -> R.string.tasks
        LumenArea.Study -> R.string.study
        LumenArea.Import -> R.string.lumen_area_import
        LumenArea.Voice -> R.string.voice_notes
        LumenArea.Whiteboard -> R.string.lumen_area_whiteboard
        LumenArea.Scan -> R.string.lumen_area_scan
        LumenArea.Knowledge -> R.string.lumen_area_knowledge
        LumenArea.Extras -> R.string.lumen_area_extras
        LumenArea.Math -> R.string.lumen_area_math
        LumenArea.Ai -> R.string.lumen_area_ai
        LumenArea.Slides -> R.string.lumen_area_slides
        LumenArea.Epub -> R.string.lumen_area_epub
        LumenArea.ExtraPlaces -> R.string.lumen_area_extra_places
    }
}
