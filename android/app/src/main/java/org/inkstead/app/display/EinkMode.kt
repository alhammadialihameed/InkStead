// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.display

import android.content.Context
import android.graphics.drawable.ColorDrawable
import android.os.Build
import android.provider.Settings
import androidx.activity.ComponentActivity
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.LocalMinimumInteractiveComponentSize
import androidx.compose.material3.LocalRippleConfiguration
import androidx.compose.material3.RippleConfiguration
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.MonotonicFrameClock
import androidx.compose.runtime.Recomposer
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.MotionDurationScale
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.platform.AndroidUiDispatcher
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.lifecycle.DefaultLifecycleObserver
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.lifecycleScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import org.inkstead.app.R
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.LocalWindowTint
import java.util.Calendar
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle

/**
 * How fast animations run in the app's compositions: not at all in e-ink mode, where each frame
 * is a refresh of the panel, and otherwise at the system's animator duration scale, which
 * "Remove animations" sets to 0 (the window recomposer that this one replaces would apply it).
 * Every animation reads it when it starts.
 */
object EinkMotion : MotionDurationScale {
    @Volatile
    var off = false

    /** Settings.Global.ANIMATOR_DURATION_SCALE, read each time the activity resumes. */
    @Volatile
    var systemScale = 1f

    /** Settings › Accessibility › Reduce motion: nothing slides or zooms, as with "Remove animations". */
    @Volatile
    var reduce = false

    /** Motion "Off" (`a11y.reduceMotionOff`): animations run even when the system's scale is 0. */
    @Volatile
    var always = false

    override val scaleFactor: Float get() = when {
        off || reduce -> 0f
        always && systemScale == 0f -> 1f
        else -> systemScale
    }

    /** Reads the system's animator duration scale; 1 when it can't be read. */
    fun readSystemScale(context: Context) {
        systemScale = runCatching {
            Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f)
        }.getOrDefault(1f).coerceAtLeast(0f)
    }
}

/**
 * A recomposer for the activity's content that runs effects with [EinkMotion], so e-ink mode
 * stops every Compose animation (dialogs and popups too, which compose under the same parent).
 */
fun ComponentActivity.einkAwareRecomposer(): Recomposer {
    val context = AndroidUiDispatcher.CurrentThread + EinkMotion
    check(context[MonotonicFrameClock] != null)
    val recomposer = Recomposer(context)
    lifecycleScope.launch(context) { recomposer.runRecomposeAndApplyChanges() }
    lifecycle.addObserver(object : DefaultLifecycleObserver {
        override fun onDestroy(owner: LifecycleOwner) {
            recomposer.cancel()
        }
    })
    return recomposer
}

/** No ripples and larger touch targets in e-ink mode. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun EinkEnvironment(on: Boolean, content: @Composable () -> Unit) {
    SideEffect { EinkMotion.off = on }
    CompositionLocalProvider(
        LocalRippleConfiguration provides if (on) null else RippleConfiguration(),
        LocalMinimumInteractiveComponentSize provides if (on) InkTokens.Size.hitTargetEink else InkTokens.Size.hitTarget.coerceAtLeast(LocalMinimumInteractiveComponentSize.current),
        content = content,
    )
}

/** The smallest tap target in the current mode. */
val DisplaySettings.hitTarget get() = if (eink) InkTokens.Size.hitTargetEink else InkTokens.Size.hitTarget

private fun minuteNow(): Int = Calendar.getInstance().let { it.get(Calendar.HOUR_OF_DAY) * 60 + it.get(Calendar.MINUTE) }

/**
 * The eye comfort tint of the moment, transparent when off; it changes when the schedule starts
 * or ends. [resumed] changes each time the activity comes back. MainActivity provides it as
 * [LocalWindowTint], for the activity's window and for every sheet, dialog and menu.
 */
@Composable
fun rememberComfortTint(display: DisplaySettings, resumed: Int, rules: DisplayRules = DisplayBridge.rules): Color {
    // Sunset to sunrise (flow 8): today's estimated times stand in for the fixed ones; read again with the minute.
    var minute by remember { mutableIntStateOf(minuteNow()) }
    val comfort = remember(display.eyeComfort, display.eyeComfortSunset, minute / 60) { SunTimes.schedule(display.eyeComfort, display.eyeComfortSunset) }
    // Back from the background the time may have passed an edge of the schedule.
    LaunchedEffect(comfort, resumed) {
        while (true) {
            minute = minuteNow()
            val wait = rules.minutesToChange(comfort, minute) ?: break
            val second = Calendar.getInstance().get(Calendar.SECOND)
            delay((wait * 60L - second).coerceAtLeast(1) * 1000L)
        }
    }
    return rules.tint(comfort, minute).color()
}

/** The core's tint as a Compose color. */
internal fun ComfortTint.color(): Color =
    if (alpha <= 0) Color.Transparent else Color(red.toFloat(), green.toFloat(), blue.toFloat(), alpha.toFloat())

/**
 * Lays [LocalWindowTint] over the activity's window: the foreground of its root view, which takes
 * no touches. Sheets, dialogs and menus are windows of their own and tint themselves (InkWindows).
 */
@Composable
fun EyeComfortLayer() {
    val view = LocalView.current
    val tint = LocalWindowTint.current
    DisposableEffect(view, tint) {
        val root = view.rootView
        root.foreground = if (tint.alpha > 0f) ColorDrawable(tint.toArgb()) else null
        onDispose { root.foreground = null }
    }
}

/** Offers e-ink mode once on a device the core recognises as e-ink (Boox, reMarkable and the like). */
@Composable
fun EinkOffer(display: DisplaySettings) {
    var show by remember {
        mutableStateOf(display.shouldOfferEink(Build.MANUFACTURER ?: "", Build.BRAND ?: "", Build.MODEL ?: "", Build.DEVICE ?: ""))
    }
    if (!show) return
    InkAlertDialog(
        onDismissRequest = {
            display.declineEink()
            show = false
        },
        title = { Text(stringResource(R.string.eink_offer_title)) },
        text = { Text(stringResource(R.string.eink_offer_body)) },
        confirmButton = {
            InkButton(stringResource(R.string.eink_offer_on), {
                display.updateEink(true)
                show = false
            }, style = InkButtonStyle.Quiet, modifier = androidx.compose.ui.Modifier.testTag("einkOfferOn"))
        },
        dismissButton = {
            InkButton(stringResource(R.string.eink_offer_not_now), {
                display.declineEink()
                show = false
            }, style = InkButtonStyle.Quiet)
        },
    )
}
