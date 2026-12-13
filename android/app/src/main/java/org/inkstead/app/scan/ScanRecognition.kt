// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.scan

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Icon
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import java.util.Locale
import org.inkstead.app.R
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.lumen.scan.scanPath
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkIconButton

/** Only for a newly saved PDF. Back always returns to the reader without stopping recognition. */
@Composable
internal fun ScanRecognition(
    title: String, folder: String, count: Int, languages: List<String>, state: OcrState, text: String?,
    onBack: () -> Unit, onShare: () -> Unit, onCopy: (String) -> Unit, onPause: () -> Unit,
) {
    val ink = LocalInkColors.current
    val locale = LocalConfiguration.current.locales[0]
    val names = languages.joinToString(", ") { Locale.forLanguageTag(it).getDisplayLanguage(locale).replaceFirstChar { c -> c.titlecase(locale) } }
    val complete = state.finished && text != null
    val error = !state.running && !state.paused && !state.finished
    Column(
        Modifier.fillMaxSize().background(ink.surface).windowInsetsPadding(WindowInsets.safeDrawing).testTag("scanRecognition"),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Row(Modifier.fillMaxWidth().padding(8.dp), verticalAlignment = Alignment.CenterVertically) {
            InkIconButton(painterResource(R.drawable.ic_back), stringResource(R.string.scan_back), onBack, Modifier.testTag("scanResultBack"))
            Column(Modifier.weight(1f)) {
                Text(scanPath(title), style = MaterialTheme.typography.titleMedium, color = ink.onSurface,
                    maxLines = 2, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis, modifier = Modifier.semantics { heading() })
                Text(listOf(stringResource(R.string.lumen_scan_pdf), pluralStringResource(R.plurals.scan_pages, count, count), scanPath(folder))
                    .filter { it.isNotBlank() }.joinToString(" · "), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted,
                    maxLines = 2, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
            }
            InkIconButton(painterResource(R.drawable.ic_copy), stringResource(R.string.lumen_scan_copy),
                { text?.let(onCopy) }, Modifier.testTag("scanCopy"), enabled = !text.isNullOrBlank())
            InkIconButton(painterResource(R.drawable.ic_share), stringResource(R.string.reader_share), onShare, Modifier.testTag("scanShare"))
        }
        Column(
            Modifier.widthIn(max = 760.dp).fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 8.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Column(
                Modifier.fillMaxWidth().background(ink.accentContainer, RoundedCornerShape(20.dp)).padding(horizontal = 18.dp, vertical = 16.dp)
                    .semantics { liveRegion = LiveRegionMode.Polite },
                verticalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Icon(painterResource(if (complete) R.drawable.ic_check else R.drawable.ic_text), null, Modifier.size(22.dp), tint = ink.onAccentContainer)
                    Text(
                        when {
                            error -> stringResource(R.string.scan_ocr_failed)
                            state.pausedForLowBattery -> stringResource(R.string.scan_ocr_low_battery_title)
                            state.paused -> stringResource(R.string.scan_ocr_paused, state.done, state.total)
                            complete && text.isNullOrBlank() -> stringResource(R.string.lumen_scan_empty_text)
                            complete -> stringResource(R.string.lumen_scan_recognized)
                            else -> stringResource(R.string.lumen_scan_recognizing)
                        },
                        color = ink.onAccentContainer, style = MaterialTheme.typography.titleMedium,
                    )
                }
                if (!error && !complete) {
                    Text(if (state.pausedForLowBattery) stringResource(R.string.scan_ocr_low_battery_body)
                        else stringResource(R.string.lumen_scan_progress, names, state.current.coerceAtLeast(1), state.total.takeIf { it > 0 } ?: count),
                        style = MaterialTheme.typography.bodyMedium, color = ink.onAccentContainer)
                    LinearProgressIndicator(progress = { state.fraction }, modifier = Modifier.fillMaxWidth(), color = ink.accentFill)
                    if (!state.finished) InkButton(stringResource(if (state.paused) R.string.scan_resume else R.string.scan_pause),
                        onPause, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("scanResultPause"))
                } else if (!text.isNullOrBlank()) {
                    Text(stringResource(R.string.lumen_scan_searchable), color = ink.onAccentContainer, style = MaterialTheme.typography.bodyMedium)
                }
                if (state.skipped > 0) Text(pluralStringResource(R.plurals.scan_ocr_skipped, state.skipped, state.skipped), color = ink.onAccentContainer)
            }
            if (!text.isNullOrBlank()) SelectionContainer {
                Text(text, color = ink.onSurface, fontSize = 15.sp, lineHeight = 23.sp,
                    modifier = Modifier.fillMaxWidth().background(ink.surfaceSunken, RoundedCornerShape(20.dp))
                        .padding(horizontal = 18.dp, vertical = 16.dp).testTag("scanRecognizedText"))
            }
        }
    }
}
