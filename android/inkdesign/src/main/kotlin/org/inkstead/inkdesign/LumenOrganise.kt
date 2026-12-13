// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.foundation.layout.*
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.painter.Painter
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import org.inkstead.app.design.LocalEink
import org.inkstead.app.design.LocalInkColors

object LumenOrganise {
    val daily = Color(0xFF7E9C7A)
    val violet = Color(0xFF6245D8)
    val sage = Color(0xFF789975)
}

@Composable
fun LumenTonalAction(label: String, onClick: () -> Unit, modifier: Modifier = Modifier, icon: Painter? = null) {
    val ink = LocalInkColors.current
    if (LocalEink.current || !LumenGlowLight.shows(ink)) {
        InkButton(label, onClick, modifier, InkButtonStyle.Secondary, icon = icon)
        return
    }
    FilledTonalButton(
        onClick = onClick, modifier = modifier.heightIn(min = 48.dp),
        colors = ButtonDefaults.filledTonalButtonColors(
            containerColor = LumenTones.secondary(ink), contentColor = LumenTones.onSecondary(ink),
        ),
    ) {
        if (icon != null) {
            Icon(icon, null, Modifier.size(18.dp))
            Spacer(Modifier.width(8.dp))
        }
        Text(label, fontWeight = FontWeight.SemiBold)
    }
}
