// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.study

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.selection.selectable
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.ai.AiCancel
import org.inkstead.app.ai.AiConsentSheet
import org.inkstead.app.ai.AiPlan
import org.inkstead.app.ai.AiService
import org.inkstead.app.ai.CardDraft
import org.inkstead.app.ai.CardsSettings
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.reader.ReaderSheetOrDialog
import org.inkstead.app.ui.SwipeToTrash
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkCheckbox
import org.inkstead.inkdesign.InkSearchField
import org.inkstead.inkdesign.InkTextField

// LRN-16 (design f6-m12 "Make cards: pick a note", "Cards from this note", "Cards kept"), as Apple #867 and HarmonyOS
// #884: cards from a whole note, always as a draft first. The core writes the prompt, checks each answer against the
// note and marks cards already in the deck; nothing joins a deck before the person keeps it, and drafts are not
// stored. A notebook's handwriting that isn't read yet is read first (RecognizeFirst). Made by the engine chosen for
// cards; an external engine only after the consent sheet.

/** The words of the draft list. Pure, for the tests. */
object CardDraftText {
    /** A cloze card's question as the list shows it: the gap as "…" ("T = 2π √(L / …)"). */
    fun question(draft: CardDraft): String {
        if (!draft.cloze) return draft.question
        return Regex("""\{\{.*?\}\}""").replace(draft.question, "…")
    }

    /** The parts of the line under a card: its answer, then the app's words ("Cloze", "Already in…"), then the source. */
    fun detail(draft: CardDraft, cloze: String, alreadyIn: String): String =
        listOfNotNull(
            draft.answer,
            cloze.takeIf { draft.cloze },
            alreadyIn.takeIf { draft.alreadyInDeck },
            draft.sourceLabel,
        ).filter { it.isNotEmpty() }.joinToString(" · ")

    /** The kinds of cards in "About 8 per 1,000 words · questions and cloze". */
    fun typesLabel(settings: CardsSettings): Int = when (settings.types) {
        "questions" -> R.string.cfn_types_questions
        "cloze" -> R.string.cfn_types_cloze
        else -> R.string.cfn_types_both
    }

    /** The notes cards can be made from: notebooks, Markdown notes and PDFs. */
    fun canMakeCards(item: LibraryItem): Boolean = when (item.kind) {
        ItemKind.Notebook, ItemKind.Note -> true
        ItemKind.File -> item.path.lowercase().endsWith(".pdf")
        ItemKind.Folder -> false
    }

    /** From a note (#873): the deck named like the note's folder, else the first deck. */
    fun deckForNote(notePath: String, decks: List<Pair<String, String>>): String? {
        val folder = ownerOf(notePath).substringBeforeLast('/', "").substringAfterLast('/')
        return decks.firstOrNull { folder.isNotEmpty() && it.second.equals(folder, ignoreCase = true) }?.first ?: decks.firstOrNull()?.first
    }

    /**
     * A note view's file (`Physics/Pendulum lab.views/Key points.md`, AUD-23) belongs to its note: the deck follows the
     * note's own folder (`Physics`), not the views folder, as HarmonyOS #930. Any other path is its own owner.
     */
    fun ownerOf(path: String): String {
        val folder = path.substringBeforeLast('/', "")
        val views = folder.substringAfterLast('/')
        if (!views.endsWith(VIEWS_SUFFIX) || views.length == VIEWS_SUFFIX.length) return path
        return folder.substringBeforeLast('/', "").let { if (it.isEmpty()) "" else "$it/" } + views.removeSuffix(VIEWS_SUFFIX)
    }

    /**
     * "Make cards from this view" (LRN-16 from a note view): the view's file is a Markdown note to the core, so it makes
     * cards as a note does, drafts first.
     */
    fun viewItem(viewPath: String, viewName: String): LibraryItem =
        LibraryItem(viewPath, viewName, ItemKind.Note, viewPath.substringBeforeLast('/', ""), 0, 0, 0)

    private const val VIEWS_SUFFIX = ".views"

    /** Recents first, then the search's other notes, without repeats, at most [limit]. */
    fun recentsFirst(recent: List<LibraryItem>, found: List<LibraryItem>, limit: Int): List<LibraryItem> =
        (recent + found).filter(::canMakeCards).distinctBy { it.path }.take(limit)
}

/**
 * The decks to keep cards in, as New flashcard lists them: the shelf decks by the note that holds their cards, then
 * `Flashcards/`; `Flashcards/Cards.md` when there is none yet (as HarmonyOS).
 */
suspend fun cardDecks(repository: InkRepository): List<Pair<String, String>> {
    val folder = runCatching { repository.io { listFolder("Flashcards", org.inkstead.app.library.SortOrder.Default) } }
        .getOrDefault(emptyList())
        .map { it.path }
        .filter { it.endsWith(".md") }
    val now = System.currentTimeMillis()
    val shelf = runCatching {
        repository.studying {
            overview(now).shelf.mapNotNull { deck ->
                val card = runCatching { practice(deck.deck, 1, now).firstOrNull() }.getOrNull()
                card?.path?.let { it to deck.name }
            }
        }
    }.getOrDefault(emptyList()).orEmpty().distinctBy { it.first }
    val names = shelf.toMap()
    val files = (shelf.map { it.first } + folder).distinct().ifEmpty { listOf(NewCardModel.FIRST_DECK) }
    return files.map { it to (names[it] ?: NewCardModel.deckName(it)) }
}

/** Where making cards from a note stands. */
sealed interface CardsStep {
    data object Pick : CardsStep
    data class Reading(val done: Int, val total: Int) : CardsStep
    data object Making : CardsStep
    data object Drafts : CardsStep
    data class Kept(val added: Int) : CardsStep
}

/** Making the drafts, and keeping the ticked ones. [decks] are the deck files and their names. */
class CardsFromNoteModel(
    val service: AiService,
    private val repository: InkRepository,
    val decks: List<Pair<String, String>>,
    private val key: String?,
    note: LibraryItem? = null,
    /** "Make cards from this note" (#873): the note is chosen and the drafts are made at once. */
    val startAtOnce: Boolean = false,
) {
    var step by mutableStateOf<CardsStep>(CardsStep.Pick)
    var query by mutableStateOf("")
    var note by mutableStateOf(note)
    var deckFile by mutableStateOf(note?.let { CardDraftText.deckForNote(it.path, decks) } ?: decks.firstOrNull()?.first ?: NewCardModel.FIRST_DECK)
    val drafts = mutableStateListOf<CardDraft>()
    var dropped by mutableIntStateOf(0)
    var failure by mutableStateOf<String?>(null)
    var consent by mutableStateOf<AiPlan?>(null)

    /** Ticked cards from an encrypted note or a locked notebook into a deck that isn't: "Keep in this deck anyway". */
    var asksPrivate by mutableStateOf(false)
    private var cancel: AiCancel? = null

    /** Stop was tapped: the reading and the engine's answer are let go. */
    @Volatile
    private var stopped = false

    val deckName: String get() = decks.firstOrNull { it.first == deckFile }?.second ?: NewCardModel.deckName(deckFile)
    val keptCount: Int get() = drafts.count { it.keep }

    /** The notes for the search: what was opened lately first, then what matches. */
    suspend fun notes(): List<LibraryItem> = withContext(Dispatchers.IO) {
        val lib = repository.library
        val q = query.trim()
        val found = runCatching { lib.quickSwitch(q, LIMIT) }.getOrDefault(emptyList())
        val recent = if (q.isEmpty()) runCatching { lib.recent(LIMIT) }.getOrDefault(emptyList()) else emptyList()
        CardDraftText.recentsFirst(recent, found, LIMIT)
    }

    /** "Make cards": reads unread handwriting first, then asks the engine. */
    suspend fun make() {
        val n = note ?: return
        failure = null
        stopped = false
        val notebookId = n.notebookId
        if (n.kind == ItemKind.Notebook && notebookId != null) {
            step = CardsStep.Reading(0, 0)
            withContext(Dispatchers.IO) {
                RecognizeFirst.run(repository.library, notebookId) { done, total ->
                    if (!stopped) step = CardsStep.Reading(done, total)
                }
            }
            if (stopped) return
        }
        step = CardsStep.Making
        try {
            val plan = withContext(Dispatchers.IO) { service.prepareCards(n.path, key) }
            if (plan.needsConsent) consent = plan else send(plan)
        } catch (e: RuntimeException) {
            fail(e.message ?: e.javaClass.simpleName)
        }
    }

    suspend fun approve() {
        val plan = consent ?: return
        consent = null
        send(plan)
    }

    suspend fun decline() {
        val plan = consent
        consent = null
        if (plan != null) withContext(Dispatchers.IO) { runCatching { service.run(plan, false, service.newCancel(), {}, { _, _ -> }) } }
        step = CardsStep.Pick
    }

    private suspend fun send(plan: AiPlan) {
        val token = service.newCancel()
        cancel = token
        val deck = deckFile.ifEmpty { null }
        try {
            val made = withContext(Dispatchers.IO) {
                service.run(plan, true, token, {}, { _, _ -> })
                service.cardDrafts(plan, deck)
            }
            if (stopped) return
            drafts.clear()
            drafts.addAll(made.cards)
            dropped = made.dropped
            step = CardsStep.Drafts
        } catch (e: RuntimeException) {
            if (!stopped) fail(e.message ?: e.javaClass.simpleName)
        }
    }

    private fun fail(message: String) {
        failure = message
        step = CardsStep.Pick
    }

    fun stop() {
        stopped = true
        cancel?.cancel()
        step = CardsStep.Pick
    }

    fun keepAll() {
        for (i in drafts.indices) drafts[i] = drafts[i].copy(keep = true)
    }

    fun tick(index: Int, keep: Boolean) {
        drafts[index] = drafts[index].copy(keep = keep)
    }

    fun delete(index: Int) {
        if (index in drafts.indices) drafts.removeAt(index)
    }

    /** "Keep N in Physics": writes the ticked cards into the deck file. */
    suspend fun keep(anyway: Boolean = false) {
        val ticked = drafts.filter { it.keep }
        if (ticked.isEmpty() || deckFile.isEmpty()) return
        try {
            val added = withContext(Dispatchers.IO) {
                when {
                    anyway -> service.keepCardsFromPrivate(deckFile, deckName, ticked)
                    service.cardsLeaveEncryption(deckFile, ticked) -> null
                    else -> service.keepCards(deckFile, deckName, ticked)
                }
            }
            if (added == null) asksPrivate = true else step = CardsStep.Kept(added)
        } catch (e: RuntimeException) {
            failure = e.message ?: e.javaClass.simpleName
        }
    }

    companion object {
        const val LIMIT = 60
    }
}

/**
 * The whole flow in one sheet, as on Apple and HarmonyOS: pick a note, the drafts, then what was kept. A dialog on
 * tablets, a bottom sheet on phones. [onStudy] gets the deck's name for "Study now".
 */
@Composable
fun CardsFromNoteSheet(model: CardsFromNoteModel, onStudy: (String) -> Unit, onClose: () -> Unit) {
    ReaderSheetOrDialog(onDismiss = {
        model.stop()
        onClose()
    }, tag = "cardsFromNote") {
        CardsFromNoteContent(model, onStudy, onClose)
    }
}

/**
 * The flow itself, in a sheet ([CardsFromNoteSheet]) or beside the page (NoteSidePanel, f6-m12 "Cards from this
 * note"). Made at once when the model was given its note ([CardsFromNoteModel.startAtOnce]).
 */
@Composable
fun CardsFromNoteContent(model: CardsFromNoteModel, onStudy: (String) -> Unit, onClose: () -> Unit, showClose: Boolean = false) {
    val ink = LocalInkColors.current
    val scope = rememberCoroutineScope()
    var editing by remember { mutableStateOf<Int?>(null) }
    LaunchedEffect(model) { if (model.startAtOnce) model.make() }
    run {
        Column(verticalArrangement = Arrangement.spacedBy(Spacing.s3), modifier = Modifier.padding(horizontal = Spacing.s6).padding(bottom = Spacing.s6)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    stringResource(if (model.step == CardsStep.Pick && !model.startAtOnce) R.string.cfn_from_note else R.string.cfn_title),
                    style = MaterialTheme.typography.titleLarge,
                    color = ink.onSurface,
                    modifier = Modifier.weight(1f).semantics { heading() },
                )
                if (showClose) {
                    InkButton(stringResource(R.string.cfn_close), {
                        model.stop()
                        onClose()
                    }, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("cardsPanelClose"))
                }
            }
            when (val step = model.step) {
                CardsStep.Pick -> Picker(model) {
                    model.stop()
                    onClose()
                }
                is CardsStep.Reading -> Progress(
                    if (step.total > 0) {
                        stringResource(R.string.cfn_reading_page, minOf(step.done + 1, step.total), step.total)
                    } else {
                        stringResource(R.string.cfn_reading)
                    },
                ) { model.stop() }
                CardsStep.Making -> Progress(stringResource(R.string.cfn_making)) { model.stop() }
                CardsStep.Drafts -> DraftList(model, onEdit = { editing = it }, onDrop = onClose)
                is CardsStep.Kept -> Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(Spacing.s4), modifier = Modifier.fillMaxWidth().padding(vertical = Spacing.s6)) {
                    Text(pluralStringResource(R.plurals.cfn_added, step.added, step.added, model.deckName), style = MaterialTheme.typography.bodyLarge, color = ink.onSurface, modifier = Modifier.testTag("cardsKept"))
                    InkButton(stringResource(R.string.cfn_study_now), { onStudy(model.deckName) }, modifier = Modifier.testTag("cardsStudyNow"))
                }
            }
        }
    }
    model.consent?.let { plan ->
        AiConsentSheet(
            plan = plan,
            localAvailable = model.service.localAvailable,
            onSend = { scope.launch { model.approve() } },
            onLocal = { scope.launch { model.decline() } },
            onCancel = { scope.launch { model.decline() } },
        )
    }
    editing?.takeIf { it in model.drafts.indices }?.let { i ->
        CardDraftEditor(model.drafts[i], onDone = { edited ->
            model.drafts[i] = edited
            editing = null
        })
    }
    if (model.asksPrivate) {
        InkAlertDialog(
            onDismissRequest = { model.asksPrivate = false },
            title = { Text(stringResource(R.string.cfn_keep_anyway_title)) },
            text = { Text(stringResource(R.string.cfn_private_body)) },
            confirmButton = {
                InkButton(stringResource(R.string.cfn_keep_anyway), {
                    model.asksPrivate = false
                    scope.launch { model.keep(anyway = true) }
                }, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("cardsKeepAnyway"))
            },
            dismissButton = { InkButton(stringResource(R.string.cancel), { model.asksPrivate = false }, style = InkButtonStyle.Quiet) },
        )
    }
}

@Composable
private fun Picker(model: CardsFromNoteModel, onCancel: () -> Unit) {
    val ink = LocalInkColors.current
    val scope = rememberCoroutineScope()
    var notes by remember { mutableStateOf<List<LibraryItem>>(emptyList()) }
    LaunchedEffect(model.query) { notes = model.notes() }
    var deckMenu by remember { mutableStateOf(false) }
    InkSearchField(
        query = model.query,
        onQueryChange = { model.query = it },
        placeholder = stringResource(R.string.cfn_search),
        clearLabel = stringResource(R.string.clear_search),
        modifier = Modifier.fillMaxWidth().testTag("cardsSearch"),
    )
    LazyColumn(Modifier.heightIn(max = 320.dp)) {
        itemsIndexed(notes, key = { _, item -> item.path }) { _, item ->
            val chosen = model.note?.path == item.path
            Column(
                Modifier
                    .fillMaxWidth()
                    .heightIn(min = 48.dp)
                    .selectable(selected = chosen, role = Role.RadioButton) { model.note = item }
                    .padding(horizontal = Spacing.s3, vertical = Spacing.s2)
                    .testTag("cardsNote"),
            ) {
                Text(item.name, style = MaterialTheme.typography.bodyLarge, color = if (chosen) ink.accent else ink.onSurface)
                Text(noteLine(item), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
            }
        }
    }
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s3)) {
        Text(stringResource(R.string.cfn_deck), style = MaterialTheme.typography.bodyLarge, color = ink.onSurface)
        Box {
            InkButton(model.deckName, { deckMenu = true }, style = InkButtonStyle.Secondary, enabled = model.decks.size > 1, modifier = Modifier.testTag("cardsDeck"))
            InkDropdownMenu(expanded = deckMenu, onDismissRequest = { deckMenu = false }) {
                model.decks.forEach { (file, name) ->
                    DropdownMenuItem(text = { Text(name) }, onClick = {
                        deckMenu = false
                        model.deckFile = file
                    })
                }
            }
        }
    }
    val settings = remember(model) { runCatching { model.service.cardsSettings }.getOrDefault(CardsSettings()) }
    Text(
        stringResource(R.string.cfn_cards) + ": " + stringResource(R.string.cfn_amount, settings.perThousandWords, stringResource(CardDraftText.typesLabel(settings))),
        style = MaterialTheme.typography.bodySmall,
        color = ink.onSurfaceMuted,
    )
    model.failure?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = ink.danger) }
    Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2, Alignment.End), modifier = Modifier.fillMaxWidth()) {
        InkButton(stringResource(R.string.cancel), onCancel, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("cardsClose"))
        InkButton(stringResource(R.string.cfn_make), { scope.launch { model.make() } }, enabled = model.note != null, modifier = Modifier.testTag("cardsMake"))
    }
}

@Composable
private fun noteLine(item: LibraryItem): String {
    val folder = item.parent.substringAfterLast('/').ifEmpty { null }
    val kind = stringResource(
        when (item.kind) {
            ItemKind.Notebook -> R.string.cfn_kind_notebook
            ItemKind.Note -> R.string.cfn_kind_markdown
            else -> R.string.cfn_kind_pdf
        },
    )
    return listOfNotNull(folder, kind).joinToString(" · ")
}

@Composable
private fun Progress(text: String, onStop: () -> Unit) {
    val ink = LocalInkColors.current
    Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(Spacing.s3), modifier = Modifier.fillMaxWidth().padding(vertical = Spacing.s6).testTag("cardsMaking")) {
        CircularProgressIndicator(color = ink.accent)
        Text(text, style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
        InkButton(stringResource(R.string.cfn_stop), onStop, style = InkButtonStyle.Secondary, modifier = Modifier.testTag("cardsStop"))
    }
}

@Composable
private fun DraftList(model: CardsFromNoteModel, onEdit: (Int) -> Unit, onDrop: () -> Unit) {
    val ink = LocalInkColors.current
    val scope = rememberCoroutineScope()
    val cloze = stringResource(R.string.cfn_cloze)
    val alreadyIn = stringResource(R.string.cfn_already_in, model.deckName)
    val editHint = stringResource(R.string.cfn_edit_hint)
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text(stringResource(R.string.cfn_count, model.drafts.size, model.keptCount), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted, modifier = Modifier.weight(1f).testTag("cardsCount"))
        InkButton(stringResource(R.string.cfn_keep_all), { model.keepAll() }, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("cardsKeepAll"))
    }
    LazyColumn(Modifier.heightIn(max = 420.dp)) {
        itemsIndexed(model.drafts, key = { i, d -> "$i:${d.question}" }) { i, draft ->
            SwipeToTrash(onTrash = { model.delete(i) }) {
                Row(
                    verticalAlignment = Alignment.Top,
                    horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
                    modifier = Modifier.fillMaxWidth().padding(vertical = Spacing.s2).testTag("cardsDraft"),
                ) {
                    InkCheckbox(draft.keep, { model.tick(i, it) }, modifier = Modifier.testTag("cardsKeep"))
                    Column(
                        Modifier
                            .weight(1f)
                            .heightIn(min = 48.dp)
                            .clickable(onClickLabel = editHint) { onEdit(i) },
                    ) {
                        Text(CardDraftText.question(draft), style = MaterialTheme.typography.bodyLarge, color = ink.onSurface)
                        Text(CardDraftText.detail(draft, cloze, alreadyIn), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                    }
                }
            }
        }
    }
    if (model.dropped > 0) {
        Text(pluralStringResource(R.plurals.cfn_left_out, model.dropped, model.dropped), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
    }
    model.failure?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = ink.danger) }
    Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s3, Alignment.End), modifier = Modifier.fillMaxWidth()) {
        InkButton(stringResource(R.string.cfn_drop_rest), onDrop, style = InkButtonStyle.Secondary, modifier = Modifier.testTag("cardsDrop"))
        InkButton(stringResource(R.string.cfn_keep_in, model.keptCount, model.deckName), { scope.launch { model.keep() } }, enabled = model.keptCount > 0, modifier = Modifier.testTag("cardsKeepTicked"))
    }
}

/** Editing one draft before it is kept: the question (or cloze sentence) and the answer. */
@Composable
private fun CardDraftEditor(draft: CardDraft, onDone: (CardDraft) -> Unit) {
    var question by remember(draft) { mutableStateOf(draft.question) }
    var answer by remember(draft) { mutableStateOf(draft.answer) }
    val ink = LocalInkColors.current
    ReaderSheetOrDialog(onDismiss = { onDone(draft.copy(question = question, answer = answer)) }, tag = "cardsEdit") {
        Column(verticalArrangement = Arrangement.spacedBy(Spacing.s3), modifier = Modifier.padding(horizontal = Spacing.s6).padding(bottom = Spacing.s6)) {
            Text(stringResource(R.string.cfn_edit_card), style = MaterialTheme.typography.titleLarge, color = ink.onSurface, modifier = Modifier.semantics { heading() })
            InkTextField(question, { question = it }, stringResource(if (draft.cloze) R.string.cfn_sentence else R.string.cfn_question), lines = 3, modifier = Modifier.fillMaxWidth().testTag("cardsEditQuestion"))
            InkTextField(answer, { answer = it }, stringResource(R.string.cfn_answer), lines = 3, modifier = Modifier.fillMaxWidth().testTag("cardsEditAnswer"))
            Row(horizontalArrangement = Arrangement.End, modifier = Modifier.fillMaxWidth()) {
                InkButton(stringResource(R.string.cfn_done), { onDone(draft.copy(question = question, answer = answer)) }, modifier = Modifier.testTag("cardsEditDone"))
            }
        }
    }
}
