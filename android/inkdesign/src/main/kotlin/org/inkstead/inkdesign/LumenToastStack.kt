// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.MutableTransitionState
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Snackbar
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshots.SnapshotStateList
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalAccessibilityManager
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay
import org.inkstead.app.design.InkTokens.Motion
import org.inkstead.app.design.LocalEink
import org.inkstead.app.design.LocalInkColors

/** One toast of a [LumenToastState]: a sentence and at most one action, usually Undo. */
@Stable
class LumenToast internal constructor(
    val id: Long,
    val message: String,
    val actionLabel: String?,
    internal val onAction: () -> Unit,
) {
    /** Set when it starts to leave; the stack drops it once it has gone. */
    var leaving: Boolean by mutableStateOf(false)
        internal set
}

/**
 * The toasts of one window, in the order they came (toast-stack.json): at most two show, the newest in front; a third
 * replaces the one behind. Only the front one can be used.
 */
@Stable
class LumenToastState {
    private var nextId = 0L

    /** Every toast still on screen, leaving ones included, oldest first. */
    val toasts: SnapshotStateList<LumenToast> = mutableStateListOf()

    /** The toasts that stay, oldest first: never more than [MAX_SHOWN]. */
    val shown: List<LumenToast> get() = toasts.filter { !it.leaving }

    /** The toast in front, the one that can be used. */
    val front: LumenToast? get() = shown.lastOrNull()

    /** Shows [message] in front; with [actionLabel] (Undo), [onAction] runs once when it is used. */
    fun show(message: String, actionLabel: String? = null, onAction: () -> Unit = {}): LumenToast {
        val toast = LumenToast(nextId++, message, actionLabel, onAction)
        val staying = shown
        // The oldest steps out so no more than two stay.
        staying.take((staying.size + 1 - MAX_SHOWN).coerceAtLeast(0)).forEach { it.leaving = true }
        toasts += toast
        return toast
    }

    /** Starts [toast] leaving. */
    fun dismiss(toast: LumenToast) {
        toast.leaving = true
    }

    /** The front toast's action: it runs once and the toast leaves (the action never shows dimmed). */
    fun act(toast: LumenToast) {
        if (toast.leaving || toast != front) return
        toast.onAction()
        dismiss(toast)
    }

    /** Drops [toast] once its exit has finished. */
    internal fun drop(toast: LumenToast) {
        toasts.remove(toast)
    }

    companion object {
        const val MAX_SHOWN: Int = 2
    }
}

/** How the toast behind the front one steps back (toast-stack.json, Older toast). */
object LumenToastBehind {
    /** 10 dp higher. */
    val rise = 10.dp
    const val SCALE: Float = 0.94f
    const val ALPHA: Float = 0.5f
}

/**
 * Toast stack (group 3, `design/elements/toast-stack.json`): the Lumen way toasts follow each other, two deep. Each is
 * the Toast element (an inverted capsule with one sentence and at most one action, Undo, in bold text); the older one
 * steps back 10 dp and to 94 % behind the new one and cannot be used. A toast rises in (Motion.toast) and stays
 * [Motion.toastHold] ms through [hold] (the app passes its pen-aware hold), or until dismissed while TalkBack is on and
 * it has an action. Reduce motion: the reduced crossfade, and no toast behind; e-ink: at once, Undo underlined.
 * Android ladder step: native, the Material 3 Snackbar in the element's colors, stacked by us.
 */
@Composable
fun LumenToastStack(
    state: LumenToastState,
    modifier: Modifier = Modifier,
    hold: suspend () -> Unit = { delay(Motion.toastHold.toLong()) },
) {
    val mode = lumenMotionMode()
    val a11y = LocalAccessibilityManager.current
    Box(modifier, contentAlignment = Alignment.BottomCenter) {
        val front = state.front
        for (toast in state.toasts) {
            key(toast.id) {
                val visible = remember { MutableTransitionState(false) }
                visible.targetState = !toast.leaving
                if (visible.isIdle && !visible.currentState && toast.leaving) {
                    LaunchedEffect(Unit) { state.drop(toast) }
                }
                LaunchedEffect(Unit) {
                    val wanted = Motion.toastHold.toLong()
                    val recommended = a11y?.calculateRecommendedTimeoutMillis(wanted, containsText = true, containsControls = toast.actionLabel != null) ?: wanted
                    if (recommended == wanted) hold() else if (recommended != Long.MAX_VALUE) delay(recommended) else return@LaunchedEffect
                    state.dismiss(toast)
                }
                val behind = toast != front && !toast.leaving
                val step = remember { Animatable(0f) }
                LaunchedEffect(behind, mode) {
                    val named = Motion.toast.takeIf { mode == LumenMotionMode.Full }
                    val to = if (behind) 1f else 0f
                    if (named == null) step.snapTo(to) else step.animateTo(to, named.spec<Float>())
                }
                // Reduce motion and e-ink: only the front toast shows.
                val hidden = behind && mode != LumenMotionMode.Full
                AnimatedVisibility(
                    visibleState = visible,
                    enter = lumenToastRiseIn(),
                    exit = lumenToastSinkOut(),
                ) {
                    LumenToastView(
                        toast = toast,
                        onAction = { state.act(toast) },
                        modifier = Modifier
                            .graphicsLayer {
                                val s = step.value
                                translationY = -LumenToastBehind.rise.toPx() * s
                                val scale = 1f - (1f - LumenToastBehind.SCALE) * s
                                scaleX = scale
                                scaleY = scale
                                alpha = if (hidden) 0f else 1f - (1f - LumenToastBehind.ALPHA) * s
                            }
                            .then(if (behind) Modifier.clearAndSetSemantics {} else Modifier.semantics { liveRegion = LiveRegionMode.Polite }),
                        usable = !behind,
                    )
                }
            }
        }
    }
}

/** One toast of the stack: the Toast element's capsule with its message and its action. */
@Composable
private fun LumenToastView(toast: LumenToast, onAction: () -> Unit, modifier: Modifier, usable: Boolean) {
    val ink = LocalInkColors.current
    val eink = LocalEink.current
    // Undo in accent-inverse, semibold; in e-ink the toast's text color, underlined.
    val actionColor = if (eink) ToastStackTokens.text(ink) else ToastStackTokens.action(ink)
    Snackbar(
        modifier = modifier.padding(horizontal = 16.dp, vertical = 12.dp).widthIn(max = 560.dp),
        shape = RoundedCornerShape(999.dp),
        containerColor = ToastStackTokens.container(ink),
        contentColor = ToastStackTokens.text(ink),
        action = toast.actionLabel?.let { label ->
            {
                TextButton(
                    onClick = onAction,
                    enabled = usable,
                    colors = ButtonDefaults.textButtonColors(
                        contentColor = actionColor,
                        // The toast behind is never dimmed: it fades as a whole and takes no touch.
                        disabledContentColor = actionColor,
                    ),
                ) {
                    Text(
                        label,
                        fontWeight = FontWeight.SemiBold,
                        textDecoration = if (eink) TextDecoration.Underline else null,
                    )
                }
            }
        },
    ) {
        Text(toast.message, style = MaterialTheme.typography.bodyMedium)
    }
}
