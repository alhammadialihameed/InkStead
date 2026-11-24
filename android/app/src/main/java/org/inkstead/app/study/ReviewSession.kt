// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.study

import android.content.Context
import android.speech.tts.TextToSpeech
import android.text.format.DateUtils
import android.view.WindowManager
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.focusable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.semantics.selected
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.material3.Icon
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.heading
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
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
import androidx.compose.material3.Checkbox
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.material3.IconToggleButton
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDirection
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.DialogProperties
import androidx.compose.ui.window.DialogWindowProvider
import androidx.core.content.edit
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat
import kotlinx.coroutines.launch
import org.inkstead.app.R
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkDialog
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.design.InkTokens.Motion
import org.inkstead.app.design.InkTokens.Radius
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.Lands
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.ReadingFont
import org.inkstead.app.design.inkRevealIn
import org.inkstead.app.design.inkRevealOut
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.knowledge.KbIconButton
import kotlin.math.roundToInt
import org.inkstead.inkdesign.InkCheckbox

/*
 * A review session (LRN-05, flow 6 "Review" A1): the card with its question, a scratch area to
 * write the answer first, the turn, and the rating buttons with the time until the card comes
 * back. With a keyboard, Space turns, 1 to 4 rate, U undoes, E opens the card in its note and S
 * suspends. After the last card a summary shows the session and the streak.
 */

/** What to study in a session. */
data class StudySessionRequest(
    val deck: String,
    val title: String,
    val practice: Boolean = false,
    /** Practice these cards (the summary's "Review the cards you missed"), not the deck's. */
    val cards: List<Flashcard>? = null,
    /** Only the cards one call just made, rated as usual (tape's "Study them now"). */
    val only: MadeCards? = null,
)

/** The state of one session; [load] and the actions run the core off the main thread. */
class ReviewModel(private val repository: InkRepository, val request: StudySessionRequest) {
    var card by mutableStateOf<Flashcard?>(null)
        private set
    var previews by mutableStateOf<List<RatingPreviewInfo>>(emptyList())
        private set
    var state by mutableStateOf<CardStateInfo?>(null)
        private set
    var flipped by mutableStateOf(false)
    var done by mutableIntStateOf(0)
        private set
    var total by mutableIntStateOf(0)
        private set
    var finished by mutableStateOf(false)
        private set
    var summary by mutableStateOf<StudySummaryInfo?>(null)
        private set
    var streak by mutableIntStateOf(0)
        private set
    var nextDueMs by mutableStateOf<Long?>(null)
        private set
    /** Ratings on each of the last 7 days, for the summary's week. */
    var week by mutableStateOf<List<Int>>(emptyList())
        private set
    /** New cards learned and cards missed in this session (flow 6 "Stats" A2). */
    val tally = SessionTally()
    var failed by mutableStateOf<String?>(null)
    val scratch = ScratchModel()
    val startMs = System.currentTimeMillis()
    private var shownAt = startMs
    private var extraNew = if (request.only != null) OnlyMade.EXTRA_NEW else 0
    private var practice = ArrayDeque<Flashcard>()

    suspend fun start() {
        if (request.cards != null) {
            practice = ArrayDeque(request.cards)
            total = practice.size
        } else if (request.practice) {
            practice = ArrayDeque(runCatching { repository.studying { practice(request.deck, 20, System.currentTimeMillis()) } }.getOrDefault(emptyList()))
            total = practice.size
        }
        next()
    }

    /** Loads the queue and shows its first card, or the summary. */
    suspend fun next() {
        scratch.clear()
        flipped = false
        if (request.practice) {
            val c = practice.removeFirstOrNull() ?: return finish()
            card = c
            previews = emptyList()
            // Practice rates nothing, but the star still shows and works.
            state = runCatching { repository.studying { cardState(c.id, System.currentTimeMillis()) } }.getOrNull()
            shownAt = System.currentTimeMillis()
            return
        }
        val now = System.currentTimeMillis()
        val (queue, preview, cardState) = repository.studying {
            val q = runCatching { queue(request.deck, extraNew, now) }.getOrDefault(StudyQueueInfo())
                .let { all -> request.only?.let { all.copy(cards = OnlyMade.filter(all.cards, it)) } ?: all }
            val first = q.cards.firstOrNull()
            Triple(
                q,
                first?.let { runCatching { preview(it.id, now) }.getOrNull() }.orEmpty(),
                first?.let { runCatching { cardState(it.id, now) }.getOrNull() },
            )
        }
        total = maxOf(total, done + queue.cards.size)
        val first = queue.cards.firstOrNull()
        if (first == null) {
            nextDueMs = queue.nextDueMs
            return finish()
        }
        card = first
        previews = preview
        state = cardState
        shownAt = System.currentTimeMillis()
    }

    private suspend fun finish() {
        card = null
        finished = true
        val now = System.currentTimeMillis()
        val (s, o, w) = repository.studying {
            Triple(
                runCatching { summary(request.deck, startMs) }.getOrNull(),
                runCatching { overview(now) }.getOrNull(),
                runCatching { stats("", 7, now) }.getOrNull(),
            )
        }
        summary = s
        streak = o?.streak ?: 0
        week = w?.let { st -> st.rightPerDay.indices.map { st.rightPerDay[it] + st.againPerDay.getOrElse(it) { 0 } } }.orEmpty()
    }

    suspend fun rate(rating: Int) {
        val c = card ?: return
        if (!flipped && !request.practice) {
            flipped = true
            return
        }
        if (request.practice) {
            done++
            return next()
        }
        val ms = (System.currentTimeMillis() - shownAt).coerceIn(0, Int.MAX_VALUE.toLong()).toInt()
        val phase = state?.phase
        runCatching { repository.studying { rate(c.id, rating, ms, System.currentTimeMillis()) } }
            .onSuccess {
                done++
                tally.rated(c, phase, rating)
            }
            .onFailure { failed = it.message ?: it.javaClass.simpleName }
        next()
    }

    suspend fun undo() {
        if (request.practice) return
        runCatching { repository.studying { undo(System.currentTimeMillis()) } }
            .onSuccess {
                if (it != null) {
                    done = (done - 1).coerceAtLeast(0)
                    tally.undo()
                    finished = false
                    summary = null
                }
            }
            .onFailure { failed = it.message }
        next()
    }

    /**
     * The star on the card on screen, or off again (flow 6, Review A1). It goes into the review
     * history and syncs; when the card comes back is not changed. Returns the new value, or null
     * when it could not be stored.
     */
    suspend fun toggleStar(): Boolean? {
        val c = card ?: return null
        val on = state?.starred != true
        return runCatching { repository.studying { star(c.id, on, System.currentTimeMillis()) } }
            .onSuccess { state = (state ?: CardStateInfo("new")).copy(starred = on) }
            .onFailure { failed = it.message ?: it.javaClass.simpleName }
            .map { on }
            .getOrNull()
    }

    suspend fun suspendCard() {
        val c = card ?: return
        if (request.practice) return
        runCatching { repository.studying { suspend(c.id, true, System.currentTimeMillis()) } }
        next()
    }

    suspend fun bury() {
        val c = card ?: return
        if (request.practice) return
        runCatching { repository.studying { bury(c.id, System.currentTimeMillis()) } }
        next()
    }

    /** Bumped when card images were drawn again. */
    var imageRevision by mutableIntStateOf(0)
        private set

    /** Draws a handwriting card's images again from its strokes (LRN-06). */
    suspend fun updateFromSource() {
        val c = card ?: return
        runCatching { repository.studying { updateInkCard(c.path, c.block) } }
            .onSuccess {
                CardImages.clear()
                imageRevision++
            }
            .onFailure { failed = it.message ?: it.javaClass.simpleName }
    }

    suspend fun studyMoreNew() {
        extraNew += 10
        finished = false
        summary = null
        next()
    }
}

/** Settings of the review screen kept on this device. */
object ReviewPreferences {
    private const val FILE = "study"
    const val SHOW_SCRATCH = "showScratch"
    const val SHOW_INTERVALS = "showIntervals"

    fun get(context: Context, key: String): Boolean = context.getSharedPreferences(FILE, Context.MODE_PRIVATE).getBoolean(key, true)

    fun set(context: Context, key: String, value: Boolean) = context.getSharedPreferences(FILE, Context.MODE_PRIVATE).edit { putBoolean(key, value) }
}

/** The session over the whole window. [onOpen] opens a card's note at its line. */
@Composable
fun ReviewSessionDialog(
    repository: InkRepository,
    request: StudySessionRequest,
    onDismiss: () -> Unit,
    onOpen: (String, Int) -> Unit,
) {
    FullScreenDialog(onDismiss, timer = true) { ReviewSession(repository, request, onDismiss, onOpen) }
}

/**
 * A dialog over the whole screen, system bars included; [content] pads itself for the bars. With
 * [timer] the study timer floats over it, and focus mode hides the bars here too (LRN-09, LRN-10).
 */
@Composable
internal fun FullScreenDialog(onDismiss: () -> Unit, timer: Boolean = false, content: @Composable () -> Unit) {
    InkDialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false),
    ) {
        // The dialog's window draws behind the system bars: give them icons that show on the page.
        val window = (LocalView.current.parent as? DialogWindowProvider)?.window
        val view = LocalView.current
        val light = LocalInkColors.current.surface.luminance() > 0.5f
        SideEffect {
            window?.let {
                WindowCompat.getInsetsController(it, view).apply {
                    isAppearanceLightStatusBars = light
                    isAppearanceLightNavigationBars = light
                }
            }
        }
        if (timer) {
            val focused = FocusMode.active
            DisposableEffect(window, focused) {
                val ctl = window?.let { WindowCompat.getInsetsController(it, view) }
                if (focused) {
                    ctl?.systemBarsBehavior = WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
                    ctl?.hide(WindowInsetsCompat.Type.systemBars())
                    window?.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                }
                onDispose {
                    if (focused) {
                        ctl?.show(WindowInsetsCompat.Type.systemBars())
                        window?.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    }
                }
            }
            Box(Modifier.fillMaxSize()) {
                content()
                StudyTimerOverlay()
            }
        } else {
            content()
        }
    }
}

@Composable
fun ReviewSession(
    repository: InkRepository,
    request: StudySessionRequest,
    onClose: () -> Unit,
    onOpen: (String, Int) -> Unit,
) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val view = androidx.compose.ui.platform.LocalView.current
    val scope = rememberCoroutineScope()
    // "Review the cards you missed" starts a practice round over them in the same window.
    var current by remember(request) { mutableStateOf(request) }
    val model = remember(current) { ReviewModel(repository, current) }
    val focus = remember { FocusRequester() }
    var showScratch by remember { mutableStateOf(ReviewPreferences.get(context, ReviewPreferences.SHOW_SCRATCH)) }
    var showIntervals by remember { mutableStateOf(ReviewPreferences.get(context, ReviewPreferences.SHOW_INTERVALS)) }
    val speech = rememberCardSpeech()
    // Review A3: the card's page beside it, for a card made from handwriting on a tablet.
    var sourceOpen by remember { mutableStateOf(false) }
    val wide = LocalConfiguration.current.screenWidthDp >= 840

    LaunchedEffect(model) {
        model.start()
        runCatching { focus.requestFocus() }
    }
    DisposableEffect(Unit) { onDispose { CardImages.clear() } }
    // Back leaves focus mode first.
    androidx.activity.compose.BackHandler(enabled = FocusMode.active) { FocusMode.request(false) }

    fun open() {
        model.card?.let { onOpen(it.path, it.line) }
    }

    Column(
        Modifier
            .fillMaxSize()
            .background(ink.surface)
            .systemBarsPadding()
            .focusRequester(focus)
            .focusable()
            .onKeyEvent { e ->
                if (e.type != KeyEventType.KeyDown || model.finished) return@onKeyEvent false
                val twoButtons = current.practice || model.previews.size == 2
                when (e.key) {
                    Key.Spacebar -> model.flipped = !model.flipped
                    Key.One -> scope.launch { model.rate(1) }
                    Key.Two -> scope.launch { model.rate(if (twoButtons) 3 else 2) }
                    Key.Three -> if (!twoButtons) scope.launch { model.rate(3) }
                    Key.Four -> if (!twoButtons) scope.launch { model.rate(4) }
                    Key.U -> scope.launch { model.undo() }
                    Key.E -> open()
                    Key.S -> scope.launch { model.suspendCard() }
                    else -> return@onKeyEvent false
                }
                true
            }
            .testTag("studySession"),
    ) {
        // Focus mode (LRN-10): only the card is left, and a small way out.
        if (FocusMode.active) {
            Row(Modifier.fillMaxWidth().heightIn(min = 60.dp).padding(horizontal = Spacing.s3), verticalAlignment = Alignment.CenterVertically) {
                LeaveFocusButton()
            }
        } else ReviewTopBar(
            model = model,
            sourceOpen = sourceOpen,
            onSource = if (wide && CardSource.parse(model.card?.source) != null) ({ sourceOpen = !sourceOpen }) else null,
            showScratch = showScratch,
            showIntervals = showIntervals,
            onClose = onClose,
            onOpen = ::open,
            onScratch = {
                showScratch = it
                ReviewPreferences.set(context, ReviewPreferences.SHOW_SCRATCH, it)
            },
            onIntervals = {
                showIntervals = it
                ReviewPreferences.set(context, ReviewPreferences.SHOW_INTERVALS, it)
            },
        )
        LinearProgressIndicator(
            progress = { if (model.total == 0) 0f else model.done.toFloat() / model.total },
            color = ink.accent,
            trackColor = ink.surfaceSunken,
            modifier = Modifier.fillMaxWidth().height(3.dp),
        )
        val card = model.card
        when {
            model.finished -> SessionSummary(
                model,
                onDone = onClose,
                onMore = { scope.launch { model.studyMoreNew() } },
                onMissed = { cards -> current = StudySessionRequest(current.deck, current.title, practice = true, cards = cards) },
            )
            card != null -> Row(Modifier.fillMaxSize()) {
            Column(
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(Spacing.s4),
                modifier = Modifier.weight(1f).fillMaxHeight().verticalScroll(rememberScrollState()).padding(Spacing.s6),
            ) {
                val width = Modifier.widthIn(max = 720.dp).fillMaxWidth()
                // A new key draws the card's images again after "Update from source".
                key(card.id, model.imageRevision) {
                    FlashcardView(
                        card, model.flipped, model.state, repository, width,
                        onSpeak = { speech.speak(card, model.flipped) },
                        onStar = {
                            scope.launch {
                                val on = model.toggleStar() ?: return@launch
                                org.inkstead.app.a11y.Announcer.say(view, context.getString(if (on) R.string.study_star_on else R.string.study_star_off))
                            }
                        },
                    ) {
                        model.flipped = !model.flipped
                    }
                }
                if (showScratch && !model.flipped) ScratchArea(model.scratch, width)
                RatingRow(model, showIntervals, width) { r -> scope.launch { model.rate(r) } }
            }
            if (sourceOpen && wide && CardSource.parse(card.source) != null) {
                Box(Modifier.width(1.dp).fillMaxHeight().background(ink.outline))
                SourcePanel(
                    card = card,
                    repository = repository,
                    onOpen = { CardSource.parse(card.source)?.let { onOpen(it.notebook, 0) } },
                    onClose = { sourceOpen = false },
                    modifier = Modifier.weight(0.8f).fillMaxHeight(),
                )
            }
            }
        }
    }

    model.failed?.let { message ->
        InkAlertDialog(
            onDismissRequest = { model.failed = null },
            title = { Text(stringResource(R.string.study_rating_failed)) },
            text = { Text(message) },
            confirmButton = { TextButton(onClick = { model.failed = null }) { Text(stringResource(R.string.study_ok)) } },
        )
    }
}

@Composable
private fun ReviewTopBar(
    model: ReviewModel,
    sourceOpen: Boolean,
    /** Opens or closes the card's page beside it; null when the card has no page to show. */
    onSource: (() -> Unit)?,
    showScratch: Boolean,
    showIntervals: Boolean,
    onClose: () -> Unit,
    onOpen: () -> Unit,
    onScratch: (Boolean) -> Unit,
    onIntervals: (Boolean) -> Unit,
) {
    val ink = LocalInkColors.current
    val scope = rememberCoroutineScope()
    var menu by remember { mutableStateOf(false) }
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s1),
        modifier = Modifier.fillMaxWidth().heightIn(min = 60.dp).padding(horizontal = Spacing.s3),
    ) {
        KbIconButton(R.drawable.ic_close, stringResource(R.string.study_close), tag = "studyClose", onClick = onClose)
        Column(Modifier.weight(1f).padding(start = Spacing.s1)) {
            Text(stringResource(R.string.study), style = MaterialTheme.typography.labelSmall, color = ink.onSurfaceMuted)
            Text(model.request.title, style = MaterialTheme.typography.titleMedium, color = ink.onSurface, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        val shown = maxOf(model.total, 1)
        Text(
            stringResource(R.string.study_of, minOf(model.done + 1, shown), shown),
            style = MaterialTheme.typography.bodyMedium,
            color = ink.onSurfaceMuted,
            modifier = Modifier.padding(horizontal = Spacing.s2),
        )
        // Source and Focus sit in the bar with their names, as in the prototype.
        if (onSource != null) {
            TextButton(
                onClick = onSource,
                colors = ButtonDefaults.textButtonColors(containerColor = if (sourceOpen) ink.accentContainer else Color.Transparent),
                modifier = Modifier.testTag("studySourceButton").semantics { selected = sourceOpen },
            ) {
                Icon(painterResource(R.drawable.ic_link), contentDescription = null, tint = if (sourceOpen) ink.onAccentContainer else ink.onSurface, modifier = Modifier.size(16.dp))
                Spacer(Modifier.width(6.dp))
                Text(stringResource(R.string.study_source), style = MaterialTheme.typography.labelLarge, color = if (sourceOpen) ink.onAccentContainer else ink.onSurface)
            }
        }
        TextButton(onClick = { FocusMode.request(true) }, modifier = Modifier.testTag("studyFocus")) {
            Text(stringResource(R.string.timer_focus), style = MaterialTheme.typography.labelLarge, color = ink.onSurface)
        }
        KbIconButton(R.drawable.ic_undo, stringResource(R.string.study_undo), enabled = model.done > 0 && !model.request.practice, tag = "studyUndo") {
            scope.launch { model.undo() }
        }
        KbIconButton(R.drawable.ic_kb_pen, stringResource(R.string.study_edit_card), enabled = model.card != null, tag = "studyEdit", onClick = onOpen)
        Box {
            KbIconButton(R.drawable.ic_more, stringResource(R.string.study_more), enabled = model.card != null, tag = "studyMore") { menu = true }
            InkDropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                if (!model.request.practice) {
                    DropdownMenuItem(text = { Text(stringResource(R.string.study_bury)) }, onClick = {
                        menu = false
                        scope.launch { model.bury() }
                    })
                    DropdownMenuItem(text = { Text(stringResource(R.string.study_suspend)) }, modifier = Modifier.testTag("studySuspend"), onClick = {
                        menu = false
                        scope.launch { model.suspendCard() }
                    })
                }
                DropdownMenuItem(text = { Text(stringResource(R.string.study_open_source)) }, onClick = {
                    menu = false
                    onOpen()
                })
                if (model.card?.source != null) {
                    DropdownMenuItem(text = { Text(stringResource(R.string.study_update_source)) }, onClick = {
                        menu = false
                        scope.launch { model.updateFromSource() }
                    })
                }
                HorizontalDivider(color = ink.outline)
                DropdownMenuItem(
                    text = { Text(stringResource(R.string.study_show_scratch)) },
                    trailingIcon = { InkCheckbox(checked = showScratch, onCheckedChange = null) },
                    onClick = { onScratch(!showScratch) },
                )
                DropdownMenuItem(
                    text = { Text(stringResource(R.string.study_show_intervals)) },
                    trailingIcon = { InkCheckbox(checked = showIntervals, onCheckedChange = null) },
                    onClick = { onIntervals(!showIntervals) },
                )
            }
        }
    }
}

/** The card itself: the question, then the answer fading in below a rule once turned. */
@Composable
fun FlashcardView(
    card: Flashcard,
    flipped: Boolean,
    state: CardStateInfo?,
    repository: InkRepository,
    modifier: Modifier = Modifier,
    onSpeak: () -> Unit,
    /** The star in the card's corner (flow 6, Review A1); none without it. */
    onStar: (() -> Unit)? = null,
    onTap: () -> Unit,
) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val shape = RoundedCornerShape(22.dp)
    val turnLabel = stringResource(R.string.study_turn)
    Column(
        verticalArrangement = Arrangement.spacedBy(Spacing.s4),
        modifier = modifier
            .heightIn(min = 320.dp)
            .shadow(14.dp, shape, ambientColor = Color.Black.copy(alpha = 0.08f), spotColor = Color.Black.copy(alpha = 0.08f))
            .background(ink.surfaceRaised, shape)
            .border(1.dp, ink.outline, shape)
            .clip(shape)
            .clickable(role = Role.Button, onClickLabel = turnLabel, onClick = onTap)
            .semantics { customActions = listOf(CustomAccessibilityAction(turnLabel) { onTap(); true }) }
            .padding(start = 26.dp, end = 26.dp, top = Spacing.s4, bottom = 22.dp)
            .testTag("studyCard"),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s2), modifier = Modifier.weight(1f)) {
                Text(
                    card.deck.replace("/", " · ").uppercase(StudyFormat.locale(context)),
                    style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.SemiBold, letterSpacing = 0.6.sp),
                    color = ink.onSurfaceMuted,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f, fill = false),
                )
                Text("· " + kindLabel(card), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted)
            }
            if (onStar != null) StarButton(state?.starred == true, onStar)
            KbIconButton(R.drawable.ic_waveform, stringResource(R.string.study_read_aloud), tint = ink.onSurfaceMuted, tag = "studySpeak", onClick = onSpeak)
        }
        if (card.isOcclusion) {
            OcclusionCard(card, flipped, repository)
        } else {
            // Clear of the button in the corner, as in the prototype; a right-to-left question
            // (an Arabic word) keeps the whole width.
            val front = if (flipped && card.isCloze) card.back else card.front
            val ltr = front.firstOrNull { it.isLetter() }?.let { Character.getDirectionality(it) == Character.DIRECTIONALITY_LEFT_TO_RIGHT } ?: true
            CardSide(front, card.path, repository, cloze = card.isCloze, modifier = Modifier.padding(end = if (ltr) 70.dp else 0.dp))
            // The answer appears below the question, as on the iPad and HarmonyOS; the card
            // doesn't turn over (design/motion.md: no rotation or 3D).
            AnimatedVisibility(visible = flipped && !card.isCloze, enter = inkRevealIn(), exit = inkRevealOut()) {
                Column(verticalArrangement = Arrangement.spacedBy(Spacing.s4)) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                        Text(stringResource(R.string.study_answer_label), style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.SemiBold), color = ink.accent)
                        Box(Modifier.weight(1f).height(1.dp).background(ink.outline))
                    }
                    CardSide(card.back, card.path, repository, prominent = false, modifier = Modifier.testTag("studyAnswer"))
                }
            }
        }
        Spacer(Modifier.weight(1f, fill = false))
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s3)) {
            if (card.source != null) {
                Text(stringResource(R.string.study_from_handwriting), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted)
            }
            val last = state?.lastMs
            if (state != null && state.ratings > 0 && last != null) {
                val ago = DateUtils.getRelativeTimeSpanString(last, System.currentTimeMillis(), DateUtils.MINUTE_IN_MILLIS).toString()
                Text(pluralStringResource(R.plurals.study_seen, state.ratings, state.ratings, ago), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted)
            }
            Spacer(Modifier.weight(1f))
            if (!flipped) {
                Text(stringResource(R.string.study_tap_to_turn), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted)
            }
        }
    }
}

/** The star beside Read aloud: filled in amber when the card has it; read out as a toggle. */
@Composable
private fun StarButton(starred: Boolean, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    val label = stringResource(R.string.study_star)
    val stateText = if (starred) stringResource(R.string.study_starred) else ""
    IconToggleButton(
        checked = starred,
        onCheckedChange = { onClick() },
        modifier = Modifier
            .semantics {
                contentDescription = label
                stateDescription = stateText
            }
            .testTag("studyStar"),
    ) {
        Icon(
            painterResource(if (starred) R.drawable.ic_star_filled else R.drawable.ic_star),
            contentDescription = null,
            tint = if (starred) ink.warning else ink.onSurfaceMuted,
        )
    }
}

@Composable
private fun kindLabel(card: Flashcard): String = stringResource(
    when (card.form) {
        "cloze" -> R.string.study_cloze
        "occlusion" -> R.string.study_tape
        "inline-both", "multi-both" -> R.string.study_both_ways
        else -> if (card.front.contains("![[")) R.string.study_handwriting else R.string.study_basic
    },
)

/** An occlusion card: the image with its shapes covered, the asked one in red; turned, it comes off. */
@Composable
private fun OcclusionCard(card: Flashcard, revealed: Boolean, repository: InkRepository) {
    val ink = LocalInkColors.current
    var image by remember(card.image) { mutableStateOf<androidx.compose.ui.graphics.ImageBitmap?>(null) }
    LaunchedEffect(card.image) {
        val target = card.image ?: return@LaunchedEffect
        image = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) { CardImages.load(repository, target, "") }
    }
    // Tape A3: the covers are numbered, so "Shape 4 of 6" can be found on the picture.
    val measurer = rememberTextMeasurer()
    val numberStyle = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Bold, color = Color.White)
    val ordered = remember(card.masks) { card.masks.sortedBy { it.id } }
    Column(verticalArrangement = Arrangement.spacedBy(Spacing.s3)) {
        Text(stringResource(R.string.study_occlusion_question), style = MaterialTheme.typography.titleLarge.copy(fontFamily = ReadingFont, fontWeight = FontWeight.SemiBold), color = ink.onSurface)
        image?.let { bitmap ->
            val ratio = bitmap.width.toFloat() / bitmap.height.coerceAtLeast(1)
            // A whole page is tall: the picture keeps within 420 high, centred, and never draws
            // over the question above it.
            Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
                Canvas(
                    Modifier
                        .heightIn(max = 420.dp)
                        .aspectRatio(ratio.takeIf { it > 0f && it.isFinite() } ?: 1f, matchHeightConstraintsFirst = true)
                        .background(ink.page, RoundedCornerShape(Radius.s))
                        .clipToBounds(),
                ) {
                    drawImage(bitmap, dstSize = androidx.compose.ui.unit.IntSize(size.width.roundToInt(), size.height.roundToInt()))
                    for (mask in card.masks) {
                        val asked = mask.id == card.asked
                        if ((revealed && asked) || (card.mode == "hide-one-guess-one" && !asked)) continue
                        val color = if (asked) Color.Red.copy(alpha = 0.85f) else Color.Gray.copy(alpha = 0.85f)
                        if (mask.shape == "path") {
                            val path = occlusionPath(mask.d, size.width, size.height)
                            drawPath(path, color)
                        } else {
                            drawRoundRect(
                                color,
                                topLeft = Offset((mask.x * size.width).toFloat(), (mask.y * size.height).toFloat()),
                                size = Size((mask.width * size.width).toFloat(), (mask.height * size.height).toFloat()),
                                cornerRadius = CornerRadius(3.dp.toPx()),
                            )
                        }
                        val number = measurer.measure((ordered.indexOf(mask) + 1).toString(), numberStyle)
                        val cx = ((mask.x + mask.width / 2) * size.width).toFloat()
                        val cy = ((mask.y + mask.height / 2) * size.height).toFloat()
                        if (number.size.width < mask.width * size.width && number.size.height < mask.height * size.height) {
                            drawText(number, topLeft = Offset(cx - number.size.width / 2f, cy - number.size.height / 2f))
                        }
                    }
                }
            }
        }
        // The answer as a chip once turned, and which cover is asked.
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s3)) {
            if (revealed) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(4.dp),
                    modifier = Modifier.background(ink.accentContainer, RoundedCornerShape(Radius.s)).padding(horizontal = Spacing.s2, vertical = 4.dp).testTag("studyOcclusionAnswer"),
                ) {
                    Icon(painterResource(R.drawable.ic_check), contentDescription = null, tint = ink.onAccentContainer, modifier = Modifier.size(14.dp))
                    Text(
                        card.back.ifEmpty { stringResource(R.string.study_no_label) },
                        style = MaterialTheme.typography.titleMedium.copy(textDirection = TextDirection.Content),
                        color = ink.onAccentContainer,
                    )
                }
            }
            val index = ordered.indexOfFirst { it.id == card.asked } + 1
            if (index > 0) {
                Text(
                    stringResource(if (card.mode == "hide-all-guess-one") R.string.study_shape_others_stay else R.string.study_shape_of, index, ordered.size),
                    style = MaterialTheme.typography.labelMedium,
                    color = ink.onSurfaceMuted,
                )
            }
        }
    }
}

/** An SVG-style path (`M x y L x y … Z`) in coordinates relative to the image. */
internal fun occlusionPath(d: String, width: Float, height: Float): Path {
    val path = Path()
    val tokens = d.replace("M", " M ").replace("L", " L ").replace("Z", " Z ").replace(",", " ").split(' ').filter { it.isNotEmpty() }
    var i = 0
    var cmd = "M"
    while (i < tokens.size) {
        val t = tokens[i]
        when (t) {
            "M", "L" -> { cmd = t; i++; continue }
            "Z" -> { path.close(); i++; continue }
        }
        val x = t.toFloatOrNull()
        val y = tokens.getOrNull(i + 1)?.toFloatOrNull()
        if (x == null || y == null) {
            i++
            continue
        }
        if (cmd == "M") {
            path.moveTo(x * width, y * height)
            cmd = "L"
        } else {
            path.lineTo(x * width, y * height)
        }
        i += 2
    }
    return path
}

@Composable
private fun ScratchArea(scratch: ScratchModel, modifier: Modifier) {
    // Lined paper with its label and Clear on top of the lines and a hint in the middle until
    // something is written.
    val ink = LocalInkColors.current
    val shape = RoundedCornerShape(18.dp)
    Box(modifier.background(ink.surfaceRaised, shape).border(1.5.dp, ink.outline, shape).clip(shape)) {
        ScratchPad(scratch, ink = ink.onSurface, line = ink.outline, height = 190.dp)
        if (scratch.isEmpty) {
            Text(
                stringResource(R.string.study_scratch_hint),
                style = MaterialTheme.typography.bodyMedium,
                color = ink.onSurfaceMuted,
                textAlign = TextAlign.Center,
                modifier = Modifier.align(Alignment.Center).padding(horizontal = Spacing.s4),
            )
        }
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth().padding(start = Spacing.s4, end = Spacing.s1)) {
            Text(stringResource(R.string.study_scratch), style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted, modifier = Modifier.weight(1f))
            TextButton(onClick = { scratch.clear() }, enabled = !scratch.isEmpty) { Text(stringResource(R.string.study_clear)) }
        }
    }
}

@Composable
private fun RatingRow(model: ReviewModel, showIntervals: Boolean, modifier: Modifier, onRate: (Int) -> Unit) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    if (!model.flipped && !model.request.practice) {
        Box(modifier, contentAlignment = Alignment.Center) {
            Button(
                onClick = { model.flipped = true },
                colors = ButtonDefaults.buttonColors(containerColor = ink.accent, contentColor = ink.onAccent),
                shape = RoundedCornerShape(Radius.l),
                contentPadding = PaddingValues(horizontal = 44.dp),
                modifier = Modifier.heightIn(min = 58.dp).testTag("studyFlip"),
            ) {
                Text(stringResource(R.string.study_show_answer), style = MaterialTheme.typography.titleMedium)
            }
        }
        return
    }
    val ratings = if (model.request.practice) listOf(1, 3) else model.previews.map { it.rating }
    Row(modifier, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        for (rating in ratings) {
            val interval = if (showIntervals) model.previews.firstOrNull { it.rating == rating }?.let { StudyFormat.interval(context, it.intervalMs) } else null
            RatingButton(rating, ratings.size == 2, interval, Modifier.weight(1f)) { onRate(rating) }
        }
    }
}

@Composable
private fun RatingButton(rating: Int, twoButtons: Boolean, interval: String?, modifier: Modifier, onClick: () -> Unit) {
    val color = StudyColors.rating(rating)
    val shape = RoundedCornerShape(if (twoButtons) 18.dp else Radius.l)
    val title = stringResource(
        if (twoButtons) {
            if (rating == 1) R.string.study_wrong else R.string.study_right
        } else {
            when (rating) {
                1 -> R.string.study_again
                2 -> R.string.study_hard
                4 -> R.string.study_easy
                else -> R.string.study_good
            }
        },
    )
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
        modifier = modifier
            .heightIn(min = if (twoButtons) 64.dp else 60.dp)
            .background(color.copy(alpha = 0.14f), shape)
            .border(1.dp, color.copy(alpha = 0.45f), shape)
            .clip(shape)
            .clickable(role = Role.Button, onClick = onClick)
            .semantics(mergeDescendants = true) { contentDescription = interval?.let { "$title, $it" } ?: title }
            .padding(vertical = Spacing.s2)
            .testTag("studyRate$rating"),
    ) {
        Text(title, style = (if (twoButtons) MaterialTheme.typography.titleMedium else MaterialTheme.typography.titleSmall).copy(fontWeight = FontWeight.SemiBold), color = color)
        if (interval != null) Text(interval, style = MaterialTheme.typography.labelSmall, color = color.copy(alpha = 0.8f))
    }
}

/**
 * After the last card (flow 6 "Stats" A2): over the dimmed session, the streak, the title and
 * when the next card comes back, the cards, time, right and new cards learned, the ratings, the
 * week, and the way on: more new cards, Done, or the cards answered Again once more.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun SessionSummary(model: ReviewModel, onDone: () -> Unit, onMore: () -> Unit, onMissed: (List<Flashcard>) -> Unit) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val s = model.summary ?: StudySummaryInfo()
    val shape = RoundedCornerShape(Radius.xl)
    val missed = model.tally.missedCards
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.18f)).verticalScroll(rememberScrollState()).padding(Spacing.s8),
    ) {
        Column(
            verticalArrangement = Arrangement.spacedBy(Spacing.s4),
            modifier = Modifier
                .widthIn(max = 480.dp)
                .fillMaxWidth()
                .shadow(24.dp, shape, ambientColor = Color.Black.copy(alpha = 0.18f), spotColor = Color.Black.copy(alpha = 0.18f))
                .background(ink.surfaceRaised, shape)
                .padding(Spacing.s6)
                .testTag("studySummary"),
        ) {
            // Settings › Study › Show streak (flow 8).
            if (model.streak > 0 && org.inkstead.app.ui.LocalAppSettings.current?.showStreak != false) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                    // The day's mark lands after the last card (design/motion.md, "Study streak").
                    Lands(Motion.streak) { StreakChip(model.streak) }
                    Text(stringResource(R.string.study_one_more_day), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                }
            }
            Column(verticalArrangement = Arrangement.spacedBy(Spacing.s1)) {
                Text(
                    stringResource(R.string.study_done_today, model.request.title.substringAfterLast(" / ")),
                    style = MaterialTheme.typography.headlineSmall.copy(fontFamily = ReadingFont, fontWeight = FontWeight.SemiBold),
                    color = ink.onSurface,
                    modifier = Modifier.semantics { heading() },
                )
                model.nextDueMs?.let {
                    Text(stringResource(R.string.study_next_back, StudyFormat.whenDue(context, it)), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
                }
            }
            FlowRow(horizontalArrangement = Arrangement.spacedBy(Spacing.s6), verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                Figure(stringResource(R.string.study_cards_label), "${s.cards}")
                Figure(stringResource(R.string.study_time), stringResource(R.string.study_min, (s.ms / 60_000.0).roundToInt().coerceAtLeast(1)))
                Figure(stringResource(R.string.study_right), "${s.rightPercent} %")
                if (!model.request.practice) Figure(stringResource(R.string.study_new_learned), "+${model.tally.newLearned}")
            }
            RatingBar(s.byRating)
            if (model.week.isNotEmpty()) {
                WeekDots(model.week, Modifier.background(ink.surfaceSunken, RoundedCornerShape(Radius.l)).padding(vertical = Spacing.s3))
            }
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s3)) {
                OutlinedButton(
                    onClick = onMore,
                    enabled = !model.request.practice,
                    modifier = Modifier.weight(1f).heightIn(min = 50.dp).testTag("studyMoreNew"),
                ) {
                    Icon(painterResource(R.drawable.ic_plus), contentDescription = null, modifier = Modifier.size(16.dp))
                    Spacer(Modifier.width(6.dp))
                    Text(stringResource(R.string.study_more_new), maxLines = 2)
                }
                Button(
                    onClick = onDone,
                    colors = ButtonDefaults.buttonColors(containerColor = ink.accent, contentColor = ink.onAccent),
                    modifier = Modifier.weight(1f).heightIn(min = 50.dp).testTag("studyDone"),
                ) {
                    Text(stringResource(R.string.study_done))
                }
            }
            if (missed.isNotEmpty()) {
                TextButton(onClick = { onMissed(missed) }, modifier = Modifier.align(Alignment.CenterHorizontally).testTag("studyMissed")) {
                    Text(pluralStringResource(R.plurals.study_review_missed, missed.size, missed.size), color = ink.accent)
                }
            }
        }
    }
}

@Composable
private fun Figure(title: String, value: String) {
    val ink = LocalInkColors.current
    Column {
        Text(title, style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted)
        Text(value, style = MaterialTheme.typography.headlineMedium.copy(fontWeight = FontWeight.Bold), color = ink.onSurface)
    }
}

/** Again, Hard, Good and Easy as one bar with a legend. */
@Composable
fun RatingBar(counts: List<Int>) {
    val ink = LocalInkColors.current
    val total = counts.sum().coerceAtLeast(1)
    Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
        Row(Modifier.fillMaxWidth().height(8.dp).clip(RoundedCornerShape(Radius.full)), horizontalArrangement = Arrangement.spacedBy(2.dp)) {
            counts.forEachIndexed { i, n ->
                if (n > 0) Box(Modifier.weight(n.toFloat() / total).fillMaxSize().background(StudyColors.rating(i + 1)))
            }
            if (counts.sum() == 0) Box(Modifier.weight(1f).fillMaxSize().background(ink.surfaceSunken))
        }
        Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s3)) {
            listOf(R.string.study_again, R.string.study_hard, R.string.study_good, R.string.study_easy).forEachIndexed { i, name ->
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                    Box(Modifier.size(8.dp).background(StudyColors.rating(i + 1), RoundedCornerShape(2.dp)))
                    Text("${stringResource(name)} ${counts.getOrElse(i) { 0 }}", style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted)
                }
            }
        }
    }
}

/** The streak as a small chip with a flame. */
@Composable
fun StreakChip(days: Int) {
    val ink = LocalInkColors.current
    val label = pluralStringResource(R.plurals.study_streak_of, days, days)
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(4.dp),
        modifier = Modifier
            .background(ink.warningContainer, RoundedCornerShape(Radius.full))
            .semantics(mergeDescendants = true) { contentDescription = label }
            .padding(horizontal = Spacing.s3, vertical = Spacing.s1),
    ) {
        androidx.compose.material3.Icon(
            androidx.compose.ui.res.painterResource(R.drawable.ic_callout_flame),
            contentDescription = null,
            tint = ink.onSurface,
            modifier = Modifier.size(14.dp),
        )
        Text(pluralStringResource(R.plurals.study_days_count, days, days), style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.SemiBold), color = ink.onSurface)
    }
}

/** Reads cards aloud with the system voice (LRN-05 step 8). */
class CardSpeech(context: Context) {
    private var ready = false
    private val tts = TextToSpeech(context.applicationContext) { ready = it == TextToSpeech.SUCCESS }

    fun speak(card: Flashcard, back: Boolean) {
        if (!ready) return
        val text = (if (back) card.back else card.front).lineSequence()
            .filter { CardPiece.embedTarget(it.trim()) == null }
            .joinToString(" ")
            .replace("[...]", "…").replace("==", "")
        if (text.isBlank()) return
        val arabic = text.any { it.code in 0x0600..0x06FF }
        tts.language = if (arabic) java.util.Locale.forLanguageTag("ar") else java.util.Locale.getDefault()
        tts.speak(text, TextToSpeech.QUEUE_FLUSH, null, card.id)
    }

    fun shutdown() = tts.shutdown()
}

@Composable
private fun rememberCardSpeech(): CardSpeech {
    val context = LocalContext.current
    val speech = remember { CardSpeech(context) }
    DisposableEffect(speech) { onDispose { speech.shutdown() } }
    return speech
}
