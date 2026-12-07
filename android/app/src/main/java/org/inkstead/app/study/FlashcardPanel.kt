// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.study

import org.inkstead.inkdesign.FlashcardTokens
import androidx.compose.foundation.Canvas
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.draw.clip
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.clickable
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch
import org.inkstead.app.R
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.design.InkTokens.Radius
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.knowledge.KbChip
import org.inkstead.app.knowledge.KbIconButton
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkSwitch
import org.inkstead.inkdesign.InkTextField

/*
 * The panel, the editor and the menu items save in the editor's [CoroutineScope]: they close when
 * a card is saved, and their own scope would end before the page's marks are read again.
 *
 * The "New flashcard" panel beside the page (flow 6 "Make" A1 and A2): the question from the
 * lasso, the answer selected on the page, typed or written, the deck, the direction and quick
 * mode. Android has no handwriting recognizer, so "Convert to text" is not offered here.
 */

@OptIn(ExperimentalLayoutApi::class)
@Composable
fun FlashcardPanel(cards: NotebookCards, scope: CoroutineScope, onToast: (String) -> Unit, modifier: Modifier = Modifier) {
    val draft = cards.draft ?: return
    val ink = LocalInkColors.current
    val density = LocalDensity.current.density
    val written = remember { ScratchModel() }
    val questionFocus = remember { FocusRequester() }
    var focusQuestionField by remember { mutableStateOf(false) }
    var decks by remember { mutableStateOf<List<String>>(emptyList()) }
    var deckMenu by remember { mutableStateOf(false) }
    val saved = stringResource(R.string.study_saved)
    val failed = stringResource(R.string.study_card_failed)
    val resources = LocalContext.current.resources
    LaunchedEffect(Unit) { decks = cards.deckFiles() }

    fun close() {
        val made = cards.end()
        if (made > 0) onToast(resources.getQuantityString(R.plurals.study_cards_made, made, made))
    }

    fun update(change: (CardDraft) -> CardDraft) {
        cards.draft = cards.draft?.let(change)
    }

    fun save() {
        val strokes = writtenInk(written.strokes.toList(), density)
        val quick = draft.quick
        scope.launch {
            val error = cards.save(strokes)
            if (error != null) {
                onToast("$failed: $error")
            } else {
                written.clear()
                if (!quick) onToast(saved)
            }
        }
    }

    Column(modifier.background(ink.surface).testTag("flashcardPanel")) {
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth().padding(start = Spacing.s4, end = Spacing.s1, top = Spacing.s1)) {
            Text(
                stringResource(if (draft.quick) R.string.study_quick_mode else R.string.study_new_flashcard),
                style = MaterialTheme.typography.titleMedium,
                color = ink.onSurface,
                modifier = Modifier.weight(1f),
            )
            KbIconButton(R.drawable.ic_close, stringResource(R.string.study_close), tag = "cardClose") { close() }
        }
        HorizontalDivider(color = ink.outline)
        Column(
            verticalArrangement = Arrangement.spacedBy(Spacing.s4),
            modifier = Modifier.weight(1f, fill = false).verticalScroll(rememberScrollState()).padding(Spacing.s4),
        ) {
            if (draft.quick) QuickHint(draft, cards.quickMade)
            Section(stringResource(R.string.study_question_from_lasso)) {
                SidePicture(draft.question, stringResource(R.string.study_lasso_question), note = stringResource(R.string.study_ink_kept))
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
                    modifier = Modifier.fillMaxWidth(),
                ) {
                    Text(
                        stringResource(R.string.study_convert_question),
                        style = MaterialTheme.typography.bodyMedium,
                        color = ink.onSurface,
                        modifier = Modifier.weight(1f),
                    )
                    InkSwitch(
                        checked = draft.convertQuestion,
                        onCheckedChange = { on ->
                            update { current ->
                                if (on) {
                                    current.copy(convertQuestion = true).acceptQuestionRecognition("")
                                } else {
                                    current.copy(convertQuestion = false, questionUnread = false)
                                }
                            }
                        },
                        modifier = Modifier.testTag("cardConvertQuestion"),
                    )
                }
                if (draft.convertQuestion) {
                    if (draft.questionUnread && draft.questionText.isBlank()) {
                        Column(
                            verticalArrangement = Arrangement.spacedBy(Spacing.s2),
                            modifier = Modifier
                                .fillMaxWidth()
                                .background(ink.surfaceRaised, RoundedCornerShape(Radius.m))
                                .border(1.dp, ink.outline, RoundedCornerShape(Radius.m))
                                .padding(Spacing.s3)
                                .testTag("cardQuestionUnread"),
                        ) {
                            Text(
                                stringResource(R.string.study_handwriting_unread),
                                style = MaterialTheme.typography.bodyMedium,
                                color = ink.onSurfaceMuted,
                            )
                            InkButton(
                                stringResource(R.string.study_question_as_text),
                                onClick = {
                                    update { it.useQuestionAsText() }
                                    focusQuestionField = true
                                },
                                style = InkButtonStyle.Secondary,
                                icon = painterResource(R.drawable.ic_kb_keyboard),
                                modifier = Modifier.testTag("cardQuestionAsText"),
                            )
                        }
                    }
                    InkTextField(
                        draft.questionText,
                        { text -> update { it.copy(questionText = text, questionUnread = false) } },
                        stringResource(R.string.study_question),
                        modifier = Modifier
                            .fillMaxWidth()
                            .focusRequester(questionFocus)
                            .testTag("cardQuestionText"),
                        lines = 2,
                        minLines = 2,
                        maxLines = 6,
                    )
                    LaunchedEffect(focusQuestionField) {
                        if (focusQuestionField) {
                            focusQuestionField = false
                            runCatching { questionFocus.requestFocus() }
                        }
                    }
                }
            }
            Section(stringResource(R.string.study_answer)) {
                // Type, Write and Select on page on one track, as the prototype draws them.
                val modes = listOf(
                    CardDraft.AnswerMode.Type to R.string.study_type,
                    CardDraft.AnswerMode.Write to R.string.study_write,
                    CardDraft.AnswerMode.Select to R.string.study_select_on_page,
                )
                StudySegments(
                    options = modes.map { stringResource(it.second) },
                    selected = modes.indexOfFirst { it.first == draft.answerMode },
                    onSelect = { i ->
                        val mode = modes[i].first
                        update { it.copy(answerMode = mode, waitingForAnswer = mode == CardDraft.AnswerMode.Select && it.answer == null) }
                    },
                    tags = modes.map { "cardAnswer${it.first}" },
                    fill = true,
                    modifier = Modifier.fillMaxWidth(),
                )
                when (draft.answerMode) {
                    CardDraft.AnswerMode.Select -> SidePicture(draft.answer, stringResource(R.string.study_lasso_answer))
                    CardDraft.AnswerMode.Type -> InkTextField(draft.answerText, { text -> update { it.copy(answerText = text) } }, stringResource(R.string.study_answer), modifier = Modifier.fillMaxWidth().testTag("cardAnswerText"), lines = 2, minLines = 2, maxLines = 6)
                    CardDraft.AnswerMode.Write -> {
                        val shape = RoundedCornerShape(Radius.m)
                        Box(Modifier.fillMaxWidth().background(ink.page, shape).border(1.dp, ink.outline, shape)) {
                            ScratchPad(written, ink = FlashcardTokens.ink(ink), line = Color.Transparent, height = 140.dp)
                        }
                    }
                }
            }
            Section(stringResource(R.string.study_deck)) {
                Box {
                    val shape = RoundedCornerShape(Radius.m)
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
                        modifier = Modifier
                            .fillMaxWidth()
                            .heightIn(min = 48.dp)
                            .clip(shape)
                            .background(ink.surfaceRaised, shape)
                            .border(1.dp, ink.outline, shape)
                            .clickable(role = Role.Button, onClickLabel = stringResource(R.string.study_deck)) { deckMenu = true }
                            .padding(horizontal = Spacing.s3)
                            .testTag("cardDeck"),
                    ) {
                        Icon(painterResource(R.drawable.ic_kb_cards), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(18.dp))
                        Text(
                            draft.deckFile.ifEmpty { stringResource(R.string.study_notebook_deck) }.removePrefix("Flashcards/").removeSuffix(".md"),
                            style = MaterialTheme.typography.bodyMedium,
                            color = ink.onSurface,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.weight(1f),
                        )
                        Icon(painterResource(R.drawable.ic_chevron_down), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(16.dp))
                    }
                    InkDropdownMenu(expanded = deckMenu, onDismissRequest = { deckMenu = false }) {
                        for (file in decks) {
                            DropdownMenuItem(text = { Text(file.removePrefix("Flashcards/").removeSuffix(".md")) }, onClick = {
                                deckMenu = false
                                update { it.copy(deckFile = file) }
                            })
                        }
                    }
                }
            }
            // The direction on one line: its name, then One way / Both ways.
            FlowRow(
                verticalArrangement = Arrangement.spacedBy(Spacing.s2),
                horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
                itemVerticalAlignment = Alignment.CenterVertically,
                modifier = Modifier.fillMaxWidth(),
            ) {
                Text(stringResource(R.string.study_direction), style = MaterialTheme.typography.bodyLarge, color = ink.onSurface, modifier = Modifier.weight(1f))
                StudySegments(
                    options = listOf(stringResource(R.string.study_one_way), stringResource(R.string.study_both_ways)),
                    selected = if (draft.bothWays) 1 else 0,
                    onSelect = { i -> update { it.copy(bothWays = i == 1) } },
                    tags = listOf("cardOneWay", "cardBothWays"),
                )
            }
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s3)) {
                Column(Modifier.weight(1f)) {
                    Text(stringResource(R.string.study_quick_mode), style = MaterialTheme.typography.bodyLarge, color = ink.onSurface)
                    Text(stringResource(R.string.study_quick_hint), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                }
                InkSwitch(
                    checked = draft.quick,
                    onCheckedChange = { on ->
                        update {
                            if (on) it.copy(quick = true, answerMode = CardDraft.AnswerMode.Select, waitingForAnswer = it.answer == null) else it.copy(quick = false)
                        }
                    },
                    modifier = Modifier.testTag("cardQuick"),
                )
            }
        }
        HorizontalDivider(color = ink.outline)
        Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s3), modifier = Modifier.padding(Spacing.s4)) {
            // Cancel keeps its own width, so Save has room for longer labels.
            InkButton(stringResource(if (draft.quick) R.string.study_done else R.string.study_cancel), { close() }, style = InkButtonStyle.Secondary, modifier = Modifier.heightIn(min = 48.dp))
            InkButton(stringResource(if (draft.bothWays) R.string.study_save_two else R.string.study_save_card), ::save, enabled = draft.ready(!written.isEmpty) && !draft.saving, icon = painterResource(R.drawable.ic_check), modifier = Modifier.weight(1f).heightIn(min = 48.dp).testTag("cardSave"))
        }
    }

    // In quick mode the second lasso saves the card at once.
    LaunchedEffect(draft.quick, draft.answer) {
        if (draft.quick && draft.question != null && draft.answer != null && !draft.saving) save()
    }
}

@Composable
private fun QuickHint(draft: CardDraft, made: Int) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier.fillMaxWidth().background(ink.accentContainer, RoundedCornerShape(Radius.m)).padding(Spacing.s3),
    ) {
        Icon(painterResource(R.drawable.ic_lasso), contentDescription = null, tint = ink.onAccentContainer, modifier = Modifier.size(18.dp))
        Text(
            stringResource(if (draft.question == null) R.string.study_lasso_a_question else R.string.study_now_answer),
            style = MaterialTheme.typography.bodyMedium,
            color = ink.onAccentContainer,
            modifier = Modifier.weight(1f).padding(horizontal = Spacing.s2),
        )
        Text(pluralStringResource(R.plurals.study_made, made, made), style = MaterialTheme.typography.labelMedium, color = ink.onAccentContainer)
    }
}

@Composable
private fun Section(title: String, content: @Composable () -> Unit) {
    val ink = LocalInkColors.current
    Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
        Text(title, style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.SemiBold), color = ink.onSurfaceMuted)
        content()
    }
}

@Composable
private fun SidePicture(side: LassoSide?, empty: String, note: String? = null) {
    val ink = LocalInkColors.current
    val shape = RoundedCornerShape(Radius.m)
    val dash = side == null
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 80.dp)
            .background(ink.page, shape)
            .then(
                if (dash) {
                    Modifier
                } else {
                    Modifier.border(1.dp, ink.outline, shape)
                },
            )
            .padding(Spacing.s2),
    ) {
        if (dash) {
            Canvas(Modifier.matchParentSize()) {
                drawRoundRect(
                    ink.outline,
                    cornerRadius = androidx.compose.ui.geometry.CornerRadius(Radius.m.toPx()),
                    style = Stroke(1.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(4.dp.toPx(), 3.dp.toPx()))),
                )
            }
        }
        val image = side?.image
        if (image != null) {
            // "Ink, kept as drawn" in the top corner: the card keeps the handwriting, not a reading of it.
            Column(horizontalAlignment = Alignment.End) {
                if (note != null) Text(note, style = MaterialTheme.typography.labelSmall, color = ink.onSurfaceMuted)
                Image(image, contentDescription = stringResource(R.string.study_handwriting), contentScale = ContentScale.Fit, modifier = Modifier.fillMaxWidth().heightIn(max = 120.dp))
            }
        } else {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                Icon(painterResource(R.drawable.ic_lasso), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(18.dp))
                Text(empty, style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
            }
        }
    }
}

/**
 * The occlusion editor (flow 6 "Tape" A1): drag rectangles over the picture; each becomes a
 * card. Labels are the answers.
 */
@Composable
fun OcclusionEditorDialog(cards: NotebookCards, scope: CoroutineScope, onToast: (String) -> Unit) {
    val draft = cards.occlusion ?: return
    val ink = LocalInkColors.current
    val failed = stringResource(R.string.study_card_failed)
    val resources = LocalContext.current.resources
    FullScreenDialog(onDismiss = { cards.occlusion = null }) {
        Column(
            verticalArrangement = Arrangement.spacedBy(Spacing.s4),
            modifier = Modifier
                .fillMaxSize()
                .background(ink.surface)
                .systemBarsPadding()
                .padding(Spacing.s4)
                .testTag("occlusionEditor"),
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                InkButton(stringResource(R.string.study_cancel), { cards.occlusion = null }, style = InkButtonStyle.Quiet)
                Text(stringResource(R.string.study_occlusion_card), style = MaterialTheme.typography.titleMedium, color = ink.onSurface, modifier = Modifier.weight(1f).padding(horizontal = Spacing.s2))
                InkButton(pluralStringResource(R.plurals.study_save_n, draft.shapes.size, draft.shapes.size), {
                        scope.launch {
                            cards.saveOcclusion()
                                .onSuccess { n -> onToast(resources.getQuantityString(R.plurals.study_occlusion_saved, n, n)) }
                                .onFailure { onToast("$failed: ${it.message}") }
                        }
                    }, enabled = draft.shapes.isNotEmpty(), modifier = Modifier.testTag("occlusionSave"))
            }
            Text(stringResource(R.string.study_occlusion_hint), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
            Box(Modifier.weight(1f).fillMaxWidth().background(ink.page)) {
                OcclusionCanvas(draft) { shape ->
                    cards.occlusion = cards.occlusion?.let { d -> d.copy(shapes = d.shapes + shape.copy(id = (d.shapes.maxOfOrNull { it.id } ?: 0) + 1)) }
                }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                KbChip(stringResource(R.string.study_hide_all), selected = draft.hideAll) { cards.occlusion = draft.copy(hideAll = true) }
                KbChip(stringResource(R.string.study_hide_one), selected = !draft.hideAll) { cards.occlusion = draft.copy(hideAll = false) }
            }
            Column(Modifier.heightIn(max = 200.dp).verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                for (shape in draft.shapes) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                        Text("${shape.id}", style = MaterialTheme.typography.titleSmall, color = ink.onSurface, modifier = Modifier.widthIn(min = 28.dp))
                        InkTextField(shape.label.orEmpty(), { text ->
                                cards.occlusion = cards.occlusion?.let { d ->
                                    d.copy(shapes = d.shapes.map { if (it.id == shape.id) it.copy(label = text.ifEmpty { null }) else it })
                                }
                            }, stringResource(R.string.study_label), modifier = Modifier.weight(1f).testTag("occlusionLabel${shape.id}"))
                        KbIconButton(R.drawable.ic_trash, stringResource(R.string.study_delete_shape, "${shape.id}")) {
                            cards.occlusion = cards.occlusion?.let { d -> d.copy(shapes = d.shapes.filter { it.id != shape.id }) }
                        }
                    }
                }
            }
        }
    }
}

/** The picture fitted in the area, its shapes, and a drag that adds a rectangle. */
@Composable
private fun OcclusionCanvas(draft: OcclusionDraft, onShape: (OcclusionShape) -> Unit) {
    val ink = LocalInkColors.current
    val image = draft.side.image
    var drag by remember { mutableStateOf<Rect?>(null) }
    Canvas(
        Modifier
            .fillMaxSize()
            .testTag("occlusionCanvas")
            .pointerInput(image) {
                var start = Offset.Zero
                detectDragGestures(
                    onDragStart = { start = it; drag = Rect(it, it) },
                    onDrag = { change, _ -> drag = Rect(start, change.position).let { r -> Rect(minOf(r.left, r.right), minOf(r.top, r.bottom), maxOf(r.left, r.right), maxOf(r.top, r.bottom)) } },
                    onDragEnd = {
                        val r = drag
                        drag = null
                        val frame = fitted(image?.width ?: 4, image?.height ?: 3, size.width.toFloat(), size.height.toFloat())
                        // The whole area takes the drag, so a thin picture is easy to cover; the shape is clipped to it.
                        val clip = r?.intersect(frame)
                        if (clip != null && clip.width > 4 && clip.height > 4) {
                            onShape(
                                OcclusionShape(
                                    0, "rect",
                                    ((clip.left - frame.left) / frame.width).toDouble(), ((clip.top - frame.top) / frame.height).toDouble(),
                                    (clip.width / frame.width).toDouble(), (clip.height / frame.height).toDouble(),
                                ),
                            )
                        }
                    },
                    onDragCancel = { drag = null },
                )
            },
    ) {
        val frame = fitted(image?.width ?: 4, image?.height ?: 3, size.width, size.height)
        if (image != null) {
            drawImage(
                image,
                dstOffset = androidx.compose.ui.unit.IntOffset(frame.left.toInt(), frame.top.toInt()),
                dstSize = androidx.compose.ui.unit.IntSize(frame.width.toInt(), frame.height.toInt()),
            )
        }
        for (shape in draft.shapes) {
            val topLeft = Offset(frame.left + (shape.x * frame.width).toFloat(), frame.top + (shape.y * frame.height).toFloat())
            val sz = Size((shape.width * frame.width).toFloat(), (shape.height * frame.height).toFloat())
            drawRect(FlashcardTokens.label(ink), topLeft, sz, alpha = 0.75f)
            drawRect(ink.accent, topLeft, sz, style = Stroke(1.5.dp.toPx()))
        }
        drag?.let { r ->
            drawRect(ink.accent, r.topLeft, r.size, style = Stroke(1.5.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(8f, 6f))))
        }
    }
}

private fun fitted(w: Int, h: Int, boxW: Float, boxH: Float): Rect {
    if (w <= 0 || h <= 0) return Rect(0f, 0f, boxW, boxH)
    val scale = minOf(boxW / w, boxH / h)
    val fw = w * scale
    val fh = h * scale
    return Rect((boxW - fw) / 2, (boxH - fh) / 2, (boxW + fw) / 2, (boxH + fh) / 2)
}

/** The page menu's card items: how many cards came from the page, Review now, and cards from its tape. */
@Composable
fun PageCardItems(
    cards: NotebookCards,
    scope: CoroutineScope,
    close: () -> Unit,
    onToast: (String) -> Unit,
    onReviewNow: ((StudySessionRequest) -> Unit)? = null,
) {
    val resources = LocalContext.current.resources
    val failed = stringResource(R.string.study_card_failed)
    val pageMarks = cards.pageMarks.distinctBy { it.block }
    val made = pageMarks.size
    if (made > 0) {
        DropdownMenuItem(text = { Text(pluralStringResource(R.plurals.study_page_cards, made, made)) }, enabled = false, onClick = {})
        if (onReviewNow != null) {
            val first = pageMarks.first()
            DropdownMenuItem(
                text = { Text(stringResource(R.string.study_review_now)) },
                leadingIcon = { Icon(painterResource(R.drawable.ic_play), contentDescription = null, modifier = Modifier.size(18.dp)) },
                modifier = Modifier.testTag("pageCardReviewNow"),
                onClick = {
                    close()
                    onReviewNow(
                        StudySessionRequest(
                            deck = "",
                            title = OnlyMade.deckName(first.deckFile),
                            only = MadeCards(first.deckFile, first.block, made),
                        ),
                    )
                },
            )
        }
    }
    val tape = cards.tapeStrips
    if (tape > 0) {
        DropdownMenuItem(
            text = { Text(pluralStringResource(R.plurals.study_from_tape, tape, tape)) },
            modifier = Modifier.testTag("cardsFromTape"),
            onClick = {
                close()
                scope.launch {
                    cards.occlusionFromTape()
                        .onSuccess { n -> onToast(resources.getQuantityString(R.plurals.study_occlusion_saved, n, n)) }
                        .onFailure { onToast("$failed: ${it.message}") }
                }
            },
        )
    }
}
