// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import org.inkstead.app.design.InkTokens

/** Material surface container high, outline variant and outline from the Android Lumen pen tray. */
object LumenTrayColors {
    fun surface(ink: InkTokens.Colors): Color = when (ink) {
        InkTokens.light -> Color(0xFFE8E8F1)
        InkTokens.dark -> Color(0xFF282A31)
        InkTokens.paper -> Color(0xFFECE5D4)
        else -> ink.surfaceSunken
    }

    fun divider(ink: InkTokens.Colors): Color = when (ink) {
        InkTokens.light -> Color(0xFFC6C6D0)
        InkTokens.dark -> Color(0xFF45464F)
        else -> ink.outlineStrong
    }

    fun grip(ink: InkTokens.Colors): Color = when (ink) {
        InkTokens.light -> Color(0x99767680)
        InkTokens.dark -> Color(0x9990909A)
        else -> ink.onSurfaceMuted
    }

    val swatchEdge = Color.Black.copy(alpha = .14f)
    val wheel = Brush.sweepGradient(
        listOf(Color(0xFFFF4D4D), Color(0xFFFFC23D), Color(0xFF3BD16F), Color(0xFF3DB7FF), Color(0xFF7B5CFF), Color(0xFFFF4DC4), Color(0xFFFF4D4D)),
    )
}
