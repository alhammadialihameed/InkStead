// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.perf

import org.inkstead.app.ink.InkLibraryHandle

/**
 * The performance notebook (debug builds, `--ez demo.perf true`): 50 pages of handwriting, the
 * same on every device, made by the core (docs/perf/measuring.md).
 */
object PerfDemo {
    @Volatile
    var requested = false

    const val PAGES = 50

    fun seed(library: InkLibraryHandle) {
        val start = System.nanoTime()
        if (library.seedPerfNotebook(PAGES)) {
            android.util.Log.i(PerfFrames.TAG, "seed performance notebook took ${(System.nanoTime() - start) / 1_000_000} ms")
        }
    }
}
