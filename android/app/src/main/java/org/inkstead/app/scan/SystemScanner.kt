// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.scan

import android.app.Activity
import android.content.Intent
import android.content.IntentSender
import android.net.Uri

/**
 * The platform's document scanner, which shows its own camera, finds the edges and crops
 * (flow 10, Capture). Where there is none, Inkstead's own camera screen stands in.
 */
interface SystemScanner {
    val id: String

    /** Asks for the scanner's screen; [unavailable] runs when the device can't show it (no Play services, say). */
    fun prepare(activity: Activity, pageLimit: Int, ready: (IntentSender) -> Unit, unavailable: (Throwable?) -> Unit)

    /** The scanned pages, one picture each, from the scanner's result. */
    fun pages(data: Intent?): List<Uri>

    /**
     * Whether the scanner can run on this device now (its module is installed): true, false, or
     * null when that cannot be told. Asked after the scanner came back with nothing, to tell the
     * person's own Close from a scanner that gave up.
     */
    fun moduleReady(activity: Activity, done: (Boolean?) -> Unit) {
        done(null)
    }
}

/**
 * What happens after the system scanner (flow 10). Play services may fail to start the ML Kit
 * scanner, or fail to download its module and show "Something went wrong"; Inkstead's own camera
 * then takes over, so the scan goes on. A Close or Back by the person ends the scan as before.
 */
object ScannerFallback {
    enum class Next {
        /** Pages came back: on to Review. */
        UsePages,

        /** The person closed the scanner: back to Review, or out of the scan when it has no pages. */
        Cancelled,

        /** The scanner failed: Inkstead's own camera instead. */
        OwnCamera,
    }

    /** Activity.RESULT_OK and RESULT_CANCELED. */
    const val RESULT_OK = -1
    const val RESULT_CANCELED = 0

    /** The module's install states, as Play services reports them (ModuleInstallStatusUpdate.InstallState). */
    const val STATE_CANCELED = 3
    const val STATE_COMPLETED = 4
    const val STATE_FAILED = 5

    /** The scanner could not be started at all (no Play services, or its intent failed). */
    fun afterStartFailure(): Next = Next.OwnCamera

    /**
     * After the scanner's screen with [resultCode] and [pages] pages. A cancel with no pages is the
     * person's own unless the scanner's module is still missing afterwards ([moduleReady] false):
     * then the download failed and the scanner gave up. Any other result is a failure too.
     */
    fun afterResult(resultCode: Int, pages: Int, moduleReady: Boolean?): Next = when (resultCode) {
        RESULT_OK -> if (pages > 0) Next.UsePages else Next.OwnCamera
        RESULT_CANCELED -> when {
            pages > 0 -> Next.UsePages
            moduleReady == false -> Next.OwnCamera
            else -> Next.Cancelled
        }
        else -> Next.OwnCamera
    }

    /** While the module downloads: true to open the scanner, false to use Inkstead's camera, null to wait. */
    fun afterInstallState(state: Int): Boolean? = when (state) {
        STATE_COMPLETED -> true
        STATE_FAILED, STATE_CANCELED -> false
        else -> null
    }

    /** How long a module download may take before Inkstead's camera takes over. */
    const val INSTALL_TIMEOUT_MS = 45_000L
}

/**
 * Finds the system scanner: the ML Kit document scanner in src/mlkit, which the Play build
 * compiles and the F-Droid build (`-Pinkstead.fdroid=true`) leaves out, so null there.
 */
object SystemScanners {
    internal const val ML_KIT_CLASS = "org.inkstead.app.scan.MlKitDocumentScanner"

    val platform: SystemScanner? by lazy { load(ML_KIT_CLASS) }

    internal fun load(className: String): SystemScanner? =
        try {
            Class.forName(className).getField("INSTANCE").get(null) as SystemScanner
        } catch (e: ReflectiveOperationException) {
            null
        } catch (e: LinkageError) {
            null
        } catch (e: RuntimeException) {
            null
        }
}
