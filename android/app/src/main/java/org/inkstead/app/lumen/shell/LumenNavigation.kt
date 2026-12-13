// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.shell

import androidx.compose.foundation.layout.Box
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.runtime.remember
import androidx.compose.runtime.mutableStateOf
import org.inkstead.app.design.InkDropdownMenu
import androidx.annotation.DrawableRes
import androidx.compose.animation.AnimatedContentTransitionScope
import androidx.compose.animation.ContentTransform
import androidx.compose.animation.EnterTransition
import androidx.compose.animation.ExitTransition
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.AnimatedVisibilityScope
import androidx.compose.animation.EnterExitState
import androidx.compose.animation.ExperimentalAnimationApi
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationDrawerItem
import androidx.compose.material3.NavigationDrawerItemDefaults
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.NavigationBarItemDefaults
import androidx.compose.material3.NavigationRail
import androidx.compose.material3.NavigationRailItem
import androidx.compose.material3.NavigationRailItemDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import org.inkstead.inkdesign.searchContainer
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.inkstead.inkdesign.LumenBrandTile
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Motion
import org.inkstead.app.design.LocalEink
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.inkFadeIn
import org.inkstead.app.design.inkFadeOut
import org.inkstead.inkdesign.InkIconButton
import org.inkstead.inkdesign.LumenMotionMode
import org.inkstead.inkdesign.SidebarTokens
import org.inkstead.inkdesign.navigationFill
import org.inkstead.inkdesign.navigationInk
import org.inkstead.inkdesign.TabBarTokens
import org.inkstead.inkdesign.inMode
import org.inkstead.inkdesign.lumenMotionMode

/*
 * The pieces of the Lumen shell: the phone's navigation bar, the tablet's rail, a drawer row, the top app bar, the
 * switch between places (DS-Motion-TabSwitch) and the predictive back of a place (DS-Motion-PredictiveBack). The
 * colors are the element tokens (TabBarTokens, SidebarTokens); the motion is the Lumen tokens through InkDesign's
 * LumenMotion core.
 */

/** The Lumen shell's measures, from the kit (kit/css.js .m-nb, .m-rail, .m-drw, .m-di). */
object LumenShellSize {
    /** The rail beside a medium window's content. */
    val rail = 96.dp

    /** The drawer: always there in an expanded window, over the screen from the rail's menu. */
    val drawer = 296.dp

    /** A drawer row: 48 dp at least, 56 dp in e-ink (target.eink). */
    val row = 48.dp
    val rowEink = 56.dp

    /** How small the place coming in starts when the places switch (fade through). */
    const val SWITCH_SCALE: Float = 0.92f

    /** Cap bottom navigation bar label scaling at 1.3x so 5 destinations never collide at 200% text (M3). */
    const val NAV_BAR_MAX_FONT_SCALE: Float = 1.3f

    fun navBarFontScale(fontScale: Float): Float = fontScale.coerceAtMost(NAV_BAR_MAX_FONT_SCALE)
}

/**
 * The switch between two places (DS-Motion-TabSwitch): the old place fades out while the new one fades in
 * (Motion.fade); the new one also grows from 92 % ([lumenPlaceGrow], Motion.standard). Reduce motion: the 160 ms
 * crossfade; e-ink: at once.
 */
@Composable
fun <S> lumenPlaceSwitch(): AnimatedContentTransitionScope<S>.() -> ContentTransform {
    val mode = lumenMotionMode()
    return {
        val fade = Motion.fade.inMode(mode)
        val enter: EnterTransition = if (fade == null) EnterTransition.None else inkFadeIn(fade)
        val exit: ExitTransition = if (fade == null) ExitTransition.None else inkFadeOut(fade)
        enter togetherWith exit using null
    }
}

/**
 * The grow half of [lumenPlaceSwitch], for the content of one place in [scope]: it starts at [LumenShellSize.SWITCH_SCALE] and
 * grows to full size with Motion.standard. Only the place coming in grows; the one leaving only fades. The grow is
 * kept out of the transition itself because Motion.scaleEnter (popovers) is 94 % and the board asks for 92 %.
 */
@OptIn(ExperimentalAnimationApi::class)
@Composable
fun Modifier.lumenPlaceGrow(scope: AnimatedVisibilityScope): Modifier {
    val mode = lumenMotionMode()
    val grow = Motion.standard.inMode(mode)?.takeIf { mode == LumenMotionMode.Full } ?: return this
    val scale by scope.transition.animateFloat(transitionSpec = { grow.spec() }, label = "lumenPlaceGrow") {
        if (it == EnterExitState.PreEnter) LumenShellSize.SWITCH_SCALE else 1f
    }
    return graphicsLayer { scaleX = scale; scaleY = scale }
}

/** The phone's navigation bar (kit .m-nb): the [tabs] with the selected one's indicator; TalkBack reads each as a tab. */
@Composable
fun LumenNavigationBar(tabs: List<LumenTab>, selected: LumenTab, onSelect: (LumenTab) -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    val density = androidx.compose.ui.platform.LocalDensity.current
    val labelDensity = androidx.compose.ui.unit.Density(density.density, LumenShellSize.navBarFontScale(density.fontScale))
    NavigationBar(
        containerColor = ink.surfaceRaised,
        tonalElevation = 0.dp,
        modifier = modifier.testTag("bottomBar"),
    ) {
        tabs.forEach { tab ->
            val on = tab == selected
            NavigationBarItem(
                selected = on,
                onClick = { onSelect(tab) },
                icon = { DestinationIcon(tab, tab == selected) },
                label = {
                    androidx.compose.runtime.CompositionLocalProvider(
                        androidx.compose.ui.platform.LocalDensity provides labelDensity,
                    ) {
                        Text(
                            stringResource(tab.label),
                            fontWeight = if (on) FontWeight.SemiBold else null,
                            maxLines = 1,
                            softWrap = false,
                            overflow = TextOverflow.Ellipsis,
                            textAlign = TextAlign.Center,
                            modifier = Modifier.padding(horizontal = 2.dp),
                        )
                    }
                },
                colors = NavigationBarItemDefaults.colors(
                    // The filled glyph and heavier label also distinguish selection without color.
                    selectedIconColor = ink.navigationInk,
                    selectedTextColor = ink.onSurface,
                    indicatorColor = ink.navigationFill,
                    unselectedIconColor = TabBarTokens.label(ink),
                    unselectedTextColor = TabBarTokens.label(ink),
                ),
                modifier = Modifier.testTag("tab-${tab.name}"),
            )
        }
    }
}

/**
 * The tablet's rail (kit .m-rail, 96 dp): the menu that opens the drawer and New at the top ([header]), the [tabs],
 * and Settings at the bottom ([footer]).
 */
@Composable
fun LumenNavigationRail(
    tabs: List<LumenTab>,
    selected: LumenTab?,
    onSelect: (LumenTab) -> Unit,
    header: @Composable ColumnScope.() -> Unit,
    footer: @Composable ColumnScope.() -> Unit,
    modifier: Modifier = Modifier,
) {
    val ink = LocalInkColors.current
    NavigationRail(
        containerColor = ink.surface,
        header = header,
        modifier = modifier.width(LumenShellSize.rail).fillMaxHeight().testTag("rail"),
    ) {
        Column(
            Modifier.weight(1f).verticalScroll(rememberScrollState()),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            tabs.forEach { tab ->
                NavigationRailItem(
                    selected = tab == selected,
                    onClick = { onSelect(tab) },
                    icon = { DestinationIcon(tab, tab == selected) },
                    label = { Text(stringResource(tab.label), fontWeight = if (tab == selected) FontWeight.SemiBold else null, maxLines = 2, overflow = TextOverflow.Ellipsis, textAlign = TextAlign.Center) },
                    colors = NavigationRailItemDefaults.colors(
                        selectedIconColor = ink.navigationInk,
                        selectedTextColor = ink.onSurface,
                        indicatorColor = ink.navigationFill,
                        unselectedIconColor = TabBarTokens.label(ink),
                        unselectedTextColor = TabBarTokens.label(ink),
                    ),
                    modifier = Modifier.testTag("rail-${tab.name}"),
                )
            }
        }
        footer()
    }
}

/**
 * A row of the Lumen drawer (kit .m-di): icon, label and a count or badge, in a pill. Selected: the selection pill's
 * fill, bold label and selected semantics. E-ink uses a black pill and white label.
 */
@Composable
fun LumenDrawerRow(
    label: String,
    @DrawableRes icon: Int?,
    selected: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    badge: String? = null,
    iconTint: Color? = null,
    lines: Int = 1,
) {
    val ink = LocalInkColors.current
    val eink = LocalEink.current
    val pill = RoundedCornerShape(999.dp)
    val labelColor = when {
        selected && eink -> ink.surface
        selected -> ink.navigationInk
        else -> SidebarTokens.row(ink)
    }
    val due = if (icon == R.drawable.ic_study) org.inkstead.app.lumen.today.LocalStudySummary.current?.due else null
    val height = if (eink) LumenShellSize.rowEink else LumenShellSize.row
    val maxHeight = if (LocalDensity.current.fontScale > 1f || lines > 1) androidx.compose.ui.unit.Dp.Infinity else height
    NavigationDrawerItem(
        selected = selected,
        onClick = onClick,
        modifier = modifier.fillMaxWidth().heightIn(min = height, max = maxHeight),
        shape = pill,
        label = {
            Text(label, style = MaterialTheme.typography.bodyLarge.copy(fontSize = 15.sp, lineHeight = 20.sp),
                fontWeight = if (selected) FontWeight.Bold else FontWeight.Medium,
                maxLines = lines, overflow = TextOverflow.Ellipsis)
        },
        icon = if (icon == null) null else ({
            Icon(painterResource(navigationIcon(icon, selected)), null, Modifier.size(24.dp))
        }),
        badge = when {
            due != null -> ({ StudyBadge(due, drawer = true) })
            badge != null -> ({
                Text(badge, style = MaterialTheme.typography.labelLarge.copy(fontSize = 13.sp),
                    fontWeight = if (selected) FontWeight.Bold else FontWeight.Medium)
            })
            else -> null
        },
        colors = NavigationDrawerItemDefaults.colors(
            selectedContainerColor = ink.navigationFill,
            unselectedContainerColor = Color.Transparent,
            selectedTextColor = labelColor,
            unselectedTextColor = labelColor,
            selectedIconColor = if (eink) labelColor else iconTint ?: labelColor,
            unselectedIconColor = iconTint ?: SidebarTokens.rowIcon(ink),
            selectedBadgeColor = labelColor,
            unselectedBadgeColor = SidebarTokens.subtitle(ink),
        ),
    )
}

/** Entry to the existing search screen, which owns text input, filters and keyboard focus. */
@Composable
internal fun LumenSearchEntry(
    onSearch: () -> Unit,
    branded: Boolean,
    modifier: Modifier = Modifier,
    trailing: @Composable () -> Unit = {},
) {
    val ink = LocalInkColors.current
    Row(
        modifier
            .clip(RoundedCornerShape(999.dp))
            .background(ink.searchContainer)
            .padding(end = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Row(
            Modifier.weight(1f)
                .clickable(role = Role.Button, onClick = onSearch)
                .heightIn(min = 56.dp)
                .padding(start = if (branded) 12.dp else 16.dp, end = 8.dp, top = 8.dp, bottom = 8.dp)
                .testTag("topSearch"),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            if (branded) LumenBrandTile(30.dp)
            else Icon(painterResource(R.drawable.ic_search), null, tint = ink.onSurfaceMuted, modifier = Modifier.size(24.dp))
            Text(
                stringResource(R.string.lumen_shell_search_hint),
                style = MaterialTheme.typography.bodyLarge,
                color = ink.onSurfaceMuted,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f),
            )
        }
        trailing()
    }
}

/**
 * The Lumen top app bar (kit .m-tab): the place's title, Back when the place has a parent, the place's own [actions],
 * then Search, Quick open and Settings when given. [titleShown] is false while the place shows its own large title
 * ([LumenTitleCollapse]); a change on the same place fades, and with Reduce motion or in e-ink it happens at once.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun LumenTopBar(
    title: String,
    modifier: Modifier = Modifier,
    titleShown: Boolean = true,
    library: Boolean = false,
    onBack: (() -> Unit)? = null,
    onQuickOpen: () -> Unit,
    onSearch: (() -> Unit)? = null,
    onSettings: (() -> Unit)? = null,
    overflow: Boolean = false,
    showActions: Boolean = true,
    deckSettings: (() -> Unit)? = null,
    todayActions: (@Composable () -> Unit)? = null,
    actions: @Composable () -> Unit = {},
    /** The place's own buttons after search and quick open: More is last. */
    trailing: @Composable () -> Unit = {},
) {
    val ink = LocalInkColors.current
    val searchEntry = if (library && !titleShown) onSearch else null
    TopAppBar(
        expandedHeight = if (searchEntry == null) 64.dp else 72.dp,
        title = {
            if (searchEntry != null) {
                LumenSearchEntry(searchEntry, branded = false, modifier = Modifier.fillMaxWidth())
            } else {
                // Keyed by the title: another place's title is there at once, the switch of places has its own fade.
                key(title) {
                    val fade = Motion.quick.named.takeIf { lumenMotionMode() == LumenMotionMode.Full }
                    AnimatedVisibility(
                        visible = titleShown,
                        enter = fade?.let { inkFadeIn(it) } ?: EnterTransition.None,
                        exit = fade?.let { inkFadeOut(it) } ?: ExitTransition.None,
                    ) {
                        Text(
                            title,
                            style = MaterialTheme.typography.titleLarge,
                            fontWeight = FontWeight.SemiBold,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.testTag("barTitle"),
                        )
                    }
                }
            }
        },
        navigationIcon = {
            if (onBack != null) {
                // Mirrors itself in right-to-left (autoMirrored drawable).
                InkIconButton(painterResource(R.drawable.ic_back), stringResource(R.string.back), onBack, modifier = Modifier.testTag("placeBack"))
            }
        },
        actions = {
            if (!showActions) return@TopAppBar
            actions()
            val search = onSearch.takeIf { searchEntry == null }
            if (overflow) {
                FrameOverflow(onQuickOpen, onSettings, search, deckSettings)
            } else {
                if (search != null) {
                    InkIconButton(painterResource(R.drawable.ic_search), stringResource(R.string.search), search, modifier = Modifier.testTag("topSearch"))
                }
                if (todayActions != null) todayActions() else {
                    InkIconButton(painterResource(R.drawable.ic_quick_open), stringResource(R.string.quick_open), onQuickOpen, modifier = Modifier.testTag("quickOpen"))
                }
                trailing()
                if (onSettings != null) {
                    InkIconButton(painterResource(R.drawable.ic_lumen_nav_settings), stringResource(R.string.settings), onSettings, modifier = Modifier.testTag("todaySettings"))
                }
            }
        },
        colors = TopAppBarDefaults.topAppBarColors(
            containerColor = ink.surfaceGrouped,
            scrolledContainerColor = ink.surfaceGrouped,
            titleContentColor = ink.onSurface,
            actionIconContentColor = ink.onSurface,
            navigationIconContentColor = ink.onSurface,
        ),
        modifier = modifier.fillMaxWidth(),
    )
}

@Composable
internal fun FrameOverflow(
    onQuickOpen: () -> Unit,
    onSettings: (() -> Unit)?,
    onSearch: (() -> Unit)? = null,
    deckSettings: (() -> Unit)? = null,
) {
    var expanded by remember { mutableStateOf(false) }
    Box {
        InkIconButton(painterResource(R.drawable.ic_more), stringResource(R.string.more),
            { expanded = true }, Modifier.testTag("frameMore"))
        InkDropdownMenu(expanded = expanded, onDismissRequest = { expanded = false }) {
            if (onSearch != null) DropdownMenuItem(
                text = { Text(stringResource(R.string.search)) },
                onClick = { expanded = false; onSearch() }, modifier = Modifier.testTag("topSearch"),
            )
            DropdownMenuItem(
                text = { Text(stringResource(R.string.quick_open)) },
                onClick = { expanded = false; onQuickOpen() }, modifier = Modifier.testTag("quickOpen"),
            )
            if (deckSettings != null) DropdownMenuItem(
                text = { Text(stringResource(R.string.study_deck_settings)) },
                onClick = { expanded = false; deckSettings() }, modifier = Modifier.testTag("studyDeckSettings"),
            )
            if (onSettings != null) DropdownMenuItem(
                text = { Text(stringResource(R.string.settings)) },
                onClick = { expanded = false; onSettings() }, modifier = Modifier.testTag("frameSettings"),
            )
        }
    }
}
