// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.ui.graphics.Color
import org.inkstead.app.design.InkTokens

/** Material secondary and primary containers on the Android boards. Keep custom contrast palettes intact. */
val InkTokens.Colors.navigationFill: Color get() = when (this) {
    InkTokens.light -> Color(0xFFE2E5F5)
    InkTokens.dark -> Color(0xFF2D3146)
    InkTokens.paper -> Color(0xFFECE4D3)
    InkTokens.eink -> onSurface
    else -> accentContainer
}

val InkTokens.Colors.navigationInk: Color get() = when (this) {
    InkTokens.light -> Color(0xFF1A2140)
    InkTokens.dark -> Color(0xFFDDE1F5)
    InkTokens.paper -> Color(0xFF2B2418)
    InkTokens.eink -> surface
    else -> onAccentContainer
}

val InkTokens.Colors.newFill: Color get() = when (this) {
    InkTokens.light -> Color(0xFFDCE3FF)
    InkTokens.paper -> Color(0xFFDDE2FA)
    else -> accentContainer
}

val InkTokens.Colors.searchContainer: Color get() = when (this) {
    InkTokens.light -> Color(0xFFE8E8F1)
    InkTokens.dark -> Color(0xFF282A31)
    InkTokens.paper -> Color(0xFFECE5D4)
    else -> surfaceSunken
}

val InkTokens.Colors.dueContainer: Color get() = when (this) {
    InkTokens.light -> Color(0xFFBA1A1A)
    InkTokens.dark -> Color(0xFFFFB4AB)
    InkTokens.paper -> Color(0xFFB3261E)
    InkTokens.eink -> onSurface
    else -> danger
}

val InkTokens.Colors.onDueContainer: Color get() = when (this) {
    InkTokens.dark -> Color(0xFF690005)
    InkTokens.eink -> surface
    else -> onDanger
}
