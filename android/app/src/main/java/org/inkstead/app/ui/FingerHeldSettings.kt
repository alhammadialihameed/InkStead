// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import android.content.Context
import android.content.SharedPreferences
import androidx.compose.foundation.layout.Column
import androidx.compose.ui.unit.dp
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.Alignment
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.clickable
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

/** Device preference for showing the held-finger pen hint chip on the page (flow 12). */
object FingerHintPrefs {
    const val KEY = "gestures.showFingerChip"
    private const val PREFS = "inkstead"

    var showHint by mutableStateOf(true)
        private set

    fun load(context: Context) = load(context.getSharedPreferences(PREFS, Context.MODE_PRIVATE))

    fun save(context: Context, show: Boolean) = save(context.getSharedPreferences(PREFS, Context.MODE_PRIVATE), show)

    fun load(prefs: SharedPreferences) {
        showHint = prefs.getBoolean(KEY, true)
    }

    fun save(prefs: SharedPreferences, show: Boolean) {
        showHint = show
        prefs.edit().putBoolean(KEY, show).apply()
    }

    internal fun setForTest(show: Boolean) {
        showHint = show
    }
}

/**
 * Settings → Pen and handwriting → Finger held (PEN-31, flow 12 settings A1): one switch for the
 * feature, then a row per tool with its second behavior; a row's menu lists what that tool can do,
 * Nothing last. The values sync (`gestures.fingerModifier` and one key per tool).
 */
@Composable
fun FingerHeldSection(modifier: Modifier = Modifier) {
    val context = androidx.compose.ui.platform.LocalContext.current
    val repository = LocalInkRepository.current ?: return
    val ink = LocalInkColors.current
    val scope = rememberCoroutineScope()
    val api = remember(repository.library) { InkToolsBridge.of(repository.library) }
    var value by remember { mutableStateOf<FingerModifiers?>(null) }
    LaunchedEffect(Unit) { FingerHintPrefs.load(context) }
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
                        HorizontalDivider(color = ink.outline)
                        // Each tool with its choices and what each does (`f12_held_*`; Ali 2026-11-26, A11).
                        Column(Modifier.selectableGroup().testTag("settingsFinger_$group")) {
                            Text(
                                stringResource(titles.getValue(group)),
                                style = MaterialTheme.typography.titleSmall,
                                color = ink.onSurface,
                                modifier = Modifier.padding(start = Spacing.s4, end = Spacing.s4, top = Spacing.s3).semantics { heading() },
                            )
                            for (choice in choices) {
                                val chosen = current.of(group) == choice
                                Row(
                                    verticalAlignment = Alignment.CenterVertically,
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .heightIn(min = 56.dp)
                                        .selectable(selected = chosen, role = Role.RadioButton) { save(current.with(group, choice)) }
                                        .padding(horizontal = Spacing.s4, vertical = Spacing.s1)
                                        .testTag("settingsFinger_${group}_$choice"),
                                ) {
                                    Column(Modifier.weight(1f)) {
                                        // The eraser names its other mode as Settings shows the eraser: "Whole stroke".
                                        Text(
                                            if (group == "eraser" && choice == FingerModifiers.OTHER_ERASER) stringResource(R.string.eraser_whole) else behaviorLabel(choice),
                                            style = MaterialTheme.typography.bodyLarge,
                                            color = ink.onSurface,
                                        )
                                        heldFingerDetail(group, choice)?.let {
                                            Text(stringResource(it), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                                        }
                                    }
                                    org.inkstead.inkdesign.InkRadio(selected = chosen, onClick = null)
                                }
                            }
                        }
                    }
                    HorizontalDivider(color = ink.outline)
                    Text(
                        stringResource(R.string.settings_finger_when_held),
                        style = MaterialTheme.typography.labelLarge,
                        color = ink.onSurfaceMuted,
                        modifier = Modifier.padding(start = Spacing.s4, end = Spacing.s4, top = Spacing.s3, bottom = Spacing.s1).semantics { heading() },
                    )
                    SettingSwitchRow(
                        stringResource(R.string.settings_finger_show_hint),
                        FingerHintPrefs.showHint,
                        { FingerHintPrefs.save(context, it) },
                        "settingsFingerChip",
                        detail = stringResource(R.string.settings_finger_show_hint_detail),
                    )
                    Text(
                        stringResource(R.string.held_finger_chip_note),
                        style = MaterialTheme.typography.bodySmall,
                        color = ink.onSurfaceMuted,
                        modifier = Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s3),
                    )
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

/** What a held-finger choice does, under its name (`f12_held_*`); null where the name says it all. */
private fun heldFingerDetail(group: String, choice: String): Int? = when (choice) {
    FingerModifiers.FILL -> R.string.held_detail_fill
    FingerModifiers.STRAIGHT_LINE -> R.string.held_detail_straight
    FingerModifiers.OTHER_ERASER -> R.string.held_detail_other_eraser
    FingerModifiers.KEEP_PROPORTIONS -> R.string.held_detail_proportions
    FingerModifiers.FROM_CENTER -> R.string.held_detail_center
    FingerModifiers.NOTHING -> when (group) {
        "highlighter" -> R.string.held_detail_nothing_highlighter
        "eraser" -> R.string.held_detail_nothing_eraser
        "lasso" -> R.string.held_detail_nothing_lasso
        "shapes" -> R.string.held_detail_nothing_shapes
        else -> R.string.held_detail_nothing_pen
    }
    else -> null
}

/**
 * Settings → Pen and handwriting → Held finger (Ali 2026-11-26, A11): a row with its state that opens the page, a
 * full-height sheet with the switch, each tool's choices and the footnotes, and Done.
 */
@OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
@Composable
fun HeldFingerRow(modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    var open by remember { mutableStateOf(false) }
    Surface(color = ink.surfaceRaised, shape = MaterialTheme.shapes.large, modifier = modifier.fillMaxWidth()) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(min = 56.dp)
                .clickable(role = Role.Button) { open = true }
                .padding(horizontal = Spacing.s4, vertical = Spacing.s2)
                .testTag("settingsHeldFinger"),
        ) {
            Column(Modifier.weight(1f)) {
                Text(stringResource(R.string.settings_finger_held), style = MaterialTheme.typography.bodyLarge, color = ink.onSurface)
                Text(stringResource(R.string.settings_finger_held_detail), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
            }
            androidx.compose.material3.Icon(
                androidx.compose.ui.res.painterResource(R.drawable.ic_chevron_right),
                contentDescription = null,
                tint = ink.onSurfaceMuted,
            )
        }
    }
    if (open) {
        org.inkstead.app.design.InkBottomSheet(
            onDismissRequest = { open = false },
            sheetState = androidx.compose.material3.rememberModalBottomSheetState(skipPartiallyExpanded = true),
        ) {
            Column(
                Modifier
                    .navigationBarsPadding()
                    .verticalScroll(androidx.compose.foundation.rememberScrollState())
                    .padding(horizontal = Spacing.s4)
                    .testTag("heldFingerPage"),
            ) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        stringResource(R.string.settings_finger_held),
                        style = MaterialTheme.typography.titleLarge,
                        color = ink.onSurface,
                        modifier = Modifier.weight(1f).semantics { heading() },
                    )
                    org.inkstead.inkdesign.InkButton(stringResource(R.string.done), { open = false }, style = org.inkstead.inkdesign.InkButtonStyle.Quiet, modifier = Modifier.testTag("heldFingerDone"))
                }
                FingerHeldSection()
            }
        }
    }
}
