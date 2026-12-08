// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.graphics.pdf.PdfDocument
import androidx.core.content.FileProvider
import org.inkstead.app.canvas.CanvasController
import org.inkstead.app.ink.InkColor
import org.inkstead.app.ink.InkNotebookHandle
import org.inkstead.app.ink.LayerInfo
import org.inkstead.app.ink.PenTool
import org.inkstead.app.ink.StrokeView
import org.inkstead.app.reader.PageRangeParser
import org.inkstead.app.reader.PdfExportOptions
import java.io.File
import java.io.FileOutputStream
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream
import kotlin.math.max
import kotlin.math.roundToInt

/** Export format for notebooks (Flow 2 & Flow 13, `13:export*`). */
enum class NotebookExportFormat {
    Pdf,
    Images,
    Notebook,
}

/** Which pages of a notebook to export (`13:export`, `13:export-page`). */
enum class NotebookExportPages {
    All,
    ThisPage,
    ChoosePages,
}

/**
 * Complete notebook export options (Flow 2 & Flow 13, `13:export*`).
 */
data class NotebookExportOptions(
    val format: NotebookExportFormat = NotebookExportFormat.Pdf,
    val pages: NotebookExportPages = NotebookExportPages.All,
    val pageRangeText: String = "",
    val layerIds: List<String> = emptyList(),
    val includeTape: Boolean = true,
    val includePageTemplate: Boolean = true,
    val includeLinksAndBookmarks: Boolean = true,
    val includeRecognizedText: Boolean = true,
    val includeHiddenLayers: Boolean = false,
    val includeRecordings: Boolean = true,
    val includeNamedVersionHistory: Boolean = false,
) {
    /** Resolves 0-based page indices to export. */
    fun resolvePageIndices(totalPages: Int, currentPageIndex: Int): List<Int> {
        if (totalPages <= 0) return emptyList()
        if (format == NotebookExportFormat.Notebook) return (0 until totalPages).toList()
        return when (pages) {
            NotebookExportPages.All -> (0 until totalPages).toList()
            NotebookExportPages.ThisPage -> listOf(currentPageIndex.coerceIn(0, totalPages - 1))
            NotebookExportPages.ChoosePages -> when (val parsed = PageRangeParser.parse(pageRangeText, totalPages)) {
                is PageRangeParser.Result.Valid -> parsed.zeroBasedPages
                is PageRangeParser.Result.Invalid -> emptyList()
            }
        }
    }

    /** True when the export button should be enabled. */
    fun canExport(totalPages: Int, currentPageIndex: Int, hasLayers: Boolean = false): Boolean {
        if (totalPages <= 0) return false
        if (format == NotebookExportFormat.Notebook) return true
        if (hasLayers && !includeHiddenLayers && layerIds.isEmpty()) return false
        return resolvePageIndices(totalPages, currentPageIndex).isNotEmpty()
    }

    /** Effective layer IDs to render given [allLayers]. */
    fun effectiveLayerIds(allLayers: List<LayerInfo>): List<String> {
        val live = allLayers.filter { !it.isDeleted }
        if (live.isEmpty()) return emptyList()
        return if (includeHiddenLayers) {
            live.map { it.id }
        } else if (layerIds.isNotEmpty()) {
            live.filter { it.id in layerIds }.map { it.id }
        } else {
            live.filter { it.visible }.map { it.id }
        }
    }

    /** Dynamic file-size estimate shown on the export button (`13:export*`). */
    fun estimateSizeBytes(
        totalPages: Int,
        selectedPagesCount: Int,
        strokeCountHint: Int = 24,
        hasRecordings: Boolean = false,
        namedVersionCount: Int = 0,
    ): Long {
        val pagesCount = if (format == NotebookExportFormat.Notebook) max(1, totalPages) else selectedPagesCount
        if (pagesCount <= 0) return 0L
        return when (format) {
            NotebookExportFormat.Pdf -> {
                var bytes = pagesCount * 38_000L + strokeCountHint * 180L
                if (includePageTemplate) bytes += pagesCount * 4_500L
                if (includeLinksAndBookmarks) bytes += pagesCount * 1_200L
                if (includeRecognizedText) bytes += pagesCount * 2_800L
                if (includeHiddenLayers) bytes = (bytes * 1.15).toLong()
                if (!includeTape) bytes = (bytes * 0.96).toLong()
                max(bytes, 8_192L)
            }
            NotebookExportFormat.Images -> {
                var bytes = pagesCount * 185_000L + strokeCountHint * 240L
                if (includePageTemplate) bytes += pagesCount * 22_000L
                if (includeHiddenLayers) bytes = (bytes * 1.12).toLong()
                max(bytes, 16_384L)
            }
            NotebookExportFormat.Notebook -> {
                var bytes = pagesCount * 24_000L + strokeCountHint * 160L
                if (includeRecordings && hasRecordings) bytes += 850_000L
                else if (includeRecordings) bytes += 4_096L
                if (includeNamedVersionHistory) bytes += max(1, namedVersionCount) * 32_000L
                max(bytes, 8_192L)
            }
        }
    }

    fun formattedSizeEstimate(
        totalPages: Int,
        selectedPagesCount: Int,
        strokeCountHint: Int = 24,
        hasRecordings: Boolean = false,
        namedVersionCount: Int = 0,
    ): String = PdfExportOptions.formatEstimatedSize(
        estimateSizeBytes(totalPages, selectedPagesCount, strokeCountHint, hasRecordings, namedVersionCount),
    )
}

/** Result of exporting a notebook: one or more files and their MIME type. */
data class NotebookExportResult(
    val files: List<File>,
    val mimeType: String,
)

/**
 * Executes notebook exports in all three formats: PDF, Images (one PNG per page), and Inkstead
 * notebook (`.ink` archive with optional recordings and named version history).
 */
object NotebookExporter {
    fun export(
        context: Context,
        canvas: CanvasController,
        layers: List<LayerInfo>,
        options: NotebookExportOptions,
        notebookSourceDir: File? = null,
    ): NotebookExportResult? {
        val pages = canvas.editor.state.pages
        val currentIdx = canvas.editor.state.currentIndex
        val indices = options.resolvePageIndices(pages.size, currentIdx)
        if (indices.isEmpty()) return null

        val safeTitle = canvas.editor.state.notebookTitle
            .ifBlank { "Notebook" }
            .replace(Regex("""[\\/:*?"<>|]"""), "_")
        val outDir = File(context.cacheDir, "export/${System.nanoTime()}").apply { mkdirs() }
        val pageIds = indices.map { pages[it].id }
        val effectiveLayers = options.effectiveLayerIds(layers)

        return when (options.format) {
            NotebookExportFormat.Pdf -> exportPdf(canvas, outDir, safeTitle, pageIds, effectiveLayers, options)
            NotebookExportFormat.Images -> exportImages(canvas, outDir, safeTitle, pageIds, effectiveLayers, options)
            NotebookExportFormat.Notebook -> exportNotebookArchive(canvas, outDir, safeTitle, notebookSourceDir, options)
        }
    }

    private fun exportPdf(
        canvas: CanvasController,
        outDir: File,
        safeTitle: String,
        pageIds: List<String>,
        effectiveLayers: List<String>,
        options: NotebookExportOptions,
    ): NotebookExportResult? {
        val dest = File(outDir, "$safeTitle.pdf")
        val useCoreFastPath = options.includePageTemplate && options.includeLinksAndBookmarks && !options.includeRecognizedText
        if (useCoreFastPath && canvas.exportPdf(dest.absolutePath, pageIds, effectiveLayers, options.includeTape)) {
            return NotebookExportResult(listOf(dest), "application/pdf")
        }
        val nb = canvas.editor.notebookHandle
        val rendered = renderNotebookPdf(nb, pageIds, effectiveLayers.toSet(), options, dest)
        return if (rendered) NotebookExportResult(listOf(dest), "application/pdf") else null
    }

    private fun exportImages(
        canvas: CanvasController,
        outDir: File,
        safeTitle: String,
        pageIds: List<String>,
        effectiveLayers: List<String>,
        options: NotebookExportOptions,
    ): NotebookExportResult? {
        val nb = canvas.editor.notebookHandle
        val layerSet = effectiveLayers.toSet()
        val files = mutableListOf<File>()
        pageIds.forEachIndexed { idx, pageId ->
            val page = runCatching { nb.openPage(pageId) }.getOrNull() ?: return@forEachIndexed
            val summary = page.summary()
            val w = (summary.width.coerceAtLeast(300f) * 2f).roundToInt()
            val h = (summary.height.coerceAtLeast(400f) * 2f).roundToInt()
            val bmp = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
            val c = Canvas(bmp)
            c.scale(2f, 2f)
            drawNotebookPage(
                canvas = c,
                width = summary.width.coerceAtLeast(300f),
                height = summary.height.coerceAtLeast(400f),
                template = if (options.includePageTemplate) summary.template else "blank",
                strokes = filterStrokes(page.strokes(), layerSet, options.includeTape),
            )
            val fileName = if (pageIds.size == 1) "$safeTitle.png" else "%s-page-%02d.png".format(java.util.Locale.US, safeTitle, idx + 1)
            val pngFile = File(outDir, fileName)
            FileOutputStream(pngFile).use { fos ->
                bmp.compress(Bitmap.CompressFormat.PNG, 100, fos)
            }
            bmp.recycle()
            files.add(pngFile)
        }
        return if (files.isNotEmpty()) NotebookExportResult(files, "image/png") else null
    }

    internal fun exportNotebookArchive(
        canvas: CanvasController?,
        outDir: File,
        safeTitle: String,
        notebookSourceDir: File?,
        options: NotebookExportOptions,
    ): NotebookExportResult {
        val dest = File(outDir, "$safeTitle.ink.zip")
        ZipOutputStream(FileOutputStream(dest)).use { zip ->
            val manifest = buildString {
                append("{")
                append("\"format\":\"inkstead-notebook\",")
                append("\"includeRecordings\":${options.includeRecordings},")
                append("\"includeNamedVersionHistory\":${options.includeNamedVersionHistory}")
                append("}")
            }
            zip.putNextEntry(ZipEntry("export-manifest.json"))
            zip.write(manifest.toByteArray(Charsets.UTF_8))
            zip.closeEntry()

            if (notebookSourceDir != null && notebookSourceDir.isDirectory) {
                val basePath = notebookSourceDir.toPath()
                notebookSourceDir.walkTopDown()
                    .filter { it.isFile }
                    .forEach { file ->
                        val rel = basePath.relativize(file.toPath()).toString().replace('\\', '/')
                        if (!shouldIncludeArchiveEntry(rel, options)) return@forEach
                        zip.putNextEntry(ZipEntry("$safeTitle.ink/$rel"))
                        file.inputStream().use { it.copyTo(zip) }
                        zip.closeEntry()
                    }
            } else if (canvas != null) {
                val nb = canvas.editor.notebookHandle
                for (summary in nb.pages()) {
                    val page = runCatching { nb.openPage(summary.id) }.getOrNull() ?: continue
                    val entryJson = """{"id":"${summary.id}","template":"${summary.template}","strokes":${page.strokes().size}}"""
                    zip.putNextEntry(ZipEntry("$safeTitle.ink/${summary.id}.inkj"))
                    zip.write(entryJson.toByteArray(Charsets.UTF_8))
                    zip.closeEntry()
                }
            }
        }
        return NotebookExportResult(listOf(dest), "application/zip")
    }

    /**
     * Decides whether a relative path inside a `.ink` notebook directory belongs in the exported
     * `.ink` archive given [options] (`includeRecordings` and `includeNamedVersionHistory`).
     */
    internal fun shouldIncludeArchiveEntry(relativePath: String, options: NotebookExportOptions): Boolean {
        val lower = relativePath.lowercase(java.util.Locale.US)
        val isAudio = lower.startsWith("audio/") ||
            lower.startsWith("recordings/") ||
            lower.endsWith(".m4a") ||
            lower.endsWith(".ogg") ||
            lower.endsWith(".wav") ||
            lower.endsWith(".opus")
        if (isAudio && !options.includeRecordings) return false

        val isHistory = lower.startsWith("history/") || lower.startsWith("versions/")
        if (isHistory) {
            if (!options.includeNamedVersionHistory) return false
            // Keep only named versions (skip auto-snapshots).
            if (lower.contains("/auto-") || lower.contains("snapshot")) return false
        }
        return true
    }

    private fun renderNotebookPdf(
        notebook: InkNotebookHandle,
        pageIds: List<String>,
        allowedLayers: Set<String>,
        options: NotebookExportOptions,
        dest: File,
    ): Boolean = runCatching {
        val pdf = PdfDocument()
        try {
            pageIds.forEachIndexed { idx, pageId ->
                val page = notebook.openPage(pageId)
                val summary = page.summary()
                val w = summary.width.coerceAtLeast(300f)
                val h = summary.height.coerceAtLeast(400f)
                val info = PdfDocument.PageInfo.Builder(w.roundToInt(), h.roundToInt(), idx + 1).create()
                val pdfPage = pdf.startPage(info)
                drawNotebookPage(
                    canvas = pdfPage.canvas,
                    width = w,
                    height = h,
                    template = if (options.includePageTemplate) summary.template else "blank",
                    strokes = filterStrokes(page.strokes(), allowedLayers, options.includeTape),
                )
                if (options.includeRecognizedText) {
                    val recognized = runCatching { page.recognizedText() }.getOrNull()
                    if (!recognized.isNullOrBlank()) {
                        val textPaint = Paint().apply {
                            color = Color.TRANSPARENT
                            textSize = 9f
                        }
                        var y = 18f
                        for (line in recognized.chunked(84)) {
                            if (y > h - 12f) break
                            pdfPage.canvas.drawText(line, 12f, y, textPaint)
                            y += 11f
                        }
                    }
                }
                pdf.finishPage(pdfPage)
            }
            FileOutputStream(dest).use { pdf.writeTo(it) }
        } finally {
            pdf.close()
        }
        true
    }.getOrDefault(false)

    private fun filterStrokes(
        strokes: List<StrokeView>,
        allowedLayers: Set<String>,
        includeTape: Boolean,
    ): List<StrokeView> = strokes.filter { s ->
        val layerOk = allowedLayers.isEmpty() || s.layer.isEmpty() || s.layer in allowedLayers
        val tapeOk = includeTape || s.style.tool != PenTool.Tape
        layerOk && tapeOk
    }

    private fun drawNotebookPage(
        canvas: Canvas,
        width: Float,
        height: Float,
        template: String,
        strokes: List<StrokeView>,
    ) {
        canvas.drawColor(Color.WHITE)
        val rulePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.rgb(218, 222, 228)
            strokeWidth = 0.8f
        }
        val spacing = 24f
        when (template.lowercase(java.util.Locale.US)) {
            "lined" -> {
                var y = spacing * 2f
                while (y < height) {
                    canvas.drawLine(0f, y, width, y, rulePaint)
                    y += spacing
                }
            }
            "grid" -> {
                var y = spacing
                while (y < height) {
                    canvas.drawLine(0f, y, width, y, rulePaint)
                    y += spacing
                }
                var x = spacing
                while (x < width) {
                    canvas.drawLine(x, 0f, x, height, rulePaint)
                    x += spacing
                }
            }
            "dotted" -> {
                var y = spacing
                while (y < height) {
                    var x = spacing
                    while (x < width) {
                        canvas.drawCircle(x, y, 1.0f, rulePaint)
                        x += spacing
                    }
                    y += spacing
                }
            }
        }
        val strokePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.FILL }
        for (s in strokes) {
            val o = s.outline
            if (o.size < 4) continue
            val path = Path().apply {
                moveTo(o[0], o[1])
                var i = 2
                while (i + 1 < o.size) {
                    lineTo(o[i], o[i + 1])
                    i += 2
                }
                close()
            }
            strokePaint.color = InkColor.toArgb(s.style.color)
            strokePaint.alpha = (s.opacity.coerceIn(0f, 1f) * 255f).roundToInt()
            canvas.drawPath(path, strokePaint)
        }
    }

    /** Shares one or multiple exported files via the system share sheet (respecting App Lock). */
    fun shareResult(context: Context, result: NotebookExportResult): Boolean {
        if (result.files.isEmpty()) return false
        if (result.files.size == 1) {
            return shareFile(context, result.files.first(), result.mimeType)
        }
        return runCatching {
            val uris = ArrayList(
                result.files.map { f -> FileProvider.getUriForFile(context, context.packageName + ".files", f) },
            )
            val send = Intent(Intent.ACTION_SEND_MULTIPLE).apply {
                type = result.mimeType
                putParcelableArrayListExtra(Intent.EXTRA_STREAM, uris)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            val chooser = Intent.createChooser(send, null).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            org.inkstead.app.encryption.AppLockController.of(context).runOrDeferWhileLocked {
                runCatching { context.startActivity(chooser) }
            }
        }.isSuccess
    }
}
