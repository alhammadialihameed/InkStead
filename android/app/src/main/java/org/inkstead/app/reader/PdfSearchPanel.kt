// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.reader

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.ReadingFont
import org.inkstead.app.document.DocHit
import org.inkstead.app.document.Highlight
import org.inkstead.app.library.Snippets

/** Where search looks (Nav A3). */
enum class SearchScope { Book, Chapter, Notes }

/** One result row: a hit in the text or a highlight or note that matched. */
private class SearchRow(val page: Int, val snippet: AnnotatedString, val hit: DocHit?, val highlight: Highlight?)

/**
 * Search in the PDF as a card on the trailing side (Nav A3): the field, the scopes Whole book,
 * This chapter and My notes with the count, results grouped by chapter with their page and the
 * words around the match, and "3 of 27" with previous and next at the foot.
 */
@Composable
internal fun PdfSearchPanel(session: PdfSession, compact: Boolean, onClose: () -> Unit, onHighlight: (Highlight) -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    var query by rememberSaveable { mutableStateOf("") }
    var scope by rememberSaveable { mutableStateOf(SearchScope.Book) }
    var active by remember { mutableStateOf(-1) }
    val focus = remember { FocusRequester() }
    LaunchedEffect(Unit) { runCatching { focus.requestFocus() } }
    val match = ink.onSurface
    val rows = remember(session.hits, scope, query, session.highlights, session.currentPage) {
        val q = query.trim()
        when (scope) {
            SearchScope.Book -> session.hits.mapNotNull { h -> h.page?.let { SearchRow(it, hitText(h.snippet), h, null) } }
            SearchScope.Chapter -> {
                val range = session.chapterPages(session.currentPage)
                session.hits.mapNotNull { h -> h.page?.takeIf { it in range }?.let { SearchRow(it, hitText(h.snippet), h, null) } }
            }
            SearchScope.Notes -> if (q.isEmpty()) emptyList() else session.highlights
                .filter { it.page != null && (it.quote.contains(q, true) || it.note.contains(q, true)) }
                .sortedBy { it.page }
                .map { SearchRow(it.page!!, marked(if (it.note.contains(q, true)) it.note else it.quote, q), null, it) }
        }
    }
    fun show(i: Int) {
        val row = rows.getOrNull(i) ?: return
        active = i
        when {
            row.hit != null -> session.showHit(row.hit)
            row.highlight != null -> {
                session.jumpTo(row.page)
                onHighlight(row.highlight)
            }
        }
    }
    Surface(
        color = ink.surfaceRaised,
        shape = RoundedCornerShape(18.dp),
        border = BorderStroke(1.dp, ink.outline),
        shadowElevation = 8.dp,
        modifier = modifier
            .then(if (compact) Modifier.fillMaxWidth() else Modifier.width(410.dp))
            .testTag("docSearchPanel"),
    ) {
        Column {
            Column(Modifier.padding(start = 14.dp, end = 6.dp, top = 14.dp, bottom = 10.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    OutlinedTextField(
                        value = query,
                        onValueChange = { query = it },
                        singleLine = true,
                        leadingIcon = { Icon(painterResource(R.drawable.ic_search), contentDescription = null) },
                        placeholder = { Text(stringResource(R.string.doc_search_hint)) },
                        shape = RoundedCornerShape(11.dp),
                        keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
                        keyboardActions = KeyboardActions(onSearch = {
                            active = -1
                            session.search(query)
                        }),
                        modifier = Modifier.weight(1f).focusRequester(focus).testTag("docSearchField"),
                    )
                    IconButton(onClick = onClose, modifier = Modifier.testTag("docSearchClose")) {
                        Icon(painterResource(R.drawable.ic_close), contentDescription = stringResource(R.string.close), tint = ink.onSurface)
                    }
                }
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                    modifier = Modifier.padding(top = 10.dp, end = 8.dp),
                ) {
                    ScopeChip(stringResource(R.string.reader_scope_book), scope == SearchScope.Book) { scope = SearchScope.Book; active = -1 }
                    ScopeChip(stringResource(R.string.reader_scope_chapter), scope == SearchScope.Chapter) { scope = SearchScope.Chapter; active = -1 }
                    ScopeChip(stringResource(R.string.reader_scope_notes), scope == SearchScope.Notes) { scope = SearchScope.Notes; active = -1 }
                    Spacer(Modifier.weight(1f))
                    if (session.searching && scope != SearchScope.Notes) {
                        CircularProgressIndicator(Modifier.size(14.dp), strokeWidth = 2.dp)
                    } else if (query.isNotBlank()) {
                        Text(
                            pluralStringResource(R.plurals.reader_results, rows.size, rows.size),
                            style = MaterialTheme.typography.bodySmall,
                            color = ink.onSurfaceMuted,
                            modifier = Modifier.testTag("docSearchCount"),
                        )
                    }
                }
            }
            HorizontalDivider(color = ink.outline)
            if (rows.isEmpty() && query.isNotBlank() && !(session.searching && scope != SearchScope.Notes)) {
                Text(
                    stringResource(R.string.doc_no_matches),
                    style = MaterialTheme.typography.bodyMedium,
                    color = ink.onSurfaceMuted,
                    modifier = Modifier.padding(Spacing.s6).align(Alignment.CenterHorizontally),
                )
            }
            // Results grouped by chapter, with a count beside each chapter's name.
            val groups = rows.withIndex().groupBy { session.chapterOf(it.value.page)?.title }
            LazyColumn(Modifier.weight(1f, fill = false).testTag("docSearchResults"), contentPadding = PaddingValues(horizontal = 6.dp, vertical = 8.dp)) {
                groups.forEach { (chapter, list) ->
                    if (chapter != null) {
                        item(key = "c$chapter") {
                            Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth().padding(start = 12.dp, end = 12.dp, top = 8.dp, bottom = 2.dp)) {
                                Text(
                                    chapter.uppercase(),
                                    style = MaterialTheme.typography.labelMedium,
                                    fontWeight = FontWeight.SemiBold,
                                    color = ink.onSurfaceMuted,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                    modifier = Modifier.weight(1f).semantics { heading() },
                                )
                                Text(
                                    list.size.toString(),
                                    style = MaterialTheme.typography.labelLarge,
                                    color = ink.onSurface,
                                    modifier = Modifier.clip(RoundedCornerShape(7.dp)).background(ink.surfaceSunken).padding(horizontal = 9.dp, vertical = 2.dp),
                                )
                            }
                        }
                    }
                    items(list, key = { it.index }) { (i, row) ->
                        val on = i == active
                        Row(
                            horizontalArrangement = Arrangement.spacedBy(12.dp),
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(12.dp))
                                .background(if (on) ink.accentContainer.copy(alpha = 0.5f) else Color.Transparent)
                                .clickable { show(i) }
                                .padding(horizontal = 12.dp, vertical = 10.dp),
                        ) {
                            Text(
                                (row.page + 1).toString(),
                                style = MaterialTheme.typography.labelLarge,
                                fontWeight = FontWeight.SemiBold,
                                color = if (on) ink.accent else ink.onSurfaceMuted,
                                modifier = Modifier.widthIn(min = 36.dp),
                            )
                            Text(
                                row.snippet,
                                style = MaterialTheme.typography.bodyLarge.copy(fontFamily = ReadingFont),
                                color = ink.onSurface.copy(alpha = 0.86f),
                                maxLines = 3,
                                overflow = TextOverflow.Ellipsis,
                            )
                        }
                    }
                }
            }
            if (rows.isNotEmpty()) {
                HorizontalDivider(color = ink.outline)
                Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth().padding(horizontal = Spacing.s2, vertical = 4.dp)) {
                    Text(
                        if (active >= 0) stringResource(R.string.reader_result_of, active + 1, rows.size) else pluralStringResource(R.plurals.reader_results, rows.size, rows.size),
                        style = MaterialTheme.typography.bodyMedium,
                        color = ink.onSurface,
                        modifier = Modifier.weight(1f).padding(start = Spacing.s2).testTag("docSearchPosition"),
                    )
                    IconButton(onClick = { show(if (active <= 0) rows.size - 1 else active - 1) }, modifier = Modifier.testTag("docSearchPrevious")) {
                        Icon(painterResource(R.drawable.ic_chevron_up), contentDescription = stringResource(R.string.reader_previous_result), tint = ink.onSurface)
                    }
                    IconButton(onClick = { show(if (active >= rows.size - 1) 0 else active + 1) }, modifier = Modifier.testTag("docSearchNext")) {
                        Icon(painterResource(R.drawable.ic_chevron_down), contentDescription = stringResource(R.string.reader_next_result), tint = ink.onSurface)
                    }
                }
            }
        }
    }
}

@Composable
private fun ScopeChip(label: String, on: Boolean, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    Text(
        label,
        style = MaterialTheme.typography.labelLarge,
        color = if (on) ink.onAccentContainer else ink.onSurface,
        maxLines = 1,
        modifier = Modifier
            .clip(RoundedCornerShape(7.dp))
            .background(if (on) ink.accentContainer else ink.surfaceRaised)
            .then(if (on) Modifier else Modifier.border(1.dp, ink.outline, RoundedCornerShape(7.dp)))
            .clickable(onClick = onClick)
            .semantics { role = Role.Tab; selected = on }
            .padding(horizontal = 9.dp, vertical = 6.dp),
    )
}

/** Search highlight: the match in bold on the highlighter's yellow, as in library search. */
private val matchStyle = SpanStyle(fontWeight = FontWeight.SemiBold, background = Color(0xFFFFF0A8), color = Color(0xFF152022))

private fun hitText(snippet: String): AnnotatedString = buildAnnotatedString {
    for (part in Snippets.parts(snippet)) {
        if (part.match) {
            pushStyle(matchStyle)
            append(part.text)
            pop()
        } else {
            append(part.text)
        }
    }
}

private fun marked(text: String, q: String): AnnotatedString = buildAnnotatedString {
    var at = 0
    while (true) {
        val i = text.indexOf(q, at, ignoreCase = true)
        if (i < 0) break
        append(text.substring(at, i))
        pushStyle(matchStyle)
        append(text.substring(i, i + q.length))
        pop()
        at = i + q.length
    }
    append(text.substring(at))
}
