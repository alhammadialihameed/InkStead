// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.NavigationBarItemDefaults
import androidx.compose.material3.NavigationRail
import androidx.compose.material3.NavigationRailItem
import androidx.compose.material3.NavigationRailItemDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.VerticalDivider
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.painter.Painter
import androidx.compose.ui.semantics.CollectionInfo
import androidx.compose.ui.semantics.CollectionItemInfo
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.collectionInfo
import androidx.compose.ui.semantics.collectionItemInfo
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.platform.testTag
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.ColumnScope
import org.inkstead.app.design.LocalInkColors

/** One of the app's sections: its name, its icon, and the filled icon for when it is chosen. */
class InkSection(
    val label: String,
    val icon: Painter,
    val selectedIcon: Painter = icon,
    val enabled: Boolean = true,
    /** A test tag for the section's item, if any. */
    val tag: String? = null,
)

/** From this width the sections sit in a navigation rail at the leading edge, below it in a bar at the bottom. */
val InkRailWidth: Dp = 600.dp

/**
 * Tab bar (group 2, `design/elements/tab-bar.json`): moves between the app's five sections. Below [InkRailWidth]
 * (phones, a foldable's outer screen) the Material 3 NavigationBar at the bottom; from it (tablets, a foldable's inner
 * screen) the NavigationRail at the leading edge, the right in Arabic. [content] is the section itself. Labels grow
 * and wrap to two lines before they are cut. TalkBack: "Selected, Notes, tab, 2 of 5".
 */
@Composable
fun InkSectionScaffold(
    sections: List<InkSection>,
    selected: Int,
    onSelect: (Int) -> Unit,
    modifier: Modifier = Modifier,
    content: @Composable () -> Unit,
) {
    BoxWithConstraints(modifier.fillMaxSize()) {
        if (maxWidth >= InkRailWidth) {
            Row(Modifier.fillMaxSize()) {
                InkNavigationRail(sections, selected, onSelect)
                Column(Modifier.weight(1f).fillMaxHeight()) { content() }
            }
        } else {
            Column(Modifier.fillMaxSize()) {
                Column(Modifier.weight(1f).fillMaxWidth()) { content() }
                InkNavigationBar(sections, selected, onSelect)
            }
        }
    }
}

/** The sections in a bar at the bottom (phones); see [InkSectionScaffold]. */
@Composable
fun InkNavigationBar(sections: List<InkSection>, selected: Int, onSelect: (Int) -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Column(modifier) {
        HorizontalDivider(color = TabBarTokens.divider(ink))
        NavigationBar(
            containerColor = TabBarTokens.bar(ink),
            modifier = Modifier.semantics { collectionInfo = CollectionInfo(rowCount = 1, columnCount = sections.size) },
        ) {
            sections.forEachIndexed { i, section ->
                NavigationBarItem(
                    selected = i == selected,
                    onClick = { onSelect(i) },
                    enabled = section.enabled,
                    icon = { Icon(if (i == selected) section.selectedIcon else section.icon, contentDescription = null) },
                    label = { Text(section.label, maxLines = 2, overflow = TextOverflow.Ellipsis, textAlign = TextAlign.Center) },
                    colors = NavigationBarItemDefaults.colors(
                        selectedIconColor = TabBarTokens.selected(ink),
                        selectedTextColor = TabBarTokens.selected(ink),
                        indicatorColor = TabBarTokens.indicator(ink),
                        unselectedIconColor = TabBarTokens.label(ink),
                        unselectedTextColor = TabBarTokens.label(ink),
                        disabledIconColor = TabBarTokens.labelDisabled(ink),
                        disabledTextColor = TabBarTokens.labelDisabled(ink),
                    ),
                    modifier = Modifier.semantics {
                        role = Role.Tab
                        collectionItemInfo = CollectionItemInfo(0, 1, i, 1)
                    },
                )
            }
        }
    }
}

/** The sections in a rail at the leading edge (tablets, a foldable's inner screen); see [InkSectionScaffold]. */
@Composable
fun InkNavigationRail(
    sections: List<InkSection>,
    selected: Int,
    onSelect: (Int) -> Unit,
    modifier: Modifier = Modifier,
    /** The rail's width; Material 3's collapsed rail is 96 dp, the default keeps the 80 dp rail. */
    width: Dp = Dp.Unspecified,
    /** Above the sections: a menu button that opens the drawer, and the FAB. */
    header: (@Composable ColumnScope.() -> Unit)? = null,
    /** No line at the trailing edge (a rail that sits on the surface, as in the tablet frame). */
    divider: Boolean = true,
) {
    val ink = LocalInkColors.current
    Row(modifier.fillMaxHeight()) {
        NavigationRail(
            containerColor = TabBarTokens.bar(ink),
            header = header,
            modifier = (if (width != Dp.Unspecified) Modifier.width(width) else Modifier)
                .semantics { collectionInfo = CollectionInfo(rowCount = sections.size, columnCount = 1) },
        ) {
            sections.forEachIndexed { i, section ->
                NavigationRailItem(
                    selected = i == selected,
                    onClick = { onSelect(i) },
                    enabled = section.enabled,
                    icon = { Icon(if (i == selected) section.selectedIcon else section.icon, contentDescription = null) },
                    label = { Text(section.label, maxLines = 2, overflow = TextOverflow.Ellipsis, textAlign = TextAlign.Center) },
                    colors = NavigationRailItemDefaults.colors(
                        selectedIconColor = TabBarTokens.selected(ink),
                        selectedTextColor = TabBarTokens.selected(ink),
                        indicatorColor = TabBarTokens.indicator(ink),
                        unselectedIconColor = TabBarTokens.label(ink),
                        unselectedTextColor = TabBarTokens.label(ink),
                        disabledIconColor = TabBarTokens.labelDisabled(ink),
                        disabledTextColor = TabBarTokens.labelDisabled(ink),
                    ),
                    modifier = (section.tag?.let { Modifier.testTag(it) } ?: Modifier).semantics {
                        role = Role.Tab
                        collectionItemInfo = CollectionItemInfo(i, 1, 0, 1)
                    },
                )
            }
        }
        if (divider) VerticalDivider(color = TabBarTokens.divider(ink))
    }
}
