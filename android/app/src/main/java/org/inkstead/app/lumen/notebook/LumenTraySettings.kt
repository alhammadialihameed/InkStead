// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.notebook

import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.display.ToolbarPlacement
import org.inkstead.app.editor.LocalInkRepository
import org.inkstead.inkdesign.InkFilterChip

/**
 * Settings › Toolbar › Position with the Lumen notebook (LumenArea.Notebook): Top, Bottom, Left, Right or Floating for
 * the pen tray, one place for every tablet and one for every phone, synced through the core. The same place a drag of
 * the tray's grip sets.
 */
@Composable
fun LumenTrayPositionChoices(classic: ToolbarPlacement, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    val library = LocalInkRepository.current?.let { runCatching { it.library }.getOrNull() }
    val deviceClass = LumenTrayDeviceClass.of(LocalConfiguration.current.smallestScreenWidthDp)
    val store = remember(library) { LumenTrayBridge.store(library) }
    var dock by remember(store, deviceClass) { mutableStateOf(store.position(deviceClass) ?: LumenTrayDock.classic(classic)) }
    Column(modifier) {
        Row(
            horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
            modifier = Modifier.padding(horizontal = Spacing.s4).horizontalScroll(rememberScrollState()).testTag("lumen.trayPosition"),
        ) {
            LumenTrayChoice.entries.forEach { choice ->
                InkFilterChip(
                    stringResource(choice.label),
                    LumenTrayChoice.of(dock) == choice,
                    {
                        val next = choice.dock(dock)
                        dock = next
                        LumenTrayWrites.run { store.setPosition(deviceClass, next) }
                    },
                    modifier = Modifier.testTag("lumen.trayPosition-${choice.tag}"),
                )
            }
        }
        Text(
            stringResource(R.string.lumen_nb_position_footer),
            style = MaterialTheme.typography.bodyMedium,
            color = ink.onSurfaceMuted,
            modifier = Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s2),
        )
    }
}

/** The Lumen tray's place on this device class, for the Toolbar row's summary in Settings. */
@Composable
fun lumenTrayPositionLabel(classic: ToolbarPlacement): String {
    val library = LocalInkRepository.current?.let { runCatching { it.library }.getOrNull() }
    val deviceClass = LumenTrayDeviceClass.of(LocalConfiguration.current.smallestScreenWidthDp)
    val dock = remember(library, deviceClass) { LumenTrayBridge.store(library).position(deviceClass) ?: LumenTrayDock.classic(classic) }
    return stringResource(LumenTrayChoice.of(dock).label)
}
