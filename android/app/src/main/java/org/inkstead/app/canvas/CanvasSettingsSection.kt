// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.canvas

import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.toggleable
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.inkdesign.InkSwitchRow
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.HoldToShape

/**
 * The M4 settings (pen, shapes, erasing, ruler, tape, pen gestures, text and images, structure).
 * Settings includes it with one line; the values live on this device (CanvasPrefsStore) and an
 * open editor picks changes up at once.
 */
@Composable
fun CanvasSettingsSection() {
    val context = LocalContext.current
    val store = remember(context) { CanvasPrefsStore(context) }
    var p by remember { mutableStateOf(store.load()) }
    fun set(next: CanvasPrefs) {
        p = next
        store.save(next)
        CanvasPrefsStore.changed(next)
    }

    Group(stringResource(R.string.cv_settings_pen)) {
        Choices(
            R.string.cv_set_hold_for_shape,
            listOf(
                HoldToShape.Off.stored to stringResource(R.string.cv_off),
                HoldToShape.Short.stored to stringResource(R.string.cv_hold_short),
                HoldToShape.Long.stored to stringResource(R.string.cv_hold_long),
            ),
            p.holdToShape.stored,
        ) { set(p.copy(holdToShape = HoldToShape.fromStored(it))) }
        // PEN-35: a held closed loop selects what it holds (Knowledge's M12 audit, #858).
        Toggle(R.string.cv_set_circle_select, p.circleToSelect) { set(p.copy(circleToSelect = it)) }
        Toggle(R.string.cv_set_snap_angles, p.snapAngles) { set(p.copy(snapAngles = it)) }
        Toggle(R.string.cv_set_diagram_mode, p.diagramMode) { set(p.copy(diagramMode = it)) }
        Choices(
            R.string.cv_set_connector_route,
            listOf("straight" to stringResource(R.string.cv_route_straight), "elbow" to stringResource(R.string.cv_route_elbow), "curved" to stringResource(R.string.cv_route_curved)),
            p.connectorRoute,
        ) { set(p.copy(connectorRoute = it)) }
    }
    // Z2/Z3 (Ali 2026-11-27): a Stylus section on any device once a stylus has been seen or the system reports one
    // (Android phones can have pens). Android has no general pen double tap, so it is the side button's press and hold
    // and its click.
    val stylus = remember(context) { stylusKnown(context) }
    if (stylus) {
        Group(stringResource(R.string.cv_settings_stylus)) {
            Toggle(R.string.cv_set_hover, p.hoverPreview) { set(p.copy(hoverPreview = it)) }
            MenuChoice(
                R.string.cv_set_side_hold,
                listOf(
                    "eraser" to stringResource(R.string.tool_eraser),
                    "lasso" to stringResource(R.string.tool_lasso),
                    "highlighter" to stringResource(R.string.tool_highlighter),
                    "nothing" to stringResource(R.string.cv_nothing),
                ),
                p.sideButtonHold,
            ) { set(p.copy(sideButtonHold = it)) }
            MenuChoice(
                R.string.cv_set_side_click,
                listOf(
                    "lasso" to stringResource(R.string.tool_lasso),
                    "previous" to stringResource(R.string.cv_previous_tool),
                    "palette" to stringResource(R.string.cv_show_palette),
                    "nothing" to stringResource(R.string.cv_nothing),
                ),
                p.sideButtonClick,
            ) { set(p.copy(sideButtonClick = it)) }
        }
        Text(
            stringResource(R.string.cv_stylus_footer),
            style = MaterialTheme.typography.bodySmall,
            color = LocalInkColors.current.onSurfaceMuted,
            modifier = Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s2),
        )
    }
    Group(stringResource(R.string.cv_settings_erase_select)) {
        Toggle(R.string.cv_set_scribble, p.scribbleToErase) { set(p.copy(scribbleToErase = it)) }
        Toggle(R.string.cv_set_lasso_mostly, p.lassoMostly) { set(p.copy(lassoMostly = it)) }
        Toggle(R.string.cv_set_lasso_rect, p.lassoRect) { set(p.copy(lassoRect = it)) }
        Toggle(R.string.cv_set_scale_width, p.scaleLineWidth) { set(p.copy(scaleLineWidth = it)) }
        Toggle(R.string.cv_set_smart_align, p.smartAlign) { set(p.copy(smartAlign = it)) }
        Toggle(R.string.cv_set_push_space, p.pushSpaceToNext) { set(p.copy(pushSpaceToNext = it)) }
        Choices(
            R.string.cv_set_reflow_direction,
            listOf("auto" to stringResource(R.string.cv_auto), "ltr" to stringResource(R.string.cv_ltr), "rtl" to stringResource(R.string.cv_rtl)),
            p.reflowDirection,
        ) { set(p.copy(reflowDirection = it)) }
    }
    Group(stringResource(R.string.cv_settings_ruler_tape)) {
        Choices(R.string.cv_set_ruler_unit, listOf("cm" to "cm", "in" to "in"), p.rulerUnit) { set(p.copy(rulerUnit = it)) }
        Toggle(R.string.cv_set_eastern_digits, p.easternDigits) { set(p.copy(easternDigits = it)) }
        Toggle(R.string.cv_set_tape_straight, p.tapeStraight) { set(p.copy(tapeStraight = it)) }
        Toggle(R.string.cv_set_laser_trail, p.laserTrail) { set(p.copy(laserTrail = it)) }
        Choices(
            R.string.cv_set_zoom_magnification,
            listOf(2f, 3f, 4f, 6f).map { it.toString() to "${it.toInt()}×" },
            p.zoomMagnification.toString(),
        ) { set(p.copy(zoomMagnification = it.toFloat())) }
        Toggle(R.string.cv_set_zoom_advance, p.zoomAutoAdvance) { set(p.copy(zoomAutoAdvance = it)) }
    }
    Group(stringResource(R.string.cv_settings_text_images)) {
        Toggle(R.string.cv_set_typing_text_box, p.typingStartsTextBox) { set(p.copy(typingStartsTextBox = it)) }
        Toggle(R.string.cv_set_markdown_shortcuts, p.markdownShortcuts) { set(p.copy(markdownShortcuts = it)) }
        Choices(
            R.string.cv_set_text_font,
            TextBoxFonts.map { (id, name) -> id to stringResource(name) },
            if (p.textFont == "inkstead") "serif" else p.textFont,
        ) { set(p.copy(textFont = it)) }
        Toggle(R.string.cv_set_keep_original, p.imageOriginal) { set(p.copy(imageOriginal = it)) }
        Toggle(R.string.cv_set_strip_location, p.stripLocation) { set(p.copy(stripLocation = it)) }
        Toggle(R.string.cv_set_lock_images, p.lockImages) { set(p.copy(lockImages = it)) }
        Toggle(R.string.cv_set_follow_links_pen, p.followLinksWithPen) { set(p.copy(followLinksWithPen = it)) }
    }
    Group(stringResource(R.string.cv_settings_structure)) {
        Toggle(R.string.cv_set_show_minimap, p.showMinimap) { set(p.copy(showMinimap = it)) }
        Toggle(R.string.cv_set_new_layer_above, p.newLayerAbove) { set(p.copy(newLayerAbove = it)) }
        Choices(R.string.cv_set_outline_levels, (1..6).map { it.toString() to it.toString() }, p.outlineLevels.toString()) { set(p.copy(outlineLevels = it.toInt())) }
    }
}

@Composable
private fun Group(title: String, content: @Composable () -> Unit) {
    val ink = LocalInkColors.current
    // Flow 8: where these settings live.
    org.inkstead.app.ui.SettingsSectionHeader(title, org.inkstead.app.ui.SettingScope.ThisDevice)
    Surface(color = ink.surfaceRaised, shape = MaterialTheme.shapes.large, modifier = Modifier.fillMaxWidth()) {
        Column { content() }
    }
}

@Composable
private fun Toggle(label: Int, value: Boolean, onChange: (Boolean) -> Unit) {
    val ink = LocalInkColors.current
    InkSwitchRow(
        title = stringResource(label),
        checked = value,
        onCheckedChange = onChange,
        modifier = Modifier.testTag("canvasSetting-$label"),
    )
    HorizontalDivider(color = ink.outline)
}

@Composable
private fun Choices(label: Int, options: List<Pair<String, String>>, selected: String, onPick: (String) -> Unit) {
    val ink = LocalInkColors.current
    Column(Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s2)) {
        Text(stringResource(label), style = MaterialTheme.typography.bodyLarge, color = ink.onSurface)
        Row(
            horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
            modifier = Modifier.padding(top = Spacing.s2).horizontalScroll(rememberScrollState()),
        ) {
            options.forEach { (value, text) -> CvChip(text, value == selected, { onPick(value) }) }
        }
    }
    HorizontalDivider(color = ink.outline, modifier = Modifier.padding(top = 2.dp))
}

/** A setting whose value opens a menu of [options] (flow 8 menu rows). */
@Composable
private fun MenuChoice(label: Int, options: List<Pair<String, String>>, selected: String, onPick: (String) -> Unit) {
    val ink = LocalInkColors.current
    var open by remember { mutableStateOf(false) }
    androidx.compose.foundation.layout.Box {
        org.inkstead.inkdesign.InkSettingsValueRow(
            title = stringResource(label),
            value = options.firstOrNull { it.first == selected }?.second ?: options.first().second,
            onClick = { open = true },
            modifier = Modifier.testTag("canvasSetting-$label"),
        )
        org.inkstead.inkdesign.InkListMenu(
            expanded = open,
            onDismiss = { open = false },
            items = options.map { (value, name) ->
                org.inkstead.inkdesign.InkMenuItem.Tick(name, value == selected) {
                    open = false
                    onPick(value)
                }
            },
        )
    }
    HorizontalDivider(color = ink.outline)
}

/** A stylus has written here before, or the system reports an input device with a stylus source. */
private fun stylusKnown(context: android.content.Context): Boolean {
    if (context.getSharedPreferences("inkstead", android.content.Context.MODE_PRIVATE).getBoolean("penSeen", false)) return true
    val input = context.getSystemService(android.hardware.input.InputManager::class.java) ?: return false
    return input.inputDeviceIds.any { id -> input.getInputDevice(id)?.supportsSource(android.view.InputDevice.SOURCE_STYLUS) == true }
}
