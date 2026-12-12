// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.runtime.DisposableEffect
import androidx.annotation.DrawableRes
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import org.inkstead.app.lumen.shell.LocalLumenShell
import org.inkstead.inkdesign.newFill
import androidx.compose.material3.FloatingActionButton
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkEdge
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.inkFadeIn
import org.inkstead.app.design.inkFadeOut
import org.inkstead.app.design.inkSlideIn
import org.inkstead.app.design.inkSlideOut

/** True inside the phone frame, where New is a FAB (P3 A) instead of a toolbar button. */
val LocalNewAsFab = staticCompositionLocalOf { false }

/**
 * The phone frame's navigation bar gives way to Select's action bar (#313, design
 * `f1_select_phone`: the actions sit where the tab bar was). Set by the screen that selects.
 */
object PhoneBars {
    var selecting by mutableStateOf(false)

    /** How many FABs are on screen: the frame's snackbars then sit above New, as M3's Scaffold puts them. */
    var fabs by mutableStateOf(0)
}

/** A snackbar on a screen with the FAB clears it: the FAB's 56 dp and its 16 dp margin. */
val SnackbarOverFab = 72.dp

/** Room under a list on a screen with the FAB, so its last row can scroll above it. */
val FabClearance = 88.dp

/** One thing New makes on a phone screen: its icon, its label and a test tag ("new-…"). */
class NewFabItem(
    @DrawableRes val icon: Int,
    val label: String,
    val tag: String,
    val onClick: () -> Unit,
)

/**
 * New on the Android phone screens that make things (decision P3 A, #312): a FAB at the bottom
 * end, above the navigation bar. With one item the FAB makes it; with more it opens the M3 FAB
 * menu, the items stacked over the FAB, which turns into Close, with a scrim that closes it.
 * Called last in a full-size Box, so it draws over the screen.
 */
@Composable
fun BoxScope.NewFab(items: List<NewFabItem>, menuTag: String = "newMenu") {
    if (items.isEmpty()) return
    val ink = LocalInkColors.current
    DisposableEffect(Unit) {
        PhoneBars.fabs++
        onDispose { PhoneBars.fabs-- }
    }
    var open by rememberSaveable { mutableStateOf(false) }
    val single = items.singleOrNull()
    val lumen = LocalLumenShell.current
    AnimatedVisibility(visible = open, enter = inkFadeIn(), exit = inkFadeOut(), modifier = Modifier.matchParentSize()) {
        Box(
            Modifier
                .fillMaxSize()
                .background(ink.scrim)
                .clickable(interactionSource = remember { MutableInteractionSource() }, indication = null) { open = false },
        )
    }
    Column(
        horizontalAlignment = Alignment.End,
        verticalArrangement = Arrangement.spacedBy(Spacing.s1),
        modifier = Modifier.align(Alignment.BottomEnd).padding(Spacing.s4),
    ) {
        if (single == null) {
            AnimatedVisibility(
                visible = open,
                enter = inkSlideIn(InkEdge.Bottom),
                exit = inkSlideOut(InkEdge.Bottom),
                // Reserve the Close target first, even in a short window or with large text.
                modifier = if (lumen) Modifier.weight(1f, fill = false) else Modifier,
            ) {
                Column(
                    horizontalAlignment = Alignment.End,
                    verticalArrangement = Arrangement.spacedBy(Spacing.s1),
                    modifier = Modifier.padding(bottom = Spacing.s2)
                        .then(if (lumen) Modifier.verticalScroll(rememberScrollState()) else Modifier)
                        .testTag(menuTag),
                ) {
                    items.forEach { item ->
                        FabMenuItem(item.icon, item.label, item.tag) {
                            open = false
                            item.onClick()
                        }
                    }
                }
            }
        }
        // M3 FAB menu: the open FAB (Close) turns to the primary color. The Lumen shell's FAB has no shadow in
        // e-ink, where it stands out by a black edge (kit .m-fab, data-eink).
        val einkEdge = lumen && org.inkstead.app.design.LocalEink.current
        FloatingActionButton(
            onClick = { if (single != null) single.onClick() else open = !open },
            containerColor = if (open) ink.accent else if (lumen) ink.newFill else ink.accentContainer,
            contentColor = if (open) ink.onAccent else ink.onAccentContainer,
            elevation = if (einkEdge) androidx.compose.material3.FloatingActionButtonDefaults.elevation(0.dp, 0.dp, 0.dp, 0.dp) else androidx.compose.material3.FloatingActionButtonDefaults.elevation(),
            modifier = Modifier
                .then(if (einkEdge) Modifier.border(1.5.dp, ink.onSurface, androidx.compose.material3.FloatingActionButtonDefaults.shape) else Modifier)
                .testTag("newButton"),
        ) {
            Icon(
                painterResource(
                    when {
                        open -> R.drawable.ic_close
                        lumen -> R.drawable.ic_pencil
                        else -> R.drawable.ic_plus
                    },
                ),
                contentDescription = when {
                    single != null -> single.label
                    open -> stringResource(R.string.home_new_close)
                    else -> stringResource(R.string.new_action)
                },
            )
        }
    }
}

/** One item of the FAB menu: a tonal pill with its icon and label. */
@Composable
private fun FabMenuItem(@DrawableRes icon: Int, label: String, tag: String, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    Surface(
        onClick = onClick,
        shape = CircleShape,
        color = if (LocalLumenShell.current) ink.newFill else ink.accentContainer,
        contentColor = ink.onAccentContainer,
        shadowElevation = if (LocalLumenShell.current && org.inkstead.app.design.LocalEink.current) 0.dp else 3.dp,
        modifier = Modifier.heightIn(min = 56.dp).testTag(tag),
    ) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
            modifier = Modifier.padding(horizontal = Spacing.s6, vertical = Spacing.s4),
        ) {
            Icon(painterResource(icon), contentDescription = null, modifier = Modifier.size(24.dp))
            Text(label, style = MaterialTheme.typography.titleMedium, maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
        }
    }
}
