// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.scan

import android.app.Activity
import android.content.Intent
import android.content.IntentSender
import android.net.Uri
import com.google.mlkit.vision.documentscanner.GmsDocumentScannerOptions
import com.google.mlkit.vision.documentscanner.GmsDocumentScanning
import com.google.mlkit.vision.documentscanner.GmsDocumentScanningResult

/**
 * The ML Kit document scanner as the system scanner (flow 10), in the Play build only: Google
 * Play services shows its camera, finds the page edges, captures on its own and crops, and hands
 * back one JPEG per page. Inkstead's review, save and text recognition take it from there.
 */
object MlKitDocumentScanner : SystemScanner {
    override val id = "mlkit-document-scanner"

    override fun prepare(activity: Activity, pageLimit: Int, ready: (IntentSender) -> Unit, unavailable: (Throwable?) -> Unit) {
        val options = GmsDocumentScannerOptions.Builder()
            // Picking pictures has its own way in ("Import a photo or PDF instead").
            .setGalleryImportAllowed(false)
            .setResultFormats(GmsDocumentScannerOptions.RESULT_FORMAT_JPEG)
            .setScannerMode(GmsDocumentScannerOptions.SCANNER_MODE_FULL)
            .apply { if (pageLimit > 0) setPageLimit(pageLimit) }
            .build()
        runCatching {
            GmsDocumentScanning.getClient(options).getStartScanIntent(activity)
                .addOnSuccessListener { ready(it) }
                .addOnFailureListener { unavailable(it) }
        }.onFailure { unavailable(it) }
    }

    override fun pages(data: Intent?): List<Uri> =
        GmsDocumentScanningResult.fromActivityResultIntent(data)?.pages?.map { it.imageUri }.orEmpty()
}
