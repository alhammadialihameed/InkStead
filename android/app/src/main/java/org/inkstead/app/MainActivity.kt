// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app

import android.content.Intent
import android.os.Bundle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.appcompat.app.AppCompatActivity
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.reader.PendingShare
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.InksteadApp
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.app.ui.ThemeChoice
import org.readium.r2.navigator.epub.EpubNavigatorFragment

/**
 * The one activity. It is an AppCompatActivity because AppCompatDelegate applies the forced
 * theme (setDefaultNightMode) and the per-app language on every Android version we support.
 */
class MainActivity : AppCompatActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        AppSettings.applyTheme(this)
        // An EPUB navigator that Android restores after the process died comes back as a
        // placeholder; the reader replaces it (Readium's documented pattern).
        supportFragmentManager.fragmentFactory = EpubNavigatorFragment.createDummyFactory()
        super.onCreate(savedInstanceState)
        if (savedInstanceState == null) PendingShare.take(intent)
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

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        PendingShare.take(intent)
    }
}
