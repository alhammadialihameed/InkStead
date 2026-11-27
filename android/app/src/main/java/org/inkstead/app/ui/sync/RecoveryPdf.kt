// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui.sync

import android.content.Context
import android.graphics.Paint
import android.graphics.Typeface
import android.graphics.pdf.PdfDocument
import android.net.Uri
import android.text.Layout
import android.text.StaticLayout
import android.text.TextPaint
import org.inkstead.app.R
import org.inkstead.app.library.SyncText

/**
 * The recovery code as a one-page PDF (flow 7, Ali 2026-11-27 Y3), written to a file the person picked in the system's
 * file picker, so nothing else on the device sees it. A4 at 72 dpi: the title, what the code is for, the code in four
 * lines of three groups, and the warning.
 */
object RecoveryPdf {
    private const val WIDTH = 595
    private const val HEIGHT = 842
    private const val MARGIN = 56f

    /** Writes the PDF to [uri]; false when the file could not be written. */
    fun write(context: Context, uri: Uri, code: String): Boolean = runCatching {
        val pdf = PdfDocument()
        try {
            val page = pdf.startPage(PdfDocument.PageInfo.Builder(WIDTH, HEIGHT, 1).create())
            val canvas = page.canvas
            val width = (WIDTH - 2 * MARGIN).toInt()
            var y = MARGIN
            fun block(text: String, size: Float, bold: Boolean = false, mono: Boolean = false, gapAfter: Float = 14f) {
                val paint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
                    textSize = size
                    typeface = when {
                        mono -> Typeface.create(Typeface.MONOSPACE, if (bold) Typeface.BOLD else Typeface.NORMAL)
                        bold -> Typeface.DEFAULT_BOLD
                        else -> Typeface.DEFAULT
                    }
                }
                val layout = StaticLayout.Builder.obtain(text, 0, text.length, paint, width)
                    .setAlignment(Layout.Alignment.ALIGN_NORMAL)
                    .build()
                canvas.save()
                canvas.translate(MARGIN, y)
                layout.draw(canvas)
                canvas.restore()
                y += layout.height + gapAfter
            }
            block(context.getString(R.string.recovery_title), 22f, bold = true)
            block(context.getString(R.string.recovery_text), 12f, gapAfter = 24f)
            block(SyncText.groups(code).chunked(3).joinToString("\n") { it.joinToString("-") }, 18f, bold = true, mono = true, gapAfter = 24f)
            block(context.getString(R.string.recovery_warning), 11f)
            pdf.finishPage(page)
            val out = context.contentResolver.openOutputStream(uri, "wt") ?: return@runCatching false
            out.use { pdf.writeTo(it) }
            true
        } finally {
            pdf.close()
        }
    }.getOrDefault(false)
}
