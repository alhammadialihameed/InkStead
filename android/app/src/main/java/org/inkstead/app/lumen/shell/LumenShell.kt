// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.shell

import androidx.annotation.DrawableRes
import androidx.annotation.StringRes
import androidx.compose.runtime.staticCompositionLocalOf
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.R
import org.inkstead.app.knowledge.KnowledgeRoutes
import org.inkstead.app.library.LibraryPaths
import org.inkstead.app.ui.AppLayout
import org.inkstead.app.ui.Place
import org.inkstead.app.ui.WidthClass

/*
 * The Lumen shell (LumenArea.Shell; boards DS-Navigation, DS-Motion-TabSwitch, DS-Motion-PredictiveBack and the
 * Phone-* and Tablet-* places): which navigation a window gets, which places it lists and where Back goes. Plain rules
 * without Android, so the unit tests check them; the frames that draw them are in LumenFrames.kt.
 */

/** True inside the Lumen shell: the sidebar rows, the FAB and the bars take their Lumen look. */
val LocalLumenShell = staticCompositionLocalOf { false }

/** Today can open Study only when the destination is enabled in this frame. */
val LocalOpenStudy = staticCompositionLocalOf<(() -> Unit)?> { null }

/** Quick open shares the branded search bar with the library chooser on Notes home. */
internal val LocalHomeSettings = staticCompositionLocalOf<(() -> Unit)?> { null }
internal val LocalHomeQuickOpen = staticCompositionLocalOf<(() -> Unit)?> { null }

/** The library switcher shares its row with the frame's collapse or dismiss button. */
internal val LocalDrawerAction = staticCompositionLocalOf<(@androidx.compose.runtime.Composable () -> Unit)?> { null }

/** How a window moves between places in the Lumen shell, by its width class (the kit's frame). */
enum class LumenNav {
    /** Compact (phones): the navigation bar at the bottom. */
    Bar,

    /** Medium (a tablet upright, a foldable open): the 96 dp rail, its menu opening the drawer over the screen. */
    Rail,

    /** Expanded (a tablet on its side): the 296 dp drawer, collapsible to a rail. */
    Drawer,
    ;

    companion object {
        fun of(width: WidthClass): LumenNav = when (width) {
            WidthClass.Compact -> Bar
            WidthClass.Medium -> Rail
            WidthClass.Expanded -> Drawer
        }
    }
}

/** A top-level place of the Lumen shell: a tab of the phone's bar and an item of the tablet's rail. */
enum class LumenTab(@param:StringRes val label: Int, @param:DrawableRes val icon: Int, val extra: Boolean) {
    Today(R.string.today, R.drawable.ic_today, extra = false),
    Notes(R.string.notes, R.drawable.ic_note, extra = false),
    Search(R.string.search, R.drawable.ic_search, extra = false),
    Study(R.string.study, R.drawable.ic_study, extra = true),
    Tasks(R.string.tasks, R.drawable.ic_tasks, extra = true),
    Voice(R.string.voice, R.drawable.ic_mic, extra = true),
}

object LumenShell {
    /** The phone opens on Notes when it has no tab of its own to return to. */
    val START: LumenTab = LumenTab.Notes

    /** Today, the place the rail and the drawer open with Today (the existing Today screen until Lumen Today). */
    val TODAY: Place = Place.Knowledge(KnowledgeRoutes.TODAY)

    /**
     * The app frame a window gets: the phone frame (the Notes home at the top) only in a compact window; a rail or a
     * drawer, with All notes at the top, from medium on.
     */
    fun appLayout(width: WidthClass): AppLayout = if (width == WidthClass.Compact) AppLayout.BottomBar else AppLayout.Sidebar

    /**
     * The phone's tabs: Today, Notes and Search; with the extra places, the board's five (Search then stays in the
     * top app bar, as before, so the bar keeps Material's five at most). Settings is in the top app bar either way.
     */
    fun phoneTabs(extraPlaces: Boolean): List<LumenTab> =
        if (extraPlaces) listOf(LumenTab.Today, LumenTab.Notes, LumenTab.Study, LumenTab.Tasks, LumenTab.Voice)
        else listOf(LumenTab.Today, LumenTab.Notes, LumenTab.Search)

    // With five tabs Search is a temporary pane. Keep the chosen tab underneath for Back.
    fun phoneSelection(chosen: LumenTab, place: Place, tabs: List<LumenTab>): LumenTab =
        if (place == Place.Search && LumenTab.Search !in tabs) LumenTab.Search
        else chosen.takeIf { it in tabs } ?: START

    // A temporary Search page has no destination of its own in the five-tab bar.
    fun barSelection(chosen: LumenTab, page: LumenTab, tabs: List<LumenTab>): LumenTab =
        page.takeIf { it in tabs } ?: chosen.takeIf { it in tabs } ?: START

    /** The rail's places: Today, Notes and Search, then the extra places when they show. */
    fun railTabs(extraPlaces: Boolean): List<LumenTab> =
        LumenTab.entries.filter { extraPlaces || !it.extra }

    /**
     * Whether [place] draws its own large title, so the shell's top app bar leaves the title out and it never shows
     * twice: the Notes home, and with their Lumen areas on ([on]) the library's folders and All notes, Today and Search.
     * Once the page scrolls the large title away the bar takes it over ([LumenTitleCollapse]). Places say nothing about
     * it themselves: this is the one list.
     */
    fun ownsTitle(place: Place, on: (LumenArea) -> Boolean): Boolean = when {
        place == Place.Home -> true
        place is Place.Folder -> on(LumenArea.Library)
        place == TODAY -> on(LumenArea.Today)
        place == Place.Search -> on(LumenArea.Search)
        place == Place.Study -> on(LumenArea.Study)
        place == Place.VoiceNotes -> on(LumenArea.Voice)
        place == Place.Trash -> on(LumenArea.Extras)
        else -> false
    }

    /** Tags sit with the extra places in the Lumen sidebar, as on Apple; Trash always shows. */
    fun showsTags(lumen: Boolean, extraPlaces: Boolean): Boolean = !lumen || extraPlaces

    /** Whether the tablet drawer frame shows the floating New button on [place]. */
    fun showsNewButton(place: Place): Boolean = place != Place.Trash

    /** Whether the phone shell top bar shows its right-side actions on [place]. Trash owns its own overflow. */
    fun showsPhoneBarActions(place: Place, extrasOn: Boolean): Boolean = !(place == Place.Trash && extrasOn)

    /** The tab a stored name opens (AppSettings.phoneTab), or the start tab when it is gone or hidden. */
    fun startTab(stored: String?, tabs: List<LumenTab>): LumenTab = tabs.firstOrNull { it.name == stored } ?: START

    /** The place a rail item or the phone's tab opens. Notes opens the top of the library ([root]). */
    fun placeOf(tab: LumenTab, root: Place): Place = when (tab) {
        LumenTab.Today -> TODAY
        LumenTab.Notes -> root
        LumenTab.Search -> Place.Search
        LumenTab.Study -> Place.Study
        LumenTab.Tasks -> Place.Tasks
        LumenTab.Voice -> Place.VoiceNotes
    }

    /**
     * The rail item that shows [place] as selected, or null when none does (a hidden place opened by a link). Every
     * library place belongs to Notes.
     */
    fun tabOf(place: Place, tabs: List<LumenTab>): LumenTab? {
        val tab = when (place) {
            Place.Home, is Place.Folder, is Place.Tag, Place.Recent, Place.Pinned, Place.Tags, Place.Trash -> LumenTab.Notes
            Place.Search -> LumenTab.Search
            Place.Study -> LumenTab.Study
            Place.Tasks -> LumenTab.Tasks
            Place.VoiceNotes -> LumenTab.Voice
            is Place.Knowledge -> if (place == TODAY) LumenTab.Today else null
        }
        return tab?.takeIf { it in tabs }
    }

    /**
     * Whether two places are the same top-level place, so moving between them is not a switch of places (no fade
     * through between two folders, only between Notes and Today).
     */
    fun switchKey(place: Place): Any = tabOf(place, LumenTab.entries) ?: place

    /** Where Back goes inside the Lumen shell, before the system's own back (leaving the app). */
    sealed interface Back {
        /** Back is not the shell's: the system's back gesture leaves the app (or a screen above takes it). */
        data object System : Back

        /** Up to [place]: the parent folder, else the top of the library. */
        data class Up(val place: Place) : Back

        /** To the Notes tab, from a tab whose place has no parent (Search on the phone). */
        data object ToNotes : Back
    }

    /**
     * Where Back goes from [place] with the library on screen. The same rule as without the shell (up the folders to
     * the top of the library, [root]); on the phone only on the Notes tab, as another tab shows its own place over
     * it, and from the Search tab back to Notes, as Search was a place of Notes before. [tab] is the phone's tab, null
     * on a tablet.
     */
    fun back(place: Place, root: Place, tab: LumenTab?): Back = when {
        tab == LumenTab.Search -> Back.ToNotes
        tab != null && tab != LumenTab.Notes -> Back.System
        place == root -> Back.System
        else -> Back.Up(up(place, root))
    }

    /** Where Back goes from [place]: the parent folder, else the top of the library ([root]). As InksteadApp's upFrom. */
    fun up(place: Place, root: Place): Place =
        if (place is Place.Folder && place.path.isNotEmpty()) {
            val parent = LibraryPaths.parentOf(place.path)
            if (parent.isEmpty() && root == Place.Home) root else Place.Folder(parent)
        } else {
            root
        }
}
