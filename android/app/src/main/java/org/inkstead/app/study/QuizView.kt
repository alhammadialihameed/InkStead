// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.study

import android.content.Context
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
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
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Checkbox
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextDirection
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.DialogProperties
import androidx.core.content.edit
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import org.inkstead.app.R
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkDialog
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.design.InkTokens.Radius
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.ReadingFont
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.knowledge.KbChip
import org.inkstead.app.knowledge.KbIconButton
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.markdown.shareText

/*
 * Quizzes (LRN-08): set up a quiz from a deck or a quiz file, answer it over the whole window
 * (multiple choice, true or false, typed, mix and match), see the score and the mistakes,
 * practise them, export the quiz as an HTML file that works offline. Flow 6 has no quiz design,
 * so the screens reuse the review's parts. Android has no handwriting recognizer: a written
 * question from a quiz file is graded by the one who wrote it, and "Write the answer" is not
 * offered when setting up a quiz.
 */

/** Where a quiz comes from: a deck (`""` for all) or a quiz file. */
sealed interface QuizSource {
    data class Deck(val deck: String) : QuizSource
    data class File(val path: String, val title: String) : QuizSource
}

/** The question kinds offered on Android, with their labels. */
private val quizKinds = listOf(
    "choice" to R.string.study_quiz_choice,
    "true-false" to R.string.study_quiz_true_false,
    "type" to R.string.study_quiz_type,
    "match" to R.string.study_quiz_match,
)

private const val PREFS = "study"
private const val COUNTS_AS_REVIEW = "quizCountsAsReview"

@OptIn(ExperimentalLayoutApi::class)
@Composable
fun QuizSetupDialog(
    repository: InkRepository,
    decks: List<DeckInfo>,
    onDismiss: () -> Unit,
    onStart: (QuizInfo, Boolean) -> Unit,
) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var source by remember { mutableStateOf<QuizSource>(QuizSource.Deck("")) }
    var files by remember { mutableStateOf<List<LibraryItem>>(emptyList()) }
    var settings by remember { mutableStateOf(StudyBridge.core.defaultQuizSettings().let { s -> s.copy(kinds = s.kinds.filter { k -> quizKinds.any { it.first == k } }) }) }
    var countsAsReview by remember { mutableStateOf(context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getBoolean(COUNTS_AS_REVIEW, false)) }
    var message by remember { mutableStateOf<String?>(null) }
    var picking by remember { mutableStateOf(false) }
    val allDecks = stringResource(R.string.study_all_decks)
    val tooFew = stringResource(R.string.study_quiz_too_few)
    val noHard = stringResource(R.string.study_quiz_no_hard)

    LaunchedEffect(repository) {
        files = runCatching { repository.io { itemsWithTag("quiz") } }.getOrDefault(emptyList())
    }

    fun start() {
        val s = settings.copy(seed = System.currentTimeMillis())
        scope.launch {
            runCatching {
                repository.studying {
                    when (val src = source) {
                        is QuizSource.Deck -> quizFromDeck(src.deck, s, System.currentTimeMillis())
                        is QuizSource.File -> quizFromFile(src.path, s)
                    }
                }
            }.onSuccess { quiz ->
                if (quiz.questions.isEmpty()) {
                    message = tooFew
                } else {
                    context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit { putBoolean(COUNTS_AS_REVIEW, countsAsReview) }
                    onStart(quiz, countsAsReview)
                }
            }.onFailure { message = if (s.hardOnly) noHard else tooFew }
        }
    }

    InkDialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Surface(
            shape = RoundedCornerShape(Radius.l),
            color = ink.surface,
            modifier = Modifier.padding(Spacing.s6).widthIn(max = 560.dp).fillMaxWidth().testTag("quizSetup"),
        ) {
            Column {
                Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth().padding(horizontal = Spacing.s3, vertical = Spacing.s2)) {
                    TextButton(onClick = onDismiss) { Text(stringResource(R.string.study_cancel)) }
                    Text(
                        stringResource(R.string.study_quiz),
                        style = MaterialTheme.typography.titleMedium,
                        color = ink.onSurface,
                        modifier = Modifier.weight(1f).semantics { heading() },
                        textAlign = androidx.compose.ui.text.style.TextAlign.Center,
                    )
                    TextButton(onClick = ::start, enabled = settings.kinds.isNotEmpty(), modifier = Modifier.testTag("quizStart")) {
                        Text(stringResource(R.string.study_quiz_start), fontWeight = FontWeight.SemiBold)
                    }
                }
                HorizontalDivider(color = ink.outline)
                Column(
                    verticalArrangement = Arrangement.spacedBy(Spacing.s4),
                    modifier = Modifier.verticalScroll(rememberScrollState()).padding(Spacing.s6),
                ) {
                    // Questions from
                    SetupLabel(stringResource(R.string.study_quiz_from))
                    Box {
                        val label = when (val s = source) {
                            is QuizSource.Deck -> if (s.deck.isEmpty()) allDecks else StudyFormat.deckTitle(s.deck)
                            is QuizSource.File -> s.title
                        }
                        OutlinedButton(onClick = { picking = true }, modifier = Modifier.fillMaxWidth().testTag("quizSource")) {
                            Text(label, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
                            Icon(painterResource(R.drawable.ic_chevron_down), contentDescription = null, modifier = Modifier.size(18.dp))
                        }
                        InkDropdownMenu(expanded = picking, onDismissRequest = { picking = false }) {
                            DropdownMenuItem(text = { Text(allDecks) }, onClick = {
                                source = QuizSource.Deck("")
                                picking = false
                            })
                            for (deck in decks) {
                                DropdownMenuItem(text = { Text(StudyFormat.deckTitle(deck.deck)) }, onClick = {
                                    source = QuizSource.Deck(deck.deck)
                                    picking = false
                                })
                            }
                            if (files.isNotEmpty()) HorizontalDivider(color = ink.outline)
                            for (file in files) {
                                DropdownMenuItem(
                                    text = { Text(file.name) },
                                    leadingIcon = { Icon(painterResource(R.drawable.ic_kb_checklist), contentDescription = null, modifier = Modifier.size(18.dp)) },
                                    onClick = {
                                        source = QuizSource.File(file.path, file.name)
                                        picking = false
                                    },
                                )
                            }
                        }
                    }

                    // Questions
                    SetupLabel(stringResource(R.string.study_quiz_questions))
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s3)) {
                        Text(
                            pluralStringResource(R.plurals.study_quiz_count, settings.count, settings.count),
                            style = MaterialTheme.typography.bodyLarge,
                            color = ink.onSurface,
                            modifier = Modifier.weight(1f).testTag("quizCount"),
                        )
                        OutlinedButton(onClick = { settings = settings.copy(count = (settings.count - 1).coerceAtLeast(3)) }, enabled = settings.count > 3) { Text("−") }
                        OutlinedButton(onClick = { settings = settings.copy(count = (settings.count + 1).coerceAtMost(50)) }, enabled = settings.count < 50) { Text("+") }
                    }
                    Column {
                        for ((kind, label) in quizKinds) {
                            val on = kind in settings.kinds
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .heightIn(min = 48.dp)
                                    .clickable(role = Role.Checkbox) { settings = settings.copy(kinds = if (on) settings.kinds - kind else settings.kinds + kind) }
                                    .testTag("quizKind:$kind"),
                            ) {
                                Checkbox(checked = on, onCheckedChange = null)
                                Spacer(Modifier.size(Spacing.s3))
                                Text(stringResource(label), style = MaterialTheme.typography.bodyLarge, color = ink.onSurface)
                            }
                        }
                    }

                    // Time limit and the rest
                    SetupLabel(stringResource(R.string.study_quiz_time_limit))
                    FlowRow(horizontalArrangement = Arrangement.spacedBy(Spacing.s2), verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                        KbChip(stringResource(R.string.study_quiz_no_limit), selected = settings.timeLimit == 0, tag = "quizLimit:0") { settings = settings.copy(timeLimit = 0) }
                        for (m in listOf(5, 10, 20, 30)) {
                            KbChip(stringResource(R.string.study_quiz_minutes, m), selected = settings.timeLimit == m * 60, tag = "quizLimit:$m") {
                                settings = settings.copy(timeLimit = m * 60)
                            }
                        }
                    }
                    if (settings.timeLimit > 0) {
                        Text(stringResource(R.string.study_quiz_time_note), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                    }
                    SetupSwitch(stringResource(R.string.study_quiz_hard_only), null, settings.hardOnly) { settings = settings.copy(hardOnly = it) }
                    SetupSwitch(stringResource(R.string.study_quiz_shuffle), null, settings.shuffle) { settings = settings.copy(shuffle = it) }
                    SetupSwitch(stringResource(R.string.study_quiz_counts), stringResource(R.string.study_quiz_counts_body), countsAsReview) { countsAsReview = it }
                    message?.let { Text(it, style = MaterialTheme.typography.bodyMedium, color = ink.danger, modifier = Modifier.testTag("quizMessage")) }
                }
            }
        }
    }
}

@Composable
private fun SetupLabel(text: String) {
    Text(
        text,
        style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.SemiBold),
        color = LocalInkColors.current.onSurfaceMuted,
        modifier = Modifier.semantics { heading() },
    )
}

@Composable
private fun SetupSwitch(title: String, body: String?, checked: Boolean, onChange: (Boolean) -> Unit) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp).clickable(role = Role.Switch) { onChange(!checked) },
    ) {
        Column(Modifier.weight(1f)) {
            Text(title, style = MaterialTheme.typography.bodyLarge, color = ink.onSurface)
            body?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted) }
        }
        Switch(
            checked = checked,
            onCheckedChange = null,
            colors = SwitchDefaults.colors(checkedTrackColor = ink.accent, checkedThumbColor = ink.onAccent),
        )
    }
}

// Running a quiz

/** One quiz being answered. A written answer is graded by the user, after showing the answer. */
class QuizModel(private val repository: InkRepository, quiz: QuizInfo, val countsAsReview: Boolean) {
    var quiz by mutableStateOf(quiz)
        private set
    var index by mutableIntStateOf(0)
        private set
    var answers by mutableStateOf<List<QuizAnswerInfo>>(emptyList())
        private set
    /** The current question's verdict: null until checked. */
    var checked by mutableStateOf<Boolean?>(null)
        private set
    var chosen by mutableStateOf<Int?>(null)
    var typed by mutableStateOf("")
    var almost by mutableStateOf(false)
        private set
    /** A written answer whose answer is shown, waiting for the user's own verdict. */
    var revealed by mutableStateOf(false)
    val pairs = mutableStateMapOf<Int, Int>()
    var pickedLeft by mutableStateOf<Int?>(null)
    val writing = ScratchModel()
    var result by mutableStateOf<QuizResultInfo?>(null)
        private set
    var finished by mutableStateOf(false)
        private set
    val startMs = System.currentTimeMillis()

    val question: QuizQuestionInfo? get() = quiz.questions.getOrNull(index)

    /** Seconds left, or null without a time limit. */
    fun remaining(nowMs: Long): Int? =
        if (quiz.timeLimit <= 0) null else (quiz.timeLimit - ((nowMs - startMs) / 1000).toInt()).coerceAtLeast(0)

    fun check() {
        val q = question ?: return
        if (checked != null) return
        when (q.kind) {
            "choice" -> chosen?.let { finish(it in q.correct) }
            "true-false" -> chosen?.let { finish(q.correct.firstOrNull() == it) }
            "match" -> finish(q.pairOf.withIndex().all { (i, j) -> pairs[i] == j })
            "write" -> revealed = true
            else -> when (StudyBridge.core.checkAnswer(typed, q.accepted)) {
                "right" -> finish(true)
                "almost" -> almost = true
                else -> finish(false)
            }
        }
    }

    /** The verdict, also the user's own one ("Almost right: count it?", a written answer). */
    fun finish(right: Boolean) {
        val q = question ?: return
        almost = false
        revealed = false
        checked = right
        answers = answers + QuizAnswerInfo(q.prompt, if (q.kind == "match") q.cards else listOf(q.id), right)
    }

    suspend fun next(nowMs: Long) {
        index++
        checked = null
        chosen = null
        typed = ""
        pairs.clear()
        pickedLeft = null
        writing.clear()
        if (index >= quiz.questions.size || remaining(nowMs) == 0) end()
    }

    suspend fun end() {
        if (finished) return
        finished = true
        index = quiz.questions.size
        val answers = answers
        result = runCatching {
            repository.studying { quizFinish(quiz.source, answers, countsAsReview && quiz.isDeck, System.currentTimeMillis()) }
        }.getOrNull()
    }

    /** A new round of the questions answered wrong. */
    fun practiceMistakes() {
        val wrong = answers.filter { !it.right }.map { it.question }.toSet()
        quiz = quiz.copy(questions = quiz.questions.filter { it.prompt in wrong }, timeLimit = 0)
        index = 0
        answers = emptyList()
        result = null
        checked = null
        finished = false
    }
}

/** The quiz over the whole window. */
@Composable
fun QuizRunDialog(repository: InkRepository, quiz: QuizInfo, countsAsReview: Boolean, onDismiss: () -> Unit) {
    FullScreenDialog(onDismiss, timer = true) { QuizRun(repository, quiz, countsAsReview, onDismiss) }
}

@Composable
private fun QuizRun(repository: InkRepository, quiz: QuizInfo, countsAsReview: Boolean, onClose: () -> Unit) {
    val ink = LocalInkColors.current
    val scope = rememberCoroutineScope()
    val model = remember(quiz) { QuizModel(repository, quiz, countsAsReview) }
    var now by remember { mutableLongStateOf(System.currentTimeMillis()) }
    // Image embeds of a quiz file sit next to it.
    val notePath = if (model.quiz.isDeck) "" else model.quiz.source
    // Back is easy to press by accident; answers given so far would be lost.
    var stopping by remember { mutableStateOf(false) }
    val close = { if (!model.finished && model.answers.isNotEmpty()) stopping = true else onClose() }
    BackHandler(onBack = close)

    if (model.quiz.timeLimit > 0 && !model.finished) {
        LaunchedEffect(model) {
            while (!model.finished) {
                now = System.currentTimeMillis()
                if (model.remaining(now) == 0) model.end()
                delay(1000)
            }
        }
    }

    Column(
        Modifier
            .fillMaxSize()
            .background(ink.surface)
            .systemBarsPadding()
            // Enter goes on to the next question once this one is graded, not to the close button.
            .onPreviewKeyEvent { e ->
                val enter = e.key == Key.Enter || e.key == Key.NumPadEnter
                if (!enter || model.checked == null || model.finished) return@onPreviewKeyEvent false
                if (e.type == KeyEventType.KeyDown) scope.launch { model.next(System.currentTimeMillis()) }
                true
            }
            .testTag("quizRun"),
    ) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
            modifier = Modifier.fillMaxWidth().heightIn(min = 60.dp).padding(horizontal = Spacing.s3),
        ) {
            KbIconButton(R.drawable.ic_close, stringResource(R.string.study_close), tag = "quizClose", onClick = close)
            Column(Modifier.weight(1f).padding(start = Spacing.s1)) {
                Text(stringResource(R.string.study_quiz), style = MaterialTheme.typography.labelSmall, color = ink.onSurfaceMuted)
                val title = when {
                    model.quiz.source == "deck:" -> stringResource(R.string.study_all_decks)
                    model.quiz.isDeck -> StudyFormat.deckTitle(model.quiz.source.removePrefix("deck:"))
                    else -> model.quiz.title
                }
                Text(title, style = MaterialTheme.typography.titleMedium, color = ink.onSurface, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
            if (!model.finished) {
                val total = model.quiz.questions.size
                Text(
                    stringResource(R.string.study_of, minOf(model.index + 1, total), total),
                    style = MaterialTheme.typography.bodyMedium,
                    color = ink.onSurfaceMuted,
                )
                model.remaining(now)?.let { left ->
                    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(horizontal = Spacing.s2).testTag("quizTimer")) {
                        Icon(painterResource(R.drawable.ic_kb_timer), contentDescription = null, tint = if (left < 60) ink.danger else ink.onSurface, modifier = Modifier.size(18.dp))
                        Spacer(Modifier.size(Spacing.s1))
                        Text(
                            "%d:%02d".format(left / 60, left % 60),
                            style = MaterialTheme.typography.bodyMedium.copy(fontFeatureSettings = "tnum"),
                            color = if (left < 60) ink.danger else ink.onSurface,
                        )
                    }
                }
            }
        }
        LinearProgressIndicator(
            progress = { if (model.quiz.questions.isEmpty()) 0f else model.index.toFloat() / model.quiz.questions.size },
            color = ink.accent,
            trackColor = ink.surfaceSunken,
            modifier = Modifier.fillMaxWidth().height(3.dp),
        )
        val q = model.question
        if (model.finished || q == null) {
            QuizResults(model, repository, notePath, onDone = onClose)
        } else {
            Column(
                horizontalAlignment = Alignment.CenterHorizontally,
                modifier = Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(Spacing.s8),
            ) {
                Column(verticalArrangement = Arrangement.spacedBy(Spacing.s6), modifier = Modifier.widthIn(max = 760.dp).fillMaxWidth()) {
                    CardSide(q.prompt, notePath, repository, modifier = Modifier.testTag("quizPrompt"), cloze = "[...]" in q.prompt)
                    QuestionBody(q, model, repository, notePath)
                    QuestionFooter(q, model) { scope.launch { model.next(System.currentTimeMillis()) } }
                }
            }
        }
    }
    if (stopping) {
        InkAlertDialog(
            onDismissRequest = { stopping = false },
            title = { Text(stringResource(R.string.study_quiz_stop_title)) },
            text = { Text(stringResource(R.string.study_quiz_stop_body)) },
            confirmButton = { TextButton(onClick = onClose, modifier = Modifier.testTag("quizStop")) { Text(stringResource(R.string.study_quiz_stop)) } },
            dismissButton = { TextButton(onClick = { stopping = false }) { Text(stringResource(R.string.study_quiz_keep_going)) } },
        )
    }
}

@Composable
private fun QuestionBody(q: QuizQuestionInfo, model: QuizModel, repository: InkRepository, notePath: String) {
    val ink = LocalInkColors.current
    when (q.kind) {
        "choice" -> Column(verticalArrangement = Arrangement.spacedBy(Spacing.s3)) {
            q.options.forEachIndexed { i, option -> OptionButton(option, i, i in q.correct, model, repository, notePath, Modifier.fillMaxWidth()) }
        }
        "true-false" -> Column(verticalArrangement = Arrangement.spacedBy(Spacing.s3)) {
            q.statement?.let {
                CardSide(
                    it,
                    notePath,
                    repository,
                    prominent = false,
                    modifier = Modifier.background(ink.surfaceRaised, RoundedCornerShape(Radius.m)).padding(Spacing.s4),
                )
            }
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s3)) {
                val right = q.correct.firstOrNull()
                OptionButton(stringResource(R.string.study_quiz_true), 0, right == 0, model, repository, notePath, Modifier.weight(1f))
                OptionButton(stringResource(R.string.study_quiz_false), 1, right == 1, model, repository, notePath, Modifier.weight(1f))
            }
        }
        "match" -> MatchView(q, model, repository, notePath)
        "write" -> {
            val shape = RoundedCornerShape(Radius.m)
            Column(Modifier.background(ink.surfaceRaised, shape).border(1.dp, ink.outline, shape)) {
                ScratchPad(model.writing, ink = ink.onSurface, line = ink.outline, height = 200.dp)
            }
        }
        else -> OutlinedTextField(
            value = model.typed,
            onValueChange = { model.typed = it },
            label = { Text(stringResource(R.string.study_quiz_your_answer)) },
            enabled = model.checked == null,
            singleLine = true,
            textStyle = MaterialTheme.typography.titleLarge.copy(fontFamily = ReadingFont, color = ink.onSurface, textDirection = TextDirection.Content),
            keyboardOptions = KeyboardOptions(imeAction = ImeAction.Done),
            keyboardActions = KeyboardActions(onDone = { model.check() }),
            modifier = Modifier.fillMaxWidth().testTag("quizAnswer"),
        )
    }
}

@Composable
private fun OptionButton(text: String, index: Int, right: Boolean, model: QuizModel, repository: InkRepository, notePath: String, modifier: Modifier) {
    val ink = LocalInkColors.current
    val state: Color? = when {
        model.checked == null -> null
        right -> StudyColors.good
        model.chosen == index -> StudyColors.again
        else -> null
    }
    val shape = RoundedCornerShape(Radius.m)
    Box(
        modifier
            .background(state?.copy(alpha = 0.15f) ?: ink.surfaceRaised, shape)
            .border(if (state != null || model.chosen == index) 2.dp else 1.dp, state ?: (if (model.chosen == index) ink.accent else ink.outline), shape)
            .clickable(enabled = model.checked == null, role = Role.Button) {
                model.chosen = index
                model.check()
            }
            .padding(Spacing.s4)
            .testTag("quizOption:$index"),
    ) {
        CardSide(text, notePath, repository, prominent = false)
    }
}

/** Questions on one side, answers on the other: tap one of each to pair them. */
@Composable
private fun MatchView(q: QuizQuestionInfo, model: QuizModel, repository: InkRepository, notePath: String) {
    Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s6)) {
        Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2), modifier = Modifier.weight(1f)) {
            q.left.forEachIndexed { i, text ->
                MatchCell(
                    text,
                    selected = model.pickedLeft == i,
                    paired = model.pairs[i] != null,
                    wrong = model.checked != null && model.pairs[i] != q.pairOf.getOrNull(i),
                    enabled = model.checked == null,
                    repository = repository,
                    notePath = notePath,
                    tag = "quizLeft:$i",
                ) { model.pickedLeft = i }
            }
        }
        Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2), modifier = Modifier.weight(1f)) {
            q.right.forEachIndexed { j, text ->
                MatchCell(
                    text,
                    selected = false,
                    paired = j in model.pairs.values,
                    wrong = false,
                    enabled = model.checked == null,
                    repository = repository,
                    notePath = notePath,
                    tag = "quizRight:$j",
                ) {
                    model.pickedLeft?.let { i ->
                        model.pairs.entries.removeAll { it.value == j }
                        model.pairs[i] = j
                        model.pickedLeft = null
                    }
                }
            }
        }
    }
}

@Composable
private fun MatchCell(
    text: String,
    selected: Boolean,
    paired: Boolean,
    wrong: Boolean,
    enabled: Boolean,
    repository: InkRepository,
    notePath: String,
    tag: String,
    onClick: () -> Unit,
) {
    val ink = LocalInkColors.current
    val shape = RoundedCornerShape(Radius.m)
    Box(
        Modifier
            .fillMaxWidth()
            .background(if (paired) ink.accentContainer else ink.surfaceRaised, shape)
            .border(if (selected) 2.dp else 1.dp, if (wrong) StudyColors.again else if (selected) ink.accent else ink.outline, shape)
            .clickable(enabled = enabled, role = Role.Button, onClick = onClick)
            .padding(Spacing.s3)
            .testTag(tag),
    ) {
        CardSide(text, notePath, repository, prominent = false, cloze = "[...]" in text)
    }
}

@Composable
private fun QuestionFooter(q: QuizQuestionInfo, model: QuizModel, onNext: () -> Unit) {
    val ink = LocalInkColors.current
    val checked = model.checked
    when {
        model.almost -> VerdictRow(stringResource(R.string.study_quiz_almost), stringResource(R.string.study_quiz_no), stringResource(R.string.study_quiz_yes)) { model.finish(it) }
        checked != null -> Column(verticalArrangement = Arrangement.spacedBy(Spacing.s3)) {
            Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.testTag("quizVerdict")) {
                Icon(
                    painterResource(if (checked) R.drawable.ic_check else R.drawable.ic_close),
                    contentDescription = null,
                    tint = if (checked) StudyColors.good else StudyColors.again,
                    modifier = Modifier.size(22.dp),
                )
                Spacer(Modifier.size(Spacing.s2))
                Text(
                    stringResource(if (checked) R.string.study_right else R.string.study_wrong),
                    style = MaterialTheme.typography.titleMedium,
                    color = if (checked) StudyColors.good else StudyColors.again,
                )
            }
            if (!checked && q.accepted.isNotEmpty() && q.kind != "write") {
                Text(stringResource(R.string.study_quiz_the_answer, q.accepted.joinToString(" | ")), style = MaterialTheme.typography.bodyLarge, color = ink.onSurface)
            }
            WideButton(stringResource(R.string.study_quiz_next), "quizNext", onClick = onNext)
        }
        q.kind == "write" && model.revealed -> Column(verticalArrangement = Arrangement.spacedBy(Spacing.s3)) {
            if (q.accepted.isNotEmpty()) {
                Text(stringResource(R.string.study_quiz_the_answer, q.accepted.joinToString(" | ")), style = MaterialTheme.typography.bodyLarge, color = ink.onSurface)
            }
            VerdictRow(stringResource(R.string.study_quiz_grade_self), stringResource(R.string.study_wrong), stringResource(R.string.study_right)) { model.finish(it) }
        }
        q.kind == "write" -> WideButton(stringResource(R.string.study_show_answer), "quizReveal") { model.check() }
        q.kind == "type" || q.kind == "match" -> WideButton(stringResource(R.string.study_quiz_check), "quizCheck") { model.check() }
    }
}

@Composable
private fun WideButton(text: String, tag: String, modifier: Modifier = Modifier, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    Button(
        onClick = onClick,
        colors = ButtonDefaults.buttonColors(containerColor = ink.accent, contentColor = ink.onAccent),
        modifier = modifier.fillMaxWidth().heightIn(min = 48.dp).testTag(tag),
    ) { Text(text) }
}

/** A question to the user with a no and a yes, as "Almost right: count it?". */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun VerdictRow(text: String, no: String, yes: String, onVerdict: (Boolean) -> Unit) {
    val ink = LocalInkColors.current
    FlowRow(
        verticalArrangement = Arrangement.spacedBy(Spacing.s2),
        horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
        itemVerticalAlignment = Alignment.CenterVertically,
        modifier = Modifier.fillMaxWidth(),
    ) {
        Text(text, style = MaterialTheme.typography.bodyLarge, color = ink.onSurface, modifier = Modifier.weight(1f))
        OutlinedButton(onClick = { onVerdict(false) }, modifier = Modifier.testTag("quizVerdictNo")) { Text(no) }
        Button(
            onClick = { onVerdict(true) },
            colors = ButtonDefaults.buttonColors(containerColor = ink.accent, contentColor = ink.onAccent),
            modifier = Modifier.testTag("quizVerdictYes"),
        ) { Text(yes) }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun QuizResults(model: QuizModel, repository: InkRepository, notePath: String, onDone: () -> Unit) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val failed = stringResource(R.string.toast_action_failed)
    val scope = rememberCoroutineScope()
    var exportFailed by remember { mutableStateOf<String?>(null) }
    val answers = model.answers
    val right = answers.count { it.right }
    val wrong = answers.filter { !it.right }
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        modifier = Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(Spacing.s8),
    ) {
        Column(verticalArrangement = Arrangement.spacedBy(Spacing.s4), modifier = Modifier.widthIn(max = 760.dp).fillMaxWidth()) {
            Text(
                stringResource(R.string.study_quiz_score, right, answers.size),
                style = MaterialTheme.typography.displaySmall.copy(fontFamily = ReadingFont, fontWeight = FontWeight.SemiBold),
                color = ink.onSurface,
                modifier = Modifier.testTag("quizScore"),
            )
            if (wrong.isNotEmpty()) {
                Text(stringResource(R.string.study_quiz_answered_wrong), style = MaterialTheme.typography.titleMedium, color = ink.onSurface, modifier = Modifier.semantics { heading() })
                val matchLabel = stringResource(R.string.study_quiz_match)
                val trueLabel = stringResource(R.string.study_quiz_true)
                val falseLabel = stringResource(R.string.study_quiz_false)
                for (a in wrong) {
                    val q = model.quiz.questions.firstOrNull { it.prompt == a.question }
                    Column(
                        verticalArrangement = Arrangement.spacedBy(Spacing.s1),
                        modifier = Modifier.fillMaxWidth().background(ink.surfaceRaised, RoundedCornerShape(Radius.m)).padding(Spacing.s3),
                    ) {
                        if (q?.kind == "match") {
                            Text(matchLabel, style = MaterialTheme.typography.bodyLarge.copy(fontFamily = ReadingFont, fontWeight = FontWeight.SemiBold), color = ink.onSurface)
                        } else {
                            CardSide(a.question, notePath, repository, prominent = false)
                        }
                        q?.let { Text(answerText(it, trueLabel, falseLabel), style = MaterialTheme.typography.bodyLarge.copy(textDirection = TextDirection.Content), color = StudyColors.good) }
                    }
                }
            }
            FlowRow(
                horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
                verticalArrangement = Arrangement.spacedBy(Spacing.s2),
                itemVerticalAlignment = Alignment.CenterVertically,
                modifier = Modifier.fillMaxWidth().padding(top = Spacing.s2),
            ) {
                if (wrong.isNotEmpty()) {
                    OutlinedButton(onClick = { model.practiceMistakes() }, modifier = Modifier.heightIn(min = 48.dp).testTag("quizPractice")) {
                        Icon(painterResource(R.drawable.ic_kb_repeat), contentDescription = null, modifier = Modifier.size(18.dp))
                        Spacer(Modifier.size(Spacing.s2))
                        Text(stringResource(R.string.study_quiz_practice_mistakes))
                    }
                }
                OutlinedButton(
                    onClick = {
                        scope.launch {
                            val lang = StudyFormat.locale(context).language
                            runCatching { repository.studying { quizHtml(model.quiz, lang) } }
                                .onSuccess { html -> shareText(context, html, model.quiz.title.replace(Regex("[/\\\\:]"), "-") + ".html", "text/html") }
                                .onFailure { exportFailed = it.message ?: failed }
                        }
                    },
                    modifier = Modifier.heightIn(min = 48.dp).testTag("quizExport"),
                ) {
                    Icon(painterResource(R.drawable.ic_share), contentDescription = null, modifier = Modifier.size(18.dp))
                    Spacer(Modifier.size(Spacing.s2))
                    Text(stringResource(R.string.study_quiz_export))
                }
                Spacer(Modifier.weight(1f))
                Button(
                    onClick = onDone,
                    colors = ButtonDefaults.buttonColors(containerColor = ink.accent, contentColor = ink.onAccent),
                    modifier = Modifier.heightIn(min = 48.dp).widthIn(min = 100.dp).testTag("quizDone"),
                ) { Text(stringResource(R.string.study_done)) }
            }
            exportFailed?.let { Text(it, style = MaterialTheme.typography.bodyMedium, color = ink.danger) }
        }
    }
}

/** The right answer of [q] as text, for the list of mistakes. */
internal fun answerText(q: QuizQuestionInfo, trueLabel: String, falseLabel: String): String = when (q.kind) {
    "choice" -> q.correct.mapNotNull { q.options.getOrNull(it) }.joinToString(", ")
    "true-false" -> if (q.correct.firstOrNull() == 0) trueLabel else falseLabel
    "match" -> q.left.indices.joinToString("\n") { i -> "${q.left[i]} → ${q.right.getOrElse(q.pairOf.getOrElse(i) { -1 }) { "" }}" }
    else -> q.accepted.joinToString(" | ")
}
