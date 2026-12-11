// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.shell

import androidx.activity.BackEventCompat
import androidx.activity.compose.PredictiveBackHandler
import androidx.annotation.DrawableRes
import androidx.compose.animation.AnimatedContentTransitionScope
import androidx.compose.animation.ContentTransform
import androidx.compose.animation.EnterTransition
import androidx.compose.animation.ExitTransition
import androidx.compose.animation.AnimatedVisibilityScope
import androidx.compose.animation.EnterExitState
import androidx.compose.animation.ExperimentalAnimationApi
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.togetherWith
import androidx.compose.animation.core.Animatable
import androidx.compose.foundation.background
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.NavigationBarItemDefaults
import androidx.compose.material3.NavigationRail
import androidx.compose.material3.NavigationRailItem
import androidx.compose.material3.NavigationRailItemDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.material3.ripple
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.InkTokens.Motion
import org.inkstead.app.design.LocalEink
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.inkFadeIn
import org.inkstead.app.design.inkFadeOut
import org.inkstead.inkdesign.InkIconButton
import org.inkstead.inkdesign.LumenMotionMode
import org.inkstead.inkdesign.LumenPredictiveBack
import org.inkstead.inkdesign.SidebarTokens
import org.inkstead.inkdesign.TabBarTokens
import org.inkstead.inkdesign.inMode
import org.inkstead.inkdesign.lumenMotionMode
import org.inkstead.inkdesign.lumenSelected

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

/**
 * A place with predictive back (DS-Motion-PredictiveBack, the list-detail pane's own behaviour): while the system back
 * gesture is held the place shrinks toward 90 %, moves up to 24 dp the way the finger goes and rounds its corners
 * ([LumenPredictiveBack.frame]); when it completes [onBack] runs and the places switch ([lumenPlaceSwitch]); when it
 * is cancelled the place springs back (Motion.standard). Reduce motion: nothing follows the finger, the switch after
 * release is the crossfade; e-ink: nothing moves, back happens at once. Back from a key or a button runs [onBack]
 * straight away, as a BackHandler does: the same callbacks, so Back means what it meant without the Lumen shell.
 */
@Composable
fun LumenBackPane(enabled: Boolean, onBack: () -> Unit, modifier: Modifier = Modifier, content: @Composable () -> Unit) {
    val mode = lumenMotionMode()
    val follows = mode == LumenMotionMode.Full
    val progress = remember { Animatable(0f) }
    var fromLeft by remember { mutableStateOf(true) }
    val scope = rememberCoroutineScope()
    val back by rememberUpdatedState(onBack)
    LaunchedEffect(enabled) { if (enabled) progress.snapTo(0f) }
    PredictiveBackHandler(enabled) { events ->
        try {
            events.collect { event ->
                fromLeft = event.swipeEdge == BackEventCompat.EDGE_LEFT
                if (follows) progress.snapTo(event.progress)
            }
            back()
        } catch (cancelled: CancellationException) {
            scope.launch {
                val spring = Motion.standard.inMode(mode).takeIf { follows }
                if (spring == null) progress.snapTo(0f) else progress.animateTo(0f, spring.spec())
            }
            throw cancelled
        }
    }
    val density = LocalDensity.current
    Box(
        modifier.graphicsLayer {
            val p = progress.value
            if (p <= 0f) return@graphicsLayer
            val frame = LumenPredictiveBack.frame(p, fromLeft, LumenMotionMode.Full)
            scaleX = frame.scale
            scaleY = frame.scale
            translationX = with(density) { frame.shift.toPx() }
            shape = RoundedCornerShape(frame.corner)
            clip = true
        },
    ) { content() }
}

/** The phone's navigation bar (kit .m-nb): the [tabs] with the selected one's indicator; TalkBack reads each as a tab. */
@Composable
fun LumenNavigationBar(tabs: List<LumenTab>, selected: LumenTab, onSelect: (LumenTab) -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    val eink = LocalEink.current
    NavigationBar(
        containerColor = ink.surfaceGrouped,
        tonalElevation = 0.dp,
        modifier = modifier.testTag("bottomBar"),
    ) {
        tabs.forEach { tab ->
            val on = tab == selected
            NavigationBarItem(
                selected = on,
                onClick = { onSelect(tab) },
                icon = { Icon(painterResource(tab.icon), contentDescription = null) },
                label = {
                    Text(
                        stringResource(tab.label),
                        fontWeight = if (on) FontWeight.SemiBold else null,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis,
                        textAlign = TextAlign.Center,
                    )
                },
                colors = NavigationBarItemDefaults.colors(
                    // The selected icon in the accent (3:1), so the soft indicator never shows the state alone.
                    selectedIconColor = if (eink) ink.onAccent else TabBarTokens.selected(ink),
                    selectedTextColor = ink.onSurface,
                    indicatorColor = if (eink) ink.onSurface else TabBarTokens.indicator(ink),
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
    val eink = LocalEink.current
    NavigationRail(
        containerColor = ink.surfaceGrouped,
        header = header,
        modifier = modifier.width(LumenShellSize.rail).fillMaxHeight().testTag("rail"),
    ) {
        tabs.forEach { tab ->
            NavigationRailItem(
                selected = tab == selected,
                onClick = { onSelect(tab) },
                icon = { Icon(painterResource(tab.icon), contentDescription = null) },
                label = { Text(stringResource(tab.label), maxLines = 2, overflow = TextOverflow.Ellipsis, textAlign = TextAlign.Center) },
                colors = NavigationRailItemDefaults.colors(
                    selectedIconColor = if (eink) ink.onAccent else TabBarTokens.selected(ink),
                    selectedTextColor = ink.onSurface,
                    indicatorColor = if (eink) ink.onSurface else TabBarTokens.indicator(ink),
                    unselectedIconColor = TabBarTokens.label(ink),
                    unselectedTextColor = TabBarTokens.label(ink),
                ),
                modifier = Modifier.testTag("rail-${tab.name}"),
            )
        }
        androidx.compose.foundation.layout.Spacer(Modifier.weight(1f))
        footer()
    }
}

/**
 * A row of the Lumen drawer (kit .m-di): icon, label and a count or badge, in a pill. Selected: the selection pill's
 * fill with its 1.5 dp accent edge (lumenSelected), the label bold; e-ink: black pill, white label.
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
        selected -> SidebarTokens.selectedLabel(ink)
        else -> SidebarTokens.row(ink)
    }
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(InkTokens.Spacing.s3),
        modifier = modifier
            .fillMaxWidth()
            .heightIn(min = if (eink) LumenShellSize.rowEink else LumenShellSize.row)
            .then(
                if (selected && eink) {
                    Modifier.background(ink.onSurface, pill)
                } else {
                    Modifier.lumenSelected(selected)
                },
            )
            .selectable(
                selected = selected,
                role = Role.Tab,
                interactionSource = remember { MutableInteractionSource() },
                indication = ripple(),
                onClick = onClick,
            )
            .padding(horizontal = InkTokens.Spacing.s4, vertical = InkTokens.Spacing.s1),
    ) {
        if (icon != null) {
            Icon(
                painterResource(icon),
                contentDescription = null,
                tint = iconTint ?: if (selected) labelColor else SidebarTokens.rowIcon(ink),
                modifier = Modifier.size(24.dp),
            )
        }
        Text(
            label,
            style = MaterialTheme.typography.bodyLarge,
            fontWeight = if (selected) FontWeight.Bold else FontWeight.Medium,
            color = labelColor,
            maxLines = lines,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f),
        )
        if (badge != null) {
            Text(badge, style = MaterialTheme.typography.labelMedium, color = if (selected) labelColor else SidebarTokens.subtitle(ink))
        }
    }
}

/**
 * The Lumen top app bar (kit .m-tab): the place's title, Back when the place has a parent, the place's own [actions],
 * then Search, Quick open and Settings when given.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun LumenTopBar(
    title: String,
    onBack: (() -> Unit)? = null,
    onQuickOpen: () -> Unit,
    onSearch: (() -> Unit)? = null,
    onSettings: (() -> Unit)? = null,
    actions: @Composable () -> Unit = {},
) {
    val ink = LocalInkColors.current
    TopAppBar(
        title = { Text(title, style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis) },
        navigationIcon = {
            if (onBack != null) {
                // Mirrors itself in right-to-left (autoMirrored drawable).
                InkIconButton(painterResource(R.drawable.ic_back), stringResource(R.string.back), onBack, modifier = Modifier.testTag("placeBack"))
            }
        },
        actions = {
            actions()
            if (onSearch != null) {
                InkIconButton(painterResource(R.drawable.ic_search), stringResource(R.string.search), onSearch, modifier = Modifier.testTag("topSearch"))
            }
            InkIconButton(painterResource(R.drawable.ic_quick_open), stringResource(R.string.quick_open), onQuickOpen, modifier = Modifier.testTag("quickOpen"))
            if (onSettings != null) {
                InkIconButton(painterResource(R.drawable.ic_settings), stringResource(R.string.settings), onSettings, modifier = Modifier.testTag("todaySettings"))
            }
        },
        colors = TopAppBarDefaults.topAppBarColors(
            containerColor = ink.surface,
            scrolledContainerColor = ink.surfaceGrouped,
            titleContentColor = ink.onSurface,
            actionIconContentColor = ink.onSurface,
            navigationIconContentColor = ink.onSurface,
        ),
        modifier = Modifier.fillMaxWidth(),
    )
}
