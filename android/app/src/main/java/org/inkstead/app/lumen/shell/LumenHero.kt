// SPDX-License-Identifier: GPL-3.0-or-later
package org.inkstead.app.lumen.shell

import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.sp

@Composable
internal fun lumenOverline() = MaterialTheme.typography.labelMedium.let {
    val rtl = LocalLayoutDirection.current == LayoutDirection.Rtl
    it.copy(fontWeight = FontWeight.SemiBold, fontSize = if (rtl) 13.sp else 12.sp,
        lineHeight = 16.sp, letterSpacing = if (rtl) 0.sp else .8.sp)
}
