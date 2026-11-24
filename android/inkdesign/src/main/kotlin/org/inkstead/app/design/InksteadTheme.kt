// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.design

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ColorScheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Shapes
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.TextUnit
import org.inkstead.app.design.InkTokens.FontWeights
import org.inkstead.app.design.InkTokens.LineHeight
import org.inkstead.app.design.InkTokens.TypeSize

/** The token colors of the current theme, for the roles Material 3 has no slot for. */
val LocalInkColors = staticCompositionLocalOf { InkTokens.light }

/** E-ink mode (M9): elements change at once, and sliders report a value when the finger lifts. */
val LocalEink = staticCompositionLocalOf { false }

/**
 * Material 3 driven by the generated tokens in [InkTokens]. Light or dark follows the system;
 * e-ink mode (M9) has its own black and white theme; [contrast] is Increase contrast (flow 8).
 */
@Composable
fun InksteadTheme(
    darkTheme: Boolean = isSystemInDarkTheme(),
    eink: Boolean = false,
    contrast: Boolean = false,
    /** Settings › Appearance › Paper: the warm light theme; it has no effect in the dark theme. */
    paper: Boolean = false,
    content: @Composable () -> Unit,
) {
    val base = when {
        eink -> InkTokens.eink
        darkTheme -> InkTokens.dark
        paper -> InkTokens.paper
        else -> InkTokens.light
    }
    // E-ink is black on white already.
    val ink = if (contrast && !eink) base.withMoreContrast() else base
    MaterialTheme(
        colorScheme = ink.toColorScheme(darkTheme),
        typography = InkTypography,
        shapes = InkShapes,
    ) {
        CompositionLocalProvider(LocalInkColors provides ink, LocalEink provides eink, content = content)
    }
}

/** The Material roles from the tokens (also read by the contrast test). */
fun InkTokens.Colors.toColorScheme(dark: Boolean): ColorScheme {
    val base = if (dark) darkColorScheme() else lightColorScheme()
    return base.copy(
        primary = accent,
        onPrimary = onAccent,
        primaryContainer = accentContainer,
        onPrimaryContainer = onAccentContainer,
        inversePrimary = accentContainer,
        // Navigation bar and drawer use the secondary container for the selected item.
        secondary = accent,
        onSecondary = onAccent,
        secondaryContainer = accentContainer,
        onSecondaryContainer = onAccentContainer,
        tertiary = accent,
        onTertiary = onAccent,
        tertiaryContainer = accentContainer,
        onTertiaryContainer = onAccentContainer,
        background = surface,
        onBackground = onSurface,
        surface = surface,
        onSurface = onSurface,
        surfaceVariant = surfaceSunken,
        onSurfaceVariant = onSurfaceMuted,
        surfaceTint = surface,
        inverseSurface = onSurface,
        inverseOnSurface = surface,
        error = danger,
        onError = onDanger,
        errorContainer = dangerContainer,
        onErrorContainer = onSurface,
        outline = outlineStrong,
        outlineVariant = outline,
        scrim = scrim,
        surfaceBright = surfaceRaised,
        surfaceDim = surfaceSunken,
        surfaceContainerLowest = surfaceRaised,
        surfaceContainerLow = surfaceRaised,
        surfaceContainer = surfaceRaised,
        surfaceContainerHigh = surfaceRaised,
        surfaceContainerHighest = surfaceSunken,
    )
}

private fun style(size: TextUnit, lineHeight: TextUnit, weight: FontWeight) =
    TextStyle(fontSize = size, lineHeight = lineHeight, fontWeight = weight)

private val InkTypography = run {
    val largeTitle = style(TypeSize.largeTitle, LineHeight.largeTitle, FontWeights.largeTitle)
    val title = style(TypeSize.title, LineHeight.title, FontWeights.title)
    val headline = style(TypeSize.headline, LineHeight.headline, FontWeights.headline)
    val body = style(TypeSize.body, LineHeight.body, FontWeights.body)
    val callout = style(TypeSize.callout, LineHeight.callout, FontWeights.callout)
    val subhead = style(TypeSize.subhead, LineHeight.subhead, FontWeights.subhead)
    val footnote = style(TypeSize.footnote, LineHeight.footnote, FontWeights.footnote)
    val caption = style(TypeSize.caption, LineHeight.caption, FontWeights.caption)
    Typography(
        displayLarge = largeTitle,
        displayMedium = largeTitle,
        displaySmall = largeTitle,
        headlineLarge = largeTitle,
        headlineMedium = title,
        headlineSmall = title,
        titleLarge = title,
        titleMedium = headline,
        titleSmall = subhead.copy(fontWeight = FontWeights.headline),
        bodyLarge = body,
        bodyMedium = subhead,
        bodySmall = footnote,
        labelLarge = callout,
        labelMedium = footnote.copy(fontWeight = FontWeights.caption),
        labelSmall = caption,
    )
}

private val InkShapes = Shapes(
    extraSmall = RoundedCornerShape(InkTokens.Radius.s),
    small = RoundedCornerShape(InkTokens.Radius.s),
    medium = RoundedCornerShape(InkTokens.Radius.m),
    large = RoundedCornerShape(InkTokens.Radius.l),
    extraLarge = RoundedCornerShape(InkTokens.Radius.xl),
)
