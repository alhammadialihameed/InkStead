// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import org.inkstead.app.design.InkTokens
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.InkRect
import org.inkstead.app.search.FindInNotebook
import org.inkstead.app.search.FindMatch
import org.inkstead.app.search.FindScope
import org.inkstead.app.search.PageWords
import org.inkstead.app.search.RecognizedWords
import org.inkstead.app.search.SearchMarks
import org.inkstead.app.search.SpokenMatch
import org.inkstead.app.search.placedOnPages
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkIconButton

/**
 * Find in this notebook (flow 5, Main and Search A3): what the bar has found and where it is.
 * Matches are the recognized handwriting; with Ink and audio, what was said in the recordings
 * shows as marks on their waveform too.
 */
@Stable
class NotebookFind {
    var query by mutableStateOf("")
    var scope by mutableStateOf(FindScope.InkAndAudio)
    var matches by mutableStateOf<List<FindMatch>>(emptyList())
        private set
    var spoken by mutableStateOf<List<SpokenMatch>>(emptyList())
        private set
    var index by mutableStateOf(0)
        private set

    /** The query the matches are for; null while the first search runs. */
    var searched by mutableStateOf<String?>(null)
        private set

    val current: FindMatch? get() = matches.getOrNull(index)

    /** The passages said, when the bar searches the audio too. */
    val spokenShown: List<SpokenMatch> get() = if (scope == FindScope.InkAndAudio) spoken else emptyList()

    val perPage: Map<String, Int> get() = FindInNotebook.perPage(matches)

    fun update(query: String, matches: List<FindMatch>, spoken: List<SpokenMatch>, startPage: Int) {
        this.matches = matches
        this.spoken = spoken
        this.searched = query
        index = FindInNotebook.startAt(matches, startPage)
    }

    /**
     * Goes to match [i]: its page opens with its words boxed. Find stops at the first and the last match (flow 2,
     * `e2_find_next`): past either end nothing happens, and the arrow there is off.
     */
    fun go(i: Int, controller: EditorController, refresh: () -> Unit) {
        if (i !in matches.indices) return
        index = i
        mark()
        current?.let { controller.goToPageId(it.pageId) }
        refresh()
    }

    /** Boxes the current page's placed matches, the current one ringed. */
    fun mark() {
        val m = current ?: return SearchMarks.clear()
        val boxes = matches.filter { it.pageId == m.pageId }.mapNotNull { it.box }
        SearchMarks.set(m.pageId, boxes, m.box)
    }

    fun close() {
        SearchMarks.clear()
        matches = emptyList()
        spoken = emptyList()
        searched = null
        query = ""
    }
}

/** Runs the search when the query changes, reading which words have their own place on the page. */
@Composable
fun NotebookFindEffect(find: NotebookFind, controller: EditorController, refresh: () -> Unit) {
    val repository = LocalInkRepository.current
    LaunchedEffect(find.query) {
        val q = find.query.trim()
        if (q.isEmpty()) {
            find.update("", emptyList(), emptyList(), 0)
            SearchMarks.clear()
            refresh()
            return@LaunchedEffect
        }
        delay(150)
        val pageIds = controller.state.pages.map { it.id }
        val (matches, spoken) = withContext(Dispatchers.IO) {
            val hits = runCatching {
                repository?.io {
                    org.inkstead.app.math.SearchMathBridge.search?.search(this)?.searchIn(controller.notebookPath, q, 200)
                        ?.placedOnPages(repository::fileOf)
                }
            }.getOrNull()?.hits.orEmpty()
            val words = HashMap<String, List<org.inkstead.app.search.RecognizedWord>>()
            fun placed(pageId: String, box: InkRect): Boolean {
                val r = repository ?: return false
                return RecognizedWords.placed(words.getOrPut(pageId) { PageWords.load(r, controller.notebookPath, pageId) }, box)
            }
            FindInNotebook.matches(hits, pageIds, ::placed) to FindInNotebook.spoken(hits)
        }
        find.update(q, matches, spoken, controller.state.currentIndex)
        find.go(find.index, controller, refresh)
    }
}

/**
 * The find bar under the title bar (flow 5, Main and Search A3): the field, "2 of 7" with
 * previous and next, Ink or Ink and audio when the notebook has recordings, and Done. A match
 * whose place on the page is not known says so under the bar.
 */
@Composable
fun NotebookFindBar(
    find: NotebookFind,
    controller: EditorController,
    hasAudio: Boolean,
    compact: Boolean,
    onDone: () -> Unit,
    refresh: () -> Unit,
) {
    val ink = LocalInkColors.current
    val focus = remember { FocusRequester() }
    LaunchedEffect(Unit) { runCatching { focus.requestFocus() } }
    Column(Modifier.fillMaxWidth().background(ink.surfaceRaised).testTag("findBar")) {
        val field: @Composable (Modifier) -> Unit = { m ->
            val label = stringResource(R.string.find_this_notebook)
            val placeholder = stringResource(R.string.find_placeholder)
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                modifier = m
                    .heightIn(min = 40.dp)
                    .clip(RoundedCornerShape(11.dp))
                    .background(ink.surfaceRaised)
                    .border(1.5.dp, ink.accent, RoundedCornerShape(11.dp))
                    .padding(horizontal = 12.dp),
            ) {
                Icon(painterResource(R.drawable.ic_search), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(18.dp))
                Box(Modifier.weight(1f).padding(vertical = 8.dp)) {
                    if (find.query.isEmpty()) Text(placeholder, style = MaterialTheme.typography.bodyLarge, color = ink.onSurfaceMuted, maxLines = 1)
                    BasicTextField(
                        value = find.query,
                        onValueChange = { find.query = it },
                        singleLine = true,
                        textStyle = MaterialTheme.typography.bodyLarge.copy(color = ink.onSurface),
                        cursorBrush = SolidColor(ink.accent),
                        keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
                        keyboardActions = KeyboardActions(onSearch = { find.go(find.index + 1, controller, refresh) }),
                        modifier = Modifier.fillMaxWidth().focusRequester(focus).semantics { contentDescription = label }.testTag("findField"),
                    )
                }
                // Clear (×) while there is something to clear (`e2fclr`).
                if (find.query.isNotEmpty()) {
                    InkIconButton(
                        painterResource(R.drawable.ic_close),
                        stringResource(R.string.find_clear),
                        { find.query = "" },
                        modifier = Modifier.size(32.dp).testTag("findClear"),
                        tint = ink.onSurfaceMuted,
                    )
                }
            }
        }
        val scopeSwitch: @Composable () -> Unit = {
            if (hasAudio) ScopeSwitch(find.scope) { find.scope = it }
        }
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            modifier = Modifier.fillMaxWidth().heightIn(min = 56.dp).padding(start = 16.dp, end = 12.dp, top = 6.dp, bottom = 6.dp),
        ) {
            field(if (compact) Modifier.weight(1f) else Modifier.width(320.dp))
            val position = when {
                find.query.isBlank() || find.searched == null -> ""
                find.matches.isEmpty() -> stringResource(R.string.find_no_matches)
                else -> stringResource(R.string.find_position, find.index + 1, find.matches.size)
            }
            Text(
                position,
                style = MaterialTheme.typography.bodyMedium.copy(fontWeight = FontWeight.Medium),
                color = ink.onSurface,
                maxLines = 1,
                modifier = Modifier.widthIn(min = 64.dp).padding(start = 4.dp).semantics { liveRegion = LiveRegionMode.Polite }.testTag("findPosition"),
            )
            // Off at the first and the last match.
            val back = find.index > 0 && find.matches.isNotEmpty()
            val on = find.index < find.matches.size - 1
            InkIconButton(painterResource(R.drawable.ic_chevron_up), stringResource(R.string.find_previous), { find.go(find.index - 1, controller, refresh) }, modifier = Modifier.testTag("findPrevious"), enabled = back, tint = if (back) ink.onSurface else ink.onSurfaceMuted)
            InkIconButton(painterResource(R.drawable.ic_chevron_down), stringResource(R.string.find_next), { find.go(find.index + 1, controller, refresh) }, modifier = Modifier.testTag("findNext"), enabled = on, tint = if (on) ink.onSurface else ink.onSurfaceMuted)
            if (!compact) scopeSwitch()
            if (!compact) Spacer(Modifier.weight(1f))
            InkButton(stringResource(R.string.find_done), onDone, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("findDone"))
        }
        if (compact && hasAudio) Box(Modifier.padding(start = 16.dp, bottom = 8.dp)) { scopeSwitch() }
        // `e2_find_none`: no match says what was looked for.
        val searched = find.searched
        if (searched != null && find.query.isNotBlank() && find.matches.isEmpty() && find.spokenShown.isEmpty()) {
            Text(
                stringResource(R.string.find_none_line, searched),
                style = MaterialTheme.typography.bodyMedium,
                color = ink.onSurfaceMuted,
                modifier = Modifier.padding(start = 16.dp, end = 16.dp, bottom = 8.dp).testTag("findNone"),
            )
        }
        if (find.current != null && find.current?.box == null) {
            Text(
                stringResource(R.string.find_unplaced),
                style = MaterialTheme.typography.bodySmall,
                color = ink.onSurfaceMuted,
                modifier = Modifier.padding(start = 16.dp, end = 16.dp, bottom = 8.dp).testTag("findUnplaced"),
            )
        }
    }
}

/** Ink or Ink and audio, on a sunken track with the chosen one raised (Search A3). */
@Composable
private fun ScopeSwitch(scope: FindScope, onPick: (FindScope) -> Unit) {
    val ink = LocalInkColors.current
    val label = stringResource(R.string.find_scope)
    Row(
        horizontalArrangement = Arrangement.spacedBy(2.dp),
        modifier = Modifier
            .clip(RoundedCornerShape(10.dp))
            .background(ink.surfaceSunken)
            .padding(3.dp)
            .semantics { contentDescription = label }
            .testTag("findScope"),
    ) {
        for ((value, text) in listOf(FindScope.Ink to R.string.find_scope_ink, FindScope.InkAndAudio to R.string.find_scope_audio)) {
            val on = value == scope
            Surface(
                onClick = { onPick(value) },
                shape = RoundedCornerShape(8.dp),
                color = if (on) ink.surfaceRaised else Color.Transparent,
                contentColor = if (on) ink.accent else ink.onSurface,
                shadowElevation = if (on) 1.dp else 0.dp,
                modifier = Modifier
                    .heightIn(min = 32.dp)
                    .semantics { role = Role.Tab; selected = on }
                    .testTag("findScope-$value"),
            ) {
                Box(contentAlignment = Alignment.Center, modifier = Modifier.padding(horizontal = 12.dp)) {
                    Text(stringResource(text), style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.SemiBold), maxLines = 1)
                }
            }
        }
    }
}

/** The count on a page thumbnail in the strip while find is open (Search A3), spoken with the page. */
@Composable
fun PageHitBadge(page: Int, count: Int, modifier: Modifier = Modifier) {
    val label = pluralStringResource(R.plurals.find_page_matches, count, page, count)
    Box(
        contentAlignment = Alignment.Center,
        modifier = modifier
            .size(22.dp)
            .clip(RoundedCornerShape(11.dp))
            .background(FIND_BADGE)
            .semantics { contentDescription = label }
            .testTag("pageHits-$page"),
    ) {
        Text(count.toString(), style = MaterialTheme.typography.labelSmall.copy(fontWeight = FontWeight.Bold), color = InkTokens.Ink.inkBlack)
    }
}

/** The highlighter's yellow, as the matches on the page; dark text on it in every theme. */
private val FIND_BADGE = InkTokens.Ink.hlYellow
