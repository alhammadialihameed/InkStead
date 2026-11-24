// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.FilterChip
import androidx.compose.material3.FilterChipDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.error
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.paneTitle
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import org.inkstead.app.design.LocalInkColors

// Devices, sharing and security (group 9): App lock, Author colors, Camera controls, Crop handles, Device row,
// Onboarding step, QR pairing, Recovery code and Sharing row. Words come in ready-made; the platform parts (the
// biometric prompt, the camera, the QR bitmap) are the app's and sit in the slots.

/** A named action for buttons (and TalkBack custom actions). */
class InkLabelAction(val label: String, val enabled: Boolean = true, val onClick: () -> Unit)

// App lock (`app-lock.json`).

/**
 * The lock screen: the lock tile (danger after a [failed] try), [title] ("Inkstead is locked."), the [line], Unlock
 * ([unlock], filled; the app shows BiometricPrompt) and the other ways ([others]: Use PIN, Quick note) quiet.
 */
@Composable
fun InkAppLock(title: String, line: String, unlock: InkLabelAction, modifier: Modifier = Modifier, others: List<InkLabelAction> = emptyList(), failed: Boolean = false) {
    val ink = LocalInkColors.current
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(16.dp, Alignment.CenterVertically),
        modifier = modifier.fillMaxSize().background(AppLockTokens.screen(ink)).padding(24.dp),
    ) {
        Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier.size(72.dp).background(if (failed) AppLockTokens.failedTile(ink) else AppLockTokens.tile(ink), RoundedCornerShape(20.dp)).border(1.dp, AppLockTokens.tileEdge(ink), RoundedCornerShape(20.dp)),
        ) { Icon(painterResource(InkIcon.Lock.res), contentDescription = null, tint = if (failed) AppLockTokens.failedIcon(ink) else AppLockTokens.icon(ink), modifier = Modifier.size(32.dp)) }
        Text(title, style = MaterialTheme.typography.headlineSmall, color = AppLockTokens.title(ink), textAlign = TextAlign.Center, modifier = Modifier.semantics { heading() })
        Text(line, style = MaterialTheme.typography.bodyLarge, color = AppLockTokens.text(ink), textAlign = TextAlign.Center, modifier = Modifier.semantics { if (failed) liveRegion = LiveRegionMode.Polite })
        Button(
            onClick = unlock.onClick,
            enabled = unlock.enabled,
            colors = ButtonDefaults.buttonColors(containerColor = AppLockTokens.unlockFill(ink), contentColor = AppLockTokens.unlockLabel(ink), disabledContainerColor = AppLockTokens.disabledFill(ink), disabledContentColor = AppLockTokens.disabled(ink)),
            modifier = Modifier.heightIn(min = 48.dp).widthIn(min = 200.dp),
        ) { Text(unlock.label) }
        others.forEach { o ->
            TextButton(onClick = o.onClick, enabled = o.enabled, colors = ButtonDefaults.textButtonColors(contentColor = AppLockTokens.quiet(ink), disabledContentColor = AppLockTokens.disabled(ink)), modifier = Modifier.heightIn(min = 48.dp)) { Text(o.label) }
        }
    }
}

/** The app switcher's blank screen: only the mark and the [name]. */
@Composable
fun InkLockShield(name: String, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp, Alignment.CenterVertically), modifier = modifier.fillMaxSize().background(AppLockTokens.screen(ink))) {
        Box(Modifier.size(48.dp).background(AppLockTokens.mark(ink), RoundedCornerShape(12.dp)))
        Text(name, style = MaterialTheme.typography.titleMedium, color = AppLockTokens.title(ink))
    }
}

/** A locked notebook's tab: the lock and "Locked notebook" in place of its title. */
@Composable
fun InkLockedTab(label: String, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        modifier = modifier.heightIn(min = 40.dp).background(AppLockTokens.tab(ink), RoundedCornerShape(10.dp)).border(1.dp, AppLockTokens.tabEdge(ink), RoundedCornerShape(10.dp)).padding(horizontal = 12.dp),
    ) {
        Icon(painterResource(InkIcon.Lock.res), contentDescription = null, tint = AppLockTokens.tabMuted(ink), modifier = Modifier.size(16.dp))
        Text(label, style = MaterialTheme.typography.labelLarge, color = AppLockTokens.tabLabel(ink))
    }
}

// Author colors (`author-colors.json`). A proposal waiting for the owner (#310): person 1 and 2 stand in with
// success and warning until the six person colors are tokens.

/** One person's colors: the [line] (underline, ring) and the [wash] behind their text. */
class InkAuthor(val name: String, val initials: String, val line: Color, val wash: Color)

/** The two stand-in person colors from the element tokens. */
@Composable
fun inkAuthorColors(): List<Pair<Color, Color>> {
    val ink = LocalInkColors.current
    return listOf(AuthorColorsTokens.p1Line(ink) to AuthorColorsTokens.p1Wash(ink), AuthorColorsTokens.p2Line(ink) to AuthorColorsTokens.p2Wash(ink))
}

/** A run of text by [author]: the wash and an underline in their color; TalkBack reads "… Written by Sam." ([writtenBy]). Tap: who wrote it. */
@Composable
fun InkAuthorRun(text: String, author: InkAuthor?, writtenBy: String?, onTap: () -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    var layout by remember { mutableStateOf<TextLayoutResult?>(null) }
    Text(
        buildAnnotatedString {
            if (author == null) append(text) else withStyle(SpanStyle(background = author.wash)) { append(text) }
        },
        style = MaterialTheme.typography.bodyLarge,
        color = AuthorColorsTokens.text(ink),
        onTextLayout = { layout = it },
        modifier = modifier
            .then(if (author != null) Modifier.clickable(onClick = onTap) else Modifier)
            .drawBehind {
                val l = layout ?: return@drawBehind
                if (author == null) return@drawBehind
                for (line in 0 until l.lineCount) {
                    val y = l.getLineBottom(line) - 1.dp.toPx()
                    drawLine(author.line, Offset(l.getLineLeft(line), y), Offset(l.getLineRight(line), y), 2.dp.toPx())
                }
            }
            .semantics { if (writtenBy != null) contentDescription = "$text $writtenBy" },
    )
}

/** The legend bar: "Authors", a chip per person (avatar, name, a sample of their line) and Hide. */
@Composable
fun InkAuthorLegend(title: String, authors: List<InkAuthor>, authorWord: String, hide: InkLabelAction, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        modifier = modifier.fillMaxWidth().background(AuthorColorsTokens.legend(ink)).border(1.dp, AuthorColorsTokens.legendEdge(ink)).padding(horizontal = 12.dp),
    ) {
        Text(title, style = MaterialTheme.typography.labelLarge, color = AuthorColorsTokens.label(ink))
        authors.forEach { a ->
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp),
                modifier = Modifier.heightIn(min = 40.dp).background(AuthorColorsTokens.chip(ink), RoundedCornerShape(50)).padding(horizontal = 6.dp).semantics(mergeDescendants = true) { contentDescription = "${a.name}, $authorWord" },
            ) {
                InkAuthorAvatar(a)
                Text(a.name, style = MaterialTheme.typography.labelLarge, color = AuthorColorsTokens.avatarLabel(ink))
                Box(Modifier.width(16.dp).height(2.dp).background(a.line))
            }
        }
        Box(Modifier.weight(1f))
        TextButton(onClick = hide.onClick, colors = ButtonDefaults.textButtonColors(contentColor = AuthorColorsTokens.hide(ink)), modifier = Modifier.heightIn(min = 48.dp)) { Text(hide.label) }
    }
}

@Composable
private fun InkAuthorAvatar(a: InkAuthor) {
    val ink = LocalInkColors.current
    Box(contentAlignment = Alignment.Center, modifier = Modifier.size(28.dp).background(a.wash, CircleShape).border(2.dp, a.line, CircleShape)) {
        Text(a.initials, style = MaterialTheme.typography.labelSmall, color = AuthorColorsTokens.avatarLabel(ink))
    }
}

/** Who wrote this: the tooltip-shaped card that names the author of the tapped text. */
@Composable
fun InkWhoWrote(author: InkAuthor, line: String, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Surface(shape = RoundedCornerShape(12.dp), color = AuthorColorsTokens.pop(ink), border = BorderStroke(1.dp, AuthorColorsTokens.popEdge(ink)), shadowElevation = 4.dp, modifier = modifier.semantics(mergeDescendants = true) { liveRegion = LiveRegionMode.Polite }) {
        Row(Modifier.padding(10.dp), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            InkAuthorAvatar(author)
            Text(line, style = MaterialTheme.typography.bodyMedium, color = AuthorColorsTokens.text(ink))
        }
    }
}

// Camera controls (`camera-controls.json`). The camera screen is always dark: wrap it in the dark theme.

/** A camera tool (Flash, Grid, Auto): a switch with the filled circle when on. */
@Composable
fun InkCameraTool(label: String, on: Boolean, onToggle: (Boolean) -> Unit, modifier: Modifier = Modifier, glyph: @Composable (Color) -> Unit) {
    val ink = LocalInkColors.current
    Box(
        contentAlignment = Alignment.Center,
        modifier = modifier
            .size(48.dp)
            .toggleable(value = on, role = Role.Switch, onValueChange = onToggle)
            .semantics { contentDescription = label },
    ) {
        Box(Modifier.size(40.dp).background(if (on) CameraControlsTokens.toolOn(ink) else Color.Transparent, CircleShape), contentAlignment = Alignment.Center) {
            glyph(if (on) CameraControlsTokens.toolOnIcon(ink) else CameraControlsTokens.label(ink))
        }
    }
}

/**
 * The bar under the picture: the [line] (a polite live region; [warning] colors it), the last page with its [count],
 * the shutter ([take]) and Save. [lastPage] is the thumbnail, the app's picture.
 */
@Composable
fun InkCameraBottomBar(line: String, take: InkLabelAction, modifier: Modifier = Modifier, warning: Boolean = false, count: String? = null, openReview: InkLabelAction? = null, save: InkLabelAction? = null, lastPage: @Composable BoxScope.() -> Unit = {}) {
    val ink = LocalInkColors.current
    Column(modifier.fillMaxWidth().background(CameraControlsTokens.bar(ink)).padding(16.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Text(line, style = MaterialTheme.typography.bodyMedium, color = if (warning) CameraControlsTokens.warning(ink) else CameraControlsTokens.line(ink), textAlign = TextAlign.Center, modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite })
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth()) {
            Box(Modifier.weight(1f), contentAlignment = Alignment.CenterStart) {
                if (count != null && openReview != null) {
                    Box(
                        modifier = Modifier.size(56.dp).border(1.5.dp, CameraControlsTokens.thumbEdge(ink), RoundedCornerShape(8.dp)).clickable(onClick = openReview.onClick).semantics { contentDescription = openReview.label; role = Role.Button },
                    ) {
                        lastPage()
                        Box(Modifier.align(Alignment.TopEnd).offset(6.dp, (-6).dp).size(22.dp).background(CameraControlsTokens.countFill(ink), CircleShape), contentAlignment = Alignment.Center) {
                            Text(count, style = MaterialTheme.typography.labelSmall, color = CameraControlsTokens.countLabel(ink), modifier = Modifier.clearAndSetSemantics {})
                        }
                    }
                }
            }
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier.size(76.dp).border(4.dp, if (take.enabled) CameraControlsTokens.shutter(ink) else CameraControlsTokens.disabled(ink), CircleShape)
                    .clickable(enabled = take.enabled, role = Role.Button, onClick = take.onClick).semantics { contentDescription = take.label },
            ) { Box(Modifier.size(60.dp).background(if (take.enabled) CameraControlsTokens.shutter(ink) else CameraControlsTokens.disabled(ink), CircleShape)) }
            Box(Modifier.weight(1f), contentAlignment = Alignment.CenterEnd) {
                if (save != null) {
                    Button(onClick = save.onClick, enabled = save.enabled, colors = ButtonDefaults.buttonColors(containerColor = CameraControlsTokens.saveFill(ink), contentColor = CameraControlsTokens.saveLabel(ink)), modifier = Modifier.heightIn(min = 48.dp)) { Text(save.label) }
                }
            }
        }
    }
}

/** The page outline as found: four corners (0 to 1 of the picture), joined in the lasso color, a dot at each. */
@Composable
fun InkPageOutline(corners: List<Offset>, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Canvas(modifier.fillMaxSize()) {
        if (corners.size != 4) return@Canvas
        val pts = corners.map { Offset(it.x * size.width, it.y * size.height) }
        val p = Path().apply { moveTo(pts[0].x, pts[0].y); pts.drop(1).forEach { lineTo(it.x, it.y) }; close() }
        drawPath(p, CameraControlsTokens.outline(ink), style = Stroke(2.dp.toPx()))
        pts.forEach { drawCircle(CameraControlsTokens.outline(ink), 5.dp.toPx(), it) }
    }
}

// Crop handles (`crop-handles.json`).

/**
 * Crop a scan: four free [corners] (0 to 1) joined by the crop edge, each a handle with a ring; each is a TalkBack
 * node ([cornerNames]) with custom actions to move it ([moveWords]: up, down, left, right) by a small step.
 */
@Composable
fun InkCropCorners(corners: List<Offset>, onMove: (Int, Offset) -> Unit, cornerNames: List<String>, moveWords: List<String>, modifier: Modifier = Modifier, focused: Int = -1) {
    val ink = LocalInkColors.current
    BoxWithConstraints(modifier.fillMaxSize()) {
        val w = maxWidth
        val h = maxHeight
        Canvas(Modifier.fillMaxSize()) {
            val pts = corners.map { Offset(it.x * size.width, it.y * size.height) }
            val p = Path().apply { moveTo(pts[0].x, pts[0].y); pts.drop(1).forEach { lineTo(it.x, it.y) }; close() }
            drawPath(p, CropHandlesTokens.edge(ink), style = Stroke(2.dp.toPx()))
        }
        val step = 0.02f
        corners.forEachIndexed { i, c ->
            val moves = listOf(Offset(0f, -step), Offset(0f, step), Offset(-step, 0f), Offset(step, 0f))
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier
                    .offset(x = w * c.x - 24.dp, y = h * c.y - 24.dp)
                    .size(48.dp)
                    .semantics {
                        contentDescription = cornerNames[i]
                        customActions = moveWords.mapIndexed { k, word ->
                            CustomAccessibilityAction(word) { onMove(i, Offset((c.x + moves[k].x).coerceIn(0f, 1f), (c.y + moves[k].y).coerceIn(0f, 1f))); true }
                        }
                    },
            ) {
                Box(Modifier.size(22.dp).background(if (i == focused) CropHandlesTokens.handleFocus(ink) else CropHandlesTokens.handleFill(ink), CircleShape).border(2.dp, CropHandlesTokens.handle(ink), CircleShape))
            }
        }
    }
}

/** The crop ratios (Free, Square, 4:3, 16:9) as radio chips, the chosen one with the accent edge. */
@Composable
fun InkCropRatios(ratios: List<String>, chosen: Int, onChoose: (Int) -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Row(modifier, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        ratios.forEachIndexed { i, r ->
            val on = i == chosen
            FilterChip(
                selected = on,
                onClick = { onChoose(i) },
                label = { Text(r) },
                colors = FilterChipDefaults.filterChipColors(labelColor = CropHandlesTokens.action(ink), selectedContainerColor = CropHandlesTokens.ratioFill(ink), selectedLabelColor = CropHandlesTokens.ratioLabel(ink)),
                border = FilterChipDefaults.filterChipBorder(enabled = true, selected = on, borderColor = CropHandlesTokens.ratio(ink), selectedBorderColor = CropHandlesTokens.ratioEdge(ink), selectedBorderWidth = 1.5.dp),
                modifier = Modifier.heightIn(min = 48.dp).semantics { role = Role.RadioButton },
            )
        }
    }
}

/** The crop's bottom: the [line] (warning colored when [warning]), quiet [actions] and Done. */
@Composable
fun InkCropBar(line: String, done: InkLabelAction, modifier: Modifier = Modifier, actions: List<InkLabelAction> = emptyList(), warning: Boolean = false) {
    val ink = LocalInkColors.current
    Column(modifier.fillMaxWidth().background(CropHandlesTokens.desk(ink)).padding(12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(line, style = MaterialTheme.typography.bodyMedium, color = if (warning) CropHandlesTokens.warning(ink) else CropHandlesTokens.line(ink), modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite })
        Row(verticalAlignment = Alignment.CenterVertically) {
            actions.forEach { a -> TextButton(onClick = a.onClick, enabled = a.enabled, colors = ButtonDefaults.textButtonColors(contentColor = CropHandlesTokens.action(ink), disabledContentColor = CropHandlesTokens.disabled(ink)), modifier = Modifier.heightIn(min = 48.dp)) { Text(a.label) } }
            Box(Modifier.weight(1f))
            Button(onClick = done.onClick, colors = ButtonDefaults.buttonColors(containerColor = CropHandlesTokens.doneFill(ink), contentColor = CropHandlesTokens.doneLabel(ink)), modifier = Modifier.heightIn(min = 48.dp)) { Text(done.label) }
        }
    }
}

// Device row (`device-row.json`).

enum class InkDeviceKind { Tablet, Phone, Laptop }

enum class InkSyncState { Synced, Syncing, Offline }

/**
 * A device in Sync and devices: its kind, [name], [meta] ("Synced 2 minutes ago"), the [thisDevice] pill, its [state]
 * as an icon and words ([stateWords]), and the chevron. TalkBack: "iPhone, Synced 2 minutes ago, Synced. Button."
 */
@Composable
fun InkDeviceRow(kind: InkDeviceKind, name: String, meta: String, state: InkSyncState, stateWords: String, onOpen: () -> Unit, modifier: Modifier = Modifier, thisDevice: String? = null, enabled: Boolean = true) {
    val ink = LocalInkColors.current
    val stateColor = if (!enabled) DeviceRowTokens.disabled(ink) else when (state) {
        InkSyncState.Synced -> DeviceRowTokens.synced(ink)
        InkSyncState.Syncing -> DeviceRowTokens.syncing(ink)
        InkSyncState.Offline -> DeviceRowTokens.offline(ink)
    }
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(14.dp),
        modifier = modifier
            .fillMaxWidth()
            .heightIn(min = 64.dp)
            .clickable(enabled = enabled, role = Role.Button, onClick = onOpen)
            .padding(horizontal = 16.dp, vertical = 10.dp)
            .semantics(mergeDescendants = true) { contentDescription = listOfNotNull(name, thisDevice, meta, stateWords).joinToString(", ") },
    ) {
        val iconColor = if (enabled) DeviceRowTokens.icon(ink) else DeviceRowTokens.disabled(ink)
        Canvas(Modifier.size(28.dp)) {
            val s = Stroke(1.8.dp.toPx())
            when (kind) {
                InkDeviceKind.Tablet -> drawRoundRect(iconColor, Offset(size.width * 0.12f, size.height * 0.08f), Size(size.width * 0.76f, size.height * 0.84f), androidx.compose.ui.geometry.CornerRadius(4.dp.toPx()), style = s)
                InkDeviceKind.Phone -> drawRoundRect(iconColor, Offset(size.width * 0.28f, size.height * 0.06f), Size(size.width * 0.44f, size.height * 0.88f), androidx.compose.ui.geometry.CornerRadius(4.dp.toPx()), style = s)
                InkDeviceKind.Laptop -> {
                    drawRoundRect(iconColor, Offset(size.width * 0.16f, size.height * 0.2f), Size(size.width * 0.68f, size.height * 0.48f), androidx.compose.ui.geometry.CornerRadius(3.dp.toPx()), style = s)
                    drawLine(iconColor, Offset(size.width * 0.04f, size.height * 0.8f), Offset(size.width * 0.96f, size.height * 0.8f), s.width)
                }
            }
        }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(name, style = MaterialTheme.typography.bodyLarge, color = if (enabled) DeviceRowTokens.name(ink) else DeviceRowTokens.disabled(ink), maxLines = 2, modifier = Modifier.weight(1f, fill = false))
                if (thisDevice != null) Text(thisDevice, style = MaterialTheme.typography.labelSmall, color = DeviceRowTokens.thisLabel(ink), modifier = Modifier.background(DeviceRowTokens.thisFill(ink), RoundedCornerShape(50)).padding(horizontal = 8.dp, vertical = 2.dp))
            }
            Text(meta, style = MaterialTheme.typography.bodySmall, color = if (enabled) DeviceRowTokens.meta(ink) else DeviceRowTokens.disabled(ink))
        }
        Row(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically) {
            val icon = when (state) { InkSyncState.Synced -> InkIcon.Synced; InkSyncState.Syncing -> InkIcon.Syncing; InkSyncState.Offline -> InkIcon.Offline }
            Icon(painterResource(icon.res), contentDescription = null, tint = stateColor, modifier = Modifier.size(18.dp))
            Text(stateWords, style = MaterialTheme.typography.labelMedium, color = if (enabled) DeviceRowTokens.state(ink) else DeviceRowTokens.disabled(ink))
        }
        Icon(painterResource(InkIcon.ChevronDown.res), contentDescription = null, tint = DeviceRowTokens.chevron(ink), modifier = Modifier.size(18.dp).rotate(if (LocalLayoutDirection.current == LayoutDirection.Rtl) 90f else -90f))
    }
}

/** A key and value in a device's details; [mono] for the fingerprint in groups of four. */
@Composable
fun InkDeviceDetail(key: String, value: String, modifier: Modifier = Modifier, mono: Boolean = false, danger: Boolean = false) {
    val ink = LocalInkColors.current
    Row(modifier.fillMaxWidth().heightIn(min = 48.dp).semantics(mergeDescendants = true) {}, verticalAlignment = Alignment.CenterVertically) {
        Text(key, style = MaterialTheme.typography.bodyMedium, color = DeviceRowTokens.detailKey(ink), modifier = Modifier.weight(0.4f))
        Text(value, style = if (mono) MaterialTheme.typography.bodyMedium.copy(fontFamily = FontFamily.Monospace) else MaterialTheme.typography.bodyMedium, color = if (danger) DeviceRowTokens.danger(ink) else DeviceRowTokens.name(ink), modifier = Modifier.weight(0.6f))
    }
}

// Onboarding step (`onboarding-step.json`).

/** The step dots: one per step, the current one filled and wide. Hidden from TalkBack (the count is the pane title). */
@Composable
fun InkStepDots(count: Int, current: Int, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Row(modifier.clearAndSetSemantics {}, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        repeat(count) { i ->
            val now = i == current
            Box(Modifier.height(8.dp).width(if (now) 24.dp else 8.dp).background(if (now) OnboardingStepTokens.dotNow(ink) else Color.Transparent, CircleShape).border(1.dp, if (now) OnboardingStepTokens.dotNow(ink) else OnboardingStepTokens.dot(ink), CircleShape))
        }
    }
}

/**
 * One first-run step: Back, the [count] ("Step 2 of 3", also the pane title), the [title] as a heading, the [line],
 * the step's own [content], the dots, Continue (filled) and Skip (quiet).
 */
@Composable
fun InkOnboardingStep(
    count: String,
    title: String,
    line: String,
    steps: Int,
    current: Int,
    next: InkLabelAction,
    modifier: Modifier = Modifier,
    back: InkLabelAction? = null,
    skip: InkLabelAction? = null,
    content: @Composable () -> Unit = {},
) {
    val ink = LocalInkColors.current
    Column(modifier.fillMaxSize().background(OnboardingStepTokens.page(ink)).padding(16.dp).semantics { paneTitle = count }, verticalArrangement = Arrangement.spacedBy(16.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.weight(1f)) { if (back != null) InkIconButton(InkIcon.Back, back.label, back.onClick) }
            Text(count, style = MaterialTheme.typography.labelLarge, color = OnboardingStepTokens.count(ink))
            Box(Modifier.weight(1f), contentAlignment = Alignment.CenterEnd) {
                if (skip != null) TextButton(onClick = skip.onClick, colors = ButtonDefaults.textButtonColors(contentColor = OnboardingStepTokens.quiet(ink)), modifier = Modifier.heightIn(min = 48.dp)) { Text(skip.label) }
            }
        }
        Text(title, style = MaterialTheme.typography.headlineMedium.copy(fontFamily = FontFamily.Serif), color = OnboardingStepTokens.title(ink), modifier = Modifier.semantics { heading() })
        Text(line, style = MaterialTheme.typography.bodyLarge, color = OnboardingStepTokens.text(ink))
        Box(Modifier.weight(1f)) { content() }
        InkStepDots(steps, current, Modifier.align(Alignment.CenterHorizontally))
        Button(
            onClick = next.onClick,
            enabled = next.enabled,
            colors = ButtonDefaults.buttonColors(containerColor = OnboardingStepTokens.primaryFill(ink), contentColor = OnboardingStepTokens.primaryLabel(ink), disabledContainerColor = OnboardingStepTokens.disabledFill(ink), disabledContentColor = OnboardingStepTokens.disabledLabel(ink)),
            modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp),
        ) { Text(next.label) }
    }
}

/** A welcome promise: a check and its words. */
@Composable
fun InkPromise(text: String, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Row(modifier, horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
        Icon(painterResource(InkIcon.Check.res), contentDescription = null, tint = OnboardingStepTokens.check(ink), modifier = Modifier.size(18.dp))
        Text(text, style = MaterialTheme.typography.bodyLarge, color = OnboardingStepTokens.text(ink))
    }
}

// QR pairing (`qr-pairing.json`).

/**
 * The pairing code on its page-colored card ([code] is the app's QR picture, [spoken] "Pairing code"), with the
 * countdown ring ([left] 0 to 1) and the time left ([time]; a polite live region the app updates each minute).
 */
@Composable
fun InkPairingCode(spoken: String, left: Float, time: String, modifier: Modifier = Modifier, expired: Boolean = false, code: @Composable BoxScope.() -> Unit) {
    val ink = LocalInkColors.current
    Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp), modifier = modifier) {
        Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier.size(220.dp).background(QrPairingTokens.card(ink), RoundedCornerShape(16.dp)).border(1.dp, QrPairingTokens.cardEdge(ink), RoundedCornerShape(16.dp)).padding(16.dp)
                .semantics { contentDescription = spoken; role = Role.Image },
            content = code,
        )
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            CircularProgressIndicator(progress = { left }, color = if (expired) QrPairingTokens.faded(ink) else QrPairingTokens.ring(ink), trackColor = QrPairingTokens.ringTrack(ink), strokeWidth = 3.dp, modifier = Modifier.size(20.dp).clearAndSetSemantics {})
            Text(time, style = MaterialTheme.typography.labelLarge, color = QrPairingTokens.time(ink), modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite })
        }
    }
}

/** A plain drawn stand-in for the QR picture (the app draws the real one): blocks in the code color. */
@Composable
fun InkCodeStandIn(modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Canvas(modifier.fillMaxSize()) {
        val n = 21
        val cell = size.minDimension / n
        for (y in 0 until n) for (x in 0 until n) {
            val finder = (x < 7 && y < 7) || (x >= n - 7 && y < 7) || (x < 7 && y >= n - 7)
            val on = if (finder) (x % 6 == 0 || y % 6 == 0 || (x % 7 in 2..4 && y % 7 in 2..4)) || (x >= n - 7 && (x == n - 7 || x == n - 1)) else ((x * 7 + y * 13 + x * y) % 5 < 2)
            if (on) drawRect(QrPairingTokens.code(ink), Offset(x * cell, y * cell), Size(cell, cell))
        }
    }
}

/** The six numbered words in sunken boxes: "Word 1, harbor". */
@Composable
fun InkPairingWords(words: List<String>, wordLabel: (Int) -> String, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Column(modifier, verticalArrangement = Arrangement.spacedBy(8.dp)) {
        words.chunked(2).forEachIndexed { row, pair ->
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                pair.forEachIndexed { k, w ->
                    val i = row * 2 + k
                    Row(
                        Modifier.weight(1f).heightIn(min = 44.dp).background(QrPairingTokens.wordFill(ink), RoundedCornerShape(8.dp)).padding(horizontal = 10.dp).semantics(mergeDescendants = true) { contentDescription = "${wordLabel(i)}, $w" },
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        Text("${i + 1}", style = MaterialTheme.typography.labelMedium, color = QrPairingTokens.number(ink))
                        Text(w, style = MaterialTheme.typography.bodyLarge.copy(fontFamily = FontFamily.Monospace), color = QrPairingTokens.text(ink))
                    }
                }
            }
        }
    }
}

/** The six digits to compare, in boxes; read in two groups ("4 8 2, 9 1 3"). */
@Composable
fun InkPairingDigits(digits: String, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    val spoken = digits.take(3).toList().joinToString(" ") + ", " + digits.drop(3).toList().joinToString(" ")
    Row(modifier.clearAndSetSemantics { contentDescription = spoken }, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        digits.forEachIndexed { i, d ->
            if (i == 3) Box(Modifier.width(8.dp))
            Box(Modifier.size(40.dp, 52.dp).border(1.dp, QrPairingTokens.digitEdge(ink), RoundedCornerShape(8.dp)), contentAlignment = Alignment.Center) {
                Text(d.toString(), style = MaterialTheme.typography.headlineSmall.copy(fontFamily = FontFamily.Monospace), color = QrPairingTokens.text(ink))
            }
        }
    }
}

/** The camera frame on the new device: four corner marks that turn when the code is [read]. [camera] is the picture. */
@Composable
fun InkPairingCamera(spoken: String, modifier: Modifier = Modifier, read: Boolean = false, camera: @Composable BoxScope.() -> Unit = {}) {
    val ink = LocalInkColors.current
    Box(modifier.aspectRatio(1f).background(QrPairingTokens.camera(ink), RoundedCornerShape(16.dp)).semantics { contentDescription = spoken; if (read) liveRegion = LiveRegionMode.Polite }) {
        camera()
        Canvas(Modifier.fillMaxSize().padding(24.dp)) {
            val c = if (read) QrPairingTokens.cornerRead(ink) else QrPairingTokens.corner(ink)
            val l = size.minDimension * 0.18f
            val s = 4.dp.toPx()
            listOf(Offset(0f, 0f) to Offset(1f, 1f), Offset(size.width, 0f) to Offset(-1f, 1f), Offset(0f, size.height) to Offset(1f, -1f), Offset(size.width, size.height) to Offset(-1f, -1f)).forEach { (o, d) ->
                drawLine(c, o, Offset(o.x + d.x * l, o.y), s)
                drawLine(c, o, Offset(o.x, o.y + d.y * l), s)
            }
        }
        if (read) Icon(painterResource(InkIcon.Check.res), contentDescription = null, tint = QrPairingTokens.readIcon(ink), modifier = Modifier.align(Alignment.Center).size(48.dp))
    }
}

// Recovery code (`recovery-code.json`).

/** The twelve numbered words in the mono face, two columns; a list of 12 for TalkBack ("1, harbor"). */
@Composable
fun InkRecoveryWords(words: List<String>, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Column(modifier, verticalArrangement = Arrangement.spacedBy(6.dp)) {
        val half = (words.size + 1) / 2
        for (r in 0 until half) {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                for (i in listOf(r, r + half)) {
                    if (i < words.size) {
                        Row(
                            Modifier.weight(1f).heightIn(min = 40.dp).background(RecoveryCodeTokens.wordFill(ink), RoundedCornerShape(8.dp)).padding(horizontal = 10.dp).semantics(mergeDescendants = true) { contentDescription = "${i + 1}, ${words[i]}" },
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(8.dp),
                        ) {
                            Text("${i + 1}", style = MaterialTheme.typography.labelMedium, color = RecoveryCodeTokens.number(ink), modifier = Modifier.width(20.dp))
                            Text(words[i], style = MaterialTheme.typography.bodyLarge.copy(fontFamily = FontFamily.Monospace), color = RecoveryCodeTokens.word(ink))
                        }
                    } else Box(Modifier.weight(1f))
                }
            }
        }
    }
}

/** The warning about the words, on the warning container, read before the buttons. */
@Composable
fun InkRecoveryWarning(text: String, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Row(modifier.fillMaxWidth().background(RecoveryCodeTokens.warningFill(ink), RoundedCornerShape(12.dp)).padding(12.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        Icon(painterResource(InkIcon.Alert.res), contentDescription = null, tint = RecoveryCodeTokens.warningIcon(ink), modifier = Modifier.size(20.dp))
        Text(text, style = MaterialTheme.typography.bodyMedium, color = RecoveryCodeTokens.text(ink))
    }
}

/** The recovery actions: [bordered] (Copy, Save as file), [primary] (I saved it) and [quiet] (Skip); [copied] with a check. */
@Composable
fun InkRecoveryActions(bordered: List<InkLabelAction>, primary: InkLabelAction, modifier: Modifier = Modifier, quiet: InkLabelAction? = null, copied: String? = null) {
    val ink = LocalInkColors.current
    Column(modifier, verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            bordered.forEach { a ->
                OutlinedButton(onClick = a.onClick, enabled = a.enabled, colors = ButtonDefaults.outlinedButtonColors(containerColor = RecoveryCodeTokens.actionFill(ink), contentColor = RecoveryCodeTokens.actionLabel(ink)), border = BorderStroke(1.dp, RecoveryCodeTokens.actionEdge(ink)), modifier = Modifier.heightIn(min = 48.dp)) { Text(a.label) }
            }
        }
        if (copied != null) {
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically, modifier = Modifier.semantics(mergeDescendants = true) { liveRegion = LiveRegionMode.Polite }) {
                Icon(painterResource(InkIcon.Check.res), contentDescription = null, tint = RecoveryCodeTokens.done(ink), modifier = Modifier.size(16.dp))
                Text(copied, style = MaterialTheme.typography.bodySmall, color = RecoveryCodeTokens.muted(ink))
            }
        }
        Button(onClick = primary.onClick, enabled = primary.enabled, colors = ButtonDefaults.buttonColors(containerColor = RecoveryCodeTokens.primaryFill(ink), contentColor = RecoveryCodeTokens.primaryLabel(ink), disabledContainerColor = RecoveryCodeTokens.disabledFill(ink), disabledContentColor = RecoveryCodeTokens.disabled(ink)), modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp)) { Text(primary.label) }
        if (quiet != null) TextButton(onClick = quiet.onClick, colors = ButtonDefaults.textButtonColors(contentColor = RecoveryCodeTokens.link(ink)), modifier = Modifier.heightIn(min = 48.dp)) { Text(quiet.label) }
    }
}

/** A word typed back ([label] "Word 9"); a wrong one shows [error] ("Not word 9. Check your copy.") with the danger edge. */
@Composable
fun InkRecoveryField(label: String, value: String, onValue: (String) -> Unit, modifier: Modifier = Modifier, error: String? = null) {
    val ink = LocalInkColors.current
    OutlinedTextField(
        value = value,
        onValueChange = onValue,
        label = { Text(label) },
        singleLine = true,
        isError = error != null,
        supportingText = if (error != null) { { Text(error) } } else null,
        textStyle = TextStyle(fontFamily = FontFamily.Monospace),
        colors = OutlinedTextFieldDefaults.colors(
            focusedContainerColor = RecoveryCodeTokens.fieldFill(ink),
            unfocusedContainerColor = RecoveryCodeTokens.fieldFill(ink),
            focusedBorderColor = RecoveryCodeTokens.fieldFocus(ink),
            unfocusedBorderColor = RecoveryCodeTokens.fieldEdge(ink),
            errorBorderColor = RecoveryCodeTokens.error(ink),
            errorSupportingTextColor = RecoveryCodeTokens.error(ink),
            focusedTextColor = RecoveryCodeTokens.word(ink),
            unfocusedTextColor = RecoveryCodeTokens.word(ink),
        ),
        modifier = modifier.fillMaxWidth().semantics { val wrong = error; if (wrong != null) this.error(wrong) },
    )
}

// Sharing row (`sharing-row.json`).

/**
 * A person a library, folder or note is shared with: [initials], [name], [meta] (email or when they joined), and either
 * [owner] ("Owner", in words) or the role chip with its menu ([roles], [role]). TalkBack: "Noor Ali, Joined 2 Nov.
 * Can edit, dropdown menu".
 */
@Composable
fun InkSharingRow(initials: String, name: String, meta: String, modifier: Modifier = Modifier, owner: String? = null, roles: List<String> = emptyList(), role: Int = 0, onRole: (Int) -> Unit = {}, roleWord: String = "dropdown menu", enabled: Boolean = true) {
    val ink = LocalInkColors.current
    var open by remember { mutableStateOf(false) }
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        modifier = modifier.fillMaxWidth().heightIn(min = 64.dp).padding(horizontal = 16.dp, vertical = 8.dp),
    ) {
        Box(Modifier.size(40.dp).background(SharingRowTokens.avatarFill(ink), CircleShape), contentAlignment = Alignment.Center) {
            Text(initials, style = MaterialTheme.typography.labelLarge, color = SharingRowTokens.avatarLabel(ink), modifier = Modifier.clearAndSetSemantics {})
        }
        Column(Modifier.weight(1f).semantics(mergeDescendants = true) {}) {
            Text(name, style = MaterialTheme.typography.bodyLarge, color = if (enabled) SharingRowTokens.name(ink) else SharingRowTokens.disabled(ink))
            Text(meta, style = MaterialTheme.typography.bodySmall, color = SharingRowTokens.meta(ink))
        }
        if (owner != null) {
            Text(owner, style = MaterialTheme.typography.labelLarge, color = SharingRowTokens.owner(ink))
        } else if (roles.isNotEmpty()) {
            Box {
                Surface(
                    onClick = { open = true },
                    enabled = enabled,
                    shape = RoundedCornerShape(8.dp),
                    color = Color.Transparent,
                    border = BorderStroke(1.dp, if (enabled) SharingRowTokens.roleEdge(ink) else SharingRowTokens.disabled(ink)),
                    modifier = Modifier.heightIn(min = 48.dp).semantics { stateDescription = roles[role]; contentDescription = "${roles[role]}, $roleWord" },
                ) {
                    Row(Modifier.padding(horizontal = 10.dp).heightIn(min = 48.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text(roles[role], style = MaterialTheme.typography.labelLarge, color = if (enabled) SharingRowTokens.roleLabel(ink) else SharingRowTokens.disabled(ink))
                        Icon(painterResource(InkIcon.ChevronDown.res), contentDescription = null, tint = if (enabled) SharingRowTokens.roleLabel(ink) else SharingRowTokens.disabled(ink), modifier = Modifier.size(16.dp))
                    }
                }
                DropdownMenu(expanded = open, onDismissRequest = { open = false }) {
                    roles.forEachIndexed { i, r -> DropdownMenuItem(text = { Text(r) }, onClick = { onRole(i); open = false }) }
                }
            }
        }
    }
}

/**
 * Someone asking to join: the accent card with the [line] ("Mira Kaya is asking to join"), the [digits] to compare, the
 * [note] (let them in only when their screen shows the same code), Let in and Decline. A polite live region.
 */
@Composable
fun InkJoinRequest(line: String, digits: String, note: String, letIn: InkLabelAction, decline: InkLabelAction, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Surface(shape = RoundedCornerShape(16.dp), color = SharingRowTokens.askFill(ink), border = BorderStroke(1.5.dp, SharingRowTokens.askEdge(ink)), modifier = modifier.fillMaxWidth().semantics { liveRegion = LiveRegionMode.Polite }) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Text(line, style = MaterialTheme.typography.titleSmall, color = SharingRowTokens.askText(ink))
            InkPairingDigits(digits)
            Text(note, style = MaterialTheme.typography.bodySmall, color = SharingRowTokens.askText(ink))
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Button(onClick = letIn.onClick, colors = ButtonDefaults.buttonColors(containerColor = SharingRowTokens.letInFill(ink), contentColor = SharingRowTokens.letInLabel(ink)), modifier = Modifier.heightIn(min = 48.dp)) { Text(letIn.label) }
                OutlinedButton(onClick = decline.onClick, colors = ButtonDefaults.outlinedButtonColors(containerColor = SharingRowTokens.declineFill(ink), contentColor = SharingRowTokens.declineLabel(ink)), border = BorderStroke(1.dp, SharingRowTokens.declineEdge(ink)), modifier = Modifier.heightIn(min = 48.dp)) { Text(decline.label) }
            }
        }
    }
}
