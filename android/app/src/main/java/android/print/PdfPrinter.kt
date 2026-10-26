// SPDX-License-Identifier: GPL-3.0-or-later

package android.print

import android.os.CancellationSignal
import android.os.ParcelFileDescriptor
import java.io.File

/**
 * Drives a [PrintDocumentAdapter] straight into a PDF file, without the system print dialog
 * (DOC-12). The layout and write callbacks only have package-private constructors, which is why
 * this class lives in `android.print`. [done] gets true when the file was written.
 */
object PdfPrinter {
    fun print(adapter: PrintDocumentAdapter, attributes: PrintAttributes, out: File, done: (Boolean) -> Unit) {
        adapter.onStart()
        adapter.onLayout(
            null,
            attributes,
            null,
            object : PrintDocumentAdapter.LayoutResultCallback() {
                override fun onLayoutFinished(info: PrintDocumentInfo?, changed: Boolean) {
                    val fd = runCatching {
                        ParcelFileDescriptor.open(out, ParcelFileDescriptor.MODE_CREATE or ParcelFileDescriptor.MODE_TRUNCATE or ParcelFileDescriptor.MODE_READ_WRITE)
                    }.getOrNull()
                    if (fd == null) {
                        finish(adapter, done, false)
                        return
                    }
                    adapter.onWrite(
                        arrayOf(PageRange.ALL_PAGES),
                        fd,
                        CancellationSignal(),
                        object : PrintDocumentAdapter.WriteResultCallback() {
                            override fun onWriteFinished(pages: Array<out PageRange>?) {
                                runCatching { fd.close() }
                                finish(adapter, done, out.length() > 0)
                            }

                            override fun onWriteFailed(error: CharSequence?) {
                                runCatching { fd.close() }
                                finish(adapter, done, false)
                            }

                            override fun onWriteCancelled() {
                                runCatching { fd.close() }
                                finish(adapter, done, false)
                            }
                        },
                    )
                }

                override fun onLayoutFailed(error: CharSequence?) = finish(adapter, done, false)

                override fun onLayoutCancelled() = finish(adapter, done, false)
            },
            null,
        )
    }

    private fun finish(adapter: PrintDocumentAdapter, done: (Boolean) -> Unit, ok: Boolean) {
        runCatching { adapter.onFinish() }
        done(ok)
    }
}
