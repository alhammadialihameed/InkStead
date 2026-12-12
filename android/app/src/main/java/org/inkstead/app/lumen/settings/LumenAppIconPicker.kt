// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.settings

import android.os.Build
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.launcher.LauncherIcon
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.SettingsSectionHeader

/** Settings stores the choice. Only the process lifecycle observer changes launcher components. */
@Composable
internal fun LumenAppIconPicker() {
    if (!LocalLumenSettings.current) return
    val context = LocalContext.current
    val prefs = remember(context) { AppSettings.prefs(context) }
    val api = Build.VERSION.SDK_INT
    var choice by remember(prefs) {
        mutableStateOf(LauncherIcon.desired(prefs.getString(LauncherIcon.KEY, null), true, api))
    }
    AppIconChoices(choice, LauncherIcon.canSwitch(api)) { icon ->
        choice = icon
        prefs.edit().putString(LauncherIcon.KEY, icon.alias).apply()
    }
}

@Composable
internal fun AppIconChoices(choice: LauncherIcon, canSwitch: Boolean, onChoose: (LauncherIcon) -> Unit) {
    val ink = LocalInkColors.current
    val shape = RoundedCornerShape(20.dp)
    Column(Modifier.fillMaxWidth().testTag("lumenAppIcons")) {
        SettingsSectionHeader(stringResource(R.string.icon_picker_title))
        FlowRow(
            Modifier.fillMaxWidth().selectableGroup(),
            horizontalArrangement = Arrangement.spacedBy(12.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            for (icon in LauncherIcon.entries) {
                val selected = choice == icon
                val name = stringResource(icon.label)
                Box(
                    Modifier.size(64.dp).clip(shape)
                        .then(if (selected) Modifier.background(ink.accentContainer).border(2.dp, ink.accent, shape) else Modifier)
                        .selectable(selected, enabled = canSwitch, role = Role.RadioButton) { onChoose(icon) }
                        .semantics { contentDescription = name }
                        .testTag("appIcon-${icon.alias}").padding(6.dp),
                ) {
                    Image(painterResource(icon.artwork), null, Modifier.size(52.dp).clip(RoundedCornerShape(11.7.dp)))
                }
            }
        }
        Text(stringResource(choice.label), color = ink.onSurface, style = MaterialTheme.typography.labelLarge,
            modifier = Modifier.padding(start = 4.dp, end = 4.dp, top = 8.dp))
        Text(
            stringResource(if (canSwitch) R.string.icon_picker_notice else R.string.icon_picker_older),
            color = ink.onSurfaceMuted, style = MaterialTheme.typography.bodySmall,
            modifier = Modifier.padding(start = 4.dp, end = 4.dp, top = 4.dp),
        )
    }
}
