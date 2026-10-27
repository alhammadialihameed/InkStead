// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app

import android.app.Application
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
        // Handwriting blocks in notes use the canvas editor (MD-18).
        InkBlockSetup.register(this)
        // Loading the core (a large native library) and opening the library take seconds on slow
        // devices; they start now, beside the first activity, which shows its loading screen
        // until they are done (C8).
        if (InkRepository.sharedOrNull() == null) {
            Thread({
                runCatching {
                    val repository = InkRepository.shared(this)
                    repository.library
                    AppSync.attach(this, repository)
                }
            }, "inkstead-start").start()
        }
    }
}
