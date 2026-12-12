// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.study

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.launch
import org.inkstead.app.R
import org.inkstead.app.design.InkDropdownMenu
import androidx.compose.material3.DropdownMenuItem
import org.inkstead.app.design.InkTokens.Radius
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.ReadingFont
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.knowledge.KbEmpty
import org.inkstead.app.knowledge.TextPromptDialog
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.lumen.study.DeckRetention
import org.inkstead.app.lumen.study.deckRetention
import org.inkstead.app.lumen.study.LumenStudy
import org.inkstead.app.ui.LocalAppSettings
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import kotlin.math.roundToInt

/*
 * The Study place of flow 6 (LRN-05): today's plan with the cards up next, the daily goal, the
 * week and the last three months, and the decks as a shelf with their new, learning and due
 * counts. Statistics are the second tab. A session runs over the whole window.
 */

/** What the overview shows, read in one go off the main thread. */
data class StudyHome(
    val overview: StudyOverviewInfo = StudyOverviewInfo(),
    val upNext: List<Flashcard> = emptyList(),
    val phases: Map<String, String> = emptyMap(),
    val stats: StudyStatsInfo = StudyStatsInfo(),
    val samples: Map<String, Flashcard> = emptyMap(),
    val retention: Map<String, DeckRetention?> = emptyMap(),
) {
    /** About how long today's cards take, from the time per card so far. */
    val minutes: Int
        get() {
            val perCard = if (stats.msPerCard > 0) stats.msPerCard.toDouble() else 9_000.0
            return (overview.waiting * perCard / 60_000).roundToInt().coerceAtLeast(1)
        }

    companion object {
        fun load(study: StudyLibrary, now: Long, includeRetention: Boolean = false): StudyHome? {
            val overview = runCatching { study.overview(now) }.getOrNull() ?: return null
            val queue = runCatching { study.queue("", 0, now) }.getOrDefault(StudyQueueInfo())
            val stats = runCatching { study.stats("", 7, now) }.getOrDefault(StudyStatsInfo())
            // A card to show on each deck of the shelf.
            val samples = overview.shelf.mapNotNull { deck ->
                val card = runCatching { study.queue(deck.deck, 0, now).cards.firstOrNull() ?: study.practice(deck.deck, 1, now).firstOrNull() }.getOrNull()
                card?.let { deck.deck to it }
            }.toMap()
            val upNext = queue.cards.take(5)
            val phases = upNext.associate { it.id to (runCatching { study.cardState(it.id, now).phase }.getOrNull() ?: "new") }
            val retention = if (includeRetention) overview.shelf.associate { deck ->
                deck.deck to runCatching { study.stats(deck.deck, 30, now).deckRetention() }.getOrNull()
            } else emptyMap()
            return StudyHome(overview, upNext, phases, stats, samples, retention)
        }
    }
}

/**
 * The notebook "Make cards" opens: the last one opened, else the first one found in the library
 * (folders a few levels deep), else null. Touches the library, so not on the main thread.
 */
internal fun notebookForCards(library: org.inkstead.app.ink.InkLibraryHandle): LibraryItem? {
    runCatching { library.recent(20) }.getOrNull()?.firstOrNull { it.kind == org.inkstead.app.library.ItemKind.Notebook }?.let { return it }
    val folders = ArrayDeque(listOf("" to 0))
    var seen = 0
    while (folders.isNotEmpty() && seen < 500) {
        val (folder, depth) = folders.removeFirst()
        val items = runCatching { library.listFolder(folder, org.inkstead.app.library.SortOrder.Default) }.getOrDefault(emptyList())
        seen += items.size
        items.firstOrNull { it.kind == org.inkstead.app.library.ItemKind.Notebook }?.let { return it }
        if (depth < 3) items.filter { it.kind == org.inkstead.app.library.ItemKind.Folder && !it.name.startsWith(".") }.forEach { folders.addLast(it.path to depth + 1) }
    }
    return null
}

/**
 * Creates `Flashcards/<name>.md` with the deck tag alone: its cards come from the New flashcard sheet, which opens on
 * it (`f6_deck_new` → "No cards in Genetics yet"); a sample card would turn up in reviews.
 */
internal fun newDeckText(name: String): String {
    val tag = name.trim().split(Regex("\\s+")).filter { it.isNotEmpty() }.joinToString("-")
    return "#flashcards/$tag\n"
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
fun StudyScreen(
    repository: InkRepository,
    snackbar: SnackbarHostState,
    onOpen: (LibraryItem) -> Unit,
    onOpenPath: (String, Int?) -> Unit,
    modifier: Modifier = Modifier,
) {
    val ink = LocalInkColors.current
    val scope = rememberCoroutineScope()
    val failed = stringResource(R.string.toast_action_failed)
    val lumen = LocalAppSettings.current?.lumen?.study == true
    if (lumen && org.inkstead.app.design.LocalAppLocked.current) return
    val protection = if (lumen) repository.librarySwitches to repository.encryptionRevision else null
    var home by remember(repository, lumen, protection) { mutableStateOf<StudyHome?>(null) }
    var tab by remember { mutableIntStateOf(0) }
    // The statistics' range and deck, set in the header row beside the tabs.
    var statsDays by remember { mutableIntStateOf(30) }
    var statsDeck by remember { mutableStateOf("") }
    var session by remember { mutableStateOf<StudySessionRequest?>(null) }
    var naming by remember { mutableStateOf(false) }
    var settingUpQuiz by remember { mutableStateOf(false) }
    var quiz by remember { mutableStateOf<Pair<QuizInfo, Boolean>?>(null) }
    var deckSettings by remember { mutableStateOf<Pair<String, String?>?>(null) }
    var timerPicker by remember { mutableStateOf(false) }
    var reload by remember { mutableIntStateOf(0) }
    // + in the title bar (#185): each new request opens the New flashcard sheet.
    var newCard by remember { mutableStateOf(false) }
    var seenRequest by remember { mutableIntStateOf(NewCardRequests.pending) }
    LaunchedEffect(NewCardRequests.pending) {
        if (NewCardRequests.pending != seenRequest) {
            seenRequest = NewCardRequests.pending
            newCard = true
        }
    }
    // LRN-16 (f6-m12): "Make cards from a note" beside From handwriting while AI and its card switch are on.
    val aiSheets = org.inkstead.app.ai.rememberAiSheets(repository.library)
    var fromNote by remember { mutableStateOf<CardsFromNoteModel?>(null) }
    fun makeCardsFromNote() {
        val service = aiSheets.service ?: return
        scope.launch {
            fromNote = CardsFromNoteModel(service, repository, cardDecks(repository), aiSheets.keyFor(org.inkstead.app.ai.AiFeature.Quiz))
        }
    }
    val allDecks = stringResource(R.string.study_all_decks)
    val practiceTitle = stringResource(R.string.study_practice)

    // "Make cards" (flow 6, Home A2): a notebook with the lasso picking cards, or, in a library
    // without one, a new deck to type cards in.
    fun makeCards() {
        scope.launch {
            val notebook = repository.io { notebookForCards(this) }
            if (notebook == null) {
                naming = true
            } else {
                CardPicking.pendingPath = notebook.path
                onOpen(notebook)
            }
        }
    }

    LaunchedEffect(repository, lumen, protection, repository.revision, repository.settingsRevision, reload) {
        val result = repository.studying { StudyHome.load(this, System.currentTimeMillis(), lumen) }
        home = result ?: StudyHome()
        if (lumen && result == null) snackbar.showSnackbar(failed)
    }

    Column(modifier.fillMaxSize().background(ink.surface).testTag("studyScreen")) {
        if (!lumen || tab == 1) StudyHeader(tab = tab, onTab = { tab = it }) {
            if (tab == 1) StatsControls(statsDays, { statsDays = it }, statsDeck, home?.overview?.decks.orEmpty()) { statsDeck = it }
        }
        val h = home
        when {
            tab == 1 -> StudyStatsView(repository, statsDays, statsDeck)
            h == null -> Unit
            lumen -> LumenStudy(
                home = h,
                showStreak = LocalAppSettings.current?.showStreak != false,
                onStart = { session = StudySessionRequest("", allDecks) },
                onPractice = { session = StudySessionRequest("", practiceTitle, practice = true) },
                onDeck = { session = StudySessionRequest(it.deck, StudyFormat.deckTitle(it.deck)) },
                onSettings = { deckSettings = if (it == null) StudyPresetInfo.DEFAULT_PRESET to null else it.preset to StudyFormat.deckTitle(it.deck) },
                onStatistics = { tab = 1 },
                onTimer = { timerPicker = true },
                onQuiz = { settingUpQuiz = true },
                onNewDeck = { naming = true },
                onMakeCards = ::makeCards,
                onFromNote = if (aiSheets.makesCards) ::makeCardsFromNote else null,
            )
            h.overview.decks.isEmpty() -> KbEmpty(
                stringResource(R.string.study_no_cards),
                stringResource(R.string.study_no_cards_body),
                action = stringResource(R.string.study_new_deck),
                onAction = { naming = true },
            )
            else -> BoxWithConstraints(Modifier.fillMaxSize()) {
                val width = maxWidth
                // At the largest text sizes the side column goes under the plan, as on the iPad.
                val wide = width > 760.dp && LocalDensity.current.fontScale < 1.5f
                Column(
                    verticalArrangement = Arrangement.spacedBy(Spacing.s8),
                    modifier = Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(Spacing.s6),
                ) {
                    if (wide) {
                        Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s6)) {
                            Today(h, Modifier.weight(1f), onStudy = { session = it }, onTimer = { timerPicker = true }, onDeckSettings = { deckSettings = StudyPresetInfo.DEFAULT_PRESET to null }, onQuiz = { settingUpQuiz = true }, onNewDeck = { naming = true }, onMakeCards = ::makeCards, onFromNote = if (aiSheets.makesCards) ::makeCardsFromNote else null, allDecks = allDecks, practiceTitle = practiceTitle)
                            SideColumn(h, Modifier.width(280.dp))
                        }
                    } else {
                        Today(h, Modifier.fillMaxWidth(), onStudy = { session = it }, onTimer = { timerPicker = true }, onDeckSettings = { deckSettings = StudyPresetInfo.DEFAULT_PRESET to null }, onQuiz = { settingUpQuiz = true }, onNewDeck = { naming = true }, onMakeCards = ::makeCards, onFromNote = if (aiSheets.makesCards) ::makeCardsFromNote else null, allDecks = allDecks, practiceTitle = practiceTitle)
                        SideColumn(h, Modifier.fillMaxWidth())
                    }
                    Column(verticalArrangement = Arrangement.spacedBy(Spacing.s3)) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text(
                                stringResource(R.string.study_decks).uppercase(),
                                style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.SemiBold, letterSpacing = 0.6.sp),
                                color = ink.onSurfaceMuted,
                                modifier = Modifier.weight(1f).semantics { heading() },
                            )
                            CountLegend()
                        }
                        val columns = ((width - Spacing.s6 * 2 + 26.dp) / (230.dp + 26.dp)).toInt().coerceAtLeast(1)
                        h.overview.shelf.chunked(columns).forEach { row ->
                            Row(horizontalArrangement = Arrangement.spacedBy(26.dp), modifier = Modifier.padding(bottom = Spacing.s2)) {
                                row.forEach { deck ->
                                    DeckTile(
                                        deck = deck,
                                        sample = h.samples[deck.deck],
                                        repository = repository,
                                        modifier = Modifier
                                            .weight(1f)
                                            .clickable(role = Role.Button) { session = StudySessionRequest(deck.deck, StudyFormat.deckTitle(deck.deck)) }
                                            .testTag("studyDeck:${deck.deck}"),
                                        onSettings = { deckSettings = deck.preset to StudyFormat.deckTitle(deck.deck) },
                                    )
                                }
                                repeat(columns - row.size) { Spacer(Modifier.weight(1f)) }
                            }
                        }
                    }
                }
            }
        }
    }

    fromNote?.let { model ->
        CardsFromNoteSheet(
            model = model,
            onStudy = { deckName ->
                fromNote = null
                // The deck the cards went into, when the shelf has it; all decks otherwise.
                val deck = home?.overview?.decks?.firstOrNull { it.name == deckName }?.deck.orEmpty()
                session = StudySessionRequest(deck, if (deck.isEmpty()) allDecks else deckName)
                reload++
            },
            onClose = {
                fromNote = null
                reload++
            },
        )
    }
    session?.let { request ->
        ReviewSessionDialog(
            repository = repository,
            request = request,
            onDismiss = {
                session = null
                reload++
            },
            onOpen = { path, line ->
                session = null
                onOpenPath(path, line)
            },
        )
    }
    if (newCard) {
        NewCardSheet(repository, initialDeck = NewCardRequests.deck) {
            newCard = false
            NewCardRequests.deck = null
            reload++
        }
    }
    if (settingUpQuiz) {
        QuizSetupDialog(
            repository = repository,
            decks = home?.overview?.decks.orEmpty(),
            onDismiss = { settingUpQuiz = false },
            onStart = { q, counts ->
                settingUpQuiz = false
                quiz = q to counts
            },
        )
    }
    quiz?.let { (q, counts) ->
        QuizRunDialog(repository, q, counts) {
            quiz = null
            reload++
        }
    }
    deckSettings?.let { (presetName, label) ->
        DeckSettingsDialog(
            repository = repository,
            initialPresetName = presetName,
            deckLabel = label,
            onDismiss = { deckSettings = null },
            onSaved = { reload++ },
        )
    }
    if (timerPicker) {
        StudyTimerPresetDialog(
            subject = "",
            onDismiss = { timerPicker = false },
        )
    }
    if (naming) {
        TextPromptDialog(
            title = stringResource(R.string.study_new_deck),
            label = stringResource(R.string.study_name),
            initial = "",
            confirm = stringResource(R.string.study_create),
            message = stringResource(R.string.study_new_deck_body),
            onDismiss = { naming = false },
            onConfirm = { name ->
                naming = false
                if (name.isBlank()) return@TextPromptDialog
                scope.launch {
                    runCatching {
                        repository.io {
                            if (runCatching { item(DECK_FOLDER) }.isFailure) createFolder("", DECK_FOLDER)
                            val note = createNote(DECK_FOLDER, name.trim())
                            openNote(note.path).apply {
                                setText(newDeckText(name))
                                save()
                            }
                            note
                        }
                    }.onSuccess {
                        repository.changed()
                        // The New flashcard sheet on the new deck, not the note (`f6_deck_new`).
                        NewCardRequests.open(it.path)
                    }.onFailure { snackbar.showSnackbar(failed) }
                }
            },
        )
    }
}

private const val DECK_FOLDER = "Flashcards"

@Composable
private fun StudyHeader(tab: Int, onTab: (Int) -> Unit, end: @Composable () -> Unit = {}) {
    // The prototype's header is the two tabs alone: the frame's title bar already says "Study",
    // and starting a session is the first button of the plan.
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier.fillMaxWidth().padding(start = Spacing.s6, end = Spacing.s6, top = Spacing.s4, bottom = Spacing.s2),
    ) {
        // Decks / Statistics as Material 3 primary tabs (`f6_study`).
        Box(Modifier.weight(1f).widthIn(max = 360.dp).testTag("studyTabs")) {
            org.inkstead.inkdesign.InkTabs(
                tabs = listOf(stringResource(R.string.study_decks), stringResource(R.string.study_statistics)),
                selected = tab,
                onSelect = onTab,
            )
        }
        Spacer(Modifier.weight(0.01f))
        end()
    }
}

/** The buttons of today's plan: 40 high with 11 corners, the first filled with the accent. */
@Composable
private fun StudyAction(
    label: String,
    icon: Int?,
    tag: String,
    prominent: Boolean = false,
    enabled: Boolean = true,
    /** Only the icon shows; [label] is read out. */
    iconOnly: Boolean = false,
    onClick: () -> Unit,
) {
    // Material 3 buttons (`f6_study`): the first filled, the others outlined, More an icon button; no dimming.
    if (iconOnly && icon != null) {
        org.inkstead.inkdesign.InkIconButton(painterResource(icon), label, onClick, modifier = Modifier.testTag(tag), enabled = enabled)
    } else {
        org.inkstead.inkdesign.InkButton(
            label,
            onClick,
            modifier = Modifier.testTag(tag),
            style = if (prominent) org.inkstead.inkdesign.InkButtonStyle.Primary else org.inkstead.inkdesign.InkButtonStyle.Secondary,
            enabled = enabled,
            icon = icon?.let { painterResource(it) },
        )
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun Today(
    home: StudyHome,
    modifier: Modifier,
    onStudy: (StudySessionRequest) -> Unit,
    onTimer: () -> Unit,
    onDeckSettings: () -> Unit,
    onQuiz: () -> Unit,
    onNewDeck: () -> Unit,
    onMakeCards: () -> Unit,
    /** "Make cards from a note" (LRN-16); null while AI or its card switch is off. */
    onFromNote: (() -> Unit)?,
    allDecks: String,
    practiceTitle: String,
) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val o = home.overview
    Column(verticalArrangement = Arrangement.spacedBy(Spacing.s4), modifier = modifier) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s3)) {
            Text(
                // "Monday, 9 November": the day without the year (`f6_study`).
                StudyFormat.locale(context).let { locale ->
                    LocalDate.now().format(DateTimeFormatter.ofPattern(android.text.format.DateFormat.getBestDateTimePattern(locale, "EEEEdMMMM"), locale))
                },
                style = MaterialTheme.typography.bodyMedium,
                color = ink.onSurfaceMuted,
            )
            // Settings › Study › Show streak (flow 8).
            if (org.inkstead.app.ui.LocalAppSettings.current?.showStreak != false) o.streak.takeIf { it > 0 }?.let { StreakChip(it) }
        }
        Text(
            if (o.waiting > 0) {
                stringResource(
                    R.string.study_waiting_line,
                    pluralStringResource(R.plurals.study_cards_waiting, o.waiting, o.waiting),
                    pluralStringResource(R.plurals.study_about_minutes, home.minutes, home.minutes),
                )
            } else {
                stringResource(R.string.study_all_done)
            },
            style = MaterialTheme.typography.headlineLarge.copy(fontFamily = ReadingFont, fontWeight = FontWeight.SemiBold),
            color = ink.onSurface,
            modifier = Modifier.testTag("studyToday"),
        )
        val next = o.nextDueMs
        if (o.waiting == 0 && next != null) {
            Text(stringResource(R.string.study_next_back, StudyFormat.whenDue(context, next)), style = MaterialTheme.typography.bodyLarge, color = ink.onSurfaceMuted)
        }
        FlowRow(horizontalArrangement = Arrangement.spacedBy(Spacing.s3), verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
            // With nothing waiting there is no Start (`f6_study_done`), not a dimmed one.
            if (o.waiting > 0) {
                StudyAction(stringResource(R.string.study_start), R.drawable.ic_play, "studyStart", prominent = true) {
                    onStudy(StudySessionRequest("", allDecks))
                }
            }
            StudyAction(stringResource(R.string.timer_study_timer), R.drawable.ic_kb_timer, "studyTimer", onClick = onTimer)
            if (onFromNote == null) {
                StudyAction(stringResource(R.string.study_make_cards), R.drawable.ic_lasso, "studyMakeCards", onClick = onMakeCards)
            } else {
                // LRN-16: a two-item menu, from a note (drafts first) or from handwriting (the lasso).
                var menu by remember { mutableStateOf(false) }
                Box {
                    StudyAction(stringResource(R.string.study_make_cards), R.drawable.ic_lasso, "studyMakeCards") { menu = true }
                    org.inkstead.app.design.InkDropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                        androidx.compose.material3.DropdownMenuItem(
                            text = {
                                Column {
                                    Text(stringResource(R.string.cfn_from_note))
                                    Text(stringResource(R.string.cfn_from_note_line), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                                }
                            },
                            onClick = {
                                menu = false
                                onFromNote()
                            },
                            modifier = Modifier.testTag("studyCardsFromNote"),
                        )
                        androidx.compose.material3.DropdownMenuItem(
                            text = { Text(stringResource(R.string.cfn_from_handwriting)) },
                            onClick = {
                                menu = false
                                onMakeCards()
                            },
                            modifier = Modifier.testTag("studyCardsFromHandwriting"),
                        )
                    }
                }
            }
            if (o.waiting == 0) {
                StudyAction(stringResource(R.string.study_practice_more), null, "studyPractice") {
                    onStudy(StudySessionRequest("", practiceTitle, practice = true))
                }
            }
            // Quiz and New deck stay a tap away, in More.
            Box {
                var more by remember { mutableStateOf(false) }
                StudyAction(stringResource(R.string.study_more_actions), R.drawable.ic_more, "studyMoreActions", iconOnly = true) { more = true }
                InkDropdownMenu(expanded = more, onDismissRequest = { more = false }) {
                    DropdownMenuItem(
                        text = { Text(stringResource(R.string.study_quiz)) },
                        leadingIcon = { Icon(painterResource(R.drawable.ic_callout_help), contentDescription = null, modifier = Modifier.size(18.dp)) },
                        onClick = { more = false; onQuiz() },
                        modifier = Modifier.testTag("studyQuiz"),
                    )
                    DropdownMenuItem(
                        text = { Text(stringResource(R.string.study_new_deck)) },
                        leadingIcon = { Icon(painterResource(R.drawable.ic_plus), contentDescription = null, modifier = Modifier.size(18.dp)) },
                        onClick = { more = false; onNewDeck() },
                        modifier = Modifier.testTag("studyNewDeck"),
                    )
                    DropdownMenuItem(
                        text = { Text(stringResource(R.string.study_deck_settings)) },
                        leadingIcon = { Icon(painterResource(R.drawable.ic_kb_cards), contentDescription = null, modifier = Modifier.size(18.dp)) },
                        onClick = { more = false; onDeckSettings() },
                        modifier = Modifier.testTag("studyDeckSettings"),
                    )
                }
            }
        }
        if (home.upNext.isNotEmpty()) UpNext(home)
    }
}

@Composable
private fun UpNext(home: StudyHome) {
    val ink = LocalInkColors.current
    val handwriting = stringResource(R.string.study_handwriting)
    Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2), modifier = Modifier.padding(top = Spacing.s4)) {
        Text(stringResource(R.string.study_up_next), style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.SemiBold), color = ink.onSurfaceMuted)
        val shape = RoundedCornerShape(Radius.m)
        for (card in home.upNext) {
            val (color, phase) = when (home.phases[card.id]) {
                "new" -> StudyColors.new to R.string.study_new
                "learning", "relearning" -> StudyColors.learning to R.string.study_learning
                else -> StudyColors.due to R.string.study_due
            }
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
                modifier = Modifier
                    .fillMaxWidth()
                    .background(ink.surfaceRaised, shape)
                    .border(1.dp, ink.outline, shape)
                    .padding(horizontal = Spacing.s4, vertical = 10.dp),
            ) {
                Spacer(Modifier.size(7.dp).background(color, CircleShape))
                Text(
                    // Isolated, so an English question keeps its punctuation in the Arabic app while
                    // the row keeps the app's alignment.
                    "\u2068" + CardPiece.firstLine(card.front, handwriting) + "\u2069",
                    style = MaterialTheme.typography.bodyLarge.copy(fontFamily = ReadingFont),
                    color = ink.onSurface,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f),
                )
                Text(card.deck.substringAfterLast('/'), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted)
                Text(
                    stringResource(phase),
                    style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.SemiBold),
                    color = color,
                    textAlign = TextAlign.End,
                    modifier = Modifier.widthIn(min = 56.dp),
                )
            }
        }
    }
}

@Composable
private fun SideColumn(home: StudyHome, modifier: Modifier) {
    val o = home.overview
    val s = home.stats
    Column(verticalArrangement = Arrangement.spacedBy(Spacing.s4), modifier = modifier.widthIn(min = 1.dp)) {
        // The goal and the week share one card, as in the prototype.
        Column(Modifier.fillMaxWidth().studyCard()) {
            if (o.dailyGoal > 0) {
                GoalCard(o.studiedToday, o.dailyGoal)
                HorizontalDivider(color = LocalInkColors.current.outline, modifier = Modifier.padding(vertical = 14.dp))
            }
            WeekCard(s.rightPerDay.indices.map { s.rightPerDay[it] + s.againPerDay.getOrElse(it) { 0 } }, o.bestStreak)
        }
        HeatmapCard(s.heatmap.takeLast(91), stringResource(R.string.study_last_3_months))
    }
}
