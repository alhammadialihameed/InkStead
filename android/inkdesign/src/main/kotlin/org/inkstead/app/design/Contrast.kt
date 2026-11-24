// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.design

import androidx.compose.ui.graphics.lerp

/**
 * Settings › Accessibility › Increase contrast (flow 8): the same theme with the dividers and
 * borders as strong as the outlines of controls, muted text closer to the main text and darker
 * template lines. Ink colors and the page stay as they are.
 */
fun InkTokens.Colors.withMoreContrast(): InkTokens.Colors = InkTokens.Colors(
    surface = surface,
    surfaceRaised = surfaceRaised,
    surfaceSunken = surfaceSunken,
    outline = outlineStrong,
    outlineStrong = lerp(outlineStrong, onSurface, 0.5f),
    onSurface = onSurface,
    onSurfaceMuted = lerp(onSurfaceMuted, onSurface, 0.5f),
    // Disabled text and parts stay apart from muted text, a little closer to the main text.
    onSurfaceDisabled = lerp(onSurfaceDisabled, onSurface, 0.25f),
    accent = accent,
    onAccent = onAccent,
    accentContainer = accentContainer,
    onAccentContainer = onAccentContainer,
    danger = danger,
    onDanger = onDanger,
    dangerContainer = dangerContainer,
    warning = warning,
    warningContainer = warningContainer,
    success = success,
    successContainer = successContainer,
    focusRing = focusRing,
    page = page,
    pageTinted = pageTinted,
    templateLine = lerp(templateLine, outlineStrong, 0.5f),
    templateLineTinted = lerp(templateLineTinted, outlineStrong, 0.5f),
    pageEdgeTinted = pageEdgeTinted,
    inkDisplayCap = inkDisplayCap,
    lasso = lasso,
    scrim = scrim,
)
