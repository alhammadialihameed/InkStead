// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.FilledIconButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.IconButtonDefaults
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.graphics.vector.path
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.dp
import org.inkstead.app.design.LocalEink
import org.inkstead.app.design.LocalInkColors

/**
 * Composer (group 1, `design/elements/composer.json`), the variants "Chat field" and "Quick-add bar": type at the
 * foot of Ask, Voice notes or a todo list. Android ladder step: native, a Material 3 OutlinedTextField with a trailing
 * IconButton (the microphone, [micLabel]) that becomes a FilledIconButton Send ([sendLabel]) as soon as there is
 * text. It grows to six lines, then scrolls inside. [onMic] null leaves the microphone out (quick-add bar).
 * TalkBack: "Ask about your notes, edit box", "Send, button".
 *
 * The voice-note recording row (hold to talk, slide up to lock) is a separate piece still to come.
 */
@Composable
fun InkComposer(
    text: String,
    onTextChange: (String) -> Unit,
    placeholder: String,
    sendLabel: String,
    onSend: () -> Unit,
    modifier: Modifier = Modifier,
    micLabel: String? = null,
    onMic: (() -> Unit)? = null,
    enabled: Boolean = true,
    /** At most this many lines before it scrolls inside. */
    maxLines: Int = 6,
    /**
     * Drawn instead of the microphone and Send where the screen has its own (Voice notes: Add photo in the field, the
     * hold-to-talk microphone beside it; the keyboard's Send still sends).
     */
    accessory: (@Composable () -> Unit)? = null,
    /** Filled Lumen pill without an outline except on high-contrast text or e-ink (board `.vc-input`). */
    filled: Boolean = false,
) {
    val ink = LocalInkColors.current
    val canSend = text.isNotBlank()
    val softFill = filled && !needsSelectedEdge(ink, LocalEink.current, LocalLumenSelection.current)
    val container = if (filled) LumenTones.searchSurface(ink) else ComposerTokens.field(ink)
    OutlinedTextField(
        value = text,
        onValueChange = onTextChange,
        placeholder = { Text(placeholder) },
        enabled = enabled,
        minLines = 1,
        maxLines = maxLines,
        shape = RoundedCornerShape(24.dp),
        keyboardOptions = KeyboardOptions(imeAction = ImeAction.Send),
        keyboardActions = KeyboardActions(onSend = { if (canSend) onSend() }),
        trailingIcon = accessory ?: {
            when {
                canSend || onMic == null -> FilledIconButton(
                    onClick = onSend,
                    enabled = enabled && canSend,
                    colors = IconButtonDefaults.filledIconButtonColors(
                        containerColor = ComposerTokens.sendFill(ink),
                        contentColor = ComposerTokens.sendIcon(ink),
                        disabledContainerColor = container,
                        disabledContentColor = ComposerTokens.disabled(ink),
                    ),
                    modifier = Modifier.size(48.dp).semantics { contentDescription = sendLabel },
                ) { Icon(SendIcon, contentDescription = null) }
                else -> IconButton(
                    onClick = onMic,
                    enabled = enabled,
                    colors = IconButtonDefaults.iconButtonColors(contentColor = ComposerTokens.mic(ink), disabledContentColor = ComposerTokens.disabled(ink)),
                    modifier = Modifier.size(48.dp).semantics { contentDescription = micLabel ?: "" },
                ) { Icon(painterResource(InkIcon.Mic.res), contentDescription = null) }
            }
        },
        colors = OutlinedTextFieldDefaults.colors(
            focusedContainerColor = container,
            unfocusedContainerColor = container,
            disabledContainerColor = container,
            focusedBorderColor = if (softFill) Color.Transparent else ComposerTokens.focus(ink),
            unfocusedBorderColor = if (softFill) Color.Transparent else ComposerTokens.edge(ink),
            disabledBorderColor = if (softFill) Color.Transparent else ComposerTokens.disabled(ink),
            focusedTextColor = ComposerTokens.value(ink),
            unfocusedTextColor = ComposerTokens.value(ink),
            disabledTextColor = ComposerTokens.disabled(ink),
            focusedPlaceholderColor = ComposerTokens.placeholder(ink),
            unfocusedPlaceholderColor = ComposerTokens.placeholder(ink),
            disabledPlaceholderColor = ComposerTokens.disabled(ink),
            cursorColor = ComposerTokens.focus(ink),
        ),
        modifier = modifier.fillMaxWidth().heightIn(min = if (filled) 48.dp else 56.dp),
    )
}

/** Send: an arrow up, in the stroke of design/icons (which has no send icon yet). */
private val SendIcon: ImageVector = ImageVector.Builder("Send", 24.dp, 24.dp, 24f, 24f).apply {
    path(stroke = SolidColor(androidx.compose.ui.graphics.Color.Black), strokeLineWidth = 1.75f, strokeLineCap = StrokeCap.Round, strokeLineJoin = StrokeJoin.Round) {
        moveTo(12f, 19f)
        verticalLineTo(5f)
        moveTo(6f, 11f)
        lineTo(12f, 5f)
        lineTo(18f, 11f)
    }
}.build()
