// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app

import android.content.Intent
import android.os.Bundle
import android.view.MotionEvent
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.appcompat.app.AppCompatActivity
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.reader.EPUB_TAG
import org.inkstead.app.reader.PendingShare
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.InksteadApp
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.app.ui.ThemeChoice
import org.inkstead.app.ui.TouchGate
import org.readium.r2.navigator.epub.EpubNavigatorFragment

/**
 * The one activity. It is an AppCompatActivity because AppCompatDelegate applies the forced
 * theme (setDefaultNightMode) and the per-app language on every Android version we support.
 */
class MainActivity : AppCompatActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        // Loading the core (a large native library) and opening the library take seconds on slow
        // devices; they start now, beside the UI, and the app shows its loading screen until
        // they are done (C8).
        if (InkRepository.sharedOrNull() == null) {
            val app = applicationContext
            Thread({ runCatching { InkRepository.shared(app).library } }, "inkstead-start").start()
        }
        AppSettings.applyTheme(this)
        // An EPUB navigator that Android restores after the process died comes back as a
        // placeholder; the reader replaces it (Readium's documented pattern).
        supportFragmentManager.fragmentFactory = EpubNavigatorFragment.createDummyFactory()
        super.onCreate(savedInstanceState)
        // That placeholder must be gone before onResume, or Readium throws: a recreated activity
        // (dark mode switched, rotation, process death) would crash with a book open. The
        // reader composes a new navigator at the saved place.
        supportFragmentManager.findFragmentByTag(EPUB_TAG)?.let { old ->
            supportFragmentManager.beginTransaction().remove(old).commitNowAllowingStateLoss()
        }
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

    override fun onResume() {
        super.onResume()
        TouchGate.dispatcher = { e -> super.dispatchTouchEvent(e) }
    }

    override fun onPause() {
        // Whatever an editor held back is delivered now, before another activity takes over.
        TouchGate.release()
        TouchGate.dispatcher = null
        super.onPause()
    }

    /** Touches that start while an editor closes wait for the library (see [TouchGate]). */
    override fun dispatchTouchEvent(ev: MotionEvent): Boolean {
        if (TouchGate.offer(ev)) return true
        return super.dispatchTouchEvent(ev)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        PendingShare.take(intent)
    }
}
