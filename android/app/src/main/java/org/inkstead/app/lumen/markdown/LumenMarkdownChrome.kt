// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.markdown

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.inkstead.app.R
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.design.LocalEink
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.knowledge.BaseLook
import org.inkstead.app.knowledge.StatusChip
import org.inkstead.app.library.NoteProperty
import org.inkstead.app.library.NoteView
import org.inkstead.app.markdown.propertyLabel
import org.inkstead.app.markdown.propertyValues
import org.inkstead.app.ui.folderLabel
import org.inkstead.app.ui.isolate
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkToolbarButton
import org.inkstead.inkdesign.InkToolbarToggle
import org.inkstead.inkdesign.LumenSurfaces
import org.inkstead.inkdesign.lumenCard

/** The word of each view, as the title bar's line and its View menu say it. */
private fun viewLabel(view: NoteView): Int = when (view) {
    NoteView.Live -> R.string.view_live
    NoteView.Source -> R.string.view_source
    NoteView.Reading -> R.string.view_reading
}

private val VIEWS = listOf(NoteView.Live, NoteView.Source, NoteView.Reading)

/**
 * The Lumen title bar of a note (board `Markdown`, top app bar): Back, the title with its folder and open view under
 * it ("Thesis · Live"), then the note's actions as icons. A tablet has Outline, Undo, Redo, View, Insert, Note info
 * and Share; a phone keeps Undo and Note info and puts the views in More (as the classic bar does). The buttons keep
 * the classic bar's test tags, so both looks drive the same.
 */
@Composable
fun LumenNoteTitleBar(
    compact: Boolean,
    title: String,
    folder: String,
    view: NoteView,
    canUndo: Boolean,
    canRedo: Boolean,
    outlineOpen: Boolean,
    infoOpen: Boolean,
    onBack: () -> Unit,
    onOutline: () -> Unit,
    onInfo: () -> Unit,
    onUndo: () -> Unit,
    onRedo: () -> Unit,
    onView: (NoteView) -> Unit,
    showsViews: Boolean,
    onShare: (() -> Unit)?,
    insert: @Composable () -> Unit,
    extra: @Composable () -> Unit,
) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val place = if (folder.isEmpty()) folderLabel(context, folder) else folder.replace("/", " › ")
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(if (compact) 0.dp else 4.dp),
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 64.dp)
            .background(ink.surface)
            .padding(horizontal = if (compact) 4.dp else 12.dp)
            .testTag("lumenNoteBar"),
    ) {
        LumenBarButton(R.drawable.ic_back, R.string.note_back, tag = "noteBack", onClick = onBack)
        Column(Modifier.weight(1f).padding(horizontal = 4.dp)) {
            Text(
                title,
                style = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.SemiBold),
                color = ink.onSurface,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.testTag("noteTitle").semantics { heading() },
            )
            Text(
                stringResource(R.string.lumen_md_where, isolate(place), stringResource(viewLabel(view))),
                style = MaterialTheme.typography.labelMedium,
                color = ink.onSurfaceMuted,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.testTag("noteFolder"),
            )
        }
        if (!compact) {
            LumenBarButton(R.drawable.ic_sidebar, R.string.outline, pressed = outlineOpen, tag = "toggleOutline", onClick = onOutline)
        }
        LumenBarButton(R.drawable.ic_undo, R.string.undo, enabled = canUndo, tag = "noteUndo", onClick = onUndo)
        if (!compact || canRedo) {
            LumenBarButton(R.drawable.ic_redo, R.string.redo, enabled = canRedo, tag = "noteRedo", onClick = onRedo)
        }
        if (!compact && showsViews) {
            var open by remember { mutableStateOf(false) }
            Box {
                LumenBarButton(R.drawable.ic_cv_read, R.string.view_mode, tag = "viewMode") { open = true }
                InkDropdownMenu(expanded = open, onDismissRequest = { open = false }) {
                    VIEWS.forEach { mode ->
                        DropdownMenuItem(
                            text = { Text(stringResource(viewLabel(mode))) },
                            leadingIcon = {
                                Icon(
                                    painterResource(
                                        when (mode) {
                                            NoteView.Live -> R.drawable.ic_text
                                            NoteView.Source -> R.drawable.ic_code
                                            NoteView.Reading -> R.drawable.ic_eye
                                        },
                                    ),
                                    contentDescription = null,
                                )
                            },
                            trailingIcon = { if (mode == view) Icon(painterResource(R.drawable.ic_check), contentDescription = null, tint = ink.accent) },
                            onClick = {
                                open = false
                                onView(mode)
                            },
                            modifier = Modifier.semantics { role = Role.RadioButton; selected = mode == view }.testTag("view-${mode.name}"),
                        )
                    }
                }
            }
        }
        if (!compact) insert()
        LumenBarButton(R.drawable.ic_info, R.string.note_info, pressed = infoOpen, tag = "toggleInfo", onClick = onInfo)
        if (!compact && onShare != null) LumenBarButton(R.drawable.ic_share, R.string.nb_share, tag = "noteShare", onClick = onShare)
        extra()
    }
}

@Composable
private fun LumenBarButton(icon: Int, label: Int, enabled: Boolean = true, pressed: Boolean? = null, tag: String, onClick: () -> Unit) {
    val modifier = Modifier.testTag(tag)
    org.inkstead.app.a11y.LargeToolbarLabel(stringResource(label)) {
        if (pressed != null) InkToolbarToggle(painterResource(icon), stringResource(label), pressed, { onClick() }, modifier = modifier, enabled = enabled)
        else InkToolbarButton(painterResource(icon), stringResource(label), onClick, modifier = modifier, enabled = enabled)
    }
}

/**
 * The note's properties as the board draws them at the top of the note: a Lumen card of name and value rows, each
 * with its icon, tags as soft pills, and "Add property" at the end. A tag opens its tag; any other row opens Note info
 * (where the values are edited), and so does Add property. Names stay as written in the file: no capitals added.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun LumenPropertiesCard(
    properties: List<NoteProperty>,
    onEdit: () -> Unit,
    onTag: ((String) -> Unit)?,
    onAdd: (() -> Unit)?,
    modifier: Modifier = Modifier,
) {
    val ink = LocalInkColors.current
    val wide = LocalLumenMarkdown.current?.wide == true
    val editLabel = stringResource(R.string.f3_props_edit)
    Column(modifier.fillMaxWidth().lumenCard().padding(horizontal = 14.dp, vertical = 4.dp).testTag("lumenProperties")) {
        properties.forEachIndexed { i, p ->
            val tags = p.key.equals("tags", ignoreCase = true)
            val status = BaseLook.isStatusKey(p.key) && p.value.isNotBlank()
            val values = propertyValues(p.value)
            val icon = when {
                tags -> R.drawable.ic_tag
                status -> R.drawable.ic_flag
                values.size == 1 && BaseLook.parseDate(values[0]) != null -> R.drawable.ic_kb_calendar
                else -> R.drawable.ic_list
            }
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(min = 40.dp)
                    .then(if (tags) Modifier else Modifier.clickable(role = Role.Button, onClickLabel = editLabel, onClick = onEdit))
                    .semantics(mergeDescendants = !tags) {}
                    .padding(vertical = 4.dp),
            ) {
                Icon(painterResource(icon), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(16.dp))
                Text(
                    p.key,
                    style = MaterialTheme.typography.bodyMedium,
                    color = ink.onSurfaceMuted,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.padding(start = 8.dp).width(if (wide) 132.dp else 96.dp),
                )
                when {
                    tags -> FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(4.dp), modifier = Modifier.weight(1f)) {
                        values.forEach { tag ->
                            Text(
                                isolate("#$tag"),
                                style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.SemiBold),
                                color = ink.accent,
                                modifier = Modifier
                                    .clip(RoundedCornerShape(8.dp))
                                    .background(ink.tintSoft)
                                    .clickable(role = Role.Button) { onTag?.invoke(tag) ?: onEdit() }
                                    .heightIn(min = 32.dp)
                                    .padding(horizontal = 8.dp, vertical = 6.dp)
                                    .testTag("propertyTag-$tag"),
                            )
                        }
                    }
                    status -> Box(Modifier.weight(1f)) { StatusChip(p.value.trim(), Modifier.testTag("statusChip")) }
                    else -> Text(
                        values.joinToString(", ") { propertyLabel(it) },
                        style = MaterialTheme.typography.bodyMedium.copy(fontWeight = FontWeight.Medium),
                        color = ink.onSurface,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f),
                    )
                }
            }
            if (i < properties.lastIndex || onAdd != null) {
                Spacer(Modifier.fillMaxWidth().height(0.5.dp).background(ink.outline))
            }
        }
        if (onAdd != null) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp),
                modifier = Modifier
                    .heightIn(min = 44.dp)
                    .clickable(role = Role.Button, onClick = onAdd)
                    .padding(end = 8.dp)
                    .testTag("lumenAddProperty"),
            ) {
                Icon(painterResource(R.drawable.ic_plus), contentDescription = null, tint = ink.accent, modifier = Modifier.size(16.dp))
                Text(stringResource(R.string.f3_info_add_property), style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.SemiBold), color = ink.accent)
            }
        }
    }
}

/**
 * Where the formatting bar sits in Lumen (board `mk-fbar`): on a tablet a floating capsule over the note with the
 * card shadow, 24 from the sides and 20 from the bottom; on a phone docked over the keyboard, edge to edge, with a
 * hairline on top. In e-ink it is white with a black edge and no shadow. [content] gets the full row; the caller
 * scrolls what has to scroll.
 *
 * With [hug] the tablet capsule is as wide as its buttons, up to the window less its margins, instead of at most
 * 760 dp: the full formatting bar is wider than that, and a capped capsule cut its last button (Handwriting) in half
 * under Hide keyboard. The caller then gives its scrolling part `weight(1f, fill = false)`, so it only scrolls where
 * the window itself is too narrow.
 */
@Composable
fun LumenFormatBarFrame(modifier: Modifier = Modifier, testTag: String, label: String? = null, hug: Boolean = false, content: @Composable RowScope.() -> Unit) {
    val ink = LocalInkColors.current
    val eink = LocalEink.current
    val wide = LocalLumenMarkdown.current?.wide == true
    val described = if (label != null) Modifier.semantics { contentDescription = label } else Modifier
    if (wide) {
        val shape = RoundedCornerShape(28.dp)
        val lifted = if (eink) Modifier else Modifier.shadow(6.dp, shape, clip = false, ambientColor = LumenSurfaces.shadowColor, spotColor = LumenSurfaces.shadowColor)
        Box(modifier.fillMaxWidth().padding(start = 24.dp, end = 24.dp, bottom = 20.dp, top = 8.dp), contentAlignment = Alignment.Center) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier
                    .then(if (hug) Modifier else Modifier.widthIn(max = 760.dp).fillMaxWidth())
                    .then(lifted)
                    .clip(shape)
                    .background(ink.surfaceRaised, shape)
                    .then(if (eink) Modifier.border(2.dp, ink.onSurface, shape) else Modifier)
                    .padding(horizontal = 8.dp, vertical = 6.dp)
                    .testTag(testTag)
                    .then(described),
                content = content,
            )
        }
    } else {
        Column(modifier.fillMaxWidth()) {
            Spacer(Modifier.fillMaxWidth().height(if (eink) 2.dp else 1.dp).background(if (eink) ink.onSurface else ink.outline))
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier
                    .fillMaxWidth()
                    .background(if (eink) ink.surfaceRaised else ink.surfaceGrouped)
                    .padding(horizontal = 8.dp, vertical = 6.dp)
                    .testTag(testTag)
                    .then(described),
                content = content,
            )
        }
    }
}

/**
 * One action of the phone's More formatting sheet: its icon on a soft circle over its name, so the actions the bar has
 * no room for read as words. TalkBack reads the name as a button.
 */
@Composable
fun LumenSheetAction(icon: Int, label: String, tag: String, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        modifier = Modifier
            // Four to a row of the sheet, whatever the phone's width, so a long name keeps its words whole.
            .fillMaxWidth(0.25f)
            .clip(RoundedCornerShape(16.dp))
            .clickable(role = Role.Button, onClick = onClick)
            .semantics(mergeDescendants = true) {}
            .padding(vertical = 10.dp, horizontal = 4.dp)
            .testTag(tag),
    ) {
        Box(Modifier.size(44.dp).clip(CircleShape).background(ink.tintSoft), contentAlignment = Alignment.Center) {
            Icon(painterResource(icon), contentDescription = null, tint = ink.accent, modifier = Modifier.size(22.dp))
        }
        Text(
            label,
            style = MaterialTheme.typography.labelMedium.copy(letterSpacing = 0.sp),
            color = ink.onSurface,
            textAlign = TextAlign.Center,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.padding(top = 6.dp),
        )
    }
}

/** Hide keyboard at the end of the Lumen formatting bar: the keyboard goes and the caret leaves the note. */
@Composable
fun LumenHideKeyboardButton() {
    val keyboard = androidx.compose.ui.platform.LocalSoftwareKeyboardController.current
    val focus = androidx.compose.ui.platform.LocalFocusManager.current
    InkToolbarButton(
        painterResource(R.drawable.ic_kb_keyboard),
        stringResource(R.string.lumen_md_hide_keyboard),
        {
            keyboard?.hide()
            focus.clearFocus()
        },
        modifier = Modifier.testTag("fmtHideKeyboard"),
    )
}

/**
 * The board's empty note (state `Empty note`): the note's name, what to do first, Start writing and, in the advanced
 * editor, Use a template. It sits under the note's only line, so the `# Title` a new note starts with stays in view.
 */
@Composable
fun LumenEmptyNote(title: String, advanced: Boolean, onStart: () -> Unit, onTemplate: (() -> Unit)?, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(10.dp),
        modifier = modifier.fillMaxWidth().padding(horizontal = 24.dp, vertical = 32.dp).testTag("lumenEmptyNote"),
    ) {
        Box(Modifier.size(64.dp).clip(CircleShape).background(ink.tintSoft), contentAlignment = Alignment.Center) {
            Icon(painterResource(R.drawable.ic_pencil), contentDescription = null, tint = ink.accent, modifier = Modifier.size(28.dp))
        }
        Text(
            title,
            style = MaterialTheme.typography.titleLarge.copy(fontWeight = FontWeight.SemiBold),
            color = ink.onSurface,
            textAlign = TextAlign.Center,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis,
        )
        Text(
            stringResource(if (advanced) R.string.lumen_md_empty_text else R.string.lumen_md_empty_text_simple),
            style = MaterialTheme.typography.bodyMedium,
            color = ink.onSurfaceMuted,
            textAlign = TextAlign.Center,
            modifier = Modifier.widthIn(max = 420.dp),
        )
        val large = LocalDensity.current.fontScale >= 1.5f
        val buttons: @Composable () -> Unit = {
            InkButton(stringResource(R.string.lumen_md_start_writing), onStart, Modifier.testTag("lumenStartWriting"), InkButtonStyle.Primary, icon = painterResource(R.drawable.ic_pencil))
            if (onTemplate != null) {
                InkButton(stringResource(R.string.lumen_md_use_template), onTemplate, Modifier.testTag("lumenUseTemplate"), InkButtonStyle.Quiet)
            }
        }
        if (large) {
            Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp)) { buttons() }
        } else {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.padding(top = 4.dp)) { buttons() }
        }
    }
}
