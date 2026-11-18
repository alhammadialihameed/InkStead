// SPDX-License-Identifier: GPL-3.0-or-later

// Provisional: a thin wrapper around the platform control with its default look, pending the
// element page in #308 (Button / Text field / Segmented control). Its final look comes when #308
// is approved.

package org.inkstead.inkdesign

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.input.ImeAction

/** What Return (the keyboard's action key) does in a text field. */
enum class InkSubmit {
    /** Goes on to the next field. */
    Next,

    /** Finishes (adds, saves). */
    Done,
}

/**
 * A one-line text field with its label. Return runs [onSubmit]; a hardware Enter does the same.
 * Focus it from outside with a FocusRequester on [modifier].
 */
@Composable
fun InkTextField(
    value: String,
    onValueChange: (String) -> Unit,
    label: String,
    modifier: Modifier = Modifier,
    placeholder: String = "",
    submit: InkSubmit = InkSubmit.Done,
    onSubmit: () -> Unit = {},
    enabled: Boolean = true,
) {
    OutlinedTextField(
        value = value,
        onValueChange = onValueChange,
        label = { Text(label) },
        placeholder = if (placeholder.isEmpty()) null else ({ Text(placeholder) }),
        singleLine = true,
        enabled = enabled,
        keyboardOptions = KeyboardOptions(imeAction = if (submit == InkSubmit.Next) ImeAction.Next else ImeAction.Done),
        keyboardActions = KeyboardActions(onNext = { onSubmit() }, onDone = { onSubmit() }),
        modifier = modifier.fillMaxWidth(),
    )
}
