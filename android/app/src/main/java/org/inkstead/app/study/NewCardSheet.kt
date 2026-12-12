// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.study

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.SnackbarDuration
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.SnackbarResult
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.foundation.layout.Box
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.DialogProperties
import kotlinx.coroutines.launch
import org.inkstead.app.R
import org.inkstead.app.design.InkBottomSheet
import org.inkstead.app.design.InkDialog
import org.inkstead.app.design.InkTokens.Radius
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.library.SortOrder
import org.inkstead.app.ui.WidthClass
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkSegmented
import org.inkstead.inkdesign.InkTextField

/*
 * The New flashcard sheet (flow 6, screens card-simple, card-simple-next and card-advanced, and
 * their -phone variants; #185). Opened from + in the Study title bar. Phones get a bottom sheet
 * with its handle and the footer above the keyboard; tablets a dialog, as Quiz does. Simple:
 * Front, Back, Deck, Add card, and the sheet stays for the next card with a snackbar to undo it.
 * Advanced: the card type first, then Save card.
 */

/** + in the Study title bar asks for the sheet; the Study screen opens it. */
object NewCardRequests {
    var pending by mutableIntStateOf(0)
        private set

    /** The deck the sheet opens on, when it was asked for one (a deck just made). */
    var deck: String? = null

    fun open(deck: String? = null) {
        this.deck = deck
        pending++
    }

    /** A card typed before the sheet was swiped away: it comes back until Done or Close, with no confirm (F11). */
    var draft: NewCardDraft? = null

    fun keep(front: String, back: String, deckFile: String) {
        draft = if (front.isBlank() && back.isBlank()) null else NewCardDraft(front, back, deckFile)
    }
}

data class NewCardDraft(val front: String, val back: String, val deckFile: String)

/** + (New flashcard) for the frame's title bar while Study is shown. */
@Composable
fun NewFlashcardAction() {
    org.inkstead.inkdesign.InkIconButton(
        painterResource(R.drawable.ic_plus),
        stringResource(R.string.study_new_flashcard),
        { NewCardRequests.open() },
        modifier = Modifier.testTag("studyNewCard"),
    )
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun NewCardSheet(repository: InkRepository, initialDeck: String? = null, onDismiss: () -> Unit) {
    val context = LocalContext.current
    var model by remember(repository, initialDeck) { mutableStateOf<NewCardModel?>(null) }
    LaunchedEffect(repository, initialDeck) {
        val folder = runCatching { repository.io { listFolder(DECK_FOLDER, SortOrder.Default) } }
            .getOrDefault(emptyList())
            .map { it.path }
            .filter { it.endsWith(".md") }
        // The shelf decks first, each by the note that holds its cards (any tagged note), then Flashcards/ (F8).
        val now = System.currentTimeMillis()
        val shelf = runCatching {
            repository.studying {
                overview(now).shelf.mapNotNull { deck ->
                    val card = runCatching { practice(deck.deck, 1, now).firstOrNull() }.getOrNull()
                    card?.path?.let { it to deck.name }
                }
            }
        }.getOrDefault(emptyList()).distinctBy { it.first }
        val files = (shelf.map { it.first } + folder).distinct()
        val counts = runCatching { repository.studying { files.associateWith { NewCardModel.countIn(this, it) } } }
            .getOrDefault(emptyMap())
        // A deck just made is in the list even before its first card.
        val all = if (initialDeck != null && initialDeck !in files) files + initialDeck else files
        val draft = NewCardRequests.draft
        model = NewCardModel(all, NewCardPrefs.of(context), initialDeck ?: draft?.deckFile) { counts[it] ?: 0 }.also { m ->
            m.names = shelf.toMap()
            if (draft != null) {
                m.front = draft.front
                m.back = draft.back
            }
        }
    }
    // Observe the load here. A sheet attaching its window can miss the first update to a null model.
    val current = model
    // A swipe-away or a tap outside keeps what was typed; Done, Cancel and Close let it go (F11).
    val keep = {
        model?.let { NewCardRequests.keep(it.front, it.back, it.deckFile) }
        onDismiss()
    }
    val close = {
        NewCardRequests.draft = null
        onDismiss()
    }
    val compact = org.inkstead.app.ui.currentWidthClass().isCompact
    if (compact) {
        InkBottomSheet(
            onDismissRequest = keep,
            sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
            modifier = Modifier.testTag("newCardSheet"),
        ) {
            if (current == null) org.inkstead.inkdesign.InkProgress(stringResource(R.string.library_loading), null)
            else NewCardContent(repository, current, close, Modifier.imePadding(), compact = true)
        }
    } else {
        InkDialog(onDismissRequest = keep, properties = DialogProperties(usePlatformDefaultWidth = false)) {
            // A Material 3 dialog: 28 dp corners on the raised surface.
            Surface(
                shape = RoundedCornerShape(28.dp),
                color = LocalInkColors.current.surfaceRaised,
                modifier = Modifier.padding(Spacing.s6).widthIn(max = 600.dp).fillMaxWidth().testTag("newCardSheet"),
            ) {
                if (current == null) org.inkstead.inkdesign.InkProgress(stringResource(R.string.library_loading), null)
                else NewCardContent(repository, current, close, Modifier)
            }
        }
    }
}

@Composable
private fun NewCardContent(repository: InkRepository, model: NewCardModel, onClose: () -> Unit, modifier: Modifier, compact: Boolean = false) {
    val ink = LocalInkColors.current
    val scope = rememberCoroutineScope()
    val snackbar = remember { SnackbarHostState() }
    val front = remember { FocusRequester() }
    val back = remember { FocusRequester() }
    var error by remember { mutableStateOf<String?>(null) }
    val failed = stringResource(R.string.toast_action_failed)
    val undo = stringResource(R.string.study_undo)
    val addedTo = stringResource(R.string.study_newcard_added_to, model.deckName)

    LaunchedEffect(model.focus) {
        runCatching {
            when (model.focus) {
                NewCardField.Front -> front.requestFocus()
                NewCardField.Back -> back.requestFocus()
                null -> Unit
            }
        }
    }

    fun add(thenClose: Boolean) {
        val card = model.cardToAdd() ?: return
        scope.launch {
            runCatching { repository.studying { makeInkCard(card) } }
                .onSuccess { made ->
                    error = null
                    model.onAdded(card, made)
                    repository.changed()
                    if (thenClose) {
                        onClose()
                        return@launch
                    }
                    snackbar.currentSnackbarData?.dismiss()
                    val result = snackbar.showSnackbar(addedTo, actionLabel = undo, duration = SnackbarDuration.Short)
                    if (result == SnackbarResult.ActionPerformed) {
                        val removed = runCatching { repository.studying { removeCard(made.deckFile, made.block) } }.getOrDefault(false)
                        model.onUndone(removed)
                        repository.changed()
                    } else if (model.lastMade == made) {
                        model.forgetLast()
                    }
                }
                .onFailure { error = it.message ?: failed }
        }
    }

    Column(modifier.fillMaxWidth()) {
        // "New flashcard" with Close: leading on a phone with the title centred, trailing on a tablet (`f6_card_simple`).
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth().padding(horizontal = Spacing.s2)) {
            val close: @Composable () -> Unit = {
                org.inkstead.inkdesign.InkIconButton(
                    painterResource(R.drawable.ic_close), stringResource(R.string.close), onClose,
                    modifier = Modifier.testTag("newCardClose"),
                )
            }
            if (compact) close()
            Text(
                stringResource(R.string.study_new_flashcard),
                style = MaterialTheme.typography.titleLarge,
                color = ink.onSurface,
                textAlign = if (compact) TextAlign.Center else TextAlign.Start,
                modifier = Modifier.weight(1f).padding(horizontal = Spacing.s4, vertical = Spacing.s2).semantics { heading() },
            )
            if (compact) Spacer(Modifier.size(48.dp)) else close()
        }
        Column(
            verticalArrangement = Arrangement.spacedBy(Spacing.s4),
            modifier = Modifier.weight(1f, fill = false).verticalScroll(rememberScrollState()).padding(horizontal = Spacing.s6, vertical = Spacing.s3),
        ) {
            InkSegmented(
                options = listOf(stringResource(R.string.study_newcard_simple), stringResource(R.string.study_newcard_advanced)),
                selected = if (model.mode == NewCardMode.Simple) 0 else 1,
                onSelect = { model.selectMode(if (it == 0) NewCardMode.Simple else NewCardMode.Advanced) },
                modifier = Modifier.fillMaxWidth().testTag("newCardMode"),
                tags = listOf("newCardSimple", "newCardAdvanced"),
            )
            if (model.mode == NewCardMode.Advanced) {
                Text(
                    stringResource(R.string.study_newcard_card_type),
                    style = MaterialTheme.typography.labelLarge,
                    color = ink.onSurfaceMuted,
                    modifier = Modifier.semantics { heading() },
                )
                TypeTiles(model)
            }
            InkTextField(
                value = model.front,
                onValueChange = { model.front = it },
                label = stringResource(R.string.study_newcard_front),
                placeholder = stringResource(R.string.study_newcard_front_hint),
                // Return moves to the back.
                keyboardOptions = androidx.compose.foundation.text.KeyboardOptions(imeAction = androidx.compose.ui.text.input.ImeAction.Next),
                keyboardActions = androidx.compose.foundation.text.KeyboardActions(onNext = { model.submitFront() }),
                modifier = Modifier.focusRequester(front).testTag("newCardFront"),
            )
            InkTextField(
                value = model.back,
                onValueChange = { model.back = it },
                label = stringResource(R.string.study_newcard_back),
                placeholder = stringResource(R.string.study_answer),
                // Return adds the card.
                keyboardOptions = androidx.compose.foundation.text.KeyboardOptions(imeAction = androidx.compose.ui.text.input.ImeAction.Done),
                keyboardActions = androidx.compose.foundation.text.KeyboardActions(onDone = { add(thenClose = model.mode == NewCardMode.Advanced) }),
                modifier = Modifier.focusRequester(back).testTag("newCardBack"),
            )
            if (model.mode == NewCardMode.Simple) {
                Text(stringResource(R.string.study_newcard_return_hint), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
            }
            Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth()) {
                Text(
                    stringResource(R.string.study_deck),
                    style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.SemiBold),
                    color = ink.onSurfaceMuted,
                    modifier = Modifier.weight(1f),
                )
                // The deck as a menu button (an M3 menu of the decks, the chosen one checked).
                Box {
                    var decks by remember { mutableStateOf(false) }
                    InkButton(
                        model.nameOf(model.deckFile),
                        { decks = true },
                        modifier = Modifier.testTag("newCardDeck"),
                        style = InkButtonStyle.Secondary,
                        icon = painterResource(R.drawable.ic_chevron_down),
                    )
                    org.inkstead.app.design.InkDropdownMenu(expanded = decks, onDismissRequest = { decks = false }) {
                        model.decks.forEach { file ->
                            androidx.compose.material3.DropdownMenuItem(
                                text = { Text(model.nameOf(file)) },
                                trailingIcon = { if (file == model.deckFile) androidx.compose.material3.Icon(painterResource(R.drawable.ic_check), contentDescription = null) },
                                onClick = { decks = false; model.selectDeck(file) },
                                modifier = Modifier.testTag("newCardDeck-${model.nameOf(file)}"),
                            )
                        }
                    }
                }
            }
            error?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = ink.danger) }
        }
        SnackbarHost(snackbar, Modifier.fillMaxWidth())
        HorizontalDivider(color = ink.outline)
        // On a phone the count has its own line over two equal buttons (`f6_card_simple_phone`).
        val count: @Composable (Modifier) -> Unit = { m ->
            Text(countLine(model), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted, modifier = m.testTag("newCardCount"))
        }
        val buttons: @Composable (Modifier) -> Unit = { m ->
            if (model.mode == NewCardMode.Simple) {
                InkButton(stringResource(R.string.study_done), onClick = onClose, style = InkButtonStyle.Secondary, modifier = m.testTag("newCardDone"))
                InkButton(
                    stringResource(R.string.study_newcard_add_card),
                    onClick = { add(thenClose = false) },
                    style = InkButtonStyle.Primary,
                    enabled = model.canAdd,
                    modifier = m.testTag("newCardAdd"),
                )
            } else {
                InkButton(stringResource(R.string.study_cancel), onClick = onClose, style = InkButtonStyle.Secondary, modifier = m.testTag("newCardCancel"))
                InkButton(
                    stringResource(R.string.study_save_card),
                    onClick = { add(thenClose = true) },
                    style = InkButtonStyle.Primary,
                    enabled = model.canAdd,
                    modifier = m.testTag("newCardSave"),
                )
            }
        }
        if (compact) {
            Column(
                verticalArrangement = Arrangement.spacedBy(Spacing.s2),
                modifier = Modifier.fillMaxWidth().padding(horizontal = Spacing.s4, vertical = Spacing.s3),
            ) {
                if (model.mode == NewCardMode.Simple) count(Modifier)
                Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2), modifier = Modifier.fillMaxWidth()) { buttons(Modifier.weight(1f)) }
            }
        } else {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
                modifier = Modifier.fillMaxWidth().padding(horizontal = Spacing.s4, vertical = Spacing.s3),
            ) {
                if (model.mode == NewCardMode.Simple) count(Modifier.weight(1f)) else Spacer(Modifier.weight(1f))
                buttons(Modifier)
            }
        }
    }
}

/** "3 cards added to Cell biology", "No cards in Genetics yet" or "12 cards in Genetics". */
@Composable
private fun countLine(model: NewCardModel): String = when {
    model.added > 0 -> stringResource(
        R.string.study_newcard_added_count,
        pluralStringResource(R.plurals.study_card_count, model.added, model.added),
        model.deckName,
    )
    model.deckCards == 0 -> stringResource(R.string.study_newcard_none_yet, model.deckName)
    else -> stringResource(
        R.string.study_newcard_in_deck,
        pluralStringResource(R.plurals.study_card_count, model.deckCards, model.deckCards),
        model.deckName,
    )
}

/** Advanced: the card types as a radio group of tiles; the ones made elsewhere are dimmed. */
@Composable
private fun TypeTiles(model: NewCardModel) {
    BoxWithConstraints(Modifier.fillMaxWidth()) {
        val columns = if (maxWidth > 440.dp) 2 else 1
        Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2), modifier = Modifier.selectableGroup()) {
            NewCardType.entries.chunked(columns).forEach { row ->
                Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                    row.forEach { TypeTile(model, it, Modifier.weight(1f)) }
                    repeat(columns - row.size) { Spacer(Modifier.weight(1f)) }
                }
            }
        }
    }
}

@Composable
private fun TypeTile(model: NewCardModel, type: NewCardType, modifier: Modifier) {
    val ink = LocalInkColors.current
    val selected = model.type == type
    val shape = RoundedCornerShape(Radius.m)
    val (title, detail, icon) = when (type) {
        NewCardType.QuestionAnswer -> Triple(R.string.study_newcard_type_qa, R.string.study_newcard_type_qa_detail, R.drawable.ic_study)
        NewCardType.BothWays -> Triple(R.string.study_both_ways, R.string.study_newcard_type_both_detail, R.drawable.ic_study)
        NewCardType.FillBlank -> Triple(R.string.study_newcard_type_blank, R.string.study_newcard_type_blank_detail, R.drawable.ic_study)
        NewCardType.TypeAnswer -> Triple(R.string.study_newcard_type_typed, R.string.study_newcard_type_typed_detail, R.drawable.ic_study)
        NewCardType.PictureCovers -> Triple(R.string.study_newcard_type_picture, R.string.study_newcard_type_picture_detail, R.drawable.ic_study)
        NewCardType.Handwriting -> Triple(R.string.study_newcard_type_ink, R.string.study_newcard_type_ink_detail, R.drawable.ic_lasso_plus)
    }
    Row(
        horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
        modifier = modifier
            .heightIn(min = 56.dp)
            .background(if (selected) ink.accentContainer else ink.surfaceRaised, shape)
            .border(if (selected) 2.dp else 1.dp, if (selected) ink.accent else ink.outlineStrong, shape)
            .selectable(selected = selected, enabled = type.isBuilt, role = Role.RadioButton) { model.selectType(type) }
            .padding(Spacing.s3)
            .testTag("newCardType:${type.name}"),
    ) {
        Icon(
            painterResource(icon),
            contentDescription = null,
            tint = if (type.isBuilt) ink.accent else ink.onSurfaceMuted,
            modifier = Modifier.size(22.dp),
        )
        Column(Modifier.weight(1f)) {
            Text(
                stringResource(title),
                style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.SemiBold),
                color = if (type.isBuilt) ink.onSurface else ink.onSurfaceMuted,
            )
            Text(stringResource(detail), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
            // What isn't made here yet says so, in words (no dimming).
            if (type == NewCardType.FillBlank || type == NewCardType.TypeAnswer) {
                Text(stringResource(R.string.study_newcard_not_yet), style = MaterialTheme.typography.labelSmall, color = ink.onSurfaceMuted)
            }
        }
    }
}

private const val DECK_FOLDER = "Flashcards"
