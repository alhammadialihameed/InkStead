// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.reader

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.ui.SettingMenuRow
import org.inkstead.app.ui.SettingScope
import org.inkstead.app.ui.SettingTitle
import org.inkstead.app.ui.SettingsSectionHeader
import org.inkstead.inkdesign.InkSegmented
import org.inkstead.inkdesign.InkSwitchRow

/**
 * Settings › PDF and ePub (flow 8, `8:set-documents`, `8:set-phone-documents`): text size for new
 * books, PDF page turn, default page strip visibility, scan text recognition prompt, and two-finger
 * tap in a PDF. All stay on this device.
 */
@Composable
fun DocumentSettingsSection(documents: DocumentSettings) {
    val ink = LocalInkColors.current
    SettingsSectionHeader(stringResource(R.string.settings_group_documents), SettingScope.ThisDevice)
    Surface(
        color = ink.surfaceRaised,
        shape = MaterialTheme.shapes.large,
        modifier = Modifier.fillMaxWidth().testTag("documentSettings"),
    ) {
        Column {
            // 1. Text size for new books (90%, 100%, 115%, 130%).
            val sizes = DocumentSettings.BOOK_TEXT_SIZES
            Column(
                verticalArrangement = Arrangement.spacedBy(Spacing.s2),
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = Spacing.s4, vertical = Spacing.s3)
                    .testTag("settingsBookText"),
            ) {
                SettingTitle(
                    title = stringResource(R.string.doc_set_book_text),
                    detail = stringResource(R.string.doc_set_book_text_detail),
                )
                InkSegmented(
                    options = sizes.map { stringResource(R.string.doc_set_book_text_percent, it) },
                    selected = sizes.indexOf(documents.bookText).coerceAtLeast(0),
                    onSelect = { documents.updateBookText(sizes[it]) },
                    tags = sizes.map { "bookText-$it" },
                    modifier = Modifier.fillMaxWidth(),
                )
            }
            HorizontalDivider(color = ink.outline)
            // 2. Page turn for PDFs: Scroll / Page by page.
            val turns = PdfPageTurn.entries
            Column(
                verticalArrangement = Arrangement.spacedBy(Spacing.s2),
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = Spacing.s4, vertical = Spacing.s3)
                    .testTag("settingsPdfPageTurn"),
            ) {
                SettingTitle(
                    title = stringResource(R.string.doc_set_page_turn),
                    detail = stringResource(R.string.doc_set_page_turn_detail),
                )
                InkSegmented(
                    options = listOf(
                        stringResource(R.string.doc_set_page_turn_scroll),
                        stringResource(R.string.doc_set_page_turn_pages),
                    ),
                    selected = turns.indexOf(documents.pageTurn).coerceAtLeast(0),
                    onSelect = { documents.updatePageTurn(turns[it]) },
                    tags = turns.map { "pdfPageTurn-${it.stored}" },
                    modifier = Modifier.fillMaxWidth(),
                )
            }
            HorizontalDivider(color = ink.outline)
            // 3. Show the page strip by default.
            InkSwitchRow(
                title = stringResource(R.string.doc_set_show_page_strip),
                hint = stringResource(R.string.doc_set_show_page_strip_detail),
                checked = documents.showPageStrip,
                onCheckedChange = documents::updateShowPageStrip,
                modifier = Modifier.testTag("settingsShowPageStrip"),
            )
            HorizontalDivider(color = ink.outline)
            // 4. Offer to recognize text in scans.
            InkSwitchRow(
                title = stringResource(R.string.doc_set_offer_ocr),
                hint = stringResource(R.string.doc_set_offer_ocr_detail),
                checked = documents.offerScanOcr,
                onCheckedChange = documents::updateOfferScanOcr,
                modifier = Modifier.testTag("settingsOfferOcr"),
            )
            HorizontalDivider(color = ink.outline)
            // 5. Two-finger tap in a PDF (Nothing / Undo / Show or hide the page strip).
            val taps = PdfTwoFingerTap.entries
            SettingMenuRow(
                title = stringResource(R.string.doc_set_two_finger_tap),
                options = listOf(
                    stringResource(R.string.doc_set_tap_nothing),
                    stringResource(R.string.doc_set_tap_undo),
                    stringResource(R.string.doc_set_tap_page_strip),
                ),
                selected = taps.indexOf(documents.twoFingerTap).coerceAtLeast(0),
                onSelect = { documents.updateTwoFingerTap(taps[it]) },
                tag = "settingsPdfTwoFingerTap",
            )
        }
    }
}
