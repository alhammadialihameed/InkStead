// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.document

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import java.io.File
import java.security.MessageDigest
import org.inkstead.app.R
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle

/** Action chosen by the user when importing a PDF that already exists in the library. */
enum class DuplicatePdfAction {
    OpenExisting,
    ImportCopy,
    Replace,
}

/** Existing PDF matched by filename or content hash. */
data class DuplicatePdfMatch(
    val existing: LibraryItem,
    val matchedByContent: Boolean,
)

/**
 * Pure JVM-testable duplicate PDF detector and copy-name generator (Flow 4: "Import a copy").
 */
object PdfDuplicateCheck {
    fun isPdfName(name: String): Boolean = name.lowercase().endsWith(".pdf")

    /**
     * Checks whether [incomingName] / [incomingFile] duplicates any PDF in [existingItems] by
     * filename (case-insensitive) or identical SHA-256 content.
     */
    fun findDuplicate(
        existingItems: List<LibraryItem>,
        incomingName: String,
        incomingFile: File?,
        fileOf: (String) -> File?,
    ): DuplicatePdfMatch? {
        if (!isPdfName(incomingName)) return null
        val pdfs = existingItems.filter { it.kind == ItemKind.File && isPdfName(it.name) }
        val byName = pdfs.firstOrNull { it.name.equals(incomingName, ignoreCase = true) }
        if (byName != null) return DuplicatePdfMatch(existing = byName, matchedByContent = false)

        val incomingHash = incomingFile?.takeIf { it.isFile }?.let(::sha256) ?: return null
        for (item in pdfs) {
            val file = fileOf(item.path)?.takeIf { it.isFile } ?: continue
            if (file.length() == incomingFile.length() && sha256(file) == incomingHash) {
                return DuplicatePdfMatch(existing = item, matchedByContent = true)
            }
        }
        return null
    }

    /**
     * Generates a unique copy name such as `Report (copy).pdf`, `Report (copy 2).pdf`, etc.,
     * that does not collide with [existingNames] (case-insensitive).
     */
    fun uniqueCopyName(baseName: String, existingNames: Set<String>): String {
        val lowerExisting = existingNames.mapTo(HashSet()) { it.lowercase() }
        val dot = baseName.lastIndexOf('.')
        val stem = if (dot > 0) baseName.substring(0, dot) else baseName
        val ext = if (dot > 0) baseName.substring(dot) else ""

        val first = "$stem (copy)$ext"
        if (first.lowercase() !in lowerExisting) return first
        var n = 2
        while (true) {
            val candidate = "$stem (copy $n)$ext"
            if (candidate.lowercase() !in lowerExisting) return candidate
            n++
        }
    }

    private fun sha256(file: File): String {
        val digest = MessageDigest.getInstance("SHA-256")
        val buf = ByteArray(16 * 1024)
        file.inputStream().use { input ->
            while (true) {
                val read = input.read(buf)
                if (read <= 0) break
                digest.update(buf, 0, read)
            }
        }
        return digest.digest().joinToString("") { "%02x".format(it) }
    }
}

/** Dialog shown when importing a PDF that is already in the library (Flow 4: "Import a copy"). */
@Composable
fun DuplicatePdfDialog(
    fileName: String,
    matchedByContent: Boolean,
    onDismiss: () -> Unit,
    onAction: (DuplicatePdfAction) -> Unit,
) {
    val ink = LocalInkColors.current
    InkAlertDialog(
        onDismissRequest = onDismiss,
        modifier = Modifier.testTag("duplicatePdfDialog"),
        title = { Text(stringResource(R.string.pdf_duplicate_title)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2), modifier = Modifier.fillMaxWidth()) {
                Text(
                    if (matchedByContent) {
                        stringResource(R.string.pdf_duplicate_content_body, fileName)
                    } else {
                        stringResource(R.string.pdf_duplicate_name_body, fileName)
                    },
                    style = MaterialTheme.typography.bodyMedium,
                    color = ink.onSurfaceMuted,
                )
                InkButton(
                    stringResource(R.string.pdf_duplicate_import_copy),
                    onClick = { onAction(DuplicatePdfAction.ImportCopy) },
                    modifier = Modifier.fillMaxWidth().testTag("duplicatePdfImportCopy"),
                )
                InkButton(
                    stringResource(R.string.pdf_duplicate_open_existing),
                    onClick = { onAction(DuplicatePdfAction.OpenExisting) },
                    style = InkButtonStyle.Secondary,
                    modifier = Modifier.fillMaxWidth().testTag("duplicatePdfOpenExisting"),
                )
                InkButton(
                    stringResource(R.string.pdf_duplicate_replace),
                    onClick = { onAction(DuplicatePdfAction.Replace) },
                    style = InkButtonStyle.Danger,
                    modifier = Modifier.fillMaxWidth().testTag("duplicatePdfReplace"),
                )
            }
        },
        confirmButton = {},
        dismissButton = {
            InkButton(stringResource(R.string.cancel), onDismiss, style = InkButtonStyle.Quiet)
        },
    )
}
