// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.notebook

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.ReadOnlyComposable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.paneTitle
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Motion
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalEink
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.LumenRoll
import org.inkstead.app.ink.EditorState
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkIconButton
import org.inkstead.inkdesign.InkSegmented
import org.inkstead.inkdesign.InkSheet
import org.inkstead.inkdesign.InkSheetShape
import org.inkstead.inkdesign.InkSwitch
import org.inkstead.inkdesign.LumenSurfaces
import org.inkstead.inkdesign.PagePositionPillTokens
import org.inkstead.inkdesign.inMode
import org.inkstead.inkdesign.lumenMotionMode

/*
 * The rest of the Lumen notebook chrome (board pen.js, Tablet-Notebook and Phone-Notebook), behind LumenArea.Notebook:
 * the page pill with its number roll, the title pill, and the inspector with Pen, Page and Info.
 */

/** The page-number roll's direction: paging forward rolls the number up, back rolls it down; right to left mirrors both. */
object LumenPageRoll {
    fun rollsUp(forward: Boolean, rightToLeft: Boolean): Boolean = forward != rightToLeft
}

/**
 * The page pill over the page ("3 / 12"): the page number rolls with the quick token the way the paging went, a
 * crossfade with Reduce motion, nothing in e-ink. A tap opens the page overview. TalkBack: "Page 3 of 12".
 */
@Composable
fun LumenPagePill(index: Int, count: Int, onClick: () -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    val rtl = LocalLayoutDirection.current == LayoutDirection.Rtl
    var last by remember { mutableStateOf(index) }
    val forward = index >= last
    val spoken = stringResource(R.string.editor_context, index + 1, count)
    // The digits of the app's language, as in "Page 1 of 3" under the title (Arabic-Indic in Arabic).
    val locale = LocalConfiguration.current.locales[0]
    androidx.compose.runtime.SideEffect { last = index }
    Surface(
        onClick = onClick,
        shape = RoundedCornerShape(50),
        color = PagePositionPillTokens.fill(ink),
        border = BorderStroke(1.dp, PagePositionPillTokens.edge(ink)),
        modifier = modifier
            .heightIn(min = 48.dp)
            .semantics { role = Role.Button; contentDescription = spoken }
            .testTag("lumen.pagePill"),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp)) {
            val style = MaterialTheme.typography.labelLarge
            LumenRoll(index + 1, forward = LumenPageRoll.rollsUp(forward, rtl)) { page ->
                Text(String.format(locale, "%d", page), style = style, color = PagePositionPillTokens.label(ink))
            }
            Text(" / " + String.format(locale, "%d", count), style = style, color = PagePositionPillTokens.muted(ink))
        }
    }
}

/** The title pill of the Lumen title bar: back, pages and the title sit together on the sunken fill. */
@Composable
@ReadOnlyComposable
fun Modifier.lumenTitlePill(): Modifier {
    val ink = LocalInkColors.current
    val shape = RoundedCornerShape(50)
    val filled = clip(shape).background(ink.surfaceSunken, shape)
    // E-ink: an edge, no grey fill difference to rely on.
    return if (LocalEink.current) filled.border(1.dp, ink.outlineStrong, shape) else filled
}

/** The inspector's tabs (board pen.js `inspector`): the pen, the page and the notebook. */
enum class LumenInspectorTab(val label: Int, val tag: String) {
    Pen(R.string.lumen_nb_tab_pen, "inspector.pen"),
    Page(R.string.lumen_nb_tab_page, "inspector.page"),
    Info(R.string.lumen_nb_tab_info, "inspector.info"),
}

/** What the inspector's Page tab does, through the same calls as the page's More menu. */
class LumenPageActions(
    val onToggleBookmark: () -> Unit,
    val onChangePaper: () -> Unit,
    val onAddPage: () -> Unit,
    val onOverview: () -> Unit,
)

/** The inspector panel's width on a tablet (board: 340). */
val LumenInspectorWidth: Dp = 340.dp

/**
 * The notebook inspector, behind LumenArea.Notebook: Pen, Page and Info in one place. On a tablet a 340 dp card at the
 * end of the page with 28 dp corners ([LumenInspectorPanel]); on a phone a bottom sheet with Done
 * ([LumenInspectorSheet]). It shows what the pen box, the page menu and Notebook info already show.
 */
@Composable
private fun ColumnScope.InspectorBody(
    state: EditorState,
    readOnly: Boolean,
    pen: @Composable () -> Unit,
    info: @Composable () -> Unit,
    page: LumenPageActions,
    bounded: Boolean,
) {
    var tab by rememberSaveable { mutableStateOf(LumenInspectorTab.Pen) }
    InkSegmented(
        options = LumenInspectorTab.entries.map { stringResource(it.label) },
        selected = tab.ordinal,
        onSelect = { tab = LumenInspectorTab.entries[it] },
        tags = LumenInspectorTab.entries.map { it.tag },
        modifier = Modifier.fillMaxWidth().padding(horizontal = Spacing.s4).padding(bottom = Spacing.s2).testTag("inspector.tabs"),
    )
    // The side panel has a height to share. The sheet scrolls its column, where a weight would leave no room at all
    // and the pen box's own scrolling would have no end: there the tab gets most of the screen's height at most.
    val sheetMax = (LocalConfiguration.current.screenHeightDp * 0.7f).dp
    Box(if (bounded) Modifier.weight(1f, fill = false).fillMaxWidth() else Modifier.fillMaxWidth().heightIn(max = sheetMax)) {
        when (tab) {
            LumenInspectorTab.Pen -> pen()
            LumenInspectorTab.Page -> PageTab(state, readOnly, page)
            LumenInspectorTab.Info -> info()
        }
    }
}

@Composable
private fun PageTab(state: EditorState, readOnly: Boolean, page: LumenPageActions) {
    val ink = LocalInkColors.current
    val current = state.currentPage
    Column(
        verticalArrangement = Arrangement.spacedBy(Spacing.s3),
        modifier = Modifier.verticalScroll(rememberScrollState()).padding(Spacing.s4).testTag("inspector.pageTab"),
    ) {
        Fact(stringResource(R.string.lumen_nb_tab_page), stringResource(R.string.lumen_nb_page_of, state.currentIndex + 1, state.pages.size))
        Fact(
            stringResource(R.string.lumen_nb_kind),
            stringResource(if (current.isWhiteboard) R.string.lumen_nb_kind_whiteboard else R.string.lumen_nb_kind_paper),
        )
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp)) {
            Text(stringResource(R.string.bookmark_page), style = MaterialTheme.typography.bodyLarge, color = ink.onSurface, modifier = Modifier.weight(1f))
            InkSwitch(
                checked = current.bookmarked,
                onCheckedChange = { page.onToggleBookmark() },
                enabled = !readOnly,
                modifier = Modifier.testTag("inspector.bookmark"),
            )
        }
        Action(R.string.lumen_nb_change_paper, R.drawable.ic_paper, "inspector.paper", !readOnly, page.onChangePaper)
        Action(R.string.lumen_nb_add_page, R.drawable.ic_plus, "inspector.addPage", !readOnly, page.onAddPage)
        Action(R.string.lumen_nb_overview, R.drawable.ic_grid, "inspector.overview", true, page.onOverview)
    }
}

@Composable
private fun Fact(title: String, value: String) {
    val ink = LocalInkColors.current
    Row(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}) {
        Text(title, style = MaterialTheme.typography.bodyLarge, color = ink.onSurface, modifier = Modifier.weight(1f))
        Text(value, style = MaterialTheme.typography.bodyLarge, color = ink.onSurfaceMuted)
    }
}

@Composable
private fun Action(label: Int, icon: Int, tag: String, enabled: Boolean, onClick: () -> Unit) {
    InkButton(
        text = stringResource(label),
        onClick = onClick,
        style = InkButtonStyle.Secondary,
        enabled = enabled,
        icon = painterResource(icon),
        modifier = Modifier.fillMaxWidth().testTag(tag),
    )
}

/** The inspector on a tablet: a card at the page's end, 16 dp from its edges; a panel of content, so solid. */
@Composable
fun LumenInspectorPanel(
    open: Boolean,
    state: EditorState,
    readOnly: Boolean,
    onClose: () -> Unit,
    pen: @Composable () -> Unit,
    info: @Composable () -> Unit,
    page: LumenPageActions,
    modifier: Modifier = Modifier,
) {
    val ink = LocalInkColors.current
    val eink = LocalEink.current
    val title = stringResource(R.string.lumen_nb_inspector)
    val mode = lumenMotionMode()
    val named = Motion.standard.inMode(mode)
    val shape = RoundedCornerShape(28.dp)
    val end = org.inkstead.app.design.InkEdge.End
    AnimatedVisibility(
        visible = open,
        enter = if (named == null) androidx.compose.animation.EnterTransition.None else org.inkstead.app.design.inkSlideIn(end, named),
        exit = if (named == null) androidx.compose.animation.ExitTransition.None else org.inkstead.app.design.inkSlideOut(end, named),
        modifier = modifier,
    ) {
        androidx.activity.compose.BackHandler(onBack = onClose)
        val lifted = if (eink) Modifier else Modifier.shadow(LumenSurfaces.cardShadow * 4, shape, ambientColor = LumenSurfaces.shadowColor, spotColor = LumenSurfaces.shadowColor)
        Column(
            Modifier
                .padding(Spacing.s4)
                .width(LumenInspectorWidth)
                .fillMaxHeight()
                .then(lifted)
                .clip(shape)
                .background(ink.surfaceRaised, shape)
                .then(if (eink) Modifier.border(1.dp, ink.outlineStrong, shape) else Modifier)
                .semantics { paneTitle = title }
                .testTag("inspector"),
        ) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier.fillMaxWidth().heightIn(min = 56.dp).padding(start = Spacing.s4, end = Spacing.s1),
            ) {
                Text(
                    title,
                    style = MaterialTheme.typography.titleMedium,
                    color = ink.onSurface,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f).semantics { heading() },
                )
                InkIconButton(painterResource(R.drawable.ic_close), stringResource(R.string.lumen_nb_close_inspector), onClose, modifier = Modifier.testTag("inspector.close"), tint = ink.onSurface)
            }
            InspectorBody(state, readOnly, pen, info, page, bounded = true)
        }
    }
}

/** The inspector on a phone: a bottom sheet with Done. */
@Composable
fun LumenInspectorSheet(
    state: EditorState,
    readOnly: Boolean,
    onClose: () -> Unit,
    pen: @Composable () -> Unit,
    info: @Composable () -> Unit,
    page: LumenPageActions,
) {
    InkSheet(
        title = stringResource(R.string.lumen_nb_inspector),
        cancelLabel = stringResource(R.string.done),
        onCancel = onClose,
        shape = InkSheetShape.Bottom,
        modifier = Modifier.testTag("inspector"),
    ) {
        InspectorBody(state, readOnly, pen, info, page, bounded = false)
    }
}
