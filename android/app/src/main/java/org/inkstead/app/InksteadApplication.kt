// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app

import android.app.Application
import androidx.lifecycle.DefaultLifecycleObserver
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.ProcessLifecycleOwner
import org.inkstead.app.capture.PendingPhotos
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.inkblock.InkBlockSetup
import org.inkstead.app.sync.AppSync

/**
 * The process. The library, its sync engine and what keeps sync running belong here, not to an
 * activity, so they survive a language, theme or rotation change (see [AppSync]).
 */
class InksteadApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        ProcessLifecycleOwner.get().lifecycle.addObserver(org.inkstead.app.launcher.LauncherIcons(this))
        ProcessLifecycleOwner.get().lifecycle.addObserver(object : DefaultLifecycleObserver {
            override fun onResume(owner: LifecycleOwner) {
                PendingPhotos.settleAfterRestart(this@InksteadApplication)
            }
        })
        // M9: an exception that kills the process leaves a crash report (PLT-14).
        org.inkstead.app.crash.CrashCenter.catchCrashes(this)
        // Handwriting blocks in notes use the canvas editor (MD-18).
        InkBlockSetup.register(this)
        // Loading the core (a large native library) and opening the library take seconds on slow
        // devices; they start now, beside the first activity, which shows its loading screen
        // until they are done (C8).
        // #258: what can wait starts after the first frame (MainActivity), or a while after the
        // process starts when no window shows.
        org.inkstead.app.perf.StartupGate.openLaterWithoutWindow()
        if (InkRepository.sharedOrNull() == null) {
            Thread({
                // M9: last run's crashes go to the core first, which also decides safe mode.
                runCatching { org.inkstead.app.crash.CrashCenter.start(this) }
                runCatching {
                    val repository = org.inkstead.app.perf.StartupGate.section("launch: open library") {
                        InkRepository.shared(this).also { it.library }
                    }
                    org.inkstead.app.crash.CrashCenter.log("library.opened")
                    if (org.inkstead.app.crash.SafeMode.active) {
                        // Safe mode: sync stays paused for this run.
                        repository.pause()
                    } else {
                        AppSync.attach(this, repository)
                        // AUD-23: "Keep views up to date" follows this library.
                        org.inkstead.app.ai.ViewsKeeper.attach(this, repository)
                        // ORG-08: note titles in system search follow this library.
                        org.inkstead.app.knowledge.SystemSearchKeeper.attach(this, repository)
                    }
                }
            }, "inkstead-start").start()
        }
    }
}
