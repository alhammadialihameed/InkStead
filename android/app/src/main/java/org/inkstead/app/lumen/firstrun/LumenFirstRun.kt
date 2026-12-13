// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.firstrun

import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.text.style.LineHeightStyle
import androidx.activity.compose.BackHandler
import androidx.annotation.DrawableRes
import androidx.annotation.StringRes
import androidx.compose.animation.core.Animatable
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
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
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.luminance
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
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
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.Paint
import androidx.compose.ui.graphics.PathMeasure
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.InkTokens.Motion
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.inkAnimates
import org.inkstead.app.design.lumenStagger
import org.inkstead.app.library.SyncPick
import org.inkstead.app.ui.AppSettings
import org.inkstead.app.ui.FirstRunEnd
import org.inkstead.app.ui.FirstRunStep
import org.inkstead.app.ui.FirstRunSteps
import org.inkstead.app.ui.HandStep
import org.inkstead.app.ui.LanguageChoice
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.app.ui.languageLabel
import org.inkstead.app.ui.sync.ChooseSyncStep
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.LumenTones
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkIconButton
import org.inkstead.inkdesign.LumenGlowLight
import org.inkstead.inkdesign.LumenBrandArt
import org.inkstead.inkdesign.LumenMotion
import org.inkstead.inkdesign.LumenMotionMode
import org.inkstead.inkdesign.LumenSurfaces
import org.inkstead.inkdesign.inMode
import org.inkstead.inkdesign.lumenCard
import org.inkstead.inkdesign.lumenMotionMode
import org.inkstead.inkdesign.rememberLumenBreathe

private enum class Place { Device, Folder, Pair }

/**
 * The first run in the Lumen design (LumenFlags.firstRun): the same steps, choices and endings as FirstRun, drawn
 * as Phone-FirstRun and Tablet-FirstRun. The welcome is the one place where the Lumen light fills the page: an aura
 * that rises from the bottom edge and breathes slowly, still with Reduce motion and gone where the glow token is
 * transparent (high contrast, e-ink). The hand and sync steps are the app's own (HandStep, ChooseSyncStep); this
 * file draws the frame around them.
 */
@Composable
fun LumenFirstRun(
    folderOffered: Boolean,
    onSync: ((SyncPick) -> Unit)? = null,
    onFinish: (FirstRunEnd) -> Unit,
) {
    val ink = LocalInkColors.current
    var step by rememberSaveable { mutableStateOf(FirstRunStep.Welcome) }
    var place by rememberSaveable { mutableStateOf(Place.Device) }
    val withSync = place == Place.Device
    fun back() {
        step = when (step) {
            FirstRunStep.Sync -> FirstRunStep.Hand
            FirstRunStep.Hand -> FirstRunStep.Library
            else -> FirstRunStep.Welcome
        }
    }
    fun afterHand() {
        when (place) {
            Place.Device -> step = FirstRunStep.Sync
            Place.Folder -> onFinish(FirstRunEnd.Folder)
            Place.Pair -> onFinish(FirstRunEnd.Pair)
        }
    }
    BackHandler(enabled = step != FirstRunStep.Welcome) { back() }
    Box(Modifier.fillMaxSize().background(ink.surface).testTag("onboarding")) {
        if (step == FirstRunStep.Welcome) WelcomeAura(Modifier.matchParentSize())
        Column(Modifier.fillMaxSize().systemBarsPadding()) {
            if (step != FirstRunStep.Welcome) {
                TopRow(
                    step = step,
                    withSync = withSync,
                    onBack = ::back,
                    onSkip = { if (step == FirstRunStep.Hand) afterHand() else onFinish(FirstRunEnd.Library) },
                )
            }
            BoxWithConstraints(Modifier.fillMaxWidth().weight(1f)) {
                val tablet = maxWidth >= 600.dp
                Column(
                    horizontalAlignment = Alignment.CenterHorizontally,
                    modifier = Modifier.fillMaxSize().verticalScroll(rememberScrollState()),
                ) {
                    Column(
                        verticalArrangement = Arrangement.spacedBy(if (step == FirstRunStep.Welcome) 16.dp else Spacing.s5),
                        modifier = Modifier
                            .widthIn(max = columnWidth(step, tablet))
                            .fillMaxWidth()
                            .padding(start = Spacing.s4, end = Spacing.s4, bottom = Spacing.s8),
                    ) {
                        when (step) {
                            FirstRunStep.Welcome -> Welcome(
                                tablet,
                                onStart = { step = FirstRunStep.Library },
                                onPair = {
                                    place = Place.Pair
                                    step = FirstRunStep.Library
                                },
                            )
                            FirstRunStep.Library -> PlaceStep(place, folderOffered, { place = it }) { step = FirstRunStep.Hand }
                            FirstRunStep.Hand -> HandStep(onContinue = ::afterHand)
                            FirstRunStep.Sync -> ChooseSyncStep(
                                onContinue = { pick -> onSync?.invoke(pick) ?: onFinish(FirstRunEnd.Sync) },
                            )
                        }
                    }
                }
            }
        }
    }
}

/** Phone 412 and tablet 560 as on the boards; the hand step keeps the width its two columns need. */
private fun columnWidth(step: FirstRunStep, tablet: Boolean): Dp = when (step) {
    FirstRunStep.Hand -> 960.dp
    // The tablet welcome's promises sit in one row that reaches past the 560 column (Tablet-FirstRun).
    FirstRunStep.Welcome -> if (tablet) 680.dp else 444.dp
    else -> if (tablet) 560.dp else 444.dp
}

/** Back, the step bar ("Step n of m" for TalkBack) and Skip or Not now, as the steps after the welcome have it. */
@Composable
private fun TopRow(step: FirstRunStep, withSync: Boolean, onBack: () -> Unit, onSkip: () -> Unit) {
    val ink = LocalInkColors.current
    val (n, of) = FirstRunSteps.label(step, withSync)
    val label = stringResource(R.string.onb_step, n, of)
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
        modifier = Modifier.fillMaxWidth().height(Size.toolbarHeight).padding(horizontal = Spacing.s1),
    ) {
        InkIconButton(painterResource(R.drawable.ic_back), stringResource(R.string.back), onBack, modifier = Modifier.testTag("onboardingBack"), tint = ink.onSurface)
        Row(
            horizontalArrangement = Arrangement.spacedBy(6.dp),
            modifier = Modifier
                .weight(1f)
                .testTag("onboardingStep")
                .clearAndSetSemantics { contentDescription = label },
        ) {
            repeat(of) { i ->
                Box(
                    Modifier
                        .weight(1f)
                        .height(4.dp)
                        .clip(RoundedCornerShape(2.dp))
                        .background(if (i < n) ink.accentFill else ink.surfaceSunken),
                )
            }
        }
        if (FirstRunSteps.canSkip(step)) {
            InkButton(
                stringResource(if (step == FirstRunStep.Sync) R.string.onb_not_now else R.string.onb_skip),
                onSkip,
                style = InkButtonStyle.Quiet,
                modifier = Modifier.heightIn(min = Size.hitTarget).testTag("onboardingSkip"),
            )
        } else {
            Spacer(Modifier.width(Size.hitTarget))
        }
    }
}

@Composable
private fun Welcome(tablet: Boolean, onStart: () -> Unit, onPair: () -> Unit) {
    val ink = LocalInkColors.current
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        modifier = Modifier.fillMaxWidth().padding(top = if (tablet) 48.dp else 40.dp),
    ) {
        ArchTile(if (tablet) 88.dp else 72.dp)
        Signature(Modifier.padding(top = Spacing.s3).width(200.dp).height(56.dp))
        // Tracking and capitals are for Latin script; spaced-out Arabic letters lose their joins.
        val ltr = LocalLayoutDirection.current == LayoutDirection.Ltr
        val eyebrow = stringResource(R.string.lumen_fr_eyebrow)
        Text(
            if (ltr) eyebrow.uppercase() else eyebrow,
            style = MaterialTheme.typography.labelSmall.copy(letterSpacing = if (ltr) 0.6.sp else 0.sp),
            color = ink.accent,
            modifier = Modifier.padding(top = Spacing.s2),
        )
        Headline(tablet, Modifier.padding(top = 10.dp, bottom = 4.dp))
    }
    val promises = listOf(
        R.drawable.ic_lumen_fr_description to R.string.lumen_fr_file,
        R.drawable.ic_lumen_fr_cloud_off to R.string.lumen_fr_offline,
        R.drawable.ic_lumen_fr_move_to_inbox to R.string.lumen_fr_bring,
    )
    if (tablet) {
        Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s5), modifier = Modifier.fillMaxWidth().padding(horizontal = 4.dp).testTag("onboardingPromises")) {
            promises.forEachIndexed { i, (icon, text) -> Promise(icon, text, i, Modifier.weight(1f)) }
        }
    } else {
        Column(verticalArrangement = Arrangement.spacedBy(Spacing.s3), modifier = Modifier.fillMaxWidth().padding(horizontal = 4.dp).testTag("onboardingPromises")) {
            promises.forEachIndexed { i, (icon, text) -> Promise(icon, text, i, Modifier.fillMaxWidth()) }
        }
    }
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(Spacing.s2),
        modifier = Modifier.fillMaxWidth().lumenStagger(promises.size),
    ) {
        LocalAppSettings.current?.let { WelcomeLanguage(it) }
        InkButton(
            onClick = onStart,
            modifier = Modifier.widthIn(max = 528.dp).fillMaxWidth().heightIn(min = 56.dp).testTag("onboardingStart"),
        ) {
            Text(stringResource(R.string.lumen_fr_start), style = MaterialTheme.typography.titleMedium,
                fontWeight = FontWeight.SemiBold, textAlign = TextAlign.Center)
        }
        InkButton(
            onClick = onPair,
            modifier = Modifier.widthIn(max = 528.dp).fillMaxWidth().heightIn(min = 56.dp)
                .background(LumenTones.secondary(ink), CircleShape).testTag("welcomePair"),
            style = InkButtonStyle.Quiet,
        ) {
            Text(stringResource(R.string.lumen_fr_returning), color = LumenTones.onSecondary(ink),
                style = MaterialTheme.typography.titleMedium, textAlign = TextAlign.Center)
        }
        Text(
            stringResource(R.string.lumen_fr_privacy), Modifier.padding(top = Spacing.s3).testTag("welcomePrivacy"),
            style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted, textAlign = TextAlign.Center,
        )
    }
}

/**
 * "Your notes, by pen, / in plain files." in the display size; the second line in the accent. Read as the one
 * sentence it is.
 */
@Composable
private fun Headline(tablet: Boolean, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    val first = stringResource(R.string.lumen_fr_headline_first)
    val second = stringResource(R.string.lumen_fr_headline_second)
    val arabic = LocalConfiguration.current.locales[0].language == "ar"
    val display = MaterialTheme.typography.displaySmall
    val style = display.copy(
        fontFamily = if (arabic) ArabicHeadline else display.fontFamily,
        lineHeightStyle = LineHeightStyle(LineHeightStyle.Alignment.Center, LineHeightStyle.Trim.None),
        fontWeight = FontWeight.Bold,
        fontSize = if (tablet) 56.sp else 40.sp,
        lineHeight = when {
            arabic -> if (tablet) 67.sp else 48.sp
            tablet -> 58.sp
            else -> 42.sp
        },
        letterSpacing = if (arabic) 0.sp else if (tablet) (-2).sp else (-1.2).sp,
        textAlign = TextAlign.Center,
    )
    val accent = if (LumenGlowLight.shows(ink)) {
        val colors = if (ink.surface.luminance() < 0.5f) LumenBrandArt.headlineDark else LumenBrandArt.headlineLight
        SpanStyle(brush = Brush.horizontalGradient(colors))
    } else SpanStyle(color = ink.accent)
    Text(
        buildAnnotatedString {
            append(first)
            append('\n')
            withStyle(accent) { append(second) }
        },
        style = style, color = ink.onSurface, modifier = modifier.semantics { heading() },
    )
}

private val ArabicHeadline = FontFamily(Font(R.font.lumen_firstrun_arabic_bold, FontWeight.Bold))

/** One promise under the headline: an accent icon and its line; they arrive one after another. */
@Composable
private fun Promise(@DrawableRes icon: Int, @StringRes text: Int, index: Int, modifier: Modifier) {
    val ink = LocalInkColors.current
    Row(
        horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
        verticalAlignment = Alignment.CenterVertically,
        modifier = modifier.lumenStagger(index),
    ) {
        Icon(painterResource(icon), contentDescription = null, tint = ink.accent, modifier = Modifier.size(22.dp))
        Text(stringResource(text), style = MaterialTheme.typography.bodyLarge.copy(fontSize = 15.sp, lineHeight = 20.sp, letterSpacing = 0.sp), color = ink.onSurface)
    }
}

/** The same per-app language setting as Settings › General, each language named in itself. */
@Composable
private fun WelcomeLanguage(settings: AppSettings) {
    val current = LanguageChoice.forWelcome(LocalConfiguration.current.locales[0]?.toLanguageTag())
    val choices = LanguageChoice.entries.filterNot { it == LanguageChoice.System }
    val ink = LocalInkColors.current
    FlowRow(
        Modifier.widthIn(max = 528.dp).fillMaxWidth().padding(horizontal = 4.dp)
            .padding(bottom = 8.dp).testTag("onboardingLanguage"),
        horizontalArrangement = Arrangement.spacedBy(10.dp, Alignment.CenterHorizontally),
        itemVerticalAlignment = Alignment.CenterVertically,
    ) {
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
            Icon(painterResource(R.drawable.ic_lumen_fr_translate), null, Modifier.size(20.dp), tint = ink.onSurfaceMuted)
            Text(stringResource(R.string.lumen_fr_language), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
        }
        FlowRow(Modifier.selectableGroup(), horizontalArrangement = Arrangement.spacedBy(2.dp)) {
            choices.forEach { choice ->
                val selected = choice == current
                Box(
                    Modifier.widthIn(min = 48.dp).heightIn(min = 48.dp).clip(CircleShape)
                        .selectable(selected, role = Role.RadioButton) { settings.updateLanguage(choice) }
                        .testTag("onboarding-language-${choice.name}"),
                    contentAlignment = Alignment.Center,
                ) {
                    Text(
                        languageLabel(choice),
                        Modifier.background(if (selected) ink.accentFill else LumenTones.secondary(ink), CircleShape)
                            .padding(horizontal = 12.dp, vertical = 6.dp),
                        style = MaterialTheme.typography.labelLarge.copy(fontSize = 13.sp, lineHeight = 20.sp, fontWeight = FontWeight.SemiBold),
                        color = if (selected) ink.onAccentFill else LumenTones.onSecondary(ink),
                    )
                }
            }
        }
    }
}

@Composable
private fun PlaceStep(place: Place, folderOffered: Boolean, onPick: (Place) -> Unit, onContinue: () -> Unit) {
    val ink = LocalInkColors.current
    Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
        Text(
            stringResource(R.string.onb_place_title),
            style = MaterialTheme.typography.headlineMedium,
            color = ink.onSurface,
            modifier = Modifier.semantics { heading() },
        )
        Text(stringResource(R.string.lumen_fr_place_sub), style = MaterialTheme.typography.bodyLarge, color = ink.onSurfaceMuted)
    }
    Column(verticalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.selectableGroup()) {
        PlaceCard(place == Place.Device, R.drawable.ic_device, R.string.onb_place_device, R.string.onb_place_device_detail, "onboarding-device") { onPick(Place.Device) }
        if (folderOffered) {
            PlaceCard(place == Place.Folder, R.drawable.ic_folder, R.string.onb_place_folder, R.string.onb_place_folder_detail, "onboarding-folder") { onPick(Place.Folder) }
        }
        PlaceCard(place == Place.Pair, R.drawable.ic_qr, R.string.onb_place_pair, R.string.onb_place_pair_detail, "onboarding-pair") { onPick(Place.Pair) }
    }
    InkButton(
        stringResource(R.string.onb_continue),
        onContinue,
        modifier = Modifier.fillMaxWidth().heightIn(min = 56.dp).padding(top = Spacing.s2).testTag("onboardingNext"),
    )
}

/**
 * A choice as a Lumen card: the icon in a soft tile, title and line, a radio at the end. Selected: the accent
 * container with a 2 dp accent edge, so the state never rests on the soft fill alone.
 */
@Composable
private fun PlaceCard(selected: Boolean, @DrawableRes icon: Int, @StringRes title: Int, @StringRes detail: Int, tag: String, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    val shape = RoundedCornerShape(LumenSurfaces.cardRadius)
    val card = if (selected) {
        Modifier.clip(shape).background(ink.accentContainer, shape).border(2.dp, ink.accent, shape)
    } else {
        Modifier.lumenCard()
    }
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.s4),
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 72.dp)
            .then(card)
            .selectable(selected = selected, role = Role.RadioButton, onClick = onClick)
            .padding(horizontal = Spacing.s4, vertical = 14.dp)
            .testTag(tag),
    ) {
        Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier.size(44.dp).clip(RoundedCornerShape(12.dp)).background(if (selected) ink.surfaceRaised else ink.surfaceSunken),
        ) {
            Icon(painterResource(icon), contentDescription = null, tint = if (selected) ink.accent else ink.onSurface, modifier = Modifier.size(24.dp))
        }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(stringResource(title), style = MaterialTheme.typography.titleMedium, color = if (selected) ink.onAccentContainer else ink.onSurface)
            Text(stringResource(detail), style = MaterialTheme.typography.bodyMedium, color = if (selected) ink.onAccentContainer else ink.onSurfaceMuted)
        }
        RadioMark(selected)
    }
}

/** The radio's look only; the row is the control (selectable with Role.RadioButton). */
@Composable
private fun RadioMark(selected: Boolean) {
    val ink = LocalInkColors.current
    Canvas(Modifier.size(22.dp)) {
        val r = size.minDimension / 2f
        drawCircle(if (selected) ink.accent else ink.outlineStrong, radius = r - 1.dp.toPx(), style = Stroke(2.dp.toPx()))
        if (selected) drawCircle(ink.accent, radius = r * 0.45f)
    }
}

/**
 * The Lumen Arch on its tile, drawn as one stroke: the arch's outline draws itself, then the arch fills in white with
 * the yellow door and the accent dot (design/logo, the 120 grid of the app icon). Reduce motion and e-ink: the mark,
 * whole, at once.
 */
@Composable
private fun ArchTile(size: Dp) {
    val ink = LocalInkColors.current
    val named = Motion.emphasized.inMode(lumenMotionMode())?.takeIf { inkAnimates() && lumenMotionMode() == LumenMotionMode.Full }
    val drawn = remember { Animatable(if (named == null) 1f else 0f) }
    val filled = remember { Animatable(if (named == null) 1f else 0f) }
    LaunchedEffect(Unit) {
        if (named == null) return@LaunchedEffect
        drawn.animateTo(1f, androidx.compose.animation.core.tween(ARCH_DRAW_MS, easing = Motion.easeInOut))
        filled.animateTo(1f, named.spec())
    }
    val arch = remember { Path() }
    val part = remember { Path() }
    val door = remember { Path() }
    val shape = RoundedCornerShape(size * 0.225f)
    val colorMark = LumenGlowLight.shows(ink)
    val tile = if (colorMark) Modifier.shadow(5.dp, shape)
        .background(Brush.linearGradient(LumenBrandArt.tile))
        .background(Brush.verticalGradient(0f to LumenBrandArt.highlight.first(), 0.5f to Color.Transparent))
    else Modifier.background(ink.accentFill, shape)
    val archColor = if (colorMark) LumenBrandArt.arch else ink.onAccentFill
    Box(
        Modifier
            .size(size)
            .then(tile).clip(shape)
            .testTag("lumenFirstRunMark"),
    ) {
        Canvas(Modifier.matchParentSize()) {
            val k = this.size.minDimension / 120f
            archPath(arch, k, 32f, 88f, 30f, 96f)
            archPath(door, k, 50.5f, 69.5f, 63.5f, 96f)
            val measure = PathMeasure()
            measure.setPath(arch, false)
            part.reset()
            measure.getSegment(0f, measure.length * drawn.value, part, true)
            drawPath(arch, archColor, alpha = filled.value)
            drawPath(part, archColor, style = Stroke(width = 4f * k, join = StrokeJoin.Round, cap = StrokeCap.Round))
            drawPath(door, if (colorMark) LumenBrandArt.door else InkTokens.Ink.hlYellow, alpha = filled.value)
            drawCircle(if (colorMark) LumenBrandArt.tile[1] else ink.accentFill, radius = 5.5f * k, center = Offset(60f * k, 46f * k), alpha = filled.value)
        }
    }
}

/** A round-topped arch from ([x0], [bottom]) up to [top] and back down to ([x1], [bottom]), in a 120 grid scaled by [k]. */
private fun archPath(path: Path, k: Float, x0: Float, x1: Float, top: Float, bottom: Float) {
    val r = (x1 - x0) / 2f
    path.reset()
    path.moveTo(x0 * k, bottom * k)
    path.lineTo(x0 * k, (top + r) * k)
    path.arcTo(Rect(x0 * k, top * k, x1 * k, (top + 2 * r) * k), 180f, 180f, false)
    path.lineTo(x1 * k, bottom * k)
    path.close()
}

/** The welcome's handwriting flourish, a single pen line that writes itself after the mark. Decoration only. */
@Composable
private fun Signature(modifier: Modifier) {
    val ink = LocalInkColors.current
    val animates = inkAnimates() && lumenMotionMode() == LumenMotionMode.Full
    val drawn = remember { Animatable(if (animates) 0f else 1f) }
    LaunchedEffect(Unit) {
        if (!animates) return@LaunchedEffect
        kotlinx.coroutines.delay(ARCH_DRAW_MS.toLong() / 2)
        drawn.animateTo(1f, androidx.compose.animation.core.tween(SIGNATURE_DRAW_MS, easing = Motion.easeOut))
    }
    val line = remember { Path() }
    val part = remember { Path() }
    Canvas(modifier) {
        val sx = size.width / 200f
        val sy = size.height / 56f
        line.reset()
        line.moveTo(6f * sx, 40f * sy)
        // The board's scribble (M6 40 C 22 10, 34 10, 40 34 S ...), as cubic pieces with the smooth points mirrored.
        val pts = floatArrayOf(
            22f, 10f, 34f, 10f, 40f, 34f,
            46f, 58f, 58f, 52f, 66f, 26f,
            74f, 0f, 88f, 8f, 96f, 34f,
            104f, 60f, 118f, 50f, 128f, 24f,
            138f, -2f, 150f, 10f, 160f, 32f,
            170f, 54f, 182f, 44f, 194f, 18f,
        )
        for (i in pts.indices step 6) {
            line.cubicTo(pts[i] * sx, pts[i + 1] * sy, pts[i + 2] * sx, pts[i + 3] * sy, pts[i + 4] * sx, pts[i + 5] * sy)
        }
        val measure = PathMeasure()
        measure.setPath(line, false)
        part.reset()
        measure.getSegment(0f, measure.length * drawn.value, part, true)
        drawPath(part, ink.tint, style = Stroke(width = 4.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
    }
}

/**
 * The aura of the welcome: the one Lumen light, filling the page. A large light rises from the bottom edge with three
 * thin horizon rings, a soft light at the top start and three sparks. It breathes on Motion.breathe; with Reduce motion
 * it holds still, and where the glow token is transparent (high contrast, e-ink) there is none.
 */
@Composable
private fun WelcomeAura(modifier: Modifier) {
    val ink = LocalInkColors.current
    if (!LumenGlowLight.shows(ink)) return
    // The kit's breathe loop (0.45 to 1 light, still with Reduce motion), as 0 to 1 for the rise of the light.
    val light = rememberLumenBreathe(live = true)
    Canvas(modifier.testTag("lumenFirstRunAura")) {
        drawAura(ink.glow, ink.tint, ink.onSurface, (light() - LumenMotion.BREATHE_LOW_ALPHA) / (1f - LumenMotion.BREATHE_LOW_ALPHA))
    }
}

private fun DrawScope.drawAura(glow: Color, tint: Color, mask: Color, breath: Float) {
    val w = size.width
    val h = size.height
    val tablet = w >= 600.dp.toPx()
    // The rising light: its centre sits below the bottom edge; on a breath it grows 6 % and lifts 14 dp.
    val radius = (if (tablet) 650.dp else 460.dp).toPx() * (1f + 0.06f * breath)
    softLight(glow, mask, Offset(w / 2f, h - 14.dp.toPx() * breath), radius, 0f to 1f, 0.38f to 0.5f, 0.62f to 0.16f, 0.78f to 0f)
    // The soft light at the top start (physical: the aura does not mirror, as on the boards).
    softLight(glow, mask, Offset(100.dp.toPx(), 120.dp.toPx()), 260.dp.toPx(), 0f to 0.7f, 1f to 0f)
    // Horizon rings around the bottom centre.
    val ringCenter = Offset(w / 2f, h)
    val rings = if (tablet) listOf(350.dp, 500.dp, 660.dp) else listOf(220.dp, 320.dp, 430.dp)
    rings.forEachIndexed { i, r ->
        drawCircle(tint, r.toPx(), ringCenter, alpha = 0.24f * (1f - 0.3f * i), style = Stroke(1.dp.toPx()))
    }
    // Sparks.
    listOf(Triple(0.16f, 0.24f, 3.dp), Triple(0.83f, 0.16f, 2.dp), Triple(0.9f, 0.74f, 2.dp)).forEach { (x, y, r) ->
        val c = Offset(w * x, h * y)
        softLight(tint, mask, c, r.toPx() * 4f, 0f to 0.45f, 1f to 0f)
        drawCircle(tint, r.toPx(), c)
    }
}

/**
 * A round light in [color] that fades out by [stops] (fraction of the radius to strength). The fade is an alpha mask
 * in its own layer, so the light thins toward clear instead of toward grey; [mask] is any opaque color, only its
 * alpha counts. The mask covers the square past the circle: a round mask would be smoothed along the same edge as the
 * light and leave a thin ring of color there.
 */
internal fun DrawScope.softLight(color: Color, mask: Color, center: Offset, radius: Float, vararg stops: Pair<Float, Float>) {
    val bounds = Rect(center, radius)
    drawIntoCanvas { canvas ->
        canvas.saveLayer(bounds, Paint())
        drawCircle(color, radius, center)
        val fade = stops.map { (at, strength) -> at to lerp(Color.Transparent, mask, strength) }.toTypedArray()
        val square = bounds.inflate(2f)
        drawRect(Brush.radialGradient(*fade, center = center, radius = radius), square.topLeft, square.size, blendMode = BlendMode.DstIn)
        canvas.restore()
    }
}

private const val ARCH_DRAW_MS = 900
private const val SIGNATURE_DRAW_MS = 1200
