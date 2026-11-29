// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.foundation.background
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsFocusedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LocalTextStyle
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TextFieldColors
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.error
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.unit.dp
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.LocalInkColors

/**
 * Text field (group 1, `design/elements/text-field.json`): typed input whose [label] is always visible (in the
 * outline), with an example [placeholder] while empty and a [hint] under it. Android ladder step: native, the
 * Material 3 OutlinedTextField in the element's colors with no alpha. An [error] says what is wrong and how to fix it;
 * it replaces the hint, with the alert icon, and TalkBack reads it ("Error, Enter an address like …"). Show it when
 * the field is left or the action is tried, not while typing.
 *
 * [clearLabel] (the variant "With Clear") shows a Clear button while the field has focus and text; the app passes
 * its name in its language. [lines] above 1 makes the field grow with its text (the variant "Multi-line").
 */
@Composable
fun InkTextField(
    value: String,
    onValueChange: (String) -> Unit,
    label: String,
    modifier: Modifier = Modifier,
    placeholder: String? = null,
    hint: String? = null,
    error: String? = null,
    enabled: Boolean = true,
    clearLabel: String? = null,
    lines: Int = 1,
    keyboardOptions: KeyboardOptions = KeyboardOptions.Default,
    keyboardActions: KeyboardActions = KeyboardActions.Default,
    /** False where the field shows only a placeholder (a search in a panel): [label] is then read, not shown. */
    showLabel: Boolean = true,
    /** The words' style where the field holds code, a formula or a heading; the type scale otherwise. */
    textStyle: TextStyle? = null,
    minLines: Int = 1,
    /** At most this many lines before it scrolls; unlimited when [lines] is more than 1 and this is null. */
    maxLines: Int? = null,
    /** Marks the field wrong without a message, where a check runs as the user types (a pairing word). */
    invalid: Boolean = false,
) {
    val ink = LocalInkColors.current
    val interactions = remember { MutableInteractionSource() }
    val focused by interactions.collectIsFocusedAsState()
    val shownPlaceholder = placeholder ?: if (showLabel) null else label
    OutlinedTextField(
        value = value,
        onValueChange = onValueChange,
        label = if (showLabel) ({ Text(label) }) else null,
        placeholder = shownPlaceholder?.let { { Text(it) } },
        supportingText = supporting(hint, error),
        isError = error != null || invalid,
        enabled = enabled,
        singleLine = lines == 1 && maxLines == null,
        minLines = minLines,
        maxLines = maxLines ?: if (lines == 1) 1 else Int.MAX_VALUE,
        textStyle = textStyle ?: LocalTextStyle.current,
        trailingIcon = if (clearLabel != null && value.isNotEmpty() && focused && enabled) {
            {
                IconButton(onClick = { onValueChange("") }, modifier = Modifier.semantics { contentDescription = clearLabel }) {
                    Icon(painterResource(InkIcon.Close.res), contentDescription = null)
                }
            }
        } else {
            null
        },
        keyboardOptions = keyboardOptions,
        keyboardActions = keyboardActions,
        interactionSource = interactions,
        colors = inkTextFieldColors(ink),
        modifier = modifier
            .fillMaxWidth()
            .heightIn(min = 56.dp)
            .semantics {
                if (error != null) error(error)
                if (!showLabel) contentDescription = label
            },
    )
}

/**
 * The same field over a [TextFieldValue], for a field that opens with its words selected (a rename) or that moves
 * the caret itself. One line, no clear button; everything else as the text field above.
 */
@Composable
fun InkTextField(
    value: TextFieldValue,
    onValueChange: (TextFieldValue) -> Unit,
    label: String,
    modifier: Modifier = Modifier,
    placeholder: String? = null,
    hint: String? = null,
    error: String? = null,
    enabled: Boolean = true,
    keyboardOptions: KeyboardOptions = KeyboardOptions.Default,
    keyboardActions: KeyboardActions = KeyboardActions.Default,
    showLabel: Boolean = true,
    textStyle: TextStyle? = null,
) {
    val ink = LocalInkColors.current
    val shownPlaceholder = placeholder ?: if (showLabel) null else label
    OutlinedTextField(
        value = value,
        onValueChange = onValueChange,
        label = if (showLabel) ({ Text(label) }) else null,
        placeholder = shownPlaceholder?.let { { Text(it) } },
        supportingText = supporting(hint, error),
        isError = error != null,
        enabled = enabled,
        singleLine = true,
        textStyle = textStyle ?: LocalTextStyle.current,
        keyboardOptions = keyboardOptions,
        keyboardActions = keyboardActions,
        colors = inkTextFieldColors(ink),
        modifier = modifier
            .fillMaxWidth()
            .heightIn(min = 56.dp)
            .semantics {
                if (error != null) error(error)
                if (!showLabel) contentDescription = label
            },
    )
}

/** How strong a new password is, for the strength bar. */
enum class InkPasswordStrength { Weak, Fair, Strong }

/**
 * A password (the variant "Password"): hidden characters with a show button ([showLabel], [hideLabel]). For a new
 * password, [strength] fills a three-part bar under it and [strengthText] says the strength in words.
 */
@Composable
fun InkPasswordField(
    value: String,
    onValueChange: (String) -> Unit,
    label: String,
    showLabel: String,
    hideLabel: String,
    modifier: Modifier = Modifier,
    hint: String? = null,
    error: String? = null,
    enabled: Boolean = true,
    strength: InkPasswordStrength? = null,
    strengthText: String? = null,
    keyboardActions: KeyboardActions = KeyboardActions.Default,
    /** On the field itself (a test tag, a focus requester); [modifier] places the whole group. */
    fieldModifier: Modifier = Modifier,
    imeAction: ImeAction = ImeAction.Done,
    /** Marks the field wrong when the screen says why elsewhere (an unlock that failed). */
    isError: Boolean = false,
) {
    val ink = LocalInkColors.current
    var shown by rememberSaveable { mutableStateOf(false) }
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        OutlinedTextField(
            value = value,
            onValueChange = onValueChange,
            label = { Text(label) },
            supportingText = supporting(hint, error),
            isError = error != null || isError,
            enabled = enabled,
            singleLine = true,
            visualTransformation = if (shown) VisualTransformation.None else PasswordVisualTransformation(),
            trailingIcon = {
                TextButton(onClick = { shown = !shown }, enabled = enabled) {
                    Text(if (shown) hideLabel else showLabel, color = if (enabled) ButtonTokens.quietLabel(ink) else ButtonTokens.disabledLabel(ink))
                }
            },
            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password, imeAction = imeAction, autoCorrectEnabled = false),
            keyboardActions = keyboardActions,
            colors = inkTextFieldColors(ink),
            modifier = fieldModifier
                .fillMaxWidth()
                .heightIn(min = 56.dp)
                .semantics { if (error != null) error(error) },
        )
        if (strength != null) {
            Row(horizontalArrangement = Arrangement.spacedBy(4.dp), modifier = Modifier.fillMaxWidth().clearAndSetSemantics {}) {
                val parts = strength.ordinal + 1
                val color = when (strength) {
                    InkPasswordStrength.Weak -> TextFieldTokens.strengthWeak(ink)
                    InkPasswordStrength.Fair -> TextFieldTokens.strengthFair(ink)
                    InkPasswordStrength.Strong -> TextFieldTokens.strengthStrong(ink)
                }
                repeat(3) { i ->
                    Box(
                        Modifier
                            .weight(1f)
                            .height(4.dp)
                            .background(if (i < parts) color else TextFieldTokens.strengthTrack(ink), RoundedCornerShape(2.dp)),
                    )
                }
            }
            if (strengthText != null) {
                Text(strengthText, style = MaterialTheme.typography.bodySmall, color = TextFieldTokens.hint(ink))
            }
        }
    }
}

/** The hint, or in its place the error with the alert icon. */
private fun supporting(hint: String?, error: String?): (@Composable () -> Unit)? = when {
    error != null -> {
        {
            Row(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.Top) {
                Icon(painterResource(InkIcon.Alert.res), contentDescription = null, modifier = Modifier.size(16.dp))
                Text(error)
            }
        }
    }
    hint != null -> { { Text(hint) } }
    else -> null
}

/** text-field.json's tokens on Material's slots, no alpha; the focused edge is the focus ring color. */
@Composable
private fun inkTextFieldColors(ink: InkTokens.Colors): TextFieldColors = OutlinedTextFieldDefaults.colors(
    focusedTextColor = TextFieldTokens.value(ink),
    unfocusedTextColor = TextFieldTokens.value(ink),
    disabledTextColor = TextFieldTokens.disabled(ink),
    errorTextColor = TextFieldTokens.value(ink),
    focusedContainerColor = TextFieldTokens.fill(ink),
    unfocusedContainerColor = TextFieldTokens.fill(ink),
    disabledContainerColor = TextFieldTokens.fillDisabled(ink),
    errorContainerColor = TextFieldTokens.fill(ink),
    cursorColor = TextFieldTokens.caret(ink),
    errorCursorColor = TextFieldTokens.caret(ink),
    focusedBorderColor = TextFieldTokens.focus(ink),
    unfocusedBorderColor = TextFieldTokens.edge(ink),
    disabledBorderColor = TextFieldTokens.disabled(ink),
    errorBorderColor = TextFieldTokens.error(ink),
    focusedLabelColor = TextFieldTokens.focus(ink),
    unfocusedLabelColor = TextFieldTokens.label(ink),
    disabledLabelColor = TextFieldTokens.disabled(ink),
    errorLabelColor = TextFieldTokens.error(ink),
    focusedPlaceholderColor = TextFieldTokens.placeholder(ink),
    unfocusedPlaceholderColor = TextFieldTokens.placeholder(ink),
    disabledPlaceholderColor = TextFieldTokens.disabled(ink),
    errorPlaceholderColor = TextFieldTokens.placeholder(ink),
    focusedSupportingTextColor = TextFieldTokens.hint(ink),
    unfocusedSupportingTextColor = TextFieldTokens.hint(ink),
    disabledSupportingTextColor = TextFieldTokens.disabled(ink),
    errorSupportingTextColor = TextFieldTokens.error(ink),
    focusedTrailingIconColor = TextFieldTokens.clear(ink),
    unfocusedTrailingIconColor = TextFieldTokens.clear(ink),
    disabledTrailingIconColor = TextFieldTokens.disabled(ink),
    errorTrailingIconColor = TextFieldTokens.clear(ink),
)
