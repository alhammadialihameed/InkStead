// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.activity.compose.BackHandler
import androidx.annotation.DrawableRes
import androidx.annotation.StringRes
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.InkTokens.Radius
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.ReadingFont

/** How the first run ends: the library opens, maybe with a settings page on top. */
enum class FirstRunEnd { Library, Folder, Pair, Sync }

private enum class FirstRunPlace { Device, Folder, Pair }

/**
 * The first run (UI-15): a welcome, where the notes live and, for a new library, whether to set up
 * sync now. Three calm screens; everything else is found later. "Later" is as large as "Set up
 * sync" (Q-UI-11), and only the library choice has no skip, because it already has a recommended
 * answer. [folderOffered] is false in a build without libraries in folders. The same screens as
 * FirstRunView on the iPad and on HarmonyOS.
 */
@Composable
fun FirstRun(folderOffered: Boolean, onFinish: (FirstRunEnd) -> Unit) {
    val ink = LocalInkColors.current
    var step by rememberSaveable { mutableStateOf(0) }
    var place by rememberSaveable { mutableStateOf(FirstRunPlace.Device) }
    BackHandler(enabled = step > 0) { step -= 1 }
    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(ink.surface)
            .systemBarsPadding()
            .testTag("onboarding"),
    ) {
        Box(Modifier.fillMaxWidth().height(Size.toolbarHeight).padding(horizontal = Spacing.s1), contentAlignment = Alignment.CenterStart) {
            if (step > 0) {
                IconButton(onClick = { step -= 1 }, modifier = Modifier.testTag("onboardingBack")) {
                    Icon(painterResource(R.drawable.ic_back), contentDescription = stringResource(R.string.back), tint = ink.onSurface)
                }
            }
        }
        Column(
            horizontalAlignment = Alignment.CenterHorizontally,
            modifier = Modifier.fillMaxWidth().weight(1f).verticalScroll(rememberScrollState()),
        ) {
            Column(
                verticalArrangement = Arrangement.spacedBy(Spacing.s6),
                modifier = Modifier
                    .widthIn(max = 440.dp)
                    .fillMaxWidth()
                    .padding(start = Spacing.s6, end = Spacing.s6, bottom = Spacing.s8),
            ) {
                when (step) {
                    0 -> {
                        Column(
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.spacedBy(Spacing.s6),
                            modifier = Modifier.fillMaxWidth().padding(top = Spacing.s12),
                        ) {
                            BrandMark(Modifier.height(72.dp).width(61.dp))
                            Text(
                                stringResource(R.string.onb_tagline),
                                style = MaterialTheme.typography.headlineMedium.copy(
                                    fontFamily = ReadingFont,
                                    fontSize = 28.sp,
                                    lineHeight = 36.sp,
                                ),
                                color = ink.onSurface,
                                textAlign = TextAlign.Center,
                                modifier = Modifier.semantics { heading() },
                            )
                        }
                        // Flow 11: what the sentence means, in three lines.
                        Column(verticalArrangement = Arrangement.spacedBy(Spacing.s3), modifier = Modifier.testTag("onboardingPromises")) {
                            Promise(R.string.onb_promise_file)
                            Promise(R.string.onb_promise_offline)
                            Promise(R.string.onb_promise_bring)
                        }
                        PrimaryButton(R.string.onb_start, "onboardingStart") { step = 1 }
                    }
                    1 -> {
                        Heading(R.string.onb_place_title)
                        Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2), modifier = Modifier.selectableGroup()) {
                            Choice(place == FirstRunPlace.Device, R.drawable.ic_device, R.string.onb_place_device, R.string.onb_place_device_detail, "onboarding-device") {
                                place = FirstRunPlace.Device
                            }
                            if (folderOffered) {
                                Choice(place == FirstRunPlace.Folder, R.drawable.ic_folder, R.string.onb_place_folder, R.string.onb_place_folder_detail, "onboarding-folder") {
                                    place = FirstRunPlace.Folder
                                }
                            }
                            Choice(place == FirstRunPlace.Pair, R.drawable.ic_qr, R.string.onb_place_pair, R.string.onb_place_pair_detail, "onboarding-pair") {
                                place = FirstRunPlace.Pair
                            }
                        }
                        PrimaryButton(R.string.onb_continue, "onboardingNext") {
                            when (place) {
                                FirstRunPlace.Device -> step = 2
                                FirstRunPlace.Folder -> onFinish(FirstRunEnd.Folder)
                                FirstRunPlace.Pair -> onFinish(FirstRunEnd.Pair)
                            }
                        }
                    }
                    else -> {
                        Heading(R.string.onb_sync_title)
                        Text(stringResource(R.string.onb_sync_body), style = MaterialTheme.typography.bodyLarge, color = ink.onSurfaceMuted)
                        Column(verticalArrangement = Arrangement.spacedBy(Spacing.s3)) {
                            PrimaryButton(R.string.onb_sync_setup, "onboardingSync") { onFinish(FirstRunEnd.Sync) }
                            Box(
                                contentAlignment = Alignment.Center,
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .heightIn(min = Size.hitTarget + 4.dp)
                                    .clip(RoundedCornerShape(Radius.m))
                                    .background(ink.surfaceRaised)
                                    .border(1.dp, ink.outlineStrong, RoundedCornerShape(Radius.m))
                                    .clickable(role = Role.Button) { onFinish(FirstRunEnd.Library) }
                                    .testTag("onboardingLater"),
                            ) {
                                Text(stringResource(R.string.onb_later), style = MaterialTheme.typography.labelLarge, color = ink.onSurface)
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun Heading(@StringRes text: Int) {
    Text(
        stringResource(text),
        style = MaterialTheme.typography.headlineSmall,
        color = LocalInkColors.current.onSurface,
        modifier = Modifier.semantics { heading() },
    )
}

/** One line under the welcome's sentence, after an accent check mark. */
@Composable
private fun Promise(@StringRes text: Int) {
    val ink = LocalInkColors.current
    Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s3), verticalAlignment = Alignment.CenterVertically) {
        Icon(painterResource(R.drawable.ic_check), contentDescription = null, tint = ink.accent, modifier = Modifier.size(18.dp))
        Text(stringResource(text), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
    }
}

@Composable
private fun Choice(selected: Boolean, @DrawableRes icon: Int, @StringRes title: Int, @StringRes detail: Int, tag: String, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    val text = if (selected) ink.onAccentContainer else ink.onSurface
    val muted = if (selected) ink.onAccentContainer else ink.onSurfaceMuted
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = Size.hitTarget)
            .clip(RoundedCornerShape(Radius.l))
            .background(if (selected) ink.accentContainer else ink.surfaceRaised)
            .selectable(selected = selected, role = Role.RadioButton, onClick = onClick)
            .padding(Spacing.s4)
            .testTag(tag),
    ) {
        Icon(painterResource(icon), contentDescription = null, tint = muted, modifier = Modifier.size(24.dp))
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(Spacing.s1)) {
            Text(stringResource(title), style = MaterialTheme.typography.titleMedium, color = text)
            Text(stringResource(detail), style = MaterialTheme.typography.bodyMedium, color = muted)
        }
        if (selected) {
            Icon(painterResource(R.drawable.ic_check), contentDescription = null, tint = text, modifier = Modifier.size(24.dp))
        } else {
            Spacer(Modifier.size(24.dp))
        }
    }
}

@Composable
private fun PrimaryButton(@StringRes label: Int, tag: String, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = Size.hitTarget + 4.dp)
            .clip(RoundedCornerShape(Radius.m))
            .background(ink.accent)
            .clickable(role = Role.Button, onClick = onClick)
            .testTag(tag),
    ) {
        Text(stringResource(label), style = MaterialTheme.typography.labelLarge, color = ink.onAccent)
    }
}

/**
 * The Inkstead mark (design/logo): the arch in the accent color with the yellow door and the dot
 * cut out, on its 56 by 66 grid like the iPad's BrandMark.
 */
@Composable
fun BrandMark(modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Canvas(modifier) {
        val k = minOf(size.width / 56f, size.height / 66f)
        val left = (size.width - 56f * k) / 2f
        val top = (size.height - 66f * k) / 2f
        fun arch(x0: Float, x1: Float, y0: Float, y1: Float) = Path().apply {
            val r = (x1 - x0) / 2f
            moveTo(left + x0 * k, top + y1 * k)
            lineTo(left + x0 * k, top + (y0 + r) * k)
            arcTo(Rect(left + x0 * k, top + y0 * k, left + x1 * k, top + (y0 + 2 * r) * k), 180f, 180f, false)
            lineTo(left + x1 * k, top + y1 * k)
            close()
        }
        drawPath(arch(0f, 56f, 0f, 66f), ink.accent)
        drawCircle(ink.surface, radius = 5f * k, center = Offset(left + 28f * k, top + 16f * k))
        drawPath(arch(20f, 36f, 34f, 66f), InkTokens.Ink.hlYellow)
    }
}
