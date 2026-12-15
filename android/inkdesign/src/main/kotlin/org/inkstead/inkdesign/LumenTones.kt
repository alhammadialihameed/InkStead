// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.ui.graphics.Color
import org.inkstead.app.design.InkTokens

/** The boards' secondary and tertiary pairs. Custom contrast and e-ink use the active palette. */
object LumenTones {
    fun tabletPenScrim(ink: InkTokens.Colors): Color = when (ink) {
        InkTokens.light -> Color.Black.copy(alpha = 0.32f)
        else -> ink.scrim
    }

    fun searchSurface(ink: InkTokens.Colors): Color = when (ink) {
        InkTokens.light -> Color(0xFFE8E8F1)
        InkTokens.dark -> Color(0xFF282A31)
        InkTokens.paper -> Color(0xFFECE5D4)
        else -> ink.surfaceSunken
    }

    fun secondary(ink: InkTokens.Colors): Color = when (ink) {
        InkTokens.light -> Color(0xFFE2E5F5)
        InkTokens.dark -> Color(0xFF2D3146)
        InkTokens.paper -> Color(0xFFECE4D3)
        else -> ink.surfaceSunken
    }

    fun onSecondary(ink: InkTokens.Colors): Color = when (ink) {
        InkTokens.light -> Color(0xFF1A2140)
        InkTokens.dark -> Color(0xFFDDE1F5)
        InkTokens.paper -> Color(0xFF2B2418)
        else -> ink.onSurface
    }

    fun tertiary(ink: InkTokens.Colors): Color = when (ink) {
        InkTokens.light -> Color(0xFFEAE2FF)
        InkTokens.dark -> Color(0xFF3B2C7A)
        else -> ink.aiContainer
    }

    fun onTertiary(ink: InkTokens.Colors): Color = when (ink) {
        InkTokens.light -> Color(0xFF2A1470)
        InkTokens.dark -> Color(0xFFE9E2FF)
        else -> ink.ai
    }
}
