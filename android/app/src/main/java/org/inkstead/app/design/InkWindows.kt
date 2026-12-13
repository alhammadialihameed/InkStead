// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.design

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.MenuDefaults
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.SheetState
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties

/*
 * Sheets, dialogs and menus (M9). Each one is a window of its own on Android, so the eye comfort
 * tint on the activity's window does not reach them. These wrappers are the one place that gives
 * them the token colors and lays the same tint over them; the app calls these instead of the
 * Material and Compose ones (WindowTintTest checks that).
 */

/** The eye comfort tint of the moment, transparent when off. MainActivity provides it. */
val LocalWindowTint = compositionLocalOf { Color.Transparent }

/** True while the app lock covers MainActivity (UI-26). Sheets, dialogs and menus stay closed while true. */
val LocalAppLocked = compositionLocalOf { false }

/** The colors every sheet, dialog and menu uses; internal for the contrast test. */
internal data class SheetColors(
    val container: Color,
    val content: Color,
    val muted: Color,
    val scrim: Color,
    /** An edge in e-ink mode, where there are no shadows; null elsewhere. */
    val border: Color?,
)

internal fun InkTokens.Colors.sheetColors(eink: Boolean) = SheetColors(
    container = surfaceRaised,
    content = onSurface,
    muted = onSurfaceMuted,
    scrim = scrim,
    border = if (eink) outlineStrong else null,
)

/**
 * The surface of a Lumen sheet that holds cards: grouped grey in the light theme, the raised grey in the dark
 * theme. The dark grouped surface is almost black, so the sheet would disappear against the dimmed page.
 */
internal val InkTokens.Colors.sheetSurface: Color
    get() = if (surface.luminance() < 0.5f) surfaceRaised else surfaceGrouped

/** [color] as it shows under [tint] (normal blending); internal for the contrast test. */
internal fun tinted(color: Color, tint: Color): Color = tint.compositeOver(color)

@Composable
private fun currentSheetColors(): SheetColors {
    val ink = LocalInkColors.current
    return ink.sheetColors(eink = ink === InkTokens.eink)
}

/**
 * Lays [LocalWindowTint] over what this element draws, and only there: rounded corners, shadows'
 * margins and the transparent parts of a window stay as they are, so nothing is tinted twice.
 * With [whole] the tint covers the element's bounds instead, for an element whose background its
 * parent draws (and clips).
 */
@Composable
fun Modifier.comfortTint(whole: Boolean = false): Modifier {
    val tint = LocalWindowTint.current
    if (tint.alpha <= 0f) return this
    if (whole) return drawWithContent {
        drawContent()
        drawRect(tint)
    }
    return this
        .graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }
        .drawWithContent {
            drawContent()
            drawRect(tint, blendMode = BlendMode.SrcAtop)
        }
}

/**
 * Settings › Appearance › Text size (flow 8), in percent: MainActivity provides it and scales the
 * app's density with it. A dialog or sheet is a window of its own whose density is the system's
 * again, so the windows below scale their content with [InWindowTextScale].
 */
val LocalTextScale = androidx.compose.runtime.staticCompositionLocalOf { 100 }

/** The app's text size inside a dialog or sheet window (see [LocalTextScale]). */
@Composable
fun InWindowTextScale(content: @Composable () -> Unit) {
    val percent = LocalTextScale.current
    if (percent == 100) {
        content()
        return
    }
    val density = androidx.compose.ui.platform.LocalDensity.current
    val scaled = androidx.compose.runtime.remember(density, percent) {
        androidx.compose.ui.unit.Density(density.density, org.inkstead.app.ui.TextScale.fontScale(density.fontScale, percent))
    }
    androidx.compose.runtime.CompositionLocalProvider(androidx.compose.ui.platform.LocalDensity provides scaled, content = content)
}

/** Material's AlertDialog with the token colors and the eye comfort tint. */
@Composable
fun InkAlertDialog(
    onDismissRequest: () -> Unit,
    confirmButton: @Composable () -> Unit,
    modifier: Modifier = Modifier,
    dismissButton: (@Composable () -> Unit)? = null,
    icon: (@Composable () -> Unit)? = null,
    title: (@Composable () -> Unit)? = null,
    text: (@Composable () -> Unit)? = null,
    properties: DialogProperties = DialogProperties(),
) {
    if (LocalAppLocked.current) return
    val colors = currentSheetColors()
    AlertDialog( // ink-native: dialog.json names Material 3 AlertDialog as Android's step; the app's one wrapper
        onDismissRequest = onDismissRequest,
        confirmButton = { InWindowTextScale(confirmButton) },
        modifier = modifier.comfortTint(),
        dismissButton = dismissButton?.let { b -> { InWindowTextScale(b) } },
        icon = icon,
        title = title?.let { t -> { InWindowTextScale(t) } },
        text = text?.let { t -> { InWindowTextScale(t) } },
        shape = MaterialTheme.shapes.extraLarge,
        containerColor = colors.container,
        iconContentColor = colors.content,
        titleContentColor = colors.content,
        textContentColor = colors.muted,
        // A tonal elevation would mix `surfaceTint` into the container.
        tonalElevation = 0.dp,
        properties = properties,
    )
}

/** A Compose Dialog whose content gets the eye comfort tint. The content draws its own surface. */
@Composable
fun InkDialog(
    onDismissRequest: () -> Unit,
    properties: DialogProperties = DialogProperties(),
    allowWhileLocked: Boolean = false,
    content: @Composable () -> Unit,
) {
    if (!allowWhileLocked && LocalAppLocked.current) return
    Dialog(onDismissRequest = onDismissRequest, properties = properties) {
        Box(Modifier.comfortTint()) { InWindowTextScale(content) }
    }
}

/** Material's ModalBottomSheet with the token colors, the token scrim and the eye comfort tint. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun InkBottomSheet(
    onDismissRequest: () -> Unit,
    modifier: Modifier = Modifier,
    sheetState: SheetState = rememberModalBottomSheetState(),
    containerColor: Color? = null,
    /** The Lumen boards' handle: its title starts 32 dp below the sheet's top edge instead of 48. */
    tightHandle: Boolean = false,
    content: @Composable ColumnScope.() -> Unit,
) {
    if (LocalAppLocked.current) return
    val colors = currentSheetColors()
    ModalBottomSheet(
        onDismissRequest = onDismissRequest,
        modifier = modifier.comfortTint(),
        sheetState = sheetState,
        containerColor = containerColor ?: colors.container,
        contentColor = colors.content,
        tonalElevation = 0.dp,
        scrimColor = colors.scrim,
        // Material's handle sits in a long-press tooltip node without a name, which TalkBack reads as
        // an unlabelled control (#277). The sheet draws its own handle; the sheet still drags down,
        // and Back, Done and the scrim ("Close sheet") close it.
        dragHandle = null,
    ) {
        val column = this
        SheetHandle(if (tightHandle) 32.dp else 48.dp)
        InWindowTextScale { column.content() }
    }
}

/** A sheet's grab handle: the 32 × 4 dp pill Material draws, as decoration only (the sheet itself drags). */
@Composable
private fun SheetHandle(height: androidx.compose.ui.unit.Dp) {
    Box(
        contentAlignment = androidx.compose.ui.Alignment.Center,
        modifier = Modifier
            .fillMaxWidth()
            .height(height)
            .clearAndSetSemantics {},
    ) {
        Box(
            Modifier
                .size(width = 32.dp, height = 4.dp)
                .background(org.inkstead.inkdesign.SheetTokens.grabber(LocalInkColors.current), RoundedCornerShape(2.dp)),
        )
    }
}

/** Material's DropdownMenu with the token colors, the eye comfort tint and, in e-ink mode, an edge instead of a shadow. */
@Composable
fun InkDropdownMenu(
    expanded: Boolean,
    onDismissRequest: () -> Unit,
    modifier: Modifier = Modifier,
    content: @Composable ColumnScope.() -> Unit,
) {
    if (LocalAppLocked.current) return
    val colors = currentSheetColors()
    DropdownMenu( // ink-native: list-menu.json names Material 3 DropdownMenu as Android's step; the app's one wrapper
        expanded = expanded,
        onDismissRequest = onDismissRequest,
        // The modifier goes to the menu's column, which fills the menu's surface.
        modifier = modifier.comfortTint(whole = true),
        containerColor = colors.container,
        tonalElevation = 0.dp,
        shadowElevation = if (colors.border != null) 0.dp else MenuDefaults.ShadowElevation,
        border = colors.border?.let { BorderStroke(1.dp, it) },
        content = content,
    )
}
