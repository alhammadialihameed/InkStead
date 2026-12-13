// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.importer

import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.draw.clip
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.library.ImportApp
import org.inkstead.app.library.ImportPick
import org.inkstead.app.library.ImportProgress
import org.inkstead.app.ui.name
import org.inkstead.app.ui.what
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkIconButton
import org.inkstead.inkdesign.LumenCard
import org.inkstead.inkdesign.LumenSettingsTile
import org.inkstead.inkdesign.LumenTileHue
import org.inkstead.inkdesign.lumenCard

internal fun importLtr(value: String) = "\u2066$value\u2069"

private val count = Regex("""[+]?\p{Nd}+(?:[,.٬]\p{Nd}+)*[%٪]?""")

/** Preserve the local digits and plural forms, including forms that omit the count. */
internal fun importCounts(text: String) = count.replace(text) { importLtr(it.value) }

@Composable
internal fun LumenImportHeader(title: String, onClose: () -> Unit, onBack: (() -> Unit)?) {
    Row(
        Modifier.fillMaxWidth().padding(Spacing.s3).testTag("lumenImport"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (onBack != null) {
            InkIconButton(painterResource(R.drawable.ic_back), stringResource(R.string.back), onBack, Modifier.testTag("importBack"))
        }
        Text(title, Modifier.weight(1f).padding(horizontal = Spacing.s1).semantics { heading() }, style = MaterialTheme.typography.titleLarge)
        InkIconButton(painterResource(R.drawable.ic_close), stringResource(R.string.close), onClose, Modifier.testTag("importClose"))
    }
}

@Composable
private fun SourceTile(app: ImportApp) {
    val (icon, hue) = when (app) {
        ImportApp.Goodnotes -> R.drawable.ic_note to LumenTileHue.Cobalt
        ImportApp.Notability -> R.drawable.ic_notebook to LumenTileHue.Orange
        ImportApp.OneNote -> R.drawable.ic_book to LumenTileHue.Purple
        ImportApp.Noteful, ImportApp.StarNote -> R.drawable.ic_pdf to LumenTileHue.Red
        ImportApp.Obsidian -> R.drawable.ic_folder to LumenTileHue.Purple
        ImportApp.Evernote -> R.drawable.ic_note to LumenTileHue.Green
        ImportApp.Niman -> R.drawable.ic_folder to LumenTileHue.Slate
        ImportApp.Other -> R.drawable.ic_pdf to LumenTileHue.Red
        ImportApp.Inkstead -> R.drawable.ic_import to LumenTileHue.Teal
    }
    LumenSettingsTile(painterResource(icon), hue, Modifier.size(44.dp).clip(RoundedCornerShape(14.dp)))
}

private val sourceOrder = listOf(
    ImportApp.OneNote, ImportApp.Goodnotes, ImportApp.Notability,
    ImportApp.Obsidian, ImportApp.Other, ImportApp.Inkstead,
    ImportApp.Noteful, ImportApp.StarNote, ImportApp.Evernote, ImportApp.Niman,
)

internal fun orderedSources(apps: List<ImportApp>): List<ImportApp> =
    apps.sortedBy { app -> sourceOrder.indexOf(app).takeIf { it >= 0 } ?: Int.MAX_VALUE }

internal fun featuredSources(apps: List<ImportApp>): List<ImportApp> =
    sourceOrder.take(6).filter { it in apps }

internal fun importColumns(widthDp: Float, fontScale: Float): Int =
    ((widthDp + 12) / (144 * fontScale.coerceAtLeast(1f) + 12)).toInt().coerceIn(1, if (widthDp >= 520) 3 else 2)

@Composable
internal fun LumenImportSources(apps: List<ImportApp>, onChoose: (ImportApp) -> Unit) {
    BoxWithConstraints(Modifier.fillMaxWidth()) {
        val columns = importColumns(maxWidth.value, LocalDensity.current.fontScale)
        val inset = if (maxWidth < 520.dp) 12.dp else 20.dp
        Column(verticalArrangement = Arrangement.spacedBy(Spacing.s3)) {
            orderedSources(apps).chunked(columns).forEach { row ->
                Row(Modifier.height(IntrinsicSize.Max), horizontalArrangement = Arrangement.spacedBy(Spacing.s3)) {
                    row.forEach { app ->
                        Column(
                            Modifier.weight(1f).fillMaxHeight().lumenCard()
                                .clickable(role = Role.Button) { onChoose(app) }
                                .testTag("importApp-${app.name}").padding(inset),
                            verticalArrangement = Arrangement.spacedBy(6.dp),
                        ) {
                            SourceTile(app)
                            val name = when (app) {
                                ImportApp.Other -> stringResource(R.string.lumen_import_files)
                                ImportApp.Obsidian -> stringResource(R.string.lumen_import_vault)
                                ImportApp.Inkstead -> stringResource(R.string.lumen_import_archive)
                                else -> app.name()
                            }
                            Text(name, style = MaterialTheme.typography.titleMedium)
                            val description = when (app) {
                                ImportApp.Other -> R.string.lumen_import_files_hint
                                ImportApp.OneNote -> R.string.imp_accepts_onenote
                                ImportApp.Goodnotes -> R.string.imp_accepts_goodnotes
                                ImportApp.Inkstead -> R.string.imp_accepts_inkstead
                                else -> app.what
                            }
                            Text(stringResource(description), style = MaterialTheme.typography.bodySmall, color = LocalInkColors.current.onSurfaceMuted)
                        }
                    }
                    repeat(columns - row.size) { Spacer(Modifier.weight(1f)) }
                }
            }
        }
    }
}

@Composable
internal fun LumenChooseExport(app: ImportApp, accepts: String, onChoose: () -> Unit) {
    InkButton(
        stringResource(R.string.imp_choose_in_files), onChoose,
        Modifier.fillMaxWidth().heightIn(min = 48.dp).testTag("importChoose"),
        icon = painterResource(if (app.pick == ImportPick.Folder) R.drawable.ic_folder else R.drawable.ic_import),
    )
    Text(accepts, style = MaterialTheme.typography.bodySmall, color = LocalInkColors.current.onSurfaceMuted)
}

@Composable
internal fun Modifier.importSection(lumen: Boolean): Modifier =
    if (lumen) fillMaxWidth().lumenCard().padding(Spacing.s4) else this

@Composable
internal fun LumenImportProgress(title: String, line: String, progress: ImportProgress) {
    val ink = LocalInkColors.current
    LumenCard(Modifier.fillMaxWidth()) {
        Column(
            Modifier.fillMaxWidth().padding(Spacing.s4),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(Spacing.s2),
        ) {
            if (progress.counted) {
                Text(importLtr("${progress.percent}%"), style = MaterialTheme.typography.displaySmall, color = ink.accent)
            }
            Text(title, style = MaterialTheme.typography.titleLarge)
            Text(importCounts(line), Modifier.testTag("importProgressText"), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
        }
    }
}

@Composable
internal fun LumenImportResult(title: String, subtitle: String, needsReview: Boolean, onClose: () -> Unit) {
    Row(
        Modifier.padding(Spacing.s4).fillMaxWidth().lumenCard().padding(Spacing.s3).testTag("lumenImportResult"),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
    ) {
        if (needsReview) {
            LumenSettingsTile(painterResource(R.drawable.ic_alert), LumenTileHue.Orange)
        } else {
            LumenSettingsTile(painterResource(R.drawable.ic_check), LumenTileHue.Green)
        }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(Spacing.s1)) {
            Text(importCounts(title), Modifier.semantics { heading() }.testTag("reportTitle"), style = MaterialTheme.typography.titleLarge)
            Text(subtitle, style = MaterialTheme.typography.bodyMedium, color = LocalInkColors.current.onSurfaceMuted)
        }
        InkIconButton(painterResource(R.drawable.ic_close), stringResource(R.string.close), onClose, Modifier.testTag("reportClose"))
    }
}

internal enum class PdfImport { Read, Recover, Notebook }

internal data class PdfPrompt(val name: String, val recoverable: Boolean) {
    val primary get() = if (recoverable) PdfImport.Recover else PdfImport.Read
    val secondary get() = if (recoverable) PdfImport.Read else PdfImport.Notebook
}

// The current bindings expose both limits as InvalidArgument with a detail string.
internal fun pdfImportMessage(detail: String?): Int? = when {
    detail?.contains("PDF does not allow copying") == true -> R.string.lumen_import_pdf_restricted
    detail?.contains("PDF backgrounds exceed 128 MiB") == true -> R.string.lumen_import_pdf_large
    else -> null
}
