// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.scan

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.reader.PdfExportOptions
import org.inkstead.app.reader.runExport
import org.inkstead.app.reader.shareFile
import org.inkstead.app.library.LibraryPaths
import org.inkstead.app.design.InkDialog
import androidx.compose.ui.window.DialogProperties
import org.inkstead.app.lumen.scan.scanBanner
import org.inkstead.app.lumen.scan.lumenScan
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.document.DocumentHandle
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.reader.PdfSession
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle

/** The reader's PDF with recognized text where it has none of its own; [doc] itself without OCR. */
fun withRecognizedText(library: InkLibraryHandle, doc: DocumentHandle): DocumentHandle =
    OcrBridge.of(library)?.let { OcrDocument(doc, it) } ?: doc

/** Files whose "Recognize text?" bar was answered Not now, while the app runs. */
private val dismissed = HashSet<String>()

/**
 * The bar under the reader's title for a scanned PDF: "This looks like a scan. Recognize text?"
 * (Result A1), and while the text is recognized, how far it is with Pause (Result A2). [ask]
 * changes when More › Recognize text is picked. Shows nothing where the build cannot recognize.
 */
@Composable
fun ScanTextBar(session: PdfSession, item: LibraryItem, ask: Int, show: (String) -> Unit) {
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
    val ink = LocalInkColors.current
    val library = session.repository.library
    val api = remember(library) { OcrBridge.of(library) }
    val path = item.path
    val docSettings = org.inkstead.app.ui.LocalAppSettings.current?.documents
    val offerOcr = docSettings?.offerScanOcr ?: true
    val selectedLangs = docSettings?.recognitionLanguages.orEmpty()
    val langs = remember(selectedLangs) { OcrBridge.languages(org.inkstead.app.recognize.HandwritingReaders.preferredLanguages(), selectedLangs) }
    var offer by remember(path) { mutableStateOf(false) }
    val state = ScanOcr.states[path]
    val lumen = lumenScan()
    var resultOpen by androidx.compose.runtime.saveable.rememberSaveable(path) { mutableStateOf(false) }
    var resultLanguages by remember(path) { mutableStateOf(langs) }
    val showNow by rememberUpdatedState(show)

    LaunchedEffect(context) { ScanOcr.attachBatteryContext(context) }

    fun start(overrideLanguages: List<String> = emptyList()) {
        offer = false
        val effective = if (overrideLanguages.isNotEmpty()) {
            OcrBridge.languages(org.inkstead.app.recognize.HandwritingReaders.preferredLanguages(), overrideLanguages)
        } else {
            langs
        }
        ScanOcr.start(library, path, session.currentPage, effective) { pages ->
            when {
                pages == null -> showNow(uiResources.getString(R.string.scan_ocr_failed))
                pages > 0 -> showNow(context.resources.getQuantityString(R.plurals.scan_ocr_done, pages, pages))
            }
        }
    }

    // A scan that was just saved: "Saved to School as Lab 4 worksheet.pdf", then recognition.
    LaunchedEffect(path, offerOcr) {
        val pending = ScanResults.take(path)
        // Saving a PDF still needs confirmation on builds without text recognition.
        if (pending != null) showNow(pending.message)
        if (api == null) return@LaunchedEffect
        if (pending?.recognize == true) {
            if (lumen) {
                resultOpen = true
                resultLanguages = pending.languages.ifEmpty { langs }
            }
            start(pending.languages)
            return@LaunchedEffect
        }
        if (!offerOcr || ScanOcr.states[path]?.running == true || path in dismissed) {
            offer = false
            return@LaunchedEffect
        }
        offer = withContext(Dispatchers.IO) {
            runCatching {
                val sample = minOf(ScanBarRule.SAMPLE, session.pageCount)
                val own = (session.doc as? OcrDocument)?.let { d -> (0 until sample).count { d.hasOwnText(it) } } ?: sample
                val done = api.ocrProgress(path, session.pageCount, emptyList()).first
                ScanBarRule.asks(sample, own, done, dismissed = false, enabled = offerOcr)
            }.getOrDefault(false)
        }
    }
    if (api == null) return
    LaunchedEffect(ask) { if (ask > 0) start() }

    // Each recognized page reads its text again, so selection and Find have it at once.
    DisposableEffect(session, path) {
        val listener: (String, Int) -> Unit = { p, page ->
            if (p == path) {
                (session.doc as? OcrDocument)?.forget(page)
                if (page == session.currentPage) session.loadPage(page)
            }
        }
        ScanOcr.addListener(listener)
        onDispose { ScanOcr.removeListener(listener) }
    }

    if (lumen && resultOpen && state != null) {
        var text by remember(path) { mutableStateOf<String?>(null) }
        LaunchedEffect(path, state.finished) {
            if (state.finished) {
                text = withContext(Dispatchers.IO) {
                    (0 until session.pageCount).mapNotNull { page ->
                        runCatching { api.ocrText(path, page)?.text }.getOrNull()?.takeIf { it.isNotBlank() }
                    }.joinToString("\n\n")
                }
            }
        }
        InkDialog({ resultOpen = false }, DialogProperties(usePlatformDefaultWidth = false)) {
            ScanRecognition(
                LibraryPaths.stem(path), LibraryPaths.parentOf(path), session.pageCount, resultLanguages, state, text,
                onBack = { resultOpen = false },
                onShare = {
                    val choice = PdfExportOptions(saveNext = false, share = true)
                    val failed = { showNow(uiResources.getString(R.string.doc_export_failed)) }
                    session.run({ runExport(context, session, item, choice) }, failed = { failed() }) { (_, file) ->
                        runCatching { shareFile(context, file) }.onFailure { failed() }
                    }
                },
                onCopy = { value ->
                    val clipboard = context.getSystemService(android.content.ClipboardManager::class.java)
                    clipboard.setPrimaryClip(android.content.ClipData.newPlainText(uiResources.getString(R.string.lumen_scan_copy), value))
                },
                onPause = {
                    when {
                        state.pausedForLowBattery -> ScanOcr.resumeNow(path)
                        state.paused -> ScanOcr.resume(path)
                        else -> ScanOcr.pause(path)
                    }
                },
            )
        }
    }

    if (state != null && (state.running || state.paused || state.pausedForLowBattery) && !state.finished) {
        val lowBattery = state.pausedForLowBattery
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
            modifier = Modifier
                .fillMaxWidth()
                .scanBanner().background(if (lowBattery) ink.warningContainer else ink.accentContainer)
                .padding(horizontal = Spacing.s4, vertical = Spacing.s2)
                .testTag(if (lowBattery) "scanOcrLowBatteryBar" else "scanOcrBar"),
        ) {
            if (lowBattery) {
                Icon(painterResource(R.drawable.ic_alert), contentDescription = null, tint = ink.warning, modifier = Modifier.size(20.dp))
            } else if (!state.paused) {
                CircularProgressIndicator(color = ink.accent, strokeWidth = 2.dp, modifier = Modifier.size(18.dp))
            }
            Column(Modifier.weight(1f).semantics { liveRegion = LiveRegionMode.Polite }) {
                val fg = if (lowBattery) ink.onSurface else ink.onAccentContainer
                Text(
                    when {
                        lowBattery -> stringResource(R.string.scan_ocr_low_battery_title)
                        state.paused -> stringResource(R.string.scan_ocr_paused, state.done, state.total)
                        else -> stringResource(R.string.scan_ocr_title, state.current, state.total)
                    },
                    style = MaterialTheme.typography.titleSmall,
                    fontWeight = FontWeight.SemiBold,
                    color = fg,
                    modifier = Modifier.testTag("scanOcrTitle"),
                )
                Text(
                    when {
                        lowBattery -> stringResource(R.string.scan_ocr_low_battery_body)
                        state.done == 0 -> stringResource(R.string.scan_ocr_first)
                        else -> pluralStringResource(R.plurals.scan_ocr_ready, state.done, state.done)
                    },
                    style = MaterialTheme.typography.bodySmall,
                    color = fg,
                )
                if (state.skipped > 0) {
                    Text(
                        pluralStringResource(R.plurals.scan_ocr_skipped, state.skipped, state.skipped),
                        style = MaterialTheme.typography.bodySmall,
                        color = fg,
                        modifier = Modifier.testTag("scanOcrSkipped"),
                    )
                }
                LinearProgressIndicator(
                    progress = { state.fraction },
                    color = if (lowBattery) ink.warning else ink.accent,
                    trackColor = ink.surfaceRaised,
                    modifier = Modifier.fillMaxWidth().padding(top = Spacing.s1),
                )
            }
            if (lowBattery) {
                InkButton(
                    stringResource(R.string.scan_ocr_resume_now),
                    { ScanOcr.resumeNow(path) },
                    style = InkButtonStyle.Secondary,
                    modifier = Modifier.heightIn(min = if (lumenScan()) 48.dp else 44.dp).testTag("scanOcrResumeNow"),
                )
            } else {
                InkButton(
                    stringResource(if (state.paused) R.string.scan_resume else R.string.scan_pause),
                    { if (state.paused) ScanOcr.resume(path) else ScanOcr.pause(path) },
                    style = InkButtonStyle.Secondary,
                    modifier = Modifier.heightIn(min = if (lumenScan()) 48.dp else 44.dp).testTag("scanOcrPause"),
                )
            }
        }
        if (!lumenScan()) HorizontalDivider(color = ink.outline)
    } else if (offer) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
            modifier = Modifier.fillMaxWidth().scanBanner().background(ink.warningContainer).padding(horizontal = Spacing.s4, vertical = Spacing.s2).testTag("scanAskBar"),
        ) {
            Icon(painterResource(R.drawable.ic_scan), contentDescription = null, tint = ink.onSurface, modifier = Modifier.size(20.dp))
            Column(Modifier.weight(1f)) {
                Text(stringResource(R.string.scan_bar_title), style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold, color = ink.onSurface)
                Text(stringResource(R.string.scan_bar_sub), style = MaterialTheme.typography.bodySmall, color = ink.onSurface)
            }
            InkButton(stringResource(R.string.scan_not_now), {
                    dismissed += path
                    offer = false
                    show(uiResources.getString(R.string.scan_later))
                }, style = InkButtonStyle.Quiet, modifier = Modifier.heightIn(min = if (lumenScan()) 48.dp else 44.dp).testTag("scanAskNotNow"))
            InkButton(stringResource(R.string.scan_bar_recognize), ::start, modifier = Modifier.heightIn(min = if (lumenScan()) 48.dp else 44.dp).testTag("scanAskRecognize"))
        }
        if (!lumenScan()) HorizontalDivider(color = ink.outline)
    }
}

/** True when the reader can offer More › Recognize text for this library. */
fun canRecognizeScans(library: InkLibraryHandle): Boolean = OcrBridge.of(library) != null
