// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.display

import org.inkstead.inkdesign.InkSlider
import org.inkstead.inkdesign.InkFilterChip
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectVerticalDragGestures
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TimePicker
import androidx.compose.material3.rememberTimePickerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.DialogProperties
import org.inkstead.app.R
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkIconButton
import org.inkstead.inkdesign.InkSegmented
import org.inkstead.inkdesign.InkSwitchRow
import org.inkstead.app.design.InkDialog
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.label
import org.inkstead.app.editor.toolbarId
import org.inkstead.app.ink.EditorTool
import org.inkstead.app.ui.PhoneLayout
import org.inkstead.app.ui.SettingScope
import org.inkstead.app.ui.SettingsSectionHeader
import org.inkstead.app.ui.WidthClass
import kotlin.math.roundToInt

/**
 * Settings › Eye comfort (Appearance, follows you), the toolbar (its own group) and e-ink mode
 * (Appearance, this device only) (M9). Each group of flow 8 shows the parts it holds.
 */
@Composable
fun DisplaySettingsSection(
    display: DisplaySettings,
    eyeComfort: Boolean = true,
    toolbar: Boolean = true,
    eink: Boolean = true,
    /** Flow 8: Text size, first under "Text and display" (it follows you; e-ink mode stays here). */
    textSize: (@Composable () -> Unit)? = null,
) {
    var editingToolbar by remember { mutableStateOf(false) }
    val comfort = display.eyeComfort
    if (eyeComfort) {
        Group(stringResource(R.string.display_eye_comfort), SettingScope.FollowsYou) {
            Toggle(stringResource(R.string.display_eye_comfort), comfort.on, "eyeComfortOn") { display.updateEyeComfort(comfort.copy(on = it)) }
            if (comfort.on) {
                StrengthRow(comfort.strength) { display.updateEyeComfort(display.eyeComfort.copy(strength = it)) }
                Toggle(stringResource(R.string.display_schedule), comfort.scheduled, "eyeComfortScheduled") {
                    display.updateEyeComfort(comfort.copy(scheduled = it))
                }
                if (comfort.scheduled) {
                    // Flow 8 (`8:pick-schedule`): fixed times or sunset to sunrise estimated from the time zone.
                    InkSegmented(
                        options = listOf(
                            stringResource(R.string.display_schedule_times),
                            stringResource(R.string.display_schedule_sunset),
                        ),
                        selected = if (display.eyeComfortSunset) 1 else 0,
                        onSelect = { display.updateEyeComfortSunset(it == 1) },
                        tags = listOf("eyeComfortScheduleTimes", "eyeComfortScheduleSunset"),
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(horizontal = Spacing.s4, vertical = Spacing.s3)
                            .testTag("eyeComfortScheduleMode"),
                    )
                    HorizontalDivider(color = LocalInkColors.current.outline)
                    if (display.eyeComfortSunset) {
                        val sun = remember(display.eyeComfortSunset) { SunTimes.forCalendar() }
                        Text(
                            stringResource(
                                R.string.display_sunset_detail,
                                "%02d:%02d".format(sun.sunset / 60, sun.sunset % 60),
                                "%02d:%02d".format(sun.sunrise / 60, sun.sunrise % 60),
                            ),
                            style = MaterialTheme.typography.bodySmall,
                            color = LocalInkColors.current.onSurfaceMuted,
                            modifier = Modifier
                                .padding(horizontal = Spacing.s4, vertical = Spacing.s3)
                                .testTag("eyeComfortSunTimes"),
                        )
                        HorizontalDivider(color = LocalInkColors.current.outline)
                    } else {
                        TimeRow(stringResource(R.string.display_from), comfort.fromMinute, "eyeComfortFrom") { display.updateEyeComfort(comfort.copy(fromMinute = it)) }
                        TimeRow(stringResource(R.string.display_to), comfort.toMinute, "eyeComfortTo") { display.updateEyeComfort(comfort.copy(toMinute = it)) }
                    }
                }
            }
            Hint(stringResource(R.string.display_eye_comfort_hint))
        }
    }
    if (toolbar) {
        Group(stringResource(R.string.display_toolbar), SettingScope.ThisDevice) {
            val ink = LocalInkColors.current
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier
                    .fillMaxWidth()
                    .clickable(role = Role.Button) { editingToolbar = true }
                    .heightIn(min = display.hitTarget)
                    .padding(horizontal = Spacing.s4, vertical = Spacing.s3)
                    .testTag("settingsToolbar"),
            ) {
                Text(stringResource(R.string.display_toolbar), style = MaterialTheme.typography.bodyLarge, color = ink.onSurface, modifier = Modifier.weight(1f))
                val lumenTray = LocalAppSettings.current?.lumen?.notebook == true
                Text(
                    if (lumenTray) org.inkstead.app.lumen.notebook.lumenTrayPositionLabel(display.toolbar.placement) else placementLabel(display.toolbar.placement),
                    style = MaterialTheme.typography.bodyLarge,
                    color = ink.onSurfaceMuted,
                )
                Icon(painterResource(R.drawable.ic_chevron_right), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(18.dp))
            }
        }
    }
    if (eink) {
        Group(stringResource(R.string.settings_text_and_display), if (textSize == null) SettingScope.ThisDevice else null) {
            if (textSize != null) {
                textSize()
                androidx.compose.material3.HorizontalDivider(color = LocalInkColors.current.outline)
            }
            Toggle(stringResource(R.string.display_eink), display.eink, "einkMode") { display.updateEink(it) }
            Hint(stringResource(R.string.display_eink_hint))
        }
    }
    if (editingToolbar) ToolbarEditor(display, onClose = { editingToolbar = false })
}

@Composable
fun placementLabel(placement: ToolbarPlacement): String = stringResource(
    when (placement) {
        ToolbarPlacement.Top -> R.string.display_top
        ToolbarPlacement.Left -> R.string.display_left
        ToolbarPlacement.Right -> R.string.display_right
        ToolbarPlacement.Floating -> R.string.display_floating
    },
)

private fun toolOf(id: String): EditorTool? = EditorTool.entries.firstOrNull { it.toolbarId == id }

/**
 * Customize toolbar: drag a tool by its handle to change the order, take it off, add tools that
 * are not on it, choose where it sits, or go back to the default. Kept on this device.
 */
@Composable
fun ToolbarEditor(display: DisplaySettings, onClose: () -> Unit) {
    val ink = LocalInkColors.current
    val rowHeight = 56.dp
    val rowPx = with(LocalDensity.current) { rowHeight.toPx() }
    InkDialog(onDismissRequest = onClose, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Surface(color = ink.surface, shape = MaterialTheme.shapes.large, modifier = Modifier.widthIn(max = 560.dp).fillMaxWidth().padding(Spacing.s4)) {
            Column(Modifier.verticalScroll(rememberScrollState()).padding(vertical = Spacing.s3).testTag("toolbarEditor")) {
                Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(horizontal = Spacing.s4)) {
                    Text(stringResource(R.string.display_customize_toolbar), style = MaterialTheme.typography.titleLarge, color = ink.onSurface, modifier = Modifier.weight(1f))
                    InkButton(stringResource(R.string.display_done), onClose, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("toolbarDone"))
                }
                Label(stringResource(R.string.display_position))
                // Lumen (LumenArea.Notebook): the pen tray's place in the core, one per device class, phones too.
                if (LocalAppSettings.current?.lumen?.notebook == true) {
                    org.inkstead.app.lumen.notebook.LumenTrayPositionChoices(display.toolbar.placement)
                } else if (org.inkstead.app.ui.currentWidthClass().isCompact) {
                    // M9: a phone keeps the floating tray, so the position would do nothing there.
                    Text(
                        stringResource(R.string.display_phone_toolbar, PhoneLayout.MAX_TOOLS),
                        style = MaterialTheme.typography.bodyMedium,
                        color = ink.onSurfaceMuted,
                        modifier = Modifier.padding(horizontal = Spacing.s4).testTag("toolbarPhoneNote"),
                    )
                } else Row(
                    horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
                    modifier = Modifier.padding(horizontal = Spacing.s4).horizontalScroll(rememberScrollState()),
                ) {
                    ToolbarPlacement.entries.forEach { place ->
                        InkFilterChip(placementLabel(place), display.toolbar.placement == place, { display.updatePlacement(place) }, modifier = Modifier.testTag("placement-${place.stored}"))
                    }
                }
                Label(stringResource(R.string.display_on_toolbar))
                val tools = display.toolbar.tools
                tools.forEachIndexed { index, id ->
                    val tool = toolOf(id) ?: return@forEachIndexed
                    var drag by remember(id, index) { mutableFloatStateOf(0f) }
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(rowHeight)
                            .offset { IntOffset(0, drag.roundToInt()) }
                            .padding(horizontal = Spacing.s2)
                            .testTag("toolbarTool-$id"),
                    ) {
                        val handleLabel = stringResource(R.string.display_drag, stringResource(tool.label))
                        Icon(
                            painterResource(R.drawable.ic_kb_drag_handle),
                            contentDescription = handleLabel,
                            tint = ink.onSurfaceMuted,
                            modifier = Modifier
                                .size(display.hitTarget)
                                .padding(10.dp)
                                .pointerInput(id, index, tools.size) {
                                    detectVerticalDragGestures(
                                        onDragEnd = {
                                            val steps = (drag / rowPx).roundToInt()
                                            drag = 0f
                                            if (steps != 0) display.moveTool(index, (index + steps).coerceIn(0, tools.size - 1))
                                        },
                                        onDragCancel = { drag = 0f },
                                    ) { change, amount ->
                                        change.consume()
                                        drag += amount
                                    }
                                }
                                .testTag("toolbarDrag-$id"),
                        )
                        Text(stringResource(tool.label), style = MaterialTheme.typography.bodyLarge, color = ink.onSurface, modifier = Modifier.weight(1f))
                        // Buttons that do what the drag does, for TalkBack and keyboards.
                        InkIconButton(painterResource(R.drawable.ic_chevron_up), stringResource(R.string.cv_move_up), { display.moveTool(index, index - 1) }, enabled = index > 0, tint = ink.onSurface)
                        InkIconButton(painterResource(R.drawable.ic_chevron_down), stringResource(R.string.cv_move_down), { display.moveTool(index, index + 1) }, enabled = index < tools.size - 1, tint = ink.onSurface)
                        val removeLabel = stringResource(R.string.display_remove, stringResource(tool.label))
                        InkIconButton(painterResource(R.drawable.ic_close), null, { display.removeTool(id) }, modifier = Modifier.semantics { contentDescription = removeLabel }.testTag("toolbarRemove-$id"), tint = ink.onSurface)
                    }
                }
                val off = DisplaySettings.TOOLBAR_CHOICES.available.filter { it !in tools }
                if (off.isNotEmpty()) {
                    Label(stringResource(R.string.display_add_tool))
                    off.forEach { id ->
                        val tool = toolOf(id) ?: return@forEach
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable(role = Role.Button) { display.addTool(id) }
                                .height(rowHeight)
                                .padding(horizontal = Spacing.s4)
                                .testTag("toolbarAdd-$id"),
                        ) {
                            Text(stringResource(tool.label), style = MaterialTheme.typography.bodyLarge, color = ink.onSurface, modifier = Modifier.weight(1f))
                            Icon(painterResource(R.drawable.ic_plus), contentDescription = null, tint = ink.accent)
                        }
                    }
                }
                Spacer(Modifier.height(Spacing.s3))
                InkButton(stringResource(R.string.display_reset_toolbar), { display.resetToolbar() }, style = InkButtonStyle.QuietDanger, modifier = Modifier.padding(horizontal = Spacing.s2).testTag("toolbarReset"))
                Hint(stringResource(R.string.display_toolbar_hint))
            }
        }
    }
}

@Composable
private fun StrengthRow(value: Double, onChange: (Double) -> Unit) {
    val ink = LocalInkColors.current
    var local by remember(value) { mutableFloatStateOf(value.toFloat()) }
    InkSlider(
        label = stringResource(R.string.display_strength),
        value = local,
        onValue = { local = it },
        valueText = "${(local * 100).roundToInt()} %",
        valueRange = 0.1f..1f,
        onValueEnd = { onChange((it * 20).roundToInt() / 20.0) },
        modifier = Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s2).testTag("eyeComfortStrength"),
    )
    HorizontalDivider(color = ink.outline)
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun TimeRow(label: String, minute: Int, tag: String, onChange: (Int) -> Unit) {
    val ink = LocalInkColors.current
    var picking by remember { mutableStateOf(false) }
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .clickable(role = Role.Button) { picking = true }
            .heightIn(min = Size.hitTarget)
            .padding(horizontal = Spacing.s4, vertical = Spacing.s3)
            .testTag(tag),
    ) {
        Text(label, style = MaterialTheme.typography.bodyLarge, color = ink.onSurface, modifier = Modifier.weight(1f))
        Text("%02d:%02d".format(minute / 60, minute % 60), style = MaterialTheme.typography.bodyLarge, color = ink.onSurfaceMuted)
    }
    HorizontalDivider(color = ink.outline)
    if (picking) {
        val state = rememberTimePickerState(initialHour = minute / 60, initialMinute = minute % 60, is24Hour = true)
        InkAlertDialog(
            onDismissRequest = { picking = false },
            confirmButton = {
                InkButton(stringResource(R.string.display_done), {
                    onChange(state.hour * 60 + state.minute)
                    picking = false
                }, style = InkButtonStyle.Quiet)
            },
            text = { TimePicker(state) }, // ink-native: date-quick-picks.json names Material 3 TimePicker for Remind me
        )
    }
}

@Composable
private fun Group(title: String, scope: SettingScope?, content: @Composable () -> Unit) {
    val ink = LocalInkColors.current
    SettingsSectionHeader(title, scope)
    Surface(color = ink.surfaceRaised, shape = MaterialTheme.shapes.large, modifier = Modifier.fillMaxWidth()) {
        Column { content() }
    }
}

@Composable
private fun Label(text: String) {
    Text(
        text,
        style = MaterialTheme.typography.labelMedium,
        color = LocalInkColors.current.onSurfaceMuted,
        modifier = Modifier.padding(start = Spacing.s4, top = Spacing.s4, bottom = Spacing.s2),
    )
}

@Composable
private fun Hint(text: String) {
    Text(
        text,
        style = MaterialTheme.typography.bodySmall,
        color = LocalInkColors.current.onSurfaceMuted,
        modifier = Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s3),
    )
}

@Composable
private fun Toggle(label: String, value: Boolean, tag: String, onChange: (Boolean) -> Unit) {
    val ink = LocalInkColors.current
    InkSwitchRow(
        title = label,
        checked = value,
        onCheckedChange = onChange,
        modifier = Modifier.testTag(tag),
    )
    HorizontalDivider(color = ink.outline)
}
