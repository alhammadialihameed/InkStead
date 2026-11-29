// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.knowledge

import androidx.compose.ui.draw.alpha
import org.inkstead.inkdesign.TemplateTileTokens
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.DialogProperties
import kotlinx.coroutines.launch
import org.inkstead.app.R
import org.inkstead.app.design.InkDialog
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.ReadingFont
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.library.LibraryItem
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkSwitch

/** A template in the gallery; [item] is null for Blank. */
class GalleryTemplate(
    val item: LibraryItem?,
    val source: String,
    val category: String?,
    /** A built-in template not in the templates folder yet (owner-kept rows, flow 3): its name; written there on use. */
    val builtInName: String? = null,
) {
    /** Blank is "", a template its path, a built-in "builtin:" and its name. */
    val key: String get() = item?.path ?: builtInName?.let { "builtin:$it" } ?: ""
}

/**
 * "New note" (flow 3, Templates A1): category chips, a grid of template cards with a small
 * preview, and beside it the chosen template's source with its fields in the accent. [onUse]
 * gets the template (null for Blank) and whether it becomes the folder's default.
 */
@Composable
fun NewNoteGallery(
    repository: InkRepository,
    folder: String,
    onDismiss: () -> Unit,
    onUse: (LibraryItem?, Boolean) -> Unit,
) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val settings = remember { KnowledgeSettings.forApp(context) }
    val templatesFolder = remember { settings[KnowledgeSettings.TEMPLATES_FOLDER] }
    val folderDefault = remember(folder) { settings.folderTemplate(folder) }
    val blank = remember { GalleryTemplate(null, "# {{title}}\n", null) }
    var templates by remember { mutableStateOf<List<GalleryTemplate>?>(null) }
    LaunchedEffect(repository) {
        templates = runCatching {
            repository.know { templates() }.map { item ->
                val text = runCatching { repository.io { openNote(item.path).text() } }.getOrDefault("")
                GalleryTemplate(item, text, TemplateGallery.category(item.path, templatesFolder))
            }
        }.getOrDefault(emptyList())
    }
    // Owner-kept rows (flow 3): the built-in templates the folder doesn't have yet, after your own.
    val builtIns = remember(templates) {
        val have = templates.orEmpty().mapNotNull { it.item?.name?.lowercase() }.toSet()
        org.inkstead.app.markdown.BuiltInTemplates.all(context).filter { it.first.lowercase() !in have }
            .map { (name, source) -> GalleryTemplate(null, source, null, builtInName = name) }
    }
    val all = listOf(blank) + templates.orEmpty() + builtIns
    val scope = androidx.compose.runtime.rememberCoroutineScope()
    val categories = remember(templates) { TemplateGallery.categories(templates.orEmpty().map { it.item!!.path }, templatesFolder) }
    var category by remember { mutableStateOf<String?>(null) }
    var chosen by remember { mutableStateOf<String?>(null) }
    LaunchedEffect(templates) {
        if (chosen == null) chosen = templates?.firstOrNull { it.item?.path == folderDefault }?.item?.path ?: ""
    }
    val current = all.firstOrNull { it.key == chosen } ?: blank
    var makeDefault by remember(current) { mutableStateOf(current.item != null && current.item.path == folderDefault) }
    val shown = all.filter { category == null || it.key.isEmpty() || it.category == category }

    InkDialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Surface(
            color = ink.surfaceRaised,
            shape = RoundedCornerShape(20.dp),
            shadowElevation = 12.dp,
            modifier = Modifier
                .padding(Spacing.s4)
                .widthIn(max = 920.dp)
                .heightIn(max = 680.dp)
                .fillMaxWidth()
                .testTag("templateGallery"),
        ) {
            BoxWithConstraints {
                val wide = maxWidth >= 680.dp
                Column(Modifier.fillMaxWidth()) {
                    // "New note", "in Physics / Lab notes" and the close button.
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        modifier = Modifier.fillMaxWidth().padding(start = 20.dp, end = Spacing.s2, top = Spacing.s3, bottom = Spacing.s2),
                    ) {
                        Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(Spacing.s2), modifier = Modifier.weight(1f)) {
                            Text(
                                stringResource(R.string.f3_gallery_title),
                                style = MaterialTheme.typography.titleLarge.copy(fontFamily = ReadingFont, fontWeight = FontWeight.SemiBold),
                                color = ink.onSurface,
                                modifier = Modifier.semantics { heading() },
                            )
                            if (folder.isNotEmpty()) {
                                Text(
                                    stringResource(R.string.f3_gallery_in, isolate(folder.replace("/", " / "))),
                                    style = MaterialTheme.typography.bodySmall,
                                    color = ink.onSurfaceMuted,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                    modifier = Modifier.padding(bottom = 3.dp),
                                )
                            }
                        }
                        KbIconButton(R.drawable.ic_close, stringResource(R.string.close), tag = "galleryClose", onClick = onDismiss)
                    }
                    val body: @Composable (Modifier) -> Unit = { m ->
                        Column(m.padding(horizontal = 20.dp)) {
                            Row(
                                horizontalArrangement = Arrangement.spacedBy(6.dp),
                                modifier = Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).padding(bottom = Spacing.s3),
                            ) {
                                CategoryChip(stringResource(R.string.f3_gallery_all), category == null, "galleryAll") { category = null }
                                categories.forEach { c -> CategoryChip(c, category == c, "galleryCategory-$c") { category = c } }
                            }
                            LazyVerticalGrid(
                                columns = GridCells.Adaptive(132.dp),
                                horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
                                verticalArrangement = Arrangement.spacedBy(Spacing.s3),
                                modifier = Modifier.fillMaxWidth().weight(1f, fill = false).testTag("galleryGrid"),
                            ) {
                                items(shown, key = { it.key }) { t ->
                                    TemplateCard(t, selected = t === current) { chosen = t.key }
                                }
                            }
                            // Start blank / Save this note as a template (`3:md-template-none`): no templates of your own yet.
                            if (templates?.isEmpty() == true) {
                                Text(
                                    stringResource(R.string.md_templates_none),
                                    style = MaterialTheme.typography.bodySmall,
                                    color = ink.onSurfaceMuted,
                                    modifier = Modifier.padding(top = Spacing.s3).testTag("galleryNone"),
                                )
                            }
                        }
                    }
                    if (wide) {
                        Row(Modifier.fillMaxWidth().weight(1f, fill = false).heightIn(min = 360.dp)) {
                            body(Modifier.weight(1f).fillMaxHeight())
                            SourcePanel(current, templatesFolder, Modifier.width(300.dp).fillMaxHeight())
                        }
                    } else {
                        Column(Modifier.fillMaxWidth().weight(1f, fill = false).verticalScroll(rememberScrollState())) {
                            body(Modifier.fillMaxWidth().heightIn(max = 420.dp))
                            SourcePanel(current, templatesFolder, Modifier.fillMaxWidth().padding(top = Spacing.s3).heightIn(max = 360.dp))
                        }
                    }
                    HorizontalDivider(color = ink.outline)
                    // The foot: the folder default, Cancel and "Use template".
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
                        modifier = Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = Spacing.s3),
                    ) {
                        if (folder.isNotEmpty() || folderDefault != null) {
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
                                modifier = Modifier
                                    .weight(1f)
                                    .toggleable(value = makeDefault, role = Role.Switch) { makeDefault = it }
                                    .heightIn(min = 44.dp)
                                    .testTag("galleryDefault"),
                            ) {
                                InkSwitch(
                                    checked = makeDefault,
                                    onCheckedChange = null,
                                )
                                Text(stringResource(R.string.f3_gallery_default), style = MaterialTheme.typography.bodyMedium, color = ink.onSurface)
                            }
                        } else {
                            Spacer(Modifier.weight(1f))
                        }
                        InkButton(stringResource(R.string.cancel), onDismiss, style = InkButtonStyle.Secondary, modifier = Modifier.testTag("galleryCancel"))
                        InkButton(
                            stringResource(if (current.item == null && current.builtInName == null) R.string.md_template_start_blank else R.string.f3_gallery_use),
                            {
                                val name = current.builtInName
                                if (name == null) {
                                    onUse(current.item, makeDefault)
                                } else {
                                    // A built-in becomes a template file of your own on first use.
                                    scope.launch {
                                        runCatching { org.inkstead.app.markdown.writeTemplate(repository, templatesFolder, name, current.source) }
                                            .onSuccess { item -> repository.changed(); onUse(item, makeDefault) }
                                    }
                                }
                            },
                            modifier = Modifier.testTag("galleryUse"),
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun CategoryChip(text: String, selected: Boolean, tag: String, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    val shape = RoundedCornerShape(8.dp)
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            .heightIn(min = 32.dp)
            .background(if (selected) ink.accentContainer else ink.surfaceRaised, shape)
            // Phase 5 (M3 sizes, 5.5): selected keeps an edge, the accent one (the fill alone is 1.2:1).
            .border(if (selected) 1.5.dp else 1.dp, if (selected) org.inkstead.inkdesign.TagChipTokens.selectedEdge(ink) else ink.outline, shape)
            .selectable(selected = selected, role = Role.Tab, onClick = onClick)
            .padding(horizontal = 12.dp)
            .testTag(tag),
    ) {
        Text(text, style = MaterialTheme.typography.labelLarge, color = if (selected) ink.onAccentContainer else ink.onSurface)
    }
}

@Composable
private fun TemplateCard(t: GalleryTemplate, selected: Boolean, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    val name = t.item?.name ?: t.builtInName ?: stringResource(R.string.f3_gallery_blank)
    val blank = t.item == null && t.builtInName == null
    val line = if (blank) stringResource(R.string.f3_gallery_blank_line) else TemplateGallery.summary(t.source)
    val shape = RoundedCornerShape(12.dp)
    Column(
        Modifier
            .selectable(selected = selected, role = Role.RadioButton, onClick = onClick)
            .testTag("galleryCard-$name"),
    ) {
        Box(
            Modifier
                .fillMaxWidth()
                .aspectRatio(1.05f)
                .then(if (selected) Modifier.border(2.5.dp, ink.accent, shape) else Modifier.border(1.dp, ink.outline, shape))
                .background(ink.surfaceRaised, shape)
                .padding(12.dp),
        ) {
            if (blank) {
                Icon(painterResource(R.drawable.ic_plus), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(22.dp).align(Alignment.Center))
            } else {
                MiniPreview(TemplateGallery.preview(t.source))
            }
        }
        Text(
            name,
            style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.SemiBold),
            color = if (selected) ink.accent else ink.onSurface,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.padding(top = 6.dp),
        )
        if (line.isNotEmpty()) {
            Text(line, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted, maxLines = 2, overflow = TextOverflow.Ellipsis)
        }
    }
}

/** The template's first lines as bars: headings dark, tasks with a box, quotes on the accent. */
@Composable
private fun MiniPreview(lines: List<PreviewLine>) {
    val ink = LocalInkColors.current
    val bar = TemplateTileTokens.cardLine(ink)
    Column(verticalArrangement = Arrangement.spacedBy(5.dp), modifier = Modifier.fillMaxSize()) {
        lines.forEach { l ->
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                when (l.kind) {
                    PreviewLine.Kind.Task -> Box(Modifier.size(6.dp).border(1.dp, ink.outlineStrong, RoundedCornerShape(1.5.dp)))
                    PreviewLine.Kind.Bullet -> Box(Modifier.size(3.dp).background(ink.outlineStrong, CircleShape))
                    PreviewLine.Kind.Quote -> Box(Modifier.width(2.dp).height(8.dp).background(ink.accent))
                    else -> Unit
                }
                // Bars are their color faded: headings stronger, quotes and the rest light.
                val (color, fade) = when (l.kind) {
                    PreviewLine.Kind.Heading -> TemplateTileTokens.cardTitle(ink) to 0.7f
                    PreviewLine.Kind.Quote -> TemplateTileTokens.ring(ink) to 0.35f
                    PreviewLine.Kind.Table -> TemplateTileTokens.selectedFill(ink) to 1f
                    else -> bar to 0.35f
                }
                Box(
                    Modifier
                        .fillMaxWidth(l.width)
                        .alpha(fade)
                        .height(if (l.kind == PreviewLine.Kind.Heading) 5.dp else if (l.kind == PreviewLine.Kind.Table) 7.dp else 3.dp)
                        .background(color, RoundedCornerShape(2.dp)),
                )
            }
        }
    }
}

/** The chosen template's name, "N fields" and its source with the fields in the accent. */
@Composable
private fun SourcePanel(t: GalleryTemplate, templatesFolder: String, modifier: Modifier) {
    val ink = LocalInkColors.current
    val name = t.item?.name ?: t.builtInName ?: stringResource(R.string.f3_gallery_blank)
    val count = TemplateGallery.fieldCount(t.source)
    val accent = ink.accent
    val accentBg = ink.accentContainer
    val text = remember(t, accent, accentBg) { markedSource(t.source, accent, accentBg) }
    Column(
        modifier
            .background(TemplateTileTokens.card(ink))
            .padding(Spacing.s4)
            .testTag("gallerySource"),
        verticalArrangement = Arrangement.spacedBy(Spacing.s3),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(name, style = MaterialTheme.typography.titleSmall, color = ink.onSurface, modifier = Modifier.weight(1f), maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text(
                pluralStringResource(R.plurals.f3_gallery_fields, count, count),
                style = MaterialTheme.typography.labelMedium,
                color = ink.onSurfaceMuted,
                modifier = Modifier.background(ink.surfaceRaised, RoundedCornerShape(6.dp)).padding(horizontal = 6.dp, vertical = 2.dp),
            )
        }
        Box(
            Modifier
                .fillMaxWidth()
                .weight(1f, fill = false)
                .background(ink.surfaceRaised, RoundedCornerShape(12.dp))
                .border(1.dp, ink.outline, RoundedCornerShape(12.dp))
                .verticalScroll(rememberScrollState())
                .padding(12.dp),
        ) {
            Text(text, style = MaterialTheme.typography.bodySmall.copy(fontFamily = FontFamily.Monospace, fontSize = 12.sp, lineHeight = 20.sp), color = ink.onSurface)
        }
        Text(
            stringResource(R.string.f3_gallery_note, isolate(templatesFolder)),
            style = MaterialTheme.typography.bodySmall,
            color = ink.onSurfaceMuted,
        )
    }
}

/** The source with each `{{field}}` shown as its name on the accent. */
internal fun markedSource(source: String, accent: Color, accentBg: Color): AnnotatedString = buildAnnotatedString {
    var pos = 0
    val lines = source.trimEnd()
    TemplateGallery.fields(lines).forEach { f ->
        append(lines.substring(pos, f.start))
        withStyle(SpanStyle(color = accent, background = accentBg, fontWeight = FontWeight.SemiBold)) { append(" ${f.name} ") }
        pos = f.end
    }
    append(lines.substring(pos))
}
