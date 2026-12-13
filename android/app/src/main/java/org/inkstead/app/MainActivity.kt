// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app

import android.content.Intent
import android.content.res.Configuration
import android.os.Bundle
import android.view.MotionEvent
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.appcompat.app.AppCompatActivity
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.SideEffect
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Density
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import org.inkstead.app.capture.LocalActivityPhotoCapture
import org.inkstead.app.capture.rememberActivityPhotoCapture
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.design.LocalWindowTint
import org.inkstead.app.display.EinkEnvironment
import org.inkstead.app.display.EinkMotion
import org.inkstead.app.display.EinkOffer
import org.inkstead.app.display.EyeComfortLayer
import org.inkstead.app.display.einkAwareRecomposer
import org.inkstead.app.display.rememberComfortTint
import org.inkstead.app.perf.DebugExtras
import org.inkstead.app.reader.EPUB_TAG
import org.inkstead.app.reader.PendingShare
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.InksteadApp
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.app.ui.SystemBarIcons
import org.inkstead.app.ui.ThemeChoice
import org.inkstead.app.ui.TouchGate
import org.readium.r2.navigator.epub.EpubNavigatorFragment

/**
 * The one activity. It is an AppCompatActivity because AppCompatDelegate applies the forced
 * theme (setDefaultNightMode) and the per-app language on every Android version we support.
 */
class MainActivity : AppCompatActivity() {
    private val videoPip by lazy {
        org.inkstead.app.media.VideoPipController(org.inkstead.app.media.AndroidVideoPipPlatform(this))
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        // The core loads and the library opens in InksteadApplication, beside this activity (C8).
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
        // The links waiting from before (also when the system ended the app), then this one.
        PendingShare.load(this)
        if (savedInstanceState == null) PendingShare.take(this, intent)
        // Debug builds: a notebook of handwriting for checking the background queue of search.
        if (DebugExtras.flag(intent, "demo.handwriting")) {
            org.inkstead.app.search.HandwritingDemo.requested = true
        }
        if (savedInstanceState == null) scanDebugHooks(intent)
        // Debug builds: performance runs (docs/perf/measuring.md).
        if (DebugExtras.flag(intent, "demo.perf")) org.inkstead.app.perf.PerfDemo.requested = true
        // Debug builds: every Lumen area on for this run (LumenFlags), for checking the Lumen work as a whole.
        if (DebugExtras.flag(intent, "lumen.all")) org.inkstead.app.lumen.LumenFlags.allForThisRun = true
        // Debug builds: only the Lumen areas named, such as "shell" to see the Lumen shell without the extra places.
        org.inkstead.app.lumen.LumenFlags.onForThisRun = org.inkstead.app.lumen.LumenFlags.areasIn(DebugExtras.text(intent, "lumen.on"))
        if (savedInstanceState == null && DebugExtras.flag(intent, "perf.frames")) org.inkstead.app.perf.PerfFrames.attach(window)
        // How the tray fits a narrow window: more (the default) or scroll, to compare (M3 sizes).
        if (DebugExtras.text(intent, "tray.narrowMode") == "scroll") org.inkstead.app.editor.TrayNarrowMode.current = org.inkstead.app.editor.TrayNarrowMode.Scroll
        // Phase 5: measure before the player throttle in the same build.
        if (DebugExtras.flag(intent, "perf.playerEveryFrame")) org.inkstead.app.audio.PlayerReaders.throttle = false
        if (DebugExtras.flag(intent, "touch.record")) {
            org.inkstead.app.editor.PageTouches.recordTo = java.io.File(filesDir, "Touch recordings").path
        }
        enableEdgeToEdge()
        systemHighContrast = readSystemHighContrast()
        // #258: loading models and indexing for system search wait until this window is on screen.
        org.inkstead.app.perf.StartupGate.openAfterFirstFrame(window.decorView)
        // M9: e-ink mode and "Remove animations" stop animations through the recomposer's motion scale.
        setContent(parent = einkAwareRecomposer()) {
            val camera = rememberActivityPhotoCapture()
            val settings = remember { AppSettings.forApp(this) }
            val display = settings.display
            val dark = when {
                display.eink -> false
                settings.theme == ThemeChoice.System -> isSystemInDarkTheme()
                else -> settings.theme == ThemeChoice.Dark
            }
            val tint = rememberComfortTint(display, resumed = resumed)
            // Flow 8: Reduce motion on top of the system's "Remove animations".
            SideEffect {
                org.inkstead.app.display.EinkMotion.reduce = settings.reduceMotion
                org.inkstead.app.display.EinkMotion.always = settings.reduceMotionOff
            }
            // Flow 8: Text size, the app's percent on top of the system's font size.
            val density = LocalDensity.current
            val scaled = remember(density, settings.textScale) {
                Density(density.density, org.inkstead.app.ui.TextScale.fontScale(density.fontScale, settings.textScale))
            }
            val appLock = remember { org.inkstead.app.encryption.AppLockController.of(this) }
            CompositionLocalProvider(
                LocalAppSettings provides settings,
                LocalActivityPhotoCapture provides camera,
                LocalWindowTint provides tint,
                org.inkstead.app.design.LocalAppLocked provides appLock.locked,
                LocalDensity provides scaled,
                org.inkstead.app.design.LocalTextScale provides settings.textScale,
                // Lumen motion (InkDesign's LumenMotion) turns moves into the reduced crossfade with Reduce motion.
                org.inkstead.inkdesign.LocalReduceMotion provides settings.reduceMotion,
                // With every Lumen area off, selected controls keep the classic accent edge.
                org.inkstead.inkdesign.LocalLumenSelection provides settings.lumen.anyOn,
                org.inkstead.app.media.LocalVideoPip provides videoPip,
            ) {
                InksteadTheme(
                    darkTheme = dark,
                    eink = display.eink,
                    contrast = settings.effectiveContrast(systemHighContrast),
                    paper = settings.theme == ThemeChoice.Paper,
                ) {
                    SystemBarIcons(window)
                    EinkEnvironment(on = display.eink) {
                        InksteadApp()
                        EinkOffer(display)
                        // M9: last run's crash, asked about once (PLT-14).
                        org.inkstead.app.crash.CrashPromptGate()
                        // M9: the app lock over everything (UI-26).
                        org.inkstead.app.encryption.AppLockGate()
                    }
                }
                EyeComfortLayer()
            }
        }
    }

    /** Counts returns to the foreground, for the eye comfort schedule. */
    private var resumed by mutableIntStateOf(0)

    /** Whether Android's system high-contrast setting is active (read on resume). */
    private var systemHighContrast by mutableStateOf(false)

    override fun onResume() {
        super.onResume()
        resumed++
        // "Remove animations" and high contrast may have changed while the app was away.
        EinkMotion.readSystemScale(this)
        systemHighContrast = readSystemHighContrast()
        TouchGate.dispatcher = { e -> super.dispatchTouchEvent(e) }
    }

    private fun readSystemHighContrast(): Boolean {
        if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            val uiMode = getSystemService(android.app.UiModeManager::class.java)
            if (uiMode != null && uiMode.contrast >= 0.5f) return true
        }
        return runCatching {
            android.provider.Settings.Secure.getInt(contentResolver, "high_text_contrast_enabled", 0) == 1
        }.getOrDefault(false)
    }

    override fun onPictureInPictureModeChanged(
        isInPictureInPictureMode: Boolean,
        newConfig: Configuration,
    ) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        videoPip.onPipModeChanged(isInPictureInPictureMode)
    }

    override fun onPause() {
        // Whatever an editor held back is delivered now, before another activity takes over.
        TouchGate.release()
        TouchGate.dispatcher = null
        super.onPause()
    }

    /** Touches that start while an editor closes wait for the library (see [TouchGate]). */
    override fun dispatchTouchEvent(ev: MotionEvent): Boolean {
        // The handwriting queue waits while the screen is touched (scrolling, zooming).
        org.inkstead.app.search.HandwritingQueueEdits.touched()
        if (TouchGate.offer(ev)) return true
        return super.dispatchTouchEvent(ev)
    }

    /**
     * Debug builds only, for the emulator, which has no paper to scan (flow 10):
     * `--ez inkstead.scanSamples true` starts a scan in Review with the pictures pushed to
     * Android/data/org.inkstead.app/files/scan-samples, and `--ez inkstead.scanSamplesNext true` gives
     * them to the next scan started in the app (Insert, Scan in a notebook).
     */
    private fun scanDebugHooks(intent: Intent) {
        val samples = {
            getExternalFilesDir("scan-samples")?.listFiles()
                ?.filter { it.extension.lowercase() in setOf("jpg", "jpeg", "png") }
                ?.sortedBy { it.name }
                .orEmpty()
        }
        if (DebugExtras.flag(intent, "inkstead.scanSamples")) {
            val files = samples()
            if (files.isNotEmpty()) org.inkstead.app.scan.ScanSamples.pending = files
        }
        if (DebugExtras.flag(intent, "inkstead.scanSamplesNext")) {
            val files = samples()
            if (files.isNotEmpty()) org.inkstead.app.scan.ScanSamples.next = files
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        PendingShare.take(this, intent)
    }
}
