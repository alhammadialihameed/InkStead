// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.study

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Path
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import org.inkstead.app.canvas.Overlay
import org.inkstead.app.canvas.OverlayItem
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.InkPoint
import org.inkstead.app.ink.InkRect
import org.inkstead.app.ink.PenTool
import org.inkstead.app.ink.StrokeStyle
import org.inkstead.app.ink.StrokeView

/*
 * M7 in the notebook (flow 6 "Make" and "Tape"): a lasso becomes a flashcard (LRN-06) or an
 * occlusion card (LRN-07), quick mode makes one card from every two lassos, tape on a page turns
 * into occlusion cards, and pages show which of their strokes became cards.
 */

/** A side picked with the lasso: what the core needs and a picture of it. */
class LassoSide(val selection: InkSelectionInfo, val image: ImageBitmap?)

/** The card being made in the panel. */
data class CardDraft(
    val question: LassoSide? = null,
    val convertQuestion: Boolean = false,
    val questionText: String = "",
    /** True when handwriting recognition could not read the question strokes (`6:card-maker-unread`). */
    val questionUnread: Boolean = false,
    val answerMode: AnswerMode = AnswerMode.Type,
    val answer: LassoSide? = null,
    val answerText: String = "",
    val deckFile: String = "",
    val bothWays: Boolean = false,
    val quick: Boolean = false,
    /** The next lasso is the answer (Select on page, or quick mode). */
    val waitingForAnswer: Boolean = false,
    val saving: Boolean = false,
) {
    enum class AnswerMode { Select, Type, Write }

    fun ready(written: Boolean): Boolean {
        val questionReady = if (convertQuestion) questionText.isNotBlank() else question != null
        val answerReady = when (answerMode) {
            AnswerMode.Select -> answer != null
            AnswerMode.Type -> answerText.isNotBlank()
            AnswerMode.Write -> written
        }
        return questionReady && answerReady
    }

    /** Applies recognized text for the lassoed question; marks unread when empty. */
    fun acceptQuestionRecognition(recognized: String?): CardDraft {
        if (!convertQuestion || questionText.isNotBlank()) return this
        val cleaned = recognized.orEmpty().trim()
        return if (cleaned.isEmpty()) {
            copy(questionUnread = true)
        } else {
            copy(questionText = cleaned, questionUnread = false)
        }
    }

    /** Switches to manual typed question entry after handwriting couldn't be read. */
    fun useQuestionAsText(): CardDraft = copy(convertQuestion = true, questionUnread = false)
}

/** The occlusion card being made over a lassoed picture. */
data class OcclusionDraft(
    val side: LassoSide,
    val shapes: List<OcclusionShape> = emptyList(),
    val hideAll: Boolean = true,
    val deckFile: String = "",
)

/** The cards of one open notebook: the panel's draft, the occlusion editor and the page marks. */
class NotebookCards(private val repository: InkRepository, private val controller: EditorController) {
    var draft by mutableStateOf<CardDraft?>(null)
    var occlusion by mutableStateOf<OcclusionDraft?>(null)
    var quickMade by mutableIntStateOf(0)
        private set
    var pageMarks by mutableStateOf<List<PageCardMarkInfo>>(emptyList())
        private set

    /** The cards quick mode saved since it started, newest first (Make A2's "Made here"). */
    var madeHere by mutableStateOf<List<MadeHere>>(emptyList())
        private set

    /** What the tape last turned into, until the card is closed (Tape A3). */
    var tapeMade by mutableStateOf<MadeCards?>(null)

    /**
     * "Lasso picks cards" (flow 6 "Make" A1): while on, each lasso goes straight to the card
     * panel, the question first, then the answer when the panel asks for one.
     */
    var picking by mutableStateOf(false)

    /** A lasso just made: hands it to the panel. True when it was taken. */
    suspend fun lassoMade(): Boolean = when {
        draft != null -> {
            lassoForCard()
            true
        }
        picking -> startFlashcard()
        else -> false
    }

    /** The tape strips on the page now open. */
    val tapeStrips: Int get() = controller.scene.strokes().count { it.style.tool == PenTool.Tape }

    /** The strokes of the current lasso, tape apart from ink. */
    private fun selected(): Pair<List<StrokeView>, List<StrokeView>> {
        val ids = controller.state.selection?.ids.orEmpty()
        val strokes = ids.mapNotNull { controller.scene[it] }
        return strokes.partition { it.style.tool != PenTool.Tape }
    }

    /** The current lasso as a side of a card, or null when it holds no ink. */
    fun lassoSide(): LassoSide? {
        val (ink, _) = selected()
        if (ink.isEmpty()) return null
        val box = ink.map { it.bbox }.reduce(InkRect::union)
        val page = controller.state.currentPage.id
        return LassoSide(InkSelectionInfo(controller.notebookId, page, ink.map { it.id }, box), strokePicture(ink))
    }

    /** "Make flashcard": the lasso is the question and the panel opens. False when nothing is lassoed. */
    suspend fun startFlashcard(): Boolean {
        val side = lassoSide() ?: return false
        var d = draft ?: CardDraft(deckFile = defaultDeck())
        d = d.copy(question = side, answer = null, waitingForAnswer = d.quick || d.answerMode == CardDraft.AnswerMode.Select)
        if (d.waitingForAnswer) d = d.copy(answerMode = CardDraft.AnswerMode.Select)
        draft = d
        controller.clearSelection()
        return true
    }

    /**
     * A lasso made while the panel waits: the answer, or in quick mode the next question. True
     * when quick mode now has a whole card to save.
     */
    fun lassoForCard(): Boolean {
        val d = draft ?: return false
        if (d.question != null && !d.waitingForAnswer) return false
        val side = lassoSide() ?: return false
        draft = if (d.question == null) {
            d.copy(question = side, waitingForAnswer = true, answerMode = CardDraft.AnswerMode.Select)
        } else {
            d.copy(answer = side, waitingForAnswer = false)
        }
        controller.clearSelection()
        return draft?.quick == true && draft?.answer != null
    }

    /** Saves the card; returns null, or the error's message. */
    suspend fun save(written: List<WrittenInk>): String? {
        val d = draft ?: return null
        val questionSide = when {
            d.convertQuestion && d.questionText.isNotBlank() -> {
                val typed = d.questionText.trim()
                d.question?.let { InkCardSide.Selection(it.selection, text = typed) } ?: InkCardSide.Text(typed)
            }
            d.question != null -> InkCardSide.Selection(d.question.selection)
            else -> return null
        }
        val answer = when (d.answerMode) {
            CardDraft.AnswerMode.Select -> InkCardSide.Selection(d.answer?.selection ?: return null)
            CardDraft.AnswerMode.Type -> InkCardSide.Text(d.answerText.trim())
            CardDraft.AnswerMode.Write -> InkCardSide.Written(written)
        }
        draft = d.copy(saving = true)
        val card = NewInkCardInfo(questionSide, answer, d.deckFile, d.bothWays)
        return runCatching { repository.studying { makeInkCard(card) } }.fold(
            onSuccess = {
                quickMade++
                if (d.quick) madeHere = QuickSteps.add(madeHere, MadeHere(d.question?.image, d.answer?.image))
                draft = if (d.quick) CardDraft(answerMode = CardDraft.AnswerMode.Select, deckFile = d.deckFile, bothWays = d.bothWays, quick = true) else null
                refreshMarks()
                null
            },
            onFailure = {
                draft = d.copy(saving = false)
                it.message ?: it.javaClass.simpleName
            },
        )
    }

    /** Closes the panel; returns how many cards quick mode made. */
    fun end(): Int {
        val made = if (draft?.quick == true) quickMade else 0
        draft = null
        quickMade = 0
        madeHere = emptyList()
        return made
    }

    /** "Occlusion card": the lassoed ink is the picture, tape in the lasso the first shapes. */
    suspend fun startOcclusion(): Boolean {
        val (ink, tape) = selected()
        val strokes = ink.ifEmpty { tape }
        if (strokes.isEmpty()) return false
        val page = controller.state.currentPage.id
        val box = (ink + tape).map { it.bbox }.reduce(InkRect::union)
        val side = LassoSide(InkSelectionInfo(controller.notebookId, page, ink.map { it.id }, box), strokePicture(strokes))
        // The core draws the picture around the ink with a margin of 4 pt; shapes are relative to it.
        val inkBox = strokes.map { it.bbox }.reduce(InkRect::union).let { InkRect(it.x - 4, it.y - 4, it.width + 8, it.height + 8) }
        val shapes = if (tape.isEmpty()) {
            emptyList()
        } else {
            runCatching { repository.studying { pageTapeMasks(controller.notebookId, page, inkBox) } }.getOrDefault(emptyList())
                .filter { it.width > 0 && it.height > 0 }
                .mapIndexed { i, s -> s.copy(id = i + 1) }
        }
        occlusion = OcclusionDraft(side, shapes, deckFile = defaultDeck())
        controller.clearSelection()
        return true
    }

    /** Saves the occlusion card; returns how many cards it made, or the error. */
    suspend fun saveOcclusion(): Result<Int> {
        val d = occlusion ?: return Result.success(0)
        if (d.shapes.isEmpty()) return Result.success(0)
        val mode = if (d.hideAll) "hide-all-guess-one" else "hide-one-guess-one"
        val notebook = controller.notebookId
        return runCatching { repository.studying { makeOcclusionCard(d.side.selection, d.shapes, mode, d.deckFile, notebook) } }
            .map {
                occlusion = null
                refreshMarks()
                d.shapes.size
            }
    }

    /** "Make occlusion cards from tape" for the page now open; returns how many. */
    suspend fun occlusionFromTape(): Result<Int> {
        val count = tapeStrips
        val page = controller.state.currentPage.id
        return runCatching { repository.studying { occlusionFromTape(controller.notebookId, page, "") } }
            .map {
                tapeMade = MadeCards(it.deckFile, it.block, count)
                refreshMarks()
                count
            }
    }

    /** The marks and the tape count of the page now open. */
    suspend fun refreshMarks() {
        val page = controller.state.currentPage.id
        val notebook = controller.notebookId
        pageMarks = runCatching { repository.studying { pageCardMarks(notebook, page) } }.getOrDefault(emptyList())
        CardPageMarks.set(page, pageMarks.map { it.bbox })
    }

    private suspend fun defaultDeck(): String =
        runCatching { repository.studying { defaultDeckFile(controller.notebookId) } }.getOrDefault("")

    /** Deck files in `Flashcards/`, the notebook's own first. */
    suspend fun deckFiles(): List<String> {
        val own = draft?.deckFile ?: occlusion?.deckFile
        val files = runCatching {
            repository.io { listFolder("Flashcards", org.inkstead.app.library.SortOrder.Default) }
        }.getOrDefault(emptyList()).map { it.path }.filter { it.endsWith(".md") }
        return (listOfNotNull(own?.takeIf { it.isNotEmpty() }) + files).distinct()
    }
}

/** "Make cards" on the Study overview: the next notebook that opens starts with the lasso picking cards. */
object CardPicking {
    var pendingPath by mutableStateOf<String?>(null)

    /** True once, when [path] is the notebook "Make cards" opened. */
    fun take(path: String): Boolean {
        if (pendingPath != path) return false
        pendingPath = null
        return true
    }
}

/** Which strokes of each page became cards, for the small mark the page draws beside them. */
object CardPageMarks {
    private val marks = HashMap<String, List<InkRect>>()
    private const val EDGE = 0xFF2C8C99.toInt()
    private const val FILL = 0xE6FFFFFF.toInt()

    @Synchronized
    fun set(page: String, boxes: List<InkRect>) {
        marks[page] = boxes
    }

    /** A small card at the top end corner of each card's strokes. */
    @Synchronized
    fun overlay(page: String): Overlay {
        val boxes = marks[page].orEmpty()
        if (boxes.isEmpty()) return Overlay.Empty
        return Overlay(
            boxes.flatMap { b ->
                val x1 = b.right + 6
                val y0 = b.y - 6
                val w = 12f
                val h = 9f
                listOf(
                    OverlayItem.Line(floatArrayOf(x1 + 2, y0 - 2, x1 + w + 2, y0 - 2, x1 + w + 2, y0 + h - 2, x1 + 2, y0 + h - 2), EDGE, widthPx = 1.2f, closed = true, fillArgb = FILL),
                    OverlayItem.Line(floatArrayOf(x1, y0, x1 + w, y0, x1 + w, y0 + h, x1, y0 + h), EDGE, widthPx = 1.2f, closed = true, fillArgb = FILL),
                )
            },
        )
    }
}

/** The selected strokes drawn on white, with a small margin, sharp enough for a full-screen editor. */
fun strokePicture(strokes: List<StrokeView>): ImageBitmap? {
    if (strokes.isEmpty()) return null
    val box = strokes.map { it.bbox }.reduce(InkRect::union)
    val margin = 6f
    // Four pixels a point, less for a large selection so the picture stays under 4096 px.
    val scale = minOf(4f, 4096f / (maxOf(box.width, box.height) + 2 * margin))
    val w = ((box.width + 2 * margin) * scale).toInt().coerceAtLeast(1)
    val h = ((box.height + 2 * margin) * scale).toInt().coerceAtLeast(1)
    val bitmap = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
    val canvas = Canvas(bitmap)
    canvas.drawColor(android.graphics.Color.WHITE) // ink-content: the card's picture of the page on white paper, as it prints
    canvas.scale(scale, scale)
    canvas.translate(margin - box.x, margin - box.y)
    val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.FILL }
    for (s in strokes) {
        val o = s.outline
        if (o.size < 6) continue
        val path = Path().apply {
            moveTo(o[0], o[1])
            var i = 2
            while (i + 1 < o.size) {
                lineTo(o[i], o[i + 1])
                i += 2
            }
            close()
        }
        paint.color = parseColor(s.style.color)
        paint.alpha = (paint.alpha * s.opacity * if (s.style.tool == PenTool.Highlighter) 0.4f else 1f).toInt().coerceIn(0, 255)
        canvas.drawPath(path, paint)
    }
    return bitmap.asImageBitmap()
}

/** `#RRGGBBAA` (or `#RRGGBB`) as an Android color. */
private fun parseColor(hex: String): Int {
    val h = hex.removePrefix("#")
    val v = h.toLongOrNull(16) ?: return android.graphics.Color.BLACK // ink-content: a stroke color the file can't name is drawn black ink
    return when (h.length) {
        8 -> ((v and 0xFF) shl 24 or (v shr 8)).toInt()
        6 -> (0xFF000000 or v).toInt()
        else -> android.graphics.Color.BLACK // ink-content: a stroke color the file can't name is drawn black ink
    }
}

/** Points written in the panel's pad (px) as strokes for the core, in pt at [density]. */
fun writtenInk(strokes: List<List<Offset>>, density: Float): List<WrittenInk> {
    val style = StrokeStyle(PenTool.Ballpoint, "#1A1A1AFF", 1.5f)
    return strokes.filter { it.isNotEmpty() }.map { points ->
        WrittenInk(style, points.mapIndexed { i, p -> InkPoint(p.x / density, p.y / density, 0.5f, 1.2f, 0f, i * 8) })
    }
}
