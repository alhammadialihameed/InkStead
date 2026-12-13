// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.library

import androidx.annotation.DrawableRes
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.ReadOnlyComposable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import org.inkstead.inkdesign.lumenTileShadow
import org.inkstead.inkdesign.lumenTileEdge
import androidx.compose.ui.unit.sp
import org.inkstead.app.looks.inkIsDark
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalEink
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.inkOpenSource
import org.inkstead.app.design.inkShelfFling
import org.inkstead.app.design.inkShelfItem
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.lumen.shell.lumenLargeTitle
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.ClearRecentButton
import org.inkstead.app.ui.ItemActions
import org.inkstead.app.ui.ItemMenu
import org.inkstead.app.ui.SelectCheck
import org.inkstead.app.ui.folderLabel
import org.inkstead.app.ui.formatDate
import org.inkstead.app.ui.isLockedNotebook
import org.inkstead.app.ui.itemActions
import org.inkstead.app.ui.onSecondaryClick
import org.inkstead.app.ui.pickedBorder
import org.inkstead.app.ui.shownName
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkFilterChip
import org.inkstead.inkdesign.InkIconButton
import org.inkstead.inkdesign.LumenSurfaces
import org.inkstead.inkdesign.bleedHorizontal
import org.inkstead.inkdesign.lumenCard

/*
 * The Lumen library (board Phone-Library, Tablet-Library; LumenFlags library): the place sits on the grouped canvas
 * (surface-grouped) with its rows in rounded segments and its covers lifted by the card shadow, as on Apple Lumen.
 * Everything here draws; the listing, the actions and the dialogs stay in LibraryScreen.
 */

/** The measures of the Lumen library. */
object LumenLibraryLook {
    /** The corner of a group of rows at its ends (the kit's card radius). */
    val groupCorner: Dp = LumenSurfaces.cardRadius

    /** The corner between two rows of one group (M3 Expressive segmented list). */
    val innerCorner: Dp = 4.dp

    /** The gap between the rows of one group. */
    val rowGap: Dp = 2.dp

    /** A cover's corner. */
    val coverCorner: Dp = 8.dp

    /** The side margin of the place: 16 dp on a phone, 24 dp on a tablet. */
    @Composable
    @ReadOnlyComposable
    fun margin(): Dp = if (LocalConfiguration.current.smallestScreenWidthDp >= 600) 24.dp else 16.dp
}

/**
 * One row of a group of rows on the canvas (index of count): a raised segment, round at the group's ends. E-ink has no
 * shadow and no grey canvas, so each segment shows by its edge.
 */
@Composable
@ReadOnlyComposable
fun Modifier.lumenSegment(index: Int, count: Int): Modifier {
    val ink = LocalInkColors.current
    val top = if (index == 0) LumenLibraryLook.groupCorner else LumenLibraryLook.innerCorner
    val bottom = if (index == count - 1) LumenLibraryLook.groupCorner else LumenLibraryLook.innerCorner
    val shape = RoundedCornerShape(topStart = top, topEnd = top, bottomStart = bottom, bottomEnd = bottom)
    val filled = clip(shape).background(ink.surfaceRaised, shape)
    return if (LocalEink.current) filled.border(1.dp, ink.outlineStrong, shape) else filled
}

/** The place's large title with its line under it ("All notes", "48 items"). */
@Composable
fun LumenLargeTitle(title: String, subtitle: String?, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Column(modifier.fillMaxWidth().padding(top = Spacing.s2, bottom = Spacing.s2).testTag("lumenLargeTitle")) {
        Text(
            title,
            style = MaterialTheme.typography.headlineLarge,
            fontWeight = FontWeight.Bold,
            color = ink.onSurface,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.semantics { heading() }.lumenLargeTitle(),
        )
        if (subtitle != null) {
            Text(subtitle, style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
    }
}

/** A section's title ("Recent", "Everything else") with what sits at its end. */
@Composable
fun LumenSectionTitle(text: String?, modifier: Modifier = Modifier, tag: String? = null, trailing: @Composable RowScope.() -> Unit = {}) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = modifier.fillMaxWidth().heightIn(min = 48.dp).then(if (tag != null) Modifier.testTag(tag) else Modifier),
    ) {
        if (text != null) {
            Text(
                text,
                style = MaterialTheme.typography.titleLarge,
                fontWeight = FontWeight.SemiBold,
                color = LocalInkColors.current.onSurface,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f).semantics { heading() },
            )
        } else {
            Box(Modifier.weight(1f))
        }
        trailing()
    }
}

/** The kind chips: All and each kind the listing has. Nothing when [kinds] is empty (one kind only). */
@Composable
fun LumenKindChips(
    kinds: List<LumenKind>,
    selected: LumenKind?,
    onSelect: (LumenKind?) -> Unit,
    modifier: Modifier = Modifier,
    pageMargin: Dp = 0.dp,
    bleed: Dp = 0.dp,
) {
    if (kinds.isEmpty()) return
    Row(
        horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
        modifier = modifier
            .bleedHorizontal(bleed)
            .fillMaxWidth()
            .horizontalScroll(rememberScrollState())
            .padding(horizontal = pageMargin)
            .testTag("lumenKindChips"),
    ) {
        InkFilterChip(
            stringResource(R.string.lumen_lib_kind_all), selected == null, { onSelect(null) },
            Modifier.testTag("kind-All"), soft = true,
        )
        kinds.forEach { kind ->
            InkFilterChip(
                stringResource(kind.label), selected == kind, { onSelect(if (selected == kind) null else kind) },
                Modifier.testTag("kind-${kind.name}"), soft = true,
            )
        }
    }
}

/** One badge on a cover: a small raised pill with an icon, a word or both. */
@Composable
private fun CoverBadge(@DrawableRes icon: Int?, text: String?, description: String, tag: String) {
    val ink = LocalInkColors.current
    val shape = RoundedCornerShape(999.dp)
    val eink = LocalEink.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(3.dp),
        modifier = Modifier
            .heightIn(min = 22.dp)
            .clip(shape)
            .background(ink.surfaceRaised, shape)
            .then(if (eink) Modifier.border(1.dp, ink.outlineStrong, shape) else Modifier)
            .padding(horizontal = if (text == null) 5.dp else 8.dp, vertical = 3.dp)
            .semantics(mergeDescendants = true) { contentDescription = description }
            .testTag(tag),
    ) {
        if (icon != null) Icon(painterResource(icon), contentDescription = null, tint = ink.onSurface, modifier = Modifier.size(12.dp))
        if (text != null) Text(text, style = MaterialTheme.typography.labelSmall, fontWeight = FontWeight.SemiBold, color = ink.onSurface, maxLines = 1)
    }
}

/**
 * The badges at a cover's top start: Pinned, Sample, and Locked or Encrypted. Locked comes from the live lock state
 * (the encryption status), so a notebook that was just unlocked loses it at once.
 */
@Composable
fun LumenBadges(item: LibraryItem, lockedNotebook: Boolean, sample: Boolean, modifier: Modifier = Modifier) {
    val pinned = stringResource(R.string.pinned)
    val lock = when {
        lockedNotebook -> stringResource(R.string.lumen_lib_badge_locked)
        item.encrypted -> stringResource(R.string.enc_encrypted_label)
        else -> null
    }
    if (!item.pinned && !sample && lock == null) return
    FlowRow(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalArrangement = Arrangement.spacedBy(4.dp), modifier = modifier) {
        if (item.pinned) CoverBadge(R.drawable.ic_pin_filled, null, pinned, "pinBadge")
        if (sample) {
            val word = stringResource(R.string.tile_sample)
            CoverBadge(null, word, word, "sampleBadge")
        }
        if (lock != null) CoverBadge(if (lockedNotebook) R.drawable.ic_lock_shield else R.drawable.ic_lock, lock, lock, "lumenLockBadge")
    }
}

/** The two layers of --sh-tile on the Android library board. E-ink uses a solid edge. */
@Composable
private fun Modifier.lumenCover(item: LibraryItem, picked: Boolean?): Modifier {
    val ink = LocalInkColors.current
    val eink = LocalEink.current
    val shape = RoundedCornerShape(LumenLibraryLook.coverCorner)
    val folderColors = org.inkstead.app.looks.folderTileColors(item, ink.surfaceRaised)
    val dark = inkIsDark()
    val lifted = if (eink) this else lumenTileShadow(shape, dark)
    val filled = lifted.clip(shape).background(folderColors?.first ?: ink.surfaceRaised, shape)
    return when {
        picked == true -> filled.border(pickedBorder(), shape)
        eink -> filled.border(1.dp, ink.outlineStrong, shape)
        folderColors != null -> filled.border(1.dp, folderColors.second, shape)
        else -> filled.border(.5.dp, lumenTileEdge(dark), shape)
    }
}

/** Whether [item] is the sample notebook the first run made. */
@Composable
internal fun isSample(item: LibraryItem): Boolean {
    if (item.kind != ItemKind.Notebook) return false
    // The app's one AppSettings: building a new one per tile reads every preference and calls the core
    // for the pen table, on the main thread, each time a tile scrolls in.
    val shared = org.inkstead.app.ui.LocalAppSettings.current
    val sample = if (shared != null) shared.sampleFolder else {
        val context = LocalContext.current
        remember(context) { AppSettings.forApp(context).sampleFolder }
    }
    return item.path == sample
}

/** Strip `.pdf` and `.epub` extensions on Lumen Library shelves, matching the Phone/Tablet Library boards. */
internal fun lumenDisplayName(name: String, kind: ItemKind): String {
    if (kind != ItemKind.File) return name
    val lower = name.lowercase()
    val stripped = when {
        lower.endsWith(".pdf") -> name.dropLast(4)
        lower.endsWith(".epub") -> name.dropLast(5)
        else -> name
    }
    return stripped.ifBlank { name }
}

@Composable
internal fun lumenShownName(item: LibraryItem): String =
    if (item.titleHidden) stringResource(R.string.applock_locked_notebook) else lumenDisplayName(item.name, item.kind)

/** "Physics · 3 Dec" in All notes, where the folder says where a note lives; the date alone in a folder. */
@Composable
private fun tileMeta(item: LibraryItem, showFolder: Boolean): String {
    val context = LocalContext.current
    if (item.kind == ItemKind.Folder) return pluralStringResource(R.plurals.item_count, item.childCount, item.childCount)
    val date = formatDate(context, item.modifiedMs)
    return if (showFolder && item.parent.isNotEmpty()) listOf(folderLabel(context, item.parent), date).filter { it.isNotEmpty() }.joinToString(" · ") else date
}

/**
 * A Lumen tile (board `lb-cell`): the cover with its badges, the title on up to two lines and the meta under it, ··· for the
 * item's menu. Long press or a right-click opens the menu too; while selecting, a tap or long press toggles the item.
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun LumenItemTile(
    item: LibraryItem,
    actions: ItemActions?,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    picked: Boolean? = null,
    showFolder: Boolean = false,
) {
    val ink = LocalInkColors.current
    val locked = isLockedNotebook(item)
    val status = org.inkstead.app.encryption.LocalEncryption.current?.model?.status
    if (locked || (item.encrypted && status?.unlocked != true) || (status != null && !ShelfAccess(status).visible(item))) return
    var menu by remember { mutableStateOf(false) }
    val menuActions = actions.takeIf { picked == null }
    val showMenu by rememberUpdatedState { if (menuActions != null) menu = true }
    Column(
        modifier = modifier
            .combinedClickable(role = Role.Button, onClick = onClick, onLongClick = { if (picked != null) onClick() else showMenu() })
            .onSecondaryClick { showMenu() }
            .itemActions(item, menuActions)
            .testTag("item-${item.name}"),
    ) {
        Box {
            Box(Modifier.fillMaxWidth().aspectRatio(0.79f).lumenCover(item, picked).inkOpenSource(item.path)) {
                LumenCoverArt(item, locked)
            }
            if (picked != null) {
                SelectCheck(picked, Modifier.align(Alignment.TopStart).padding(Spacing.s2))
            } else {
                LumenBadges(item, locked, isSample(item), Modifier.align(Alignment.TopStart).padding(Spacing.s2))
            }
            ItemMenu(item, menuActions, menu, lumen = true) { menu = false }
        }
        Box(Modifier.fillMaxWidth()) {
            Column(
                Modifier.fillMaxWidth().padding(top = 8.dp, end = if (menuActions != null) 36.dp else 0.dp),
                verticalArrangement = Arrangement.spacedBy(2.dp),
            ) {
                ShelfTitle(lumenShownName(item), maxLines = 2)
                ShelfSubtitle(tileMeta(item, showFolder))
            }
            if (menuActions != null) {
                InkIconButton(
                    painterResource(R.drawable.ic_more),
                    stringResource(R.string.lib_item_more, lumenShownName(item)),
                    { menu = true },
                    modifier = Modifier.align(Alignment.BottomEnd).size(48.dp).testTag("itemMore-${item.name}"),
                    tint = ink.onSurfaceMuted,
                )
            }
        }
    }
}

@Composable
private fun ShelfTitle(label: String, maxLines: Int = 1) {
    Text(label, style = MaterialTheme.typography.titleSmall.copy(fontSize = 13.sp, lineHeight = 18.sp),
        color = LocalInkColors.current.onSurface, fontWeight = FontWeight.SemiBold,
        maxLines = maxLines, overflow = TextOverflow.Ellipsis)
}

@Composable
private fun ShelfSubtitle(label: String) {
    Text(label, style = MaterialTheme.typography.bodySmall.copy(fontSize = 12.sp, lineHeight = 16.sp),
        color = LocalInkColors.current.onSurfaceMuted, maxLines = 1, overflow = TextOverflow.Ellipsis)
}

/** The tablet frame owns the top bar, while LibraryScreen owns Select and More (Import, Recent actions). */
internal class LibraryBar {
    // Two folders are on screen while one replaces the other. If the first comes back before the second is gone, its
    // own entry is still here, so the buttons do not disappear.
    private val entries = mutableStateListOf<@Composable () -> Unit>()

    val actions: (@Composable () -> Unit)? get() = entries.lastOrNull()

    fun show(entry: @Composable () -> Unit) {
        entries += entry
    }

    fun hide(entry: @Composable () -> Unit) {
        entries -= entry
    }
}

internal val LocalLibraryBar = staticCompositionLocalOf<LibraryBar?> { null }

/**
 * Recent (board `lb-hs`): the last opened items as small covers side by side, with Show all and Clear at the
 * section's end on phones (and inside the top bar's More menu on tablets). The shelf flings and settles on a
 * cover (design/motion.md).
 */
@Composable
fun LumenRecentShelf(
    repository: org.inkstead.app.editor.InkRepository,
    items: List<LibraryItem>,
    onOpen: (LibraryItem) -> Unit,
    onShowAll: () -> Unit,
    onClear: () -> Unit,
    modifier: Modifier = Modifier,
    showHeaderActions: Boolean = true,
) {
    val phone = LocalConfiguration.current.smallestScreenWidthDp < 600
    Column(modifier.testTag("recentStrip")) {
        LumenSectionTitle(stringResource(R.string.recent)) {
            if (showHeaderActions) {
                InkButton(stringResource(R.string.recent_show_all), onShowAll, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("recentShowAll"))
                ClearRecentButton(onClear)
            }
        }
        val shelf = rememberLazyListState()
        LazyRow(
            state = shelf,
            flingBehavior = inkShelfFling(shelf),
            horizontalArrangement = Arrangement.spacedBy(Spacing.s4),
            contentPadding = androidx.compose.foundation.layout.PaddingValues(top = Spacing.s1, bottom = Spacing.s2),
        ) {
            items(items, key = { "recent\u0000" + it.path }) { item ->
                val name = lumenShownName(item)
                Column(
                    modifier = inkShelfItem()
                        .width(if (phone) 96.dp else 120.dp)
                        .combinedClickableOpen(stringResource(R.string.lib_open, name)) { onOpen(item) }
                        .testTag("recent-${item.name}"),
                ) {
                    val locked = isLockedNotebook(item)
                    Box(Modifier.fillMaxWidth().aspectRatio(0.79f).lumenCover(item, null)) {
                        LumenCoverArt(item, locked)
                        LumenBadges(item, locked, isSample(item), Modifier.align(Alignment.TopStart).padding(6.dp))
                    }
                    Column(Modifier.padding(top = 8.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        ShelfTitle(name)
                        ReadingProgress(repository, item)
                        ShelfSubtitle(tileMeta(item, showFolder = true))
                    }
                }
            }
        }
    }
}

@OptIn(ExperimentalFoundationApi::class)
private fun Modifier.combinedClickableOpen(label: String, onClick: () -> Unit): Modifier =
    combinedClickable(role = Role.Button, onClickLabel = label, onClick = onClick)

/**
 * The Lumen empty state (board `emptyBlock`): the symbol in a soft disc, one sentence, a line under it and the
 * actions, the first one filled. E-ink leaves the disc out.
 */
@Composable
fun LumenEmptyBlock(
    title: String,
    modifier: Modifier = Modifier,
    @DrawableRes icon: Int? = null,
    body: String? = null,
    primary: Pair<String, () -> Unit>? = null,
    secondary: Pair<String, () -> Unit>? = null,
    tertiary: Pair<String, () -> Unit>? = null,
    /** The filled action's icon: + where it makes something, none where it goes somewhere. */
    @DrawableRes primaryIcon: Int? = R.drawable.ic_plus,
) {
    val ink = LocalInkColors.current
    val eink = LocalEink.current
    Box(contentAlignment = Alignment.Center, modifier = modifier.fillMaxSize().testTag("emptyState")) {
        Column(
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(Spacing.s3),
            modifier = Modifier.widthIn(max = 440.dp).padding(Spacing.s6).testTag("lumenEmpty"),
        ) {
            if (icon != null && !eink) {
                Box(Modifier.size(72.dp).background(ink.accentContainer, CircleShape), contentAlignment = Alignment.Center) {
                    Icon(painterResource(icon), contentDescription = null, tint = ink.onAccentContainer, modifier = Modifier.size(32.dp))
                }
            }
            Text(title, style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.SemiBold, color = ink.onSurface, textAlign = TextAlign.Center)
            if (body != null) Text(body, style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted, textAlign = TextAlign.Center)
            if (primary != null || secondary != null || tertiary != null) {
                FlowRow(
                    horizontalArrangement = Arrangement.spacedBy(Spacing.s2, Alignment.CenterHorizontally),
                    verticalArrangement = Arrangement.spacedBy(Spacing.s2),
                    modifier = Modifier.padding(top = Spacing.s2),
                ) {
                    primary?.let { (label, action) -> InkButton(label, action, icon = primaryIcon?.let { painterResource(it) }) }
                    secondary?.let { (label, action) -> InkButton(label, action, style = InkButtonStyle.Quiet) }
                    tertiary?.let { (label, action) -> InkButton(label, action, style = InkButtonStyle.Quiet) }
                }
            }
        }
    }
}

/** A card of the Lumen place (the ready card, the home's sync line): [lumenCard] with the place's padding. */
@Composable
fun LumenPlaceCard(modifier: Modifier = Modifier, content: @Composable () -> Unit) {
    Box(modifier.fillMaxWidth().lumenCard().padding(Spacing.s4)) { content() }
}
