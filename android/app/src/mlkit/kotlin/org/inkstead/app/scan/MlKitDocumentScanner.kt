// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.scan

import android.app.Activity
import android.content.Intent
import android.content.IntentSender
import android.net.Uri
import android.os.Handler
import android.os.Looper
import com.google.android.gms.common.moduleinstall.InstallStatusListener
import com.google.android.gms.common.moduleinstall.ModuleInstall
import com.google.android.gms.common.moduleinstall.ModuleInstallClient
import com.google.android.gms.common.moduleinstall.ModuleInstallRequest
import com.google.mlkit.vision.documentscanner.GmsDocumentScanner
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
        val client = runCatching { client(pageLimit) }.getOrElse { unavailable(it); return }
        val launch = {
            runCatching {
                client.getStartScanIntent(activity)
                    .addOnSuccessListener { ready(it) }
                    .addOnFailureListener { unavailable(it) }
            }.onFailure { unavailable(it) }
            Unit
        }
        // The scanner is a Play services module: when it is not on the device yet, it is fetched
        // first, so a failed download leads to Inkstead's camera rather than "Something went wrong".
        val installer = runCatching { ModuleInstall.getClient(activity) }.getOrElse { launch(); return }
        runCatching {
            installer.areModulesAvailable(client)
                .addOnSuccessListener { if (it.areModulesAvailable()) launch() else ModuleWait(installer, client, launch, unavailable).start() }
                .addOnFailureListener { launch() }
        }.onFailure { launch() }
    }

    override fun moduleReady(activity: Activity, done: (Boolean?) -> Unit) {
        runCatching {
            ModuleInstall.getClient(activity).areModulesAvailable(client(0))
                .addOnSuccessListener { done(it.areModulesAvailable()) }
                .addOnFailureListener { done(null) }
        }.onFailure { done(null) }
    }

    private fun client(pageLimit: Int): GmsDocumentScanner {
        val options = GmsDocumentScannerOptions.Builder()
            // Picking pictures has its own way in ("Import a photo or PDF instead").
            .setGalleryImportAllowed(false)
            .setResultFormats(GmsDocumentScannerOptions.RESULT_FORMAT_JPEG)
            // C4 (Ali 2026-11-27): crop, rotate and reorder only; the filters live in our review, as designed.
            .setScannerMode(GmsDocumentScannerOptions.SCANNER_MODE_BASE)
            .apply { if (pageLimit > 0) setPageLimit(pageLimit) }
            .build()
        return GmsDocumentScanning.getClient(options)
    }

    /** Installs the scanner's module, then opens the scanner; a failure, a cancel or the timeout give up. */
    private class ModuleWait(
        private val installer: ModuleInstallClient,
        private val client: GmsDocumentScanner,
        private val launch: () -> Unit,
        private val unavailable: (Throwable?) -> Unit,
    ) : InstallStatusListener {
        private val main = Handler(Looper.getMainLooper())
        private val timeout = Runnable { settle(false, IllegalStateException("the scanner module did not arrive in time")) }
        private var settled = false

        fun start() {
            main.postDelayed(timeout, ScannerFallback.INSTALL_TIMEOUT_MS)
            runCatching {
                installer.installModules(ModuleInstallRequest.newBuilder().addApi(client).setListener(this).build())
                    .addOnSuccessListener { if (it.areModulesAlreadyInstalled()) settle(true, null) }
                    .addOnFailureListener { settle(false, it) }
            }.onFailure { settle(false, it) }
        }

        override fun onInstallStatusUpdated(update: com.google.android.gms.common.moduleinstall.ModuleInstallStatusUpdate) {
            when (ScannerFallback.afterInstallState(update.installState)) {
                true -> settle(true, null)
                false -> settle(false, IllegalStateException("scanner module: state ${update.installState}, error ${update.errorCode}"))
                null -> Unit
            }
        }

        private fun settle(ok: Boolean, error: Throwable?) {
            main.post {
                if (settled) return@post
                settled = true
                main.removeCallbacks(timeout)
                runCatching { installer.unregisterListener(this) }
                if (ok) launch() else unavailable(error)
            }
        }
    }

    override fun pages(data: Intent?): List<Uri> =
        GmsDocumentScanningResult.fromActivityResultIntent(data)?.pages?.map { it.imageUri }.orEmpty()
}
