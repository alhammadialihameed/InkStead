// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.design

import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.lerp

/**
 * Settings › Accessibility › Increase contrast (flow 8): the same theme with the dividers and
 * borders as strong as the outlines of controls, muted text closer to the main text and darker
 * template lines. Ink colors and the page stay as they are.
 */
fun InkTokens.Colors.withMoreContrast(): InkTokens.Colors = InkTokens.Colors(
    surface = surface,
    surfaceGrouped = surfaceGrouped,
    surfaceRaised = surfaceRaised,
    surfaceSunken = surfaceSunken,
    outline = outlineStrong,
    outlineStrong = lerp(outlineStrong, onSurface, 0.5f),
    onSurface = onSurface,
    onSurfaceMuted = lerp(onSurfaceMuted, onSurface, 0.5f),
    onSurfaceDisabled = lerp(onSurfaceDisabled, onSurface, 0.25f),
    accent = accent,
    onAccent = onAccent,
    accentContainer = accentContainer,
    onAccentContainer = onAccentContainer,
    accentFill = accentFill,
    onAccentFill = onAccentFill,
    tint = tint,
    tintSoft = tintSoft,
    tintRing = tintRing,
    accentInverse = accentInverse,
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
    // Live math answers keep their theme blue (answer-ink is already 7:1 in the high-contrast and e-ink themes).
    answerInk = answerInk,
    // Increase contrast hides the Lumen glow, as the high-contrast themes do.
    glow = Color.Transparent,
    ai = ai,
    aiContainer = aiContainer,
)

/**
 * The mark or words on a color that isn't a theme pair (a swatch, a folder color, a collaborator's color): the ink
 * palette's black or the light theme's page white, whichever contrasts more. A light color (yellow, light green)
 * gets black, a deep one white; the same rule as HarmonyOS's onSwatch.
 */
fun onSwatch(color: Color): Color {
    val dark = InkTokens.Ink.inkBlack
    val light = InkTokens.Theme.LIGHT.colors.page
    return if (contrastRatio(color, dark) >= contrastRatio(color, light)) dark else light
}

/** WCAG contrast ratio between two colors, 1 to 21. */
fun contrastRatio(a: Color, b: Color): Float {
    val (hi, lo) = listOf(a.luminance(), b.luminance()).sortedDescending()
    return (hi + 0.05f) / (lo + 0.05f)
}
