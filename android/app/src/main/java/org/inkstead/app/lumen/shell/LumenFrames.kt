// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.shell

import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import org.inkstead.app.lumen.library.LibraryBar
import org.inkstead.app.lumen.library.LocalLibraryBar
import org.inkstead.app.lumen.study.LocalStudyBar
import org.inkstead.app.lumen.study.StudyBar
import androidx.compose.animation.AnimatedContent
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.DrawerValue
import androidx.compose.material3.ModalDrawerSheet
import androidx.compose.material3.ModalNavigationDrawer
import androidx.compose.material3.PermanentDrawerSheet
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.rememberDrawerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import org.inkstead.app.lumen.today.LocalStudySummary
import org.inkstead.app.lumen.today.rememberStudySummary
import org.inkstead.app.lumen.today.LocalTodayBar
import org.inkstead.app.lumen.today.TodayBar
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.launch
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.library.SortOrder
import org.inkstead.app.ui.AppLayout
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.LocalNewAsFab
import org.inkstead.app.ui.LocalNewInRail
import org.inkstead.app.ui.PhoneBars
import org.inkstead.app.ui.Place
import org.inkstead.app.ui.SnackbarOverFab
import org.inkstead.app.ui.currentWidthClass
import org.inkstead.app.ui.placeTitle
import org.inkstead.inkdesign.InkIconButton
import org.inkstead.inkdesign.LumenPredictiveBackPane

/**
 * The app frame of the Lumen shell (LumenArea.Shell), in place of InksteadApp's PhoneFrame and TabletFrame: the phone
 * frame for [AppLayout.BottomBar], else the rail or the drawer by the window's width ([LumenNav]). [overlays] (the
 * handoff card and import progress) sit over the place. Open tabs have their own space beside or above navigation.
 */
@Composable
fun LumenFrame(
    layout: AppLayout,
    place: Place,
    root: Place,
    extraPlaces: Boolean,
    sidebar: @Composable ColumnScope.(onDone: () -> Unit) -> Unit,
    placeContent: @Composable (Place) -> Unit,
    overlays: @Composable BoxScope.() -> Unit,
    home: @Composable (toVoice: () -> Unit) -> Unit,
    snackbar: SnackbarHostState,
    backEnabled: Boolean,
    onPlace: (Place) -> Unit,
    onQuickOpen: () -> Unit,
    onOpenSettings: () -> Unit,
    newButton: @Composable (compact: Boolean) -> Unit,
    openTabs: @Composable () -> Unit,
    onOpenSync: () -> Unit,
    settings: AppSettings,
    repository: InkRepository,
) {
    val summary = if (extraPlaces) rememberStudySummary(repository) else null
    CompositionLocalProvider(LocalStudySummary provides summary) {
        if (layout == AppLayout.BottomBar) {
            LumenPhoneFrame(
                place = place,
                root = root,
                extraPlaces = extraPlaces,
                title = { placeTitle(it) },
                ownsTitle = { p -> LumenShell.ownsTitle(p) { settings.lumen.isOn(it) } },
                placeContent = placeContent,
                overlays = overlays,
                home = home,
                openTabs = openTabs,
                tabContent = { LumenPhoneTab(it, repository, snackbar) },
                snackbar = snackbar,
                backEnabled = backEnabled,
                onPlace = onPlace,
                onQuickOpen = onQuickOpen,
                onOpenSettings = onOpenSettings,
                settings = settings,
                repository = repository,
            )
        } else {
            LumenTabletFrame(
                nav = if (LumenNav.of(currentWidthClass()) == LumenNav.Drawer) LumenNav.Drawer else LumenNav.Rail,
                place = place,
                root = root,
                extraPlaces = extraPlaces,
                title = placeTitle(place),
                ownsTitle = LumenShell.ownsTitle(place) { settings.lumen.isOn(it) },
                sidebar = sidebar,
                placeContent = placeContent,
                overlays = overlays,
                snackbar = snackbar,
                backEnabled = backEnabled,
                onPlace = onPlace,
                onQuickOpen = onQuickOpen,
                onOpenSettings = onOpenSettings,
                newButton = newButton,
                openTabs = openTabs,
                syncButton = { LumenRailSync(repository, onOpenSync) },
                // + (New flashcard) on Study (#185, decision 11A).
                actions = { if (place == Place.Study) org.inkstead.app.study.NewFlashcardAction() },
            )
        }
    }
}

/** A phone tab with a screen of its own: Today (the existing one until Lumen Today), and the extra places. */
@Composable
private fun LumenPhoneTab(tab: LumenTab, repository: InkRepository, snackbar: SnackbarHostState) {
    val scope = rememberCoroutineScope()
    when (tab) {
        LumenTab.Today, LumenTab.Tasks -> org.inkstead.app.knowledge.KnowledgePhoneTab(repository, today = tab == LumenTab.Today)
        // M5: voice notes (AUD-07).
        LumenTab.Voice -> org.inkstead.app.speech.VoiceNotesScreen(repository) { text -> scope.launch { snackbar.showSnackbar(text) } }
        LumenTab.Study -> org.inkstead.app.study.StudyScreen(
            repository,
            snackbar,
            onOpen = { org.inkstead.app.knowledge.KnowledgeNav.openPath(it.path, null) },
            onOpenPath = { p, l -> org.inkstead.app.knowledge.KnowledgeNav.openPath(p, l) },
        )
        // Notes and Search show a place of the library.
        LumenTab.Notes, LumenTab.Search -> Unit
    }
}

/** What the phone shows: a tab, and for Notes the place of the library in it. Each pair is its own page. */
private data class PhoneShown(val tab: LumenTab, val place: Place?)

/**
 * The Lumen phone frame (Phone-* boards, DS-Navigation compact): the places in the navigation bar ([LumenShell.phoneTabs]:
 * Today, Notes and Search, or the five with the extra places), a top app bar over every place but the Notes home, which
 * draws its own search bar, and New as a FAB on the places that make things. Every switch of page fades through
 * ([lumenPlaceSwitch]) and Back is predictive ([LumenPredictiveBackPane], [LumenShell.back]).
 *
 * [place] is the frame's place; one that another tab shows (Search, Today, or a place of the extra tabs, asked for by
 * a link, Ctrl+F or Search everywhere) selects that tab and leaves Notes where it was. [backEnabled] is false while
 * something covers the library (an editor, Settings), as Back is then theirs.
 */
@Composable
fun LumenPhoneFrame(
    place: Place,
    root: Place,
    extraPlaces: Boolean,
    title: @Composable (Place) -> String,
    ownsTitle: (Place) -> Boolean,
    placeContent: @Composable (Place) -> Unit,
    overlays: @Composable BoxScope.() -> Unit,
    home: @Composable (toVoice: () -> Unit) -> Unit,
    openTabs: @Composable () -> Unit,
    tabContent: @Composable (LumenTab) -> Unit,
    snackbar: SnackbarHostState,
    backEnabled: Boolean,
    onPlace: (Place) -> Unit,
    onQuickOpen: () -> Unit,
    onOpenSettings: () -> Unit,
    settings: AppSettings,
    repository: InkRepository,
) {
    val ink = LocalInkColors.current
    // One list per setting: a new list on every tab change made the page lambdas new as well, so the page
    // being left (the whole Notes home) composed again during the switch.
    val tabs = remember(extraPlaces) { LumenShell.phoneTabs(extraPlaces) }
    var chosen by rememberSaveable { mutableStateOf(LumenShell.startTab(settings.phoneTab, tabs)) }
    // Notes when the extra places were turned off while one of them was open.
    val selected = LumenShell.phoneSelection(chosen, place, tabs)
    val temporarySearch = selected == LumenTab.Search && selected !in tabs
    // Ali 2026-11-26: the phone opens on Notes for a new or empty library, then on the last tab used.
    var startChecked by rememberSaveable { mutableStateOf(false) }
    LaunchedEffect(Unit) {
        if (startChecked) return@LaunchedEffect
        startChecked = true
        if (selected != LumenTab.Notes) {
            val empty = runCatching { repository.io { listFolder("", SortOrder.Default).isEmpty() } }.getOrDefault(false)
            if (empty) chosen = LumenTab.Notes
        }
    }
    // Search never replaces the saved start destination.
    LaunchedEffect(selected) { if (selected != LumenTab.Search) settings.phoneTab = selected.name }
    // Where Notes is: the frame's place, unless that is another tab's place.
    val routed = LumenShell.tabOf(place, tabs)
    val inNotes = !temporarySearch && (routed == null || routed == LumenTab.Notes)
    var notesCode by rememberSaveable { mutableStateOf(if (inNotes) place.encode() else root.encode()) }
    SideEffect { if (inNotes) notesCode = place.encode() }
    val notesPlace = if (inNotes) place else Place.decode(notesCode)
    LaunchedEffect(place, routed) {
        if (routed != null && routed != LumenTab.Notes) {
            chosen = routed
            onPlace(notesPlace)
        }
    }
    val todayBar = remember { TodayBar() }
    val studyBar = remember { StudyBar() }
    val pages = androidx.compose.runtime.key(repository.libraryRoot, repository.librarySwitches, repository.encryptionRevision) {
        rememberSaveableStateHolder()
    }
    // Retain the current Notes destination while switching tabs, without accumulating every visited folder.
    androidx.compose.runtime.DisposableEffect(pages, notesCode) {
        val key = LumenTab.Notes.name + ":" + notesCode
        onDispose { pages.removeState(key) }
    }
    val atHome = selected == LumenTab.Notes && notesPlace == Place.Home
    val shown = PhoneShown(selected, notesPlace.takeIf { selected == LumenTab.Notes })
    val back = LumenShell.back(notesPlace, root, selected)
    val titles = rememberLumenTitleCollapses()
    Scaffold(
        topBar = {
            val notes = selected == LumenTab.Notes
            val barPlace = if (notes) notesPlace else LumenShell.placeOf(selected, root)
            // Compact Tasks supplies its own search, back and list actions.
            val taskBar = barPlace == Place.Tasks && settings.lumen.tasks && currentWidthClass().isCompact
            val searchBar = selected == LumenTab.Search && settings.lumen.search
            val overflow = when (selected) {
                LumenTab.Notes -> settings.lumen.library
                LumenTab.Voice -> settings.lumen.voice
                LumenTab.Study -> settings.lumen.study
                else -> false
            }
            if (!atHome && !PhoneBars.selecting && !taskBar && !searchBar) {
                // The large title reports its place on every scroll frame; only its crossing into the bar
                // may recompose the bar.
                val titleInBar by remember(titles, shown) { derivedStateOf { titles.of(shown).inBar } }
                LumenTopBar(
                    title = when {
                        notes -> title(notesPlace)
                        selected == LumenTab.Voice && settings.lumen.voice -> stringResource(R.string.voice_notes)
                        else -> stringResource(selected.label)
                    },
                    modifier = titles.bar,
                    library = barPlace is Place.Folder,
                    titleShown = !ownsTitle(barPlace) || titleInBar,
                    onBack = when {
                        temporarySearch -> ({ onPlace(notesPlace) })
                        notes -> ({ onPlace(LumenShell.up(notesPlace, root)) })
                        else -> null
                    },
                    onQuickOpen = onQuickOpen,
                    onSearch = if (selected == LumenTab.Search) null else ({ onPlace(Place.Search) }),
                    onSettings = if (notes && !overflow) null else onOpenSettings,
                    overflow = overflow,
                    showActions = LumenShell.showsPhoneBarActions(barPlace, settings.lumen.extrasEnabled),
                    deckSettings = if (selected == LumenTab.Study) studyBar.deckSettings else null,
                    todayActions = if (selected == LumenTab.Today) todayBar.actions else null,
                ) {
                    if (selected == LumenTab.Study) {
                        org.inkstead.app.study.NewFlashcardAction()
                        studyBar.statistics?.let {
                            InkIconButton(painterResource(R.drawable.ic_study_statistics), stringResource(R.string.study_statistics),
                                it, Modifier.testTag("studyBarStatistics"))
                        }
                    }
                }
            }
        },
        bottomBar = {
            // While the library selects, its action bar takes this place (#313).
            if (!PhoneBars.selecting) Column {
                // Keep the tap target for returning to open tabs clear of the pencil.
                openTabs()
                // What keeps playing after leaving its notebook sits above the tabs (R11).
                org.inkstead.app.audio.LibraryMiniPlayer(Modifier.fillMaxWidth().padding(horizontal = InkTokens.Spacing.s3).padding(bottom = InkTokens.Spacing.s2))
                LumenNavigationBar(tabs, LumenShell.barSelection(chosen, selected, tabs), onSelect = { tab ->
                    // Notes again goes back to its home (M3: reselecting a destination).
                    if (tab == LumenTab.Notes && selected == LumenTab.Notes) onPlace(root)
                    if (temporarySearch) onPlace(notesPlace)
                    chosen = tab
                })
            }
        },
        // Above New when a FAB is on screen (M3: a snackbar never covers the FAB).
        snackbarHost = { SnackbarHost(snackbar, Modifier.padding(bottom = if (PhoneBars.fabs > 0) SnackbarOverFab else 0.dp)) },
        containerColor = ink.surfaceGrouped,
    ) { padding ->
        // #312: New is a FAB on the phone screens that make things (P3 A).
        val openStudy: (() -> Unit)? = if (extraPlaces) ({ chosen = LumenTab.Study }) else null
        CompositionLocalProvider(
            LocalNewAsFab provides true,
            LocalTodayBar provides todayBar,
            LocalStudyBar provides studyBar,
            LocalHomeSettings provides onOpenSettings,
            LocalOpenStudy provides openStudy,
            LocalHomeQuickOpen provides onQuickOpen,
        ) {
            Box(Modifier.padding(padding).consumeWindowInsets(padding).fillMaxSize()) {
                AnimatedContent(targetState = shown, transitionSpec = lumenPlaceSwitch(), label = "lumenPhonePlace") { page ->
                    val current = page == shown
                    LumenPredictiveBackPane(
                        enabled = current && backEnabled && back != LumenShell.Back.System,
                        onBack = {
                            when (val to = LumenShell.back(notesPlace, root, selected)) {
                                is LumenShell.Back.Up -> onPlace(to.place)
                                LumenShell.Back.ToNotes -> if (temporarySearch) onPlace(notesPlace) else chosen = LumenTab.Notes
                                LumenShell.Back.System -> Unit
                            }
                        },
                        modifier = Modifier.fillMaxSize().lumenPlaceGrow(this),
                        key = page,
                    ) {
                        pages.SaveableStateProvider(page.tab.name + ":" + page.place?.encode()) {
                            LumenTitlePage(titles, page) {
                                when (page.tab) {
                                    LumenTab.Notes -> {
                                        val p = page.place ?: root
                                        // Recording from the Notes home goes to Voice, a tab only with the extra places.
                                        if (p == Place.Home) home { if (LumenTab.Voice in tabs) chosen = LumenTab.Voice else onPlace(Place.VoiceNotes) } else placeContent(p)
                                    }
                                    LumenTab.Search -> placeContent(Place.Search)
                                    else -> tabContent(page.tab)
                                }
                            }
                        }
                    }
                }
                // Over a place of the library, as before: not over the Notes home or a tab with its own screen.
                if (shown.tab == LumenTab.Search || (shown.tab == LumenTab.Notes && !atHome)) overlays()
            }
        }
    }
}

/**
 * The Lumen tablet frame (Tablet-* boards, DS-Navigation medium and expanded). [nav] Rail: the 96 dp rail with the menu,
 * New, the places ([LumenShell.railTabs]) and Settings, the menu opening the drawer over the screen with the scrim.
 * [nav] Drawer: the 296 dp sidebar beside the content until collapsed, with New at the lower end of the place.
 * The modal drawer and the expanded drawer both use the same library switcher and Today-first rows.
 * Switching places fades through; Back walks up the folders with the predictive back of a list-detail pane.
 */
@Composable
fun LumenTabletFrame(
    nav: LumenNav,
    place: Place,
    root: Place,
    extraPlaces: Boolean,
    title: String,
    ownsTitle: Boolean,
    sidebar: @Composable ColumnScope.(onDone: () -> Unit) -> Unit,
    placeContent: @Composable (Place) -> Unit,
    overlays: @Composable BoxScope.() -> Unit,
    snackbar: SnackbarHostState,
    backEnabled: Boolean,
    onPlace: (Place) -> Unit,
    onQuickOpen: () -> Unit,
    onOpenSettings: () -> Unit,
    newButton: @Composable (compact: Boolean) -> Unit,
    actions: @Composable () -> Unit,
    openTabs: @Composable () -> Unit = {},
    syncButton: @Composable () -> Unit = {},
) {
    val ink = LocalInkColors.current
    val titles = rememberLumenTitleCollapses()
    val libraryBar = remember { LibraryBar() }
    var collapsed by rememberSaveable { mutableStateOf(false) }
    val expanded = nav == LumenNav.Drawer && !collapsed
    val openStudy: (() -> Unit)? = if (extraPlaces) ({ onPlace(Place.Study) }) else null
    val main: @Composable (Modifier) -> Unit = { modifier ->
        Scaffold(
            topBar = {
                val titleInBar by remember(titles, place) { derivedStateOf { titles.of(place).inBar } }
                LumenTopBar(
                    title = title,
                    modifier = titles.bar,
                    library = place is Place.Folder,
                    titleShown = !ownsTitle || titleInBar,
                    onQuickOpen = onQuickOpen,
                    onSearch = if (place == Place.Search) null else ({ onPlace(Place.Search) }),
                    actions = actions,
                    trailing = { if (place is Place.Folder) libraryBar.actions?.invoke() },
                )
            },
            // Scaffold measures this row, including scaled text and system insets, before
            // laying out the place. No list, selection toolbar or mini player sits under New.
            bottomBar = {
                Row(
                    Modifier.fillMaxWidth()
                        .windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Bottom + WindowInsetsSides.Horizontal))
                        .padding(horizontal = 24.dp)
                        .padding(top = if (expanded) 8.dp else 0.dp, bottom = if (expanded) 24.dp else 0.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    openTabs()
                    Box(Modifier.weight(1f), contentAlignment = Alignment.Center) {
                        org.inkstead.app.audio.LibraryMiniPlayer(Modifier.padding(horizontal = 12.dp).widthIn(max = 520.dp).fillMaxWidth())
                    }
                    if (expanded && LumenShell.showsNewButton(place)) newButton(false)
                }
            },
            snackbarHost = { SnackbarHost(snackbar) },
            containerColor = ink.surfaceGrouped,
            modifier = modifier,
        ) { padding ->
            Box(Modifier.padding(padding).consumeWindowInsets(padding).fillMaxSize()) {
                CompositionLocalProvider(LocalNewInRail provides true, LocalOpenStudy provides openStudy, LocalLibraryBar provides libraryBar) {
                    AnimatedContent(targetState = place, transitionSpec = lumenPlaceSwitch(), label = "lumenTabletPlace") { p ->
                        val back = LumenShell.back(p, root, tab = null)
                        LumenPredictiveBackPane(
                            enabled = p == place && backEnabled && back != LumenShell.Back.System,
                            onBack = { (LumenShell.back(place, root, tab = null) as? LumenShell.Back.Up)?.let { onPlace(it.place) } },
                            modifier = Modifier.fillMaxSize().lumenPlaceGrow(this),
                            key = p,
                        ) { LumenTitlePage(titles, p) { placeContent(p) } }
                    }
                }
                overlays()
            }
        }
    }
    if (expanded) {
        Row(Modifier.fillMaxSize()) {
            PermanentDrawerSheet(
                modifier = Modifier.width(LumenShellSize.drawer).testTag("sidebar"),
                drawerContainerColor = ink.surfaceGrouped,
                drawerTonalElevation = 0.dp,
            ) {
                val collapse: @Composable () -> Unit = {
                    InkIconButton(
                        painterResource(R.drawable.ic_menu),
                        stringResource(R.string.lumen_shell_collapse_drawer),
                        { collapsed = true },
                        modifier = Modifier.testTag("collapseDrawer"),
                        tint = ink.onSurface,
                    )
                }
                CompositionLocalProvider(LocalDrawerAction provides collapse) { sidebar {} }
            }
            main(Modifier.weight(1f))
        }
    } else {
        LumenRailFrame(
            place, extraPlaces, root, sidebar, onPlace, onOpenSettings,
            newButton = { newButton(true) },
            syncButton = syncButton,
            expand = if (nav == LumenNav.Drawer) ({ collapsed = false }) else null,
            main = main,
        )
    }
}

/** The rail and, from its menu, the drawer over the screen; see [LumenTabletFrame]. */
@Composable
internal fun LumenRailFrame(
    place: Place?,
    extraPlaces: Boolean,
    root: Place,
    sidebar: @Composable ColumnScope.(onDone: () -> Unit) -> Unit,
    onPlace: (Place) -> Unit,
    onOpenSettings: () -> Unit,
    newButton: @Composable () -> Unit,
    syncButton: @Composable () -> Unit,
    expand: (() -> Unit)?,
    main: @Composable (Modifier) -> Unit,
) {
    val ink = LocalInkColors.current
    val drawer = rememberDrawerState(DrawerValue.Closed)
    val scope = rememberCoroutineScope()
    val drawerShown = drawer.currentValue == DrawerValue.Open || drawer.targetValue == DrawerValue.Open
    val tabs = LumenShell.railTabs(extraPlaces)
    ModalNavigationDrawer(
        drawerState = drawer,
        scrimColor = ink.scrim,
        drawerContent = {
            ModalDrawerSheet(
                drawerState = drawer,
                modifier = Modifier.width(LumenShellSize.drawer).testTag("sidebar"),
                drawerShape = RoundedCornerShape(topEnd = 16.dp, bottomEnd = 16.dp),
                drawerContainerColor = ink.surfaceGrouped,
            ) {
                if (drawerShown || drawer.isAnimationRunning) {
                    val close: @Composable () -> Unit = {
                        InkIconButton(
                            painterResource(R.drawable.ic_close),
                            stringResource(R.string.lumen_shell_close_drawer),
                            { scope.launch { drawer.close() } },
                            modifier = Modifier.testTag("closeDrawer"),
                            tint = ink.onSurface,
                        )
                    }
                    CompositionLocalProvider(LocalDrawerAction provides close) {
                        sidebar { scope.launch { drawer.close() } }
                    }
                }
            }
        },
    ) {
        Row(Modifier.fillMaxSize()) {
            LumenNavigationRail(
                tabs = tabs,
                selected = place?.let { LumenShell.tabOf(it, tabs) },
                onSelect = { onPlace(LumenShell.placeOf(it, root)) },
                header = {
                    InkIconButton(
                        painterResource(R.drawable.ic_menu),
                        stringResource(R.string.lumen_shell_open_drawer),
                        { if (expand != null) expand() else scope.launch { drawer.open() } },
                        modifier = Modifier.testTag("openDrawer"),
                        tint = ink.onSurface,
                    )
                    Spacer(Modifier.height(4.dp))
                    newButton()
                    Spacer(Modifier.height(24.dp))
                },
                footer = {
                    syncButton()
                    InkIconButton(
                        painterResource(R.drawable.ic_lumen_nav_settings),
                        stringResource(R.string.settings),
                        onOpenSettings,
                        modifier = Modifier.testTag("railSettings"),
                        tint = ink.onSurface,
                    )
                    Spacer(Modifier.height(InkTokens.Spacing.s4))
                },
            )
            main(Modifier.weight(1f))
        }
    }
}

@Composable
internal fun LumenRailSync(repository: InkRepository, onOpenSync: () -> Unit) {
    val status = repository.syncStatus
    InkIconButton(
        painterResource(org.inkstead.app.ui.sync.syncIcon(status)),
        org.inkstead.app.ui.sync.syncTitle(status),
        onOpenSync,
        modifier = Modifier.testTag("railSync"),
        tint = org.inkstead.app.ui.sync.syncTint(status),
    )
}
