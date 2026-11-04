// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.study

import android.graphics.BitmapFactory
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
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
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDirection
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.ReadingFont
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.knowledge.KnowledgeBridge
import org.inkstead.app.library.LibraryPaths
import java.util.concurrent.ConcurrentHashMap

/*
 * A side of a flashcard: Markdown text in the reading font, with image embeds (handwriting
 * snapshots as SVG, pictures as PNG) drawn inline and cloze gaps shown as a soft box or filled in.
 */

/** The pieces of a card side, line by line. */
sealed interface CardPiece {
    data class Text(val text: String) : CardPiece
    data class Image(val target: String) : CardPiece

    companion object {
        /** Splits Markdown into text runs and image embeds (`![[x]]`, `![](x)`). */
        fun parse(markdown: String): List<CardPiece> {
            val out = mutableListOf<CardPiece>()
            val text = mutableListOf<String>()
            fun flush() {
                val joined = text.joinToString("\n").trim()
                if (joined.isNotEmpty()) out += Text(joined)
                text.clear()
            }
            for (raw in markdown.split('\n')) {
                val target = embedTarget(raw.trim())
                if (target != null) {
                    flush()
                    out += Image(target)
                } else {
                    text += raw
                }
            }
            flush()
            return out
        }

        fun embedTarget(line: String): String? {
            if (line.startsWith("![[") && line.endsWith("]]")) {
                return line.substring(3, line.length - 2).substringBefore('|').trim()
            }
            if (line.startsWith("![") && line.endsWith(")")) {
                val open = line.indexOf("](").takeIf { it > 0 } ?: return null
                val inner = line.substring(open + 2, line.length - 1).substringBefore(' ')
                return runCatching { java.net.URLDecoder.decode(inner.replace("+", "%2B"), "UTF-8") }.getOrDefault(inner)
            }
            return null
        }

        /** The first line of text on a card, for lists ("Handwriting" when there is none). */
        fun firstLine(markdown: String, handwriting: String): String =
            parse(markdown).filterIsInstance<Text>().firstOrNull()?.text?.lineSequence()?.first()?.replace("[...]", "…")?.replace("==", "")
                ?: handwriting
    }
}

/** Card images read once per session; cleared when a session ends or its images are drawn again. */
object CardImages {
    private val images = ConcurrentHashMap<String, ImageBitmap>()

    /**
     * Loads [target] next to [note], from the library root, or where the library resolves it as
     * a wikilink (a quiz from a deck has no note). Off the main thread.
     */
    fun load(repository: InkRepository, target: String, note: String): ImageBitmap? {
        val key = note + "\u0000" + target
        images[key]?.let { return it }
        val folder = LibraryPaths.parentOf(note)
        val linked = sequence { runCatching { repository.library.resolveLink(target, note) }.getOrNull()?.let { yield(it) } }
        for (path in sequenceOf(if (folder.isEmpty()) target else "$folder/$target", target) + linked) {
            val file = repository.fileOf(path)?.takeIf { it.isFile } ?: continue
            val bytes = runCatching { file.readBytes() }.getOrNull() ?: continue
            val png = if (path.endsWith(".svg", ignoreCase = true)) {
                runCatching { KnowledgeBridge.core.svgToPng(String(bytes), 3f) }.getOrNull() ?: continue
            } else {
                bytes
            }
            val bitmap = BitmapFactory.decodeByteArray(png, 0, png.size)?.asImageBitmap() ?: continue
            images[key] = bitmap
            return bitmap
        }
        return null
    }

    fun clear() = images.clear()
}

/** One side of a card. [prominent] is a front; [cloze] boxes the gaps. */
@Composable
fun CardSide(
    markdown: String,
    notePath: String,
    repository: InkRepository,
    modifier: Modifier = Modifier,
    prominent: Boolean = true,
    cloze: Boolean = false,
    revision: Int = 0,
    tile: Boolean = false,
) {
    val ink = LocalInkColors.current
    // A question as the prototype sets it, an answer a little smaller, and on a deck tile of
    // the shelf a centred headline.
    val style = TextStyle(
        fontFamily = ReadingFont,
        fontSize = if (tile) 17.sp else if (prominent) 28.sp else 22.sp,
        lineHeight = if (tile) 23.sp else if (prominent) 37.sp else 30.sp,
        fontWeight = FontWeight.SemiBold,
        color = ink.onSurface,
        textAlign = if (tile) TextAlign.Center else TextAlign.Unspecified,
        // Each paragraph takes its own direction (an Arabic question, a Dutch answer).
        textDirection = TextDirection.Content,
    )
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(Spacing.s3)) {
        for (piece in remember(markdown) { CardPiece.parse(markdown) }) {
            when (piece) {
                is CardPiece.Text -> Text(
                    inlineMarkdown(piece.text, cloze, ink.accentContainer, ink.onAccentContainer),
                    style = style,
                    modifier = Modifier.fillMaxWidth(),
                )
                is CardPiece.Image -> CardImage(repository, piece.target, notePath, if (prominent) 220 else 180, revision)
            }
        }
    }
}

@Composable
private fun CardImage(repository: InkRepository, target: String, notePath: String, maxHeight: Int, revision: Int) {
    val ink = LocalInkColors.current
    var image by remember(target, notePath, revision) { mutableStateOf<ImageBitmap?>(null) }
    var missing by remember(target, notePath, revision) { mutableStateOf(false) }
    LaunchedEffect(target, notePath, revision) {
        image = withContext(Dispatchers.IO) { CardImages.load(repository, target, notePath) }
        missing = image == null
    }
    val label = stringResource(R.string.study_handwriting)
    val shape = RoundedCornerShape(InkTokens.Radius.s)
    image?.let {
        Image(
            it,
            contentDescription = label,
            contentScale = ContentScale.Fit,
            alignment = Alignment.CenterStart,
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(max = maxHeight.dp)
                .background(ink.page, shape)
                .padding(Spacing.s2),
        )
    }
    if (missing) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(Spacing.s1),
            modifier = Modifier.background(ink.surfaceSunken, shape).padding(Spacing.s2).semantics { contentDescription = target },
        ) {
            Icon(painterResource(R.drawable.ic_image), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(16.dp))
            Text(target, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
        }
    }
}

/**
 * The inline Markdown a card uses: `**bold**`, `*italic*`, `` `code` ``, and for cloze cards
 * `==gap==` (the filled-in answer) and `[...]` (the empty gap), both in a tinted box.
 */
fun inlineMarkdown(text: String, cloze: Boolean, gap: androidx.compose.ui.graphics.Color, onGap: androidx.compose.ui.graphics.Color): AnnotatedString = buildAnnotatedString {
    var i = 0
    var bold = false
    var italic = false
    var highlight = false
    fun style() = SpanStyle(
        fontWeight = if (bold) FontWeight.Bold else null,
        fontStyle = if (italic) FontStyle.Italic else null,
        background = if (highlight) gap else androidx.compose.ui.graphics.Color.Unspecified,
        color = if (highlight) onGap else androidx.compose.ui.graphics.Color.Unspecified,
    )
    while (i < text.length) {
        when {
            text.startsWith("**", i) -> { bold = !bold; i += 2 }
            text.startsWith("==", i) -> { highlight = !highlight; i += 2 }
            cloze && text.startsWith("[...]", i) -> {
                withStyle(SpanStyle(background = gap)) { append(" … ") }
                i += 5
            }
            text[i] == '`' -> {
                val end = text.indexOf('`', i + 1)
                if (end < 0) {
                    append('`')
                    i++
                } else {
                    withStyle(SpanStyle(fontFamily = FontFamily.Monospace)) { append(text, i + 1, end) }
                    i = end + 1
                }
            }
            italicMark(text, i, italic) -> {
                italic = !italic
                i++
            }
            else -> {
                val start = i
                while (i < text.length && text[i] !in "*_=`[" ) i++
                if (i == start) i++
                withStyle(style()) { append(text, start, i) }
            }
        }
    }
}

/** True when the `*` or `_` at [i] opens or closes italics (`_` only around words, not in `snake_case`). */
private fun italicMark(text: String, i: Int, open: Boolean): Boolean {
    val c = text[i]
    val next = text.getOrNull(i + 1)
    val prev = text.getOrNull(i - 1)
    return when (c) {
        '*' -> open || (next != null && !next.isWhitespace())
        '_' -> if (open) next == null || !next.isLetterOrDigit() else (prev == null || prev.isWhitespace()) && next != null && !next.isWhitespace()
        else -> false
    }
}
