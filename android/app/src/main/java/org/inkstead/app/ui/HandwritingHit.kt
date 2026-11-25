// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Fill
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.editor.Thumbnail
import org.inkstead.app.editor.loadThumbnail
import org.inkstead.app.search.InkCrop
import org.inkstead.app.search.PageWords
import org.inkstead.app.search.RecognizedWords
import org.inkstead.app.search.SourceHit

/** What a handwriting hit can show: the strip of ink with the words boxed, or nothing to draw. */
class HitInk(val crop: InkCrop, val page: Thumbnail)

/**
 * Loads the ink of a handwriting hit (flow 5, Search A1 and A4): the line the word is on, from
 * the page's saved picture, when the recognizer placed the word on the page. Null when it read
 * the page as a whole (no word places) or the page has no picture yet.
 */
@Composable
fun rememberHitInk(hit: SourceHit, repository: InkRepository?): HitInk? {
    val ink by produceState<HitInk?>(null, hit, repository) {
        val pageId = hit.pageId
        value = if (repository == null || pageId == null || hit.boxes.isEmpty()) {
            null
        } else {
            withContext(Dispatchers.IO) {
                runCatching {
                    val words = PageWords.load(repository, hit.path, pageId)
                    val crop = RecognizedWords.crop(words, hit.boxes, pad = 10f) ?: return@runCatching null
                    val svg = repository.fileOf("${hit.path}/$pageId.svg")?.takeIf { it.isFile }?.readText() ?: return@runCatching null
                    loadThumbnail(svg)?.let { HitInk(crop, it) }
                }.getOrNull()
            }
        }
    }
    return ink
}

/** The strip of ink with the found words on the highlighter's yellow, ringed in dark ink (A1). */
@Composable
fun HitInkStrip(ink: HitInk, label: String, modifier: Modifier = Modifier) {
    val colors = LocalInkColors.current
    val area = ink.crop.area
    Canvas(
        modifier
            .heightIn(max = 44.dp)
            .height(40.dp)
            .aspectRatio((area.width / area.height).coerceIn(1f, 12f))
            .widthIn(max = 320.dp)
            .clip(RoundedCornerShape(6.dp))
            .background(colors.page)
            .semantics { contentDescription = label }
            .testTag("hitInk"),
    ) {
        val k = minOf(size.width / area.width, size.height / area.height)
        val ox = (size.width - area.width * k) / 2
        val oy = (size.height - area.height * k) / 2
        // The words first, so the ink stays on top of the yellow.
        for (b in ink.crop.marks) {
            drawRoundRect(
                HIT_FILL,
                Offset(ox + (b.x - 3 - area.x) * k, oy + (b.y - 3 - area.y) * k),
                Size((b.width + 6) * k, (b.height + 6) * k),
                CornerRadius(4.dp.toPx()),
                alpha = 0.7f,
            )
        }
        clipRect {
            withTransform({
                translate(ox, oy)
                scale(k, k, pivot = Offset.Zero)
                translate(-area.x, -area.y)
            }) {
                for ((path, shape) in ink.page.paths) {
                    // Ink only: the paper's lines are stroked and its white sheet would cover the
                    // yellow; the ink is filled.
                    shape.fill?.takeIf { it != PAPER_WHITE }?.let { drawPath(path, Color(it), style = Fill) }
                }
            }
        }
        for (b in ink.crop.marks) {
            drawRoundRect(
                colors.onSurface,
                Offset(ox + (b.x - 3 - area.x) * k, oy + (b.y - 3 - area.y) * k),
                Size((b.width + 6) * k, (b.height + 6) * k),
                CornerRadius(4.dp.toPx()),
                style = Stroke(1.5.dp.toPx()),
            )
        }
    }
}

/** The highlighter's yellow under found words, in every theme (the page stays paper-white). */
private val HIT_FILL = org.inkstead.app.design.InkTokens.Ink.hlYellow

/** The sheet the saved page picture starts with. */
private const val PAPER_WHITE = 0xFFFFFFFF.toInt()
