// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import kotlinx.coroutines.launch
import org.inkstead.app.R
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.editor.LocalInkRepository
import org.inkstead.app.editor.behaviorLabel
import org.inkstead.app.inktools.FingerModifiers
import org.inkstead.app.inktools.InkToolsBridge

/**
 * Settings → Pen and handwriting → Finger held (PEN-31, flow 12 settings A1): one switch for the
 * feature, then a row per tool with its second behavior; a row's menu lists what that tool can do,
 * Nothing last. The values sync (`gestures.fingerModifier` and one key per tool).
 */
@Composable
fun FingerHeldSection(modifier: Modifier = Modifier) {
    val repository = LocalInkRepository.current ?: return
    val ink = LocalInkColors.current
    val scope = rememberCoroutineScope()
    val api = remember(repository.library) { InkToolsBridge.of(repository.library) }
    var value by remember { mutableStateOf<FingerModifiers?>(null) }
    LaunchedEffect(api) { value = runCatching { repository.io { api.fingerModifiers() } }.getOrNull() ?: FingerModifiers() }
    val current = value ?: return
    fun save(next: FingerModifiers) {
        value = next
        scope.launch { runCatching { repository.io { api.setFingerModifiers(next) } } }
    }
    Column(modifier) {
        SettingsSectionHeader(stringResource(R.string.settings_finger_held), SettingScope.FollowsYou)
        Surface(color = ink.surfaceRaised, shape = MaterialTheme.shapes.large, modifier = Modifier.fillMaxWidth()) {
            Column {
                SettingSwitchRow(
                    stringResource(R.string.settings_finger_master),
                    current.enabled,
                    { save(current.copy(enabled = it)) },
                    "settingsFingerModifiers",
                    detail = stringResource(R.string.settings_finger_master_hint),
                )
                if (current.enabled) {
                    HorizontalDivider(color = ink.outline)
                    Text(
                        stringResource(R.string.settings_finger_per_tool),
                        style = MaterialTheme.typography.labelLarge,
                        color = ink.onSurfaceMuted,
                        modifier = Modifier.padding(start = Spacing.s4, end = Spacing.s4, top = Spacing.s3, bottom = Spacing.s1).semantics { heading() },
                    )
                    val titles = mapOf(
                        "highlighter" to R.string.settings_finger_highlighter,
                        "pen" to R.string.settings_finger_pen,
                        "eraser" to R.string.settings_finger_eraser,
                        "lasso" to R.string.settings_finger_lasso,
                        "shapes" to R.string.settings_finger_shapes,
                    )
                    for (group in FingerModifiers.GROUPS) {
                        // Fill needs the core; without it the highlighter offers a straight line.
                        val choices = FingerModifiers.choices(group).filter { api.isNative || it != FingerModifiers.FILL }
                        // The eraser's row names its other mode as Settings shows the eraser: "Whole stroke" (`f12_settings`).
                        val labels = choices.map { if (group == "eraser" && it == FingerModifiers.OTHER_ERASER) stringResource(R.string.eraser_whole) else behaviorLabel(it) }
                        HorizontalDivider(color = ink.outline)
                        SettingMenuRow(
                            stringResource(titles.getValue(group)),
                            labels,
                            choices.indexOf(current.of(group)).coerceAtLeast(0),
                            { save(current.with(group, choices[it])) },
                            "settingsFinger_$group",
                        )
                    }
                }
            }
        }
        Text(
            stringResource(R.string.settings_finger_footer),
            style = MaterialTheme.typography.bodySmall,
            color = ink.onSurfaceMuted,
            modifier = Modifier.padding(horizontal = Spacing.s1, vertical = Spacing.s2).testTag("settingsFingerFooter"),
        )
    }
}
