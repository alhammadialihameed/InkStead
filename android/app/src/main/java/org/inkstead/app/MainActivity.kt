// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app

import android.os.Bundle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.appcompat.app.AppCompatActivity
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.InksteadApp
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.app.ui.ThemeChoice

/**
 * The one activity. It is an AppCompatActivity because AppCompatDelegate applies the forced
 * theme (setDefaultNightMode) and the per-app language on every Android version we support.
 */
class MainActivity : AppCompatActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        AppSettings.applyTheme(this)
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        setContent {
            val settings = remember { AppSettings.forApp(this) }
            val dark = when (settings.theme) {
                ThemeChoice.System -> isSystemInDarkTheme()
                ThemeChoice.Light -> false
                ThemeChoice.Dark -> true
            }
            CompositionLocalProvider(LocalAppSettings provides settings) {
                InksteadTheme(darkTheme = dark) {
                    InksteadApp()
                }
            }
        }
    }
}
