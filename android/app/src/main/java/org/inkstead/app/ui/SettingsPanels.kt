// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import android.view.MotionEvent
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.ExperimentalComposeUiApi
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.input.pointer.pointerInteropFilter
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.DialogProperties
import org.inkstead.app.R
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkDialog
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.InkTokens.Radius
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.ink.PenPressure
import org.inkstead.app.ink.PressureCurveChoice
import kotlin.math.roundToInt

/*
 * The controls of the settings groups in flow 8: switches, segmented choices, menus, the theme
 * cards, "Restore <group> defaults", and the pages a row opens (pen test, shortcuts, licenses,
 * the lock screen preview).
 */

/** A white card that holds the rows of a section. */
@Composable
internal fun SettingsCard(modifier: Modifier = Modifier, content: @Composable () -> Unit) {
    Surface(color = LocalInkColors.current.surfaceRaised, shape = MaterialTheme.shapes.large, modifier = modifier.fillMaxWidth()) {
        Column { content() }
    }
}

/** A setting with a switch at its end; the whole row toggles it. */
@Composable
internal fun SettingSwitchRow(
    title: String,
    checked: Boolean,
    onChange: (Boolean) -> Unit,
    tag: String,
    detail: String? = null,
    scope: SettingScope? = null,
    enabled: Boolean = true,
) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .toggleable(value = checked, enabled = enabled, role = Role.Switch, onValueChange = onChange)
            .heightIn(min = Size.hitTarget)
            .padding(horizontal = Spacing.s4, vertical = Spacing.s3)
            .testTag(tag),
    ) {
        Box(Modifier.weight(1f)) {
            SettingTitle(title, detail = detail, scope = scope)
            if (!enabled) Box(Modifier.matchParentSize().background(ink.surfaceRaised.copy(alpha = 0.45f)))
        }
        Switch(
            checked = checked,
            onCheckedChange = null,
            enabled = enabled,
            colors = SwitchDefaults.colors(checkedTrackColor = ink.accent, checkedThumbColor = ink.onAccent),
            modifier = Modifier.padding(start = Spacing.s3),
        )
    }
}

/**
 * A setting with its choices side by side, as the prototype's segmented controls. Below the
 * name when the row is narrow or the text is large.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun SettingSegmentedRow(
    title: String,
    options: List<String>,
    selected: Int,
    onSelect: (Int) -> Unit,
    tag: String,
    detail: String? = null,
    scope: SettingScope? = null,
) {
    FlowRow(
        verticalArrangement = Arrangement.spacedBy(Spacing.s2),
        horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
        itemVerticalAlignment = Alignment.CenterVertically,
        modifier = Modifier.fillMaxWidth().padding(horizontal = Spacing.s4, vertical = Spacing.s3).testTag(tag),
    ) {
        SettingTitle(title, Modifier.weight(1f).widthIn(min = 160.dp), detail, scope)
        Segmented(options, selected, onSelect, tag)
    }
}

@Composable
internal fun Segmented(options: List<String>, selected: Int, onSelect: (Int) -> Unit, tag: String) {
    val ink = LocalInkColors.current
    Row(
        modifier = Modifier
            .background(ink.surfaceSunken, RoundedCornerShape(10.dp))
            .padding(3.dp)
            .selectableGroup(),
    ) {
        options.forEachIndexed { i, label ->
            val on = i == selected
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier
                    .clip(RoundedCornerShape(8.dp))
                    .background(if (on) ink.surfaceRaised else Color.Transparent)
                    .then(if (on) Modifier.border(1.dp, ink.outline, RoundedCornerShape(8.dp)) else Modifier)
                    .selectable(selected = on, role = Role.RadioButton) { onSelect(i) }
                    .heightIn(min = 40.dp)
                    .padding(horizontal = 14.dp, vertical = 6.dp)
                    .testTag("$tag-$i"),
            ) {
                Text(
                    label,
                    style = MaterialTheme.typography.labelLarge.copy(fontWeight = if (on) FontWeight.SemiBold else FontWeight.Medium),
                    color = if (on) ink.accent else ink.onSurface,
                )
            }
        }
    }
}

/** A setting whose value opens a menu of its choices. */
@Composable
internal fun SettingMenuRow(
    title: String,
    options: List<String>,
    selected: Int,
    onSelect: (Int) -> Unit,
    tag: String,
    detail: String? = null,
    scope: SettingScope? = null,
) {
    val ink = LocalInkColors.current
    var open by remember { mutableStateOf(false) }
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .clickable(role = Role.Button) { open = true }
            .semantics { stateDescription = options[selected] }
            .heightIn(min = Size.hitTarget)
            .padding(horizontal = Spacing.s4, vertical = Spacing.s3)
            .testTag(tag),
    ) {
        SettingTitle(title, Modifier.weight(1f), detail, scope)
        Box {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier
                    .padding(start = Spacing.s2)
                    .border(1.dp, ink.outline, RoundedCornerShape(8.dp))
                    .padding(start = 12.dp, end = 8.dp, top = 6.dp, bottom = 6.dp),
            ) {
                Text(options[selected], style = MaterialTheme.typography.bodyMedium, color = ink.onSurface)
                Icon(painterResource(R.drawable.ic_chevron_down), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.padding(start = 6.dp).size(16.dp))
            }
            InkDropdownMenu(expanded = open, onDismissRequest = { open = false }) {
                options.forEachIndexed { i, label ->
                    DropdownMenuItem(
                        text = { Text(label, fontWeight = if (i == selected) FontWeight.SemiBold else FontWeight.Normal) },
                        onClick = {
                            open = false
                            onSelect(i)
                        },
                        trailingIcon = if (i == selected) ({ Icon(painterResource(R.drawable.ic_check), contentDescription = null, tint = ink.accent) }) else null,
                        modifier = Modifier.testTag("$tag-$i"),
                    )
                }
            }
        }
    }
}

/**
 * "Restore <group> defaults" at the foot of a group (flow 8). It asks first: only that group's
 * settings go back, and nothing else changes.
 */
@Composable
internal fun RestoreDefaultsLink(group: SettingsGroup, onRestore: () -> Unit) {
    val ink = LocalInkColors.current
    var asking by remember { mutableStateOf(false) }
    val name = stringResource(group.title)
    if (asking) {
        InkAlertDialog(
            onDismissRequest = { asking = false },
            title = { Text(stringResource(R.string.settings_restore_ask, name)) },
            text = { Text(stringResource(R.string.settings_restore_ask_body, name)) },
            confirmButton = {
                TextButton(
                    onClick = {
                        asking = false
                        onRestore()
                    },
                    modifier = Modifier.testTag("settingsRestoreConfirm"),
                ) { Text(stringResource(R.string.settings_restore_button)) }
            },
            dismissButton = { TextButton(onClick = { asking = false }) { Text(stringResource(R.string.cancel)) } },
        )
    }
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .padding(top = Spacing.s6)
            .clip(RoundedCornerShape(8.dp))
            .clickable(role = Role.Button) { asking = true }
            .heightIn(min = Size.hitTarget)
            .padding(horizontal = Spacing.s2)
            .testTag("settingsRestore-${group.name}"),
    ) {
        Icon(painterResource(R.drawable.ic_undo), contentDescription = null, tint = ink.accent, modifier = Modifier.size(16.dp))
        Text(
            stringResource(R.string.settings_restore_defaults, name),
            style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.SemiBold),
            color = ink.accent,
            modifier = Modifier.padding(start = 6.dp),
        )
    }
}

/** A short line under a card, with an info icon. */
@Composable
internal fun SettingsFootnote(text: String, icon: Int = R.drawable.ic_info) {
    val ink = LocalInkColors.current
    Row(Modifier.padding(horizontal = Spacing.s2, vertical = Spacing.s2)) {
        Icon(painterResource(icon), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.padding(top = 2.dp, end = 6.dp).size(14.dp))
        Text(text, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
    }
}

/** Settings › Appearance › Theme: a card per theme with a small page in its colors (flow 8). */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun ThemeCards(selected: ThemeChoice, onPick: (ThemeChoice) -> Unit) {
    val ink = LocalInkColors.current
    FlowRow(
        horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
        verticalArrangement = Arrangement.spacedBy(Spacing.s3),
        modifier = Modifier.fillMaxWidth().padding(Spacing.s3).selectableGroup(),
    ) {
        listOf(
            ThemeChoice.Light to R.string.theme_light,
            ThemeChoice.Paper to R.string.theme_paper,
            ThemeChoice.Dark to R.string.theme_dark,
            ThemeChoice.System to R.string.theme_system,
        ).forEach { (choice, label) ->
            val on = choice == selected
            val name = stringResource(label)
            Column(
                modifier = Modifier
                    .width(112.dp)
                    .clip(RoundedCornerShape(10.dp))
                    .selectable(selected = on, role = Role.RadioButton) { onPick(choice) }
                    .padding(4.dp)
                    .testTag("theme-${choice.name}"),
            ) {
                ThemePreview(
                    choice,
                    Modifier
                        .fillMaxWidth()
                        .height(68.dp)
                        .border(if (on) 2.dp else 1.dp, if (on) ink.accent else ink.outline, RoundedCornerShape(10.dp))
                        .clip(RoundedCornerShape(10.dp)),
                )
                Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(top = 6.dp)) {
                    Text(
                        name,
                        style = MaterialTheme.typography.bodyMedium.copy(fontWeight = if (on) FontWeight.SemiBold else FontWeight.Normal),
                        color = if (on) ink.accent else ink.onSurface,
                        modifier = Modifier.weight(1f),
                    )
                    if (on) {
                        Icon(
                            painterResource(R.drawable.ic_check),
                            contentDescription = null,
                            tint = ink.onAccent,
                            modifier = Modifier.size(18.dp).background(ink.accent, CircleShape).padding(3.dp),
                        )
                    }
                }
            }
        }
    }
}

/** A page with a few written lines, in the colors of [choice]; Match system shows both halves. */
@Composable
private fun ThemePreview(choice: ThemeChoice, modifier: Modifier) {
    val light = InkTokens.light
    val dark = InkTokens.dark
    Canvas(modifier.semantics { contentDescription = "" }) {
        fun page(colors: InkTokens.Colors, ink: Color) {
            drawRect(colors.surfaceRaised)
            val left = size.width * 0.12f
            val stroke = 2.dp.toPx()
            listOf(0.30f, 0.48f, 0.66f).forEachIndexed { i, y ->
                val end = size.width * (if (i == 2) 0.55f else 0.85f)
                drawLine(colors.templateLine, Offset(left, size.height * y + 6.dp.toPx()), Offset(size.width * 0.88f, size.height * y + 6.dp.toPx()), 1.dp.toPx())
                drawLine(ink, Offset(left, size.height * y), Offset(end, size.height * y), stroke, StrokeCap.Round)
            }
            drawLine(colors.accent, Offset(left, size.height * 0.84f), Offset(size.width * 0.4f, size.height * 0.84f), stroke, StrokeCap.Round)
        }
        when (choice) {
            ThemeChoice.Light -> page(light, light.onSurface)
            ThemeChoice.Paper -> page(InkTokens.paper, InkTokens.paper.onSurface)
            ThemeChoice.Dark -> page(dark, dark.onSurface)
            ThemeChoice.System -> {
                page(light, light.onSurface)
                val path = androidx.compose.ui.graphics.Path().apply {
                    moveTo(size.width * 0.62f, 0f)
                    lineTo(size.width, 0f)
                    lineTo(size.width, size.height)
                    lineTo(size.width * 0.38f, size.height)
                    close()
                }
                clipPath(path) { page(dark, dark.onSurface) }
            }
        }
    }
}

/**
 * Settings › Pen and handwriting › Check your pen: a page to write on that shows the pressure and
 * the tilt as they come from the pen, so you can see whether the system reports them.
 */
@OptIn(ExperimentalComposeUiApi::class)
@Composable
internal fun PenTestDialog(onDismiss: () -> Unit) {
    val ink = LocalInkColors.current
    val density = LocalDensity.current.density
    // Each segment: from, to, width in px.
    val segments = remember { mutableStateListOf<Triple<Offset, Offset, Float>>() }
    var last by remember { mutableStateOf<Offset?>(null) }
    var pressure by remember { mutableStateOf<Float?>(null) }
    var tilt by remember { mutableStateOf<Float?>(null) }
    var pen by remember { mutableStateOf<Boolean?>(null) }
    InkDialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Surface(
            color = ink.surfaceRaised,
            shape = MaterialTheme.shapes.extraLarge,
            modifier = Modifier.widthIn(max = 720.dp).fillMaxWidth(0.94f).padding(vertical = Spacing.s6).testTag("penTest"),
        ) {
            Column(Modifier.padding(Spacing.s6)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        stringResource(R.string.pen_test_title),
                        style = MaterialTheme.typography.titleLarge.copy(fontWeight = FontWeight.Bold),
                        color = ink.onSurface,
                        modifier = Modifier.weight(1f).semantics { heading() },
                    )
                    TextButton(onClick = { segments.clear(); pressure = null; tilt = null }, modifier = Modifier.testTag("penTestClear")) {
                        Text(stringResource(R.string.pen_test_clear))
                    }
                    TextButton(onClick = onDismiss, modifier = Modifier.testTag("penTestDone")) { Text(stringResource(R.string.done)) }
                }
                Text(stringResource(R.string.pen_test_hint), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
                val area = stringResource(R.string.pen_test_area)
                Box(
                    Modifier
                        .padding(vertical = Spacing.s4)
                        .fillMaxWidth()
                        .height(280.dp)
                        .clip(RoundedCornerShape(12.dp))
                        .background(ink.page)
                        .border(1.dp, ink.outline, RoundedCornerShape(12.dp))
                        .semantics { contentDescription = area }
                        .pointerInteropFilter { e ->
                            val type = e.getToolType(0)
                            val isPen = type == MotionEvent.TOOL_TYPE_STYLUS || type == MotionEvent.TOOL_TYPE_ERASER
                            pen = isPen
                            val p = e.pressure.coerceIn(0f, 1f)
                            pressure = p
                            tilt = if (isPen) Math.toDegrees(e.getAxisValue(MotionEvent.AXIS_TILT).toDouble()).toFloat() else null
                            val at = Offset(e.x, e.y)
                            when (e.actionMasked) {
                                MotionEvent.ACTION_DOWN -> last = at
                                MotionEvent.ACTION_MOVE -> {
                                    // The line follows this device's pressure curve, as new strokes do.
                                    val q = if (isPen) PenPressure.map(p) else p
                                    last?.let { segments += Triple(it, at, (1f + 5f * q) * density) }
                                    last = at
                                }
                                else -> last = null
                            }
                            true
                        },
                ) {
                    if (segments.isEmpty()) {
                        Text(area, style = MaterialTheme.typography.bodyLarge, color = ink.onSurfaceMuted, modifier = Modifier.align(Alignment.Center))
                    }
                    Canvas(Modifier.fillMaxSize()) {
                        segments.forEach { (a, b, w) -> drawLine(Color(0xFF1A1A1A), a, b, w, StrokeCap.Round) }
                    }
                }
                Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s6)) {
                    Meter(
                        stringResource(R.string.pen_test_pressure),
                        pressure?.let { if (pen == true || it in 0.01f..0.99f) "${(it * 100).roundToInt()} %" else stringResource(R.string.pen_test_none) } ?: "–",
                    )
                    Meter(stringResource(R.string.pen_test_tilt), tilt?.let { "${it.roundToInt()}°" } ?: "–")
                    Meter(
                        stringResource(R.string.pen_test_tool),
                        when (pen) {
                            true -> stringResource(R.string.pen_test_tool_pen)
                            false -> stringResource(R.string.pen_test_tool_finger)
                            null -> "–"
                        },
                    )
                }
            }
        }
    }
}

@Composable
private fun Meter(label: String, value: String) {
    val ink = LocalInkColors.current
    Column(Modifier.semantics(mergeDescendants = true) {}) {
        Text(label, style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted)
        Text(value, style = MaterialTheme.typography.titleMedium, color = ink.onSurface)
    }
}

/** One keyboard shortcut of the app: where it works, its keys and what it does. */
internal data class Shortcut(val place: Int, val keys: String, val action: Int)

/** The shortcuts the library and the editors handle (InksteadApp, NotebookEditor, MarkdownEditorScreen). */
internal val SHORTCUTS = listOf(
    Shortcut(R.string.shortcuts_library, "Ctrl O", R.string.shortcut_quick_open),
    Shortcut(R.string.shortcuts_library, "Ctrl F", R.string.shortcut_search),
    Shortcut(R.string.shortcuts_library, "Ctrl N", R.string.shortcut_new_note),
    Shortcut(R.string.shortcuts_library, "Ctrl ,", R.string.shortcut_settings),
    Shortcut(R.string.shortcuts_notebook, "Ctrl Z", R.string.shortcut_undo),
    Shortcut(R.string.shortcuts_notebook, "Ctrl Shift Z", R.string.shortcut_redo),
    Shortcut(R.string.shortcuts_notebook, "Ctrl Y", R.string.shortcut_redo),
    Shortcut(R.string.shortcuts_notebook, "Ctrl C", R.string.shortcut_copy),
    Shortcut(R.string.shortcuts_notebook, "Ctrl X", R.string.shortcut_cut),
    Shortcut(R.string.shortcuts_notebook, "Ctrl V", R.string.shortcut_paste),
    Shortcut(R.string.shortcuts_notebook, "Ctrl Shift F", R.string.shortcut_focus),
    Shortcut(R.string.shortcuts_note, "Ctrl Z", R.string.shortcut_undo),
    Shortcut(R.string.shortcuts_note, "Ctrl Shift Z", R.string.shortcut_redo),
    Shortcut(R.string.shortcuts_note, "Ctrl B", R.string.shortcut_bold),
    Shortcut(R.string.shortcuts_note, "Ctrl I", R.string.shortcut_italic),
    Shortcut(R.string.shortcuts_note, "Ctrl K", R.string.shortcut_link),
    Shortcut(R.string.shortcuts_note, "Ctrl L", R.string.shortcut_wikilink),
    Shortcut(R.string.shortcuts_note, "Ctrl E", R.string.shortcut_reading),
)

/** Settings › Gestures and keyboard › Keyboard shortcuts. */
@Composable
internal fun ShortcutsDialog(onDismiss: () -> Unit) {
    val ink = LocalInkColors.current
    InkAlertDialog(
        onDismissRequest = onDismiss,
        confirmButton = { TextButton(onClick = onDismiss, modifier = Modifier.testTag("shortcutsDone")) { Text(stringResource(R.string.done)) } },
        title = { Text(stringResource(R.string.settings_keyboard_shortcuts)) },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState()).testTag("shortcuts")) {
                SHORTCUTS.groupBy { it.place }.forEach { (place, list) ->
                    Text(
                        stringResource(place),
                        style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.SemiBold),
                        color = ink.onSurfaceMuted,
                        modifier = Modifier.padding(top = Spacing.s3, bottom = Spacing.s1).semantics { heading() },
                    )
                    list.forEach { s ->
                        Row(Modifier.fillMaxWidth().padding(vertical = 4.dp).semantics(mergeDescendants = true) {}) {
                            Text(stringResource(s.action), style = MaterialTheme.typography.bodyMedium, color = ink.onSurface, modifier = Modifier.weight(1f))
                            // Keys read left to right in every language.
                            Text(
                                "⁦${s.keys}⁩",
                                style = MaterialTheme.typography.labelLarge,
                                color = ink.onSurface,
                                modifier = Modifier.background(ink.surfaceSunken, RoundedCornerShape(6.dp)).padding(horizontal = 8.dp, vertical = 2.dp),
                            )
                        }
                    }
                }
            }
        },
    )
}

/** One library or font the app ships, with its license. */
internal data class ThirdParty(val name: String, val license: String)

/**
 * What the Android app ships besides its own code, from the version catalog
 * (android/gradle/libs.versions.toml) and design/fonts. ML Kit is left out of the F-Droid build.
 */
internal fun thirdParties(withMlKit: Boolean): List<ThirdParty> = listOfNotNull(
    ThirdParty("AndroidX Activity, AppCompat, Fragment, Lifecycle", "Apache-2.0"),
    ThirdParty("AndroidX Biometric, Browser, WebKit", "Apache-2.0"),
    ThirdParty("AndroidX Camera", "Apache-2.0"),
    ThirdParty("AndroidX Glance, WorkManager, ProfileInstaller", "Apache-2.0"),
    ThirdParty("AndroidX Graphics", "Apache-2.0"),
    ThirdParty("AndroidX Media3", "Apache-2.0"),
    ThirdParty("Jetpack Compose, Material 3", "Apache-2.0"),
    ThirdParty("Kotlin standard library, kotlinx.coroutines", "Apache-2.0"),
    ThirdParty("Java desugaring library", "GPL-2.0-with-classpath-exception"),
    ThirdParty("JNA", "Apache-2.0 OR LGPL-2.1-or-later"),
    ThirdParty("Readium Kotlin Toolkit", "BSD-3-Clause"),
    ThirdParty("Reorderable", "Apache-2.0"),
    ThirdParty("ZXing", "Apache-2.0"),
    if (withMlKit) ThirdParty("Google ML Kit Digital Ink Recognition", "ML Kit Terms of Service") else null,
    ThirdParty("Literata (font)", "OFL-1.1"),
    ThirdParty("Markazi Text (font)", "OFL-1.1"),
    ThirdParty("Caveat (font)", "OFL-1.1"),
    // The six pairing words (SYN-06), kept in the core.
    ThirdParty("EFF short word list", "CC-BY-3.0-US"),
)

/**
 * Settings › About Inkstead › Licenses: what the Android app ships, then the core's Rust crates
 * (flow 8), from the list tools/licenses/write-licenses.py made from core/Cargo.lock.
 */
@Composable
internal fun LicensesDialog(parties: List<ThirdParty>, crates: List<ThirdParty>, onDismiss: () -> Unit) {
    val ink = LocalInkColors.current
    InkAlertDialog(
        onDismissRequest = onDismiss,
        confirmButton = { TextButton(onClick = onDismiss, modifier = Modifier.testTag("licensesDone")) { Text(stringResource(R.string.done)) } },
        title = { Text(stringResource(R.string.about_licenses)) },
        text = {
            androidx.compose.foundation.lazy.LazyColumn(Modifier.heightIn(max = 520.dp).testTag("licenses")) {
                item { Text(stringResource(R.string.about_licenses_detail), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted) }
                items(parties.size) { i -> LicenseRow(parties[i], divider = i > 0) }
                if (crates.isNotEmpty()) {
                    item {
                        Text(
                            androidx.compose.ui.res.pluralStringResource(R.plurals.about_licenses_core, crates.size, crates.size),
                            style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.SemiBold),
                            color = ink.onSurfaceMuted,
                            modifier = Modifier.padding(top = Spacing.s4, bottom = Spacing.s1).semantics { heading() }.testTag("licensesCore"),
                        )
                    }
                    items(crates.size) { i -> LicenseRow(crates[i], divider = i > 0) }
                }
            }
        },
    )
}

@Composable
private fun LicenseRow(p: ThirdParty, divider: Boolean) {
    val ink = LocalInkColors.current
    if (divider) HorizontalDivider(color = ink.outline)
    Column(Modifier.fillMaxWidth().padding(vertical = Spacing.s2).semantics(mergeDescendants = true) {}) {
        Text("⁨${p.name}⁩", style = MaterialTheme.typography.bodyMedium, color = ink.onSurface)
        Text("⁦${p.license}⁩", style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
    }
}

/** Settings › Privacy › Preview lock screen: the lock screen as others see it, until a tap. */
@Composable
internal fun LockPreview(onDismiss: () -> Unit) {
    val ink = LocalInkColors.current
    InkDialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false),
    ) {
        Box(Modifier.fillMaxSize().testTag("lockPreview")) {
            org.inkstead.app.encryption.AppLockScreen(onUnlock = onDismiss)
            Text(
                stringResource(R.string.privacy_preview_back),
                style = MaterialTheme.typography.labelLarge,
                color = ink.onAccent,
                modifier = Modifier
                    .align(Alignment.TopCenter)
                    .padding(top = Spacing.s8)
                    .clip(CircleShape)
                    .background(ink.accent)
                    .clickable(role = Role.Button, onClick = onDismiss)
                    .heightIn(min = Size.hitTarget)
                    .padding(horizontal = Spacing.s4, vertical = Spacing.s3)
                    .testTag("lockPreviewBack"),
            )
        }
    }
}

/** Pluralized count helpers for row values. */
@Composable
internal fun shortcutsCount(): String = pluralStringResource(R.plurals.shortcuts_count, SHORTCUTS.size, SHORTCUTS.size)

@Composable
internal fun licensesCount(n: Int): String = pluralStringResource(R.plurals.licenses_count, n, n)

/** An outlined button at the end of a row, as "Switch library…" and "Preview lock screen". */
@Composable
internal fun RowButton(label: String, onClick: () -> Unit, tag: String) {
    OutlinedButton(onClick = onClick, modifier = Modifier.heightIn(min = Size.hitTarget).testTag(tag)) {
        Text(label, style = MaterialTheme.typography.labelLarge, color = LocalInkColors.current.onSurface)
    }
}

/** The card title of a pressure curve. */
internal fun pressureCurveTitle(c: PressureCurveChoice): Int = when (c) {
    PressureCurveChoice.Light -> R.string.pressure_light
    PressureCurveChoice.Default -> R.string.pressure_default
    PressureCurveChoice.Firm -> R.string.pressure_firm
}

private fun pressureCurveDetail(c: PressureCurveChoice): Int = when (c) {
    PressureCurveChoice.Light -> R.string.pressure_light_detail
    PressureCurveChoice.Default -> R.string.pressure_default_detail
    PressureCurveChoice.Firm -> R.string.pressure_firm_detail
}

/**
 * Settings › Pen and handwriting › Pressure (PEN-03, flow 8): three cards with the curve drawn on
 * each, as in the prototype. The graph reads left to right in every language. A custom curve
 * (none of the three) leaves every card unselected.
 */
@Composable
internal fun PressureCurveCards(selected: PressureCurveChoice?, onPick: (PressureCurveChoice) -> Unit) {
    val ink = LocalInkColors.current
    val direction = LocalLayoutDirection.current
    Column(Modifier.padding(Spacing.s3)) {
        CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) {
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s3), modifier = Modifier.fillMaxWidth().selectableGroup()) {
                PressureCurveChoice.entries.forEach { c ->
                    CompositionLocalProvider(LocalLayoutDirection provides direction) {
                        val on = c == selected
                        val shape = RoundedCornerShape(Radius.m)
                        val detail = stringResource(pressureCurveDetail(c))
                        Column(
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.spacedBy(Spacing.s2),
                            modifier = Modifier
                                .weight(1f)
                                .clip(shape)
                                .background(if (on) ink.accentContainer else ink.surface)
                                .border(if (on) 2.dp else 1.dp, if (on) ink.accent else ink.outline, shape)
                                .selectable(selected = on, role = Role.RadioButton) { onPick(c) }
                                .semantics { stateDescription = detail }
                                .padding(Spacing.s3)
                                .testTag("pressure-${c.stored}"),
                        ) {
                            val table = remember(c) { PenPressure.table(c.stored) }
                            val line = if (on) ink.accent else ink.onSurfaceMuted
                            val axis = ink.outline
                            Canvas(Modifier.size(width = 64.dp, height = 60.dp)) {
                                val inset = 6.dp.toPx()
                                val w = size.width - 2 * inset
                                val h = size.height - 2 * inset
                                drawLine(axis, Offset(inset, inset), Offset(inset, inset + h), 1.2.dp.toPx())
                                drawLine(axis, Offset(inset, inset + h), Offset(inset + w, inset + h), 1.2.dp.toPx())
                                val path = Path()
                                table.forEachIndexed { i, v ->
                                    val x = inset + w * i / (table.size - 1)
                                    val y = inset + h * (1f - v)
                                    if (i == 0) path.moveTo(x, y) else path.lineTo(x, y)
                                }
                                drawPath(path, line, style = Stroke(width = 2.4.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
                            }
                            Text(
                                stringResource(pressureCurveTitle(c)),
                                style = MaterialTheme.typography.bodyMedium.copy(fontWeight = if (on) FontWeight.SemiBold else FontWeight.Medium),
                                color = if (on) ink.onAccentContainer else ink.onSurface,
                            )
                        }
                    }
                }
            }
        }
        Text(
            stringResource(R.string.settings_pressure_footer),
            style = MaterialTheme.typography.bodySmall,
            color = ink.onSurfaceMuted,
            modifier = Modifier.padding(start = Spacing.s1, top = Spacing.s2),
        )
    }
}

/**
 * Settings › Pen and handwriting › Writing hand (UI-06, flow 11): a card per hand, left on the
 * left in every language, and "Not set, so right" until one is picked.
 */
@Composable
internal fun WritingHandCards(selected: WritingHand?, onPick: (WritingHand) -> Unit) {
    val ink = LocalInkColors.current
    val direction = LocalLayoutDirection.current
    Column(Modifier.padding(Spacing.s3)) {
        CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) {
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s3), modifier = Modifier.fillMaxWidth().selectableGroup()) {
                WritingHand.entries.forEach { hand ->
                    CompositionLocalProvider(LocalLayoutDirection provides direction) {
                        val on = hand == selected
                        val shape = RoundedCornerShape(Radius.m)
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
                            modifier = Modifier
                                .weight(1f)
                                .heightIn(min = 72.dp)
                                .clip(shape)
                                .background(if (on) ink.accentContainer else ink.surface)
                                .border(if (on) 2.dp else 1.dp, if (on) ink.accent else ink.outline, shape)
                                .selectable(selected = on, role = Role.RadioButton) { onPick(hand) }
                                .padding(Spacing.s2)
                                .testTag("writingHand-${hand.name}"),
                        ) {
                            HandPicture(hand, Modifier.size(48.dp))
                            Column(Modifier.weight(1f)) {
                                Text(
                                    stringResource(if (hand == WritingHand.Left) R.string.hand_left else R.string.hand_right),
                                    style = MaterialTheme.typography.bodyLarge.copy(fontWeight = FontWeight.SemiBold),
                                    color = if (on) ink.onAccentContainer else ink.onSurface,
                                )
                                Text(
                                    stringResource(if (hand == WritingHand.Left) R.string.settings_hand_left_detail else R.string.settings_hand_right_detail),
                                    style = MaterialTheme.typography.bodySmall,
                                    color = if (on) ink.onAccentContainer else ink.onSurfaceMuted,
                                )
                            }
                        }
                    }
                }
            }
        }
        if (selected == null) {
            Text(
                stringResource(R.string.settings_hand_not_set),
                style = MaterialTheme.typography.bodySmall,
                color = ink.onSurfaceMuted,
                modifier = Modifier.padding(start = Spacing.s1, top = Spacing.s2).testTag("writingHandNotSet"),
            )
        }
    }
}
