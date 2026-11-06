// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.study

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Radius
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.ink.InkRect
import org.inkstead.app.knowledge.KbIconButton
import org.json.JSONObject

/*
 * "Source" in a review (flow 6 "Review" A3): the page a handwriting card was made from, beside
 * the card, with its strokes marked. A card typed in a note has no page to show.
 */

/** Where a handwriting card came from: the notebook, its page and the page's number. */
data class CardSource(val notebook: String, val page: String) {
    /** "Physics lab" for `School/Physics lab.ink`. */
    val title: String get() = notebook.substringAfterLast('/').removeSuffix(".ink")

    /** The page as the core keeps it next to the notebook's pages, for drawing. */
    val svg: String get() = "$notebook/$page.svg"

    companion object {
        /** `Biology.ink#page=p-…`, or null for anything else. */
        fun parse(link: String?): CardSource? {
            val l = link?.trim() ?: return null
            val hash = l.indexOf("#page=")
            if (hash <= 0) return null
            val notebook = l.substring(0, hash)
            val page = l.substring(hash + 6).substringBefore('&')
            if (!notebook.endsWith(".ink") || page.isEmpty()) return null
            return CardSource(notebook, page)
        }

        /** The page's number (from 1) in the notebook's `book.json`, or null. */
        fun pageNumber(bookJson: String, page: String): Int? = runCatching {
            val pages = JSONObject(bookJson).getJSONArray("pages")
            val list = (0 until pages.length()).map { pages.getJSONObject(it) }
                .sortedBy { it.optString("order") }
                .map { it.optString("id") }
            list.indexOf(page).takeIf { it >= 0 }?.plus(1)
        }.getOrNull()
    }
}

/** What the panel shows: the page, its size in points and where the card's strokes are. */
private class SourcePage(val image: ImageBitmap?, val width: Float, val height: Float, val number: Int?, val boxes: List<InkRect>)

@Composable
fun SourcePanel(card: Flashcard, repository: InkRepository, onOpen: () -> Unit, onClose: () -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    val source = remember(card.source) { CardSource.parse(card.source) } ?: return
    var page by remember(card.id) { mutableStateOf<SourcePage?>(null) }
    LaunchedEffect(card.id) {
        page = withContext(Dispatchers.IO) {
            val image = runCatching { CardImages.load(repository, source.svg, "") }.getOrNull()
            val svg = runCatching { repository.fileOf(source.svg)?.readText() }.getOrNull().orEmpty()
            val box = Regex("viewBox=\"0 0 ([0-9.]+) ([0-9.]+)\"").find(svg)
            val number = runCatching { repository.fileOf("${source.notebook}/book.json")?.readText() }.getOrNull()?.let { CardSource.pageNumber(it, source.page) }
            val boxes = runCatching {
                val id = repository.library.item(source.notebook).notebookId ?: return@runCatching emptyList()
                StudyBridge.library(repository.library).pageCardMarks(id, source.page)
                    .filter { it.block == card.block }
                    .map { it.bbox }
            }.getOrDefault(emptyList())
            SourcePage(image, box?.groupValues?.get(1)?.toFloatOrNull() ?: 595.28f, box?.groupValues?.get(2)?.toFloatOrNull() ?: 841.89f, number, boxes)
        }
    }
    Column(modifier.background(ink.surfaceSunken).testTag("studySource")) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s2), modifier = Modifier.fillMaxWidth().padding(start = Spacing.s4, end = Spacing.s1, top = Spacing.s2, bottom = Spacing.s2)) {
            Icon(painterResource(R.drawable.ic_kb_pen), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(16.dp))
            Column(Modifier.weight(1f)) {
                val number = page?.number
                Text(
                    if (number != null) stringResource(R.string.study_source_page, source.title, number) else stringResource(R.string.study_source_of, source.title),
                    style = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.SemiBold),
                    color = ink.onSurface,
                    maxLines = 1,
                    modifier = Modifier.semantics { heading() },
                )
                Text(stringResource(R.string.study_source_line), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted)
            }
            KbIconButton(R.drawable.ic_link, stringResource(R.string.study_open_source), tag = "studySourceOpen", onClick = onOpen)
            KbIconButton(R.drawable.ic_close, stringResource(R.string.study_close), tag = "studySourceClose", onClick = onClose)
        }
        Box(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = Spacing.s4, vertical = Spacing.s2)) {
            val p = page
            val image = p?.image
            if (p != null && image != null) {
                val label = stringResource(R.string.study_source_page_label, source.title)
                val shape = RoundedCornerShape(Radius.s)
                Box(Modifier.fillMaxWidth().aspectRatio(p.width / p.height).background(ink.page, shape).border(1.dp, ink.outline, shape).semantics { contentDescription = label }) {
                    Canvas(Modifier.fillMaxSize()) {
                        drawImage(image, dstSize = androidx.compose.ui.unit.IntSize(size.width.toInt(), size.height.toInt()))
                        // The card's strokes, boxed with a dashed line as in the prototype.
                        val k = size.width / p.width
                        for (b in p.boxes) {
                            val pad = 6f
                            drawRoundRect(
                                ink.accent,
                                topLeft = Offset((b.x - pad) * k, (b.y - pad) * k),
                                size = Size((b.width + 2 * pad) * k, (b.height + 2 * pad) * k),
                                cornerRadius = CornerRadius(4.dp.toPx()),
                                style = Stroke(1.5.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(5.dp.toPx(), 4.dp.toPx()))),
                            )
                        }
                    }
                }
            }
        }
    }
}
