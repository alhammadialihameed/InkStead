// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.inkdesign.LocalLumenSelection

/** Standalone screens need the same settings and selection style as MainActivity. */
@Composable
internal fun LumenTestTheme(
    darkTheme: Boolean = isSystemInDarkTheme(),
    eink: Boolean = false,
    contrast: Boolean = false,
    paper: Boolean = false,
    content: @Composable () -> Unit,
) {
    val settings = LocalAppSettings.current ?: remember { AppSettings.inMemory() }
    CompositionLocalProvider(LocalAppSettings provides settings, LocalLumenSelection provides settings.lumen.anyOn) {
        InksteadTheme(darkTheme, eink, contrast, paper, content)
    }
}
