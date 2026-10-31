// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors

/**
 * A lock screen: the lock in a circle, a title, a message, one secure field and the unlock
 * button. Kept free of what it unlocks, so the app lock (M9, UI-26) can use it as encrypted
 * notes do. [error] shows under the field; [footer] holds links such as "Forgot your password?".
 */
@Composable
fun LockScreen(
    title: String,
    message: String,
    fieldLabel: String,
    password: String,
    onPasswordChange: (String) -> Unit,
    unlockLabel: String,
    busyLabel: String,
    busy: Boolean,
    error: String?,
    onUnlock: () -> Unit,
    modifier: Modifier = Modifier,
    footer: @Composable () -> Unit = {},
) {
    val ink = LocalInkColors.current
    val focus = remember { FocusRequester() }
    val canUnlock = password.isNotEmpty() && !busy
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        modifier = modifier.fillMaxWidth().testTag("lockScreen"),
    ) {
        Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier
                .size(64.dp)
                .background(ink.accentContainer, CircleShape),
        ) {
            Icon(painterResource(R.drawable.ic_lock), contentDescription = null, tint = ink.accent, modifier = Modifier.size(30.dp))
        }
        Spacer(Modifier.height(Spacing.s4))
        Text(
            title,
            style = MaterialTheme.typography.titleLarge,
            color = ink.onSurface,
            textAlign = TextAlign.Center,
            modifier = Modifier.semantics { heading() },
        )
        Spacer(Modifier.height(Spacing.s2))
        Text(message, style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted, textAlign = TextAlign.Center)
        Spacer(Modifier.height(Spacing.s6))
        OutlinedTextField(
            value = password,
            onValueChange = onPasswordChange,
            label = { Text(fieldLabel) },
            singleLine = true,
            enabled = !busy,
            isError = error != null,
            visualTransformation = PasswordVisualTransformation(),
            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password, imeAction = ImeAction.Done, autoCorrectEnabled = false),
            keyboardActions = KeyboardActions(onDone = { if (canUnlock) onUnlock() }),
            modifier = Modifier.fillMaxWidth().focusRequester(focus).testTag("lockPassword"),
        )
        if (error != null) {
            Text(
                error,
                style = MaterialTheme.typography.bodySmall,
                color = ink.danger,
                modifier = Modifier.fillMaxWidth().padding(top = Spacing.s2).testTag("lockError"),
            )
        }
        Spacer(Modifier.height(Spacing.s4))
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.Center) {
            Button(
                onClick = onUnlock,
                enabled = canUnlock,
                colors = ButtonDefaults.buttonColors(containerColor = ink.accent, contentColor = ink.onAccent),
                modifier = Modifier.testTag("lockUnlock"),
            ) { Text(if (busy) busyLabel else unlockLabel) }
            if (busy) {
                CircularProgressIndicator(Modifier.padding(start = Spacing.s3).size(20.dp), strokeWidth = 2.dp)
            }
        }
        footer()
    }
    LaunchedEffect(Unit) { runCatching { focus.requestFocus() } }
    // After a failed try the field takes the focus again for the next one.
    LaunchedEffect(error) {
        if (error != null) runCatching { focus.requestFocus() }
    }
}
