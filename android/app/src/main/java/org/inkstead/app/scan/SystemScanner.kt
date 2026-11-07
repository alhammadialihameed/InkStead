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
