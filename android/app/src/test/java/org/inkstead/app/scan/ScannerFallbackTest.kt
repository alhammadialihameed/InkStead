// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.scan

import android.app.Activity
import org.inkstead.app.scan.ScannerFallback.Next
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Flow 10: when the system scanner gives way to Inkstead's own camera, and when it does not. */
class ScannerFallbackTest {
    @Test
    fun resultCodesMatchTheActivityOnes() {
        assertEquals(Activity.RESULT_OK, ScannerFallback.RESULT_OK)
        assertEquals(Activity.RESULT_CANCELED, ScannerFallback.RESULT_CANCELED)
    }

    @Test
    fun scannedPagesGoToReview() {
        assertEquals(Next.UsePages, ScannerFallback.afterResult(Activity.RESULT_OK, 3, null))
        assertEquals(Next.UsePages, ScannerFallback.afterResult(Activity.RESULT_CANCELED, 1, true))
    }

    @Test
    fun thePersonsOwnCloseEndsTheScanAsBefore() {
        // The scanner's module is there, so nothing went wrong: the person closed it.
        assertEquals(Next.Cancelled, ScannerFallback.afterResult(Activity.RESULT_CANCELED, 0, true))
        // Play services could not say: still the person's close, no camera opens uninvited.
        assertEquals(Next.Cancelled, ScannerFallback.afterResult(Activity.RESULT_CANCELED, 0, null))
    }

    @Test
    fun aScannerThatGaveUpLeadsToInksteadsCamera() {
        // "Something went wrong": the module download failed and the scanner closed itself.
        assertEquals(Next.OwnCamera, ScannerFallback.afterResult(Activity.RESULT_CANCELED, 0, false))
        // OK without pages, or a result code of its own: the scanner failed.
        assertEquals(Next.OwnCamera, ScannerFallback.afterResult(Activity.RESULT_OK, 0, null))
        assertEquals(Next.OwnCamera, ScannerFallback.afterResult(Activity.RESULT_FIRST_USER, 0, true))
        assertEquals(Next.OwnCamera, ScannerFallback.afterResult(2, 0, null))
        // It could not even start (no Play services, or its intent failed).
        assertEquals(Next.OwnCamera, ScannerFallback.afterStartFailure())
    }

    @Test
    fun theModuleDownloadOpensTheScannerOrGivesWay() {
        assertTrue(ScannerFallback.afterInstallState(ScannerFallback.STATE_COMPLETED) == true)
        assertFalse(ScannerFallback.afterInstallState(ScannerFallback.STATE_FAILED) ?: true)
        assertFalse(ScannerFallback.afterInstallState(ScannerFallback.STATE_CANCELED) ?: true)
        // Pending, downloading, installing, paused: keep waiting.
        listOf(0, 1, 2, 6, 7).forEach { assertNull(ScannerFallback.afterInstallState(it)) }
        assertTrue(ScannerFallback.INSTALL_TIMEOUT_MS in 10_000L..120_000L)
    }
}
