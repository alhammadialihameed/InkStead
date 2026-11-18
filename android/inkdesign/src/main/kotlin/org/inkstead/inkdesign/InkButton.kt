// SPDX-License-Identifier: GPL-3.0-or-later

// Provisional: a thin wrapper around the platform control with its default look, pending the
// element page in #308 (Button / Text field / Segmented control). Its final look comes when #308
// is approved.

package org.inkstead.inkdesign

import androidx.compose.material3.Button
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.painter.Painter

/** How much a button stands out. */
enum class InkButtonVariant {
    /** The one main action of a screen or sheet ("Add card"): a filled button. */
    Primary,

    /** A second action beside the primary one: an outlined button. */
    Secondary,

    /** A plain action ("Done", "Undo", an icon in a bar): a text or icon button. */
    Quiet,
}

/**
 * A button. The app passes the words, an optional icon, the variant and whether it is enabled;
 * the look belongs to the element. With [iconOnly] only the icon shows and [text] is what
 * TalkBack reads. Material keeps the touch target at 48 dp.
 */
@Composable
fun InkButton(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    variant: InkButtonVariant = InkButtonVariant.Secondary,
    enabled: Boolean = true,
    icon: Painter? = null,
    iconOnly: Boolean = false,
) {
    if (iconOnly && icon != null) {
        IconButton(onClick = onClick, modifier = modifier, enabled = enabled) {
            Icon(icon, contentDescription = text)
        }
        return
    }
    val content: @Composable () -> Unit = { Text(text) }
    when (variant) {
        InkButtonVariant.Primary -> Button(onClick = onClick, modifier = modifier, enabled = enabled) { content() }
        InkButtonVariant.Secondary -> OutlinedButton(onClick = onClick, modifier = modifier, enabled = enabled) { content() }
        InkButtonVariant.Quiet -> TextButton(onClick = onClick, modifier = modifier, enabled = enabled) { content() }
    }
}
