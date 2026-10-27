// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type

/**
 * Whether an activation key (Enter, Space, the D-pad centre) may press the focused button.
 *
 * With a hardware keyboard, the first Enter in a reader whose focus nobody chose moves the
 * focus to the first button in the bar, Back, and the next Enter presses it: the PDF closed "by
 * itself" right after Go to page (C7). Activation keys count only after the user moved the
 * focus on purpose (Tab or an arrow key); until then a reader swallows them.
 */
object KeyGuard {
    private val navigationKeys = setOf(Key.Tab, Key.DirectionUp, Key.DirectionDown, Key.DirectionLeft, Key.DirectionRight)
    private val activationKeys = setOf(Key.Enter, Key.NumPadEnter, Key.Spacebar, Key.DirectionCenter)

    /** What to do with [key]: true when it moves the focus on purpose. */
    fun isNavigation(key: Key): Boolean = key in navigationKeys

    /** True when [key] would press the focused button. */
    fun isActivation(key: Key): Boolean = key in activationKeys

    /** True when the event must be swallowed: an activation key before any deliberate focus move. */
    fun swallow(key: Key, navigated: Boolean): Boolean = isActivation(key) && !navigated
}

/** Whether the user moved the keyboard focus on purpose in this screen. */
class KeyNavigation {
    var navigated by mutableStateOf(false)
}

/** Notes Tab and arrow keys anywhere in the screen; put it on the screen's root. */
fun Modifier.trackKeyNavigation(nav: KeyNavigation): Modifier = onPreviewKeyEvent { e ->
    if (KeyGuard.isNavigation(e.key) && e.type == KeyEventType.KeyDown) nav.navigated = true
    false
}

/**
 * Swallows Enter, Space and the D-pad centre aimed at the buttons inside, until [nav] says
 * the user moved the focus on purpose ([KeyGuard]). Put it on a toolbar, not on a screen with
 * text fields, which need Enter and Space.
 */
fun Modifier.guardActivationKeys(nav: KeyNavigation): Modifier = onPreviewKeyEvent { e ->
    KeyGuard.swallow(e.key, nav.navigated)
}
