// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.reader

import android.os.SystemClock
import android.util.Log

/**
 * Timings of the PDF reader in logcat (tag `InksteadPerf`): tap to first page, and search to
 * first hit and to the end. Cheap enough to stay in release builds; read with
 * `adb logcat -s InksteadPerf`.
 */
object ReaderTrace {
    private const val TAG = "InksteadPerf"

    @Volatile
    private var openedAt = 0L

    /** The user opened a document. */
    fun opened() {
        openedAt = SystemClock.elapsedRealtime()
    }

    /** The first page of the document just opened is ready to draw; logged once per open. */
    fun firstPage() {
        val at = openedAt
        if (at == 0L) return
        openedAt = 0L
        Log.i(TAG, "firstPage ms=${SystemClock.elapsedRealtime() - at}")
    }

    fun now(): Long = SystemClock.elapsedRealtime()

    fun log(message: String) {
        Log.i(TAG, message)
    }
}
