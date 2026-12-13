// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.foundation.border
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.SearchBarDefaults
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextFieldDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.unit.dp
import org.inkstead.app.design.LocalInkColors

/**
 * Search field (group 1, `design/elements/search-field.json`): searches as you type, or narrows a list, a picker or
 * Settings. The [placeholder] says what is searched ("Search notes and handwriting"). Android ladder step: native,
 * Material 3's search input (SearchBarDefaults.InputField) in the element's colors with the 1 dp edge; the screen
 * that owns it decides whether it expands to a search view. [clearLabel] names the Clear button that shows while
 * there is text. TalkBack: "Search notes and handwriting, edit box".
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun InkSearchField(
    query: String,
    onQueryChange: (String) -> Unit,
    placeholder: String,
    clearLabel: String,
    modifier: Modifier = Modifier,
    onSearch: (String) -> Unit = {},
    enabled: Boolean = true,
    /** On the input itself (a test tag, a focus requester); [modifier] places the field. */
    fieldModifier: Modifier = Modifier,
    lumen: Boolean = false,
) {
    val ink = LocalInkColors.current
    val shape = RoundedCornerShape(28.dp)
    val filled = lumen && (ink === org.inkstead.app.design.InkTokens.light ||
        ink === org.inkstead.app.design.InkTokens.dark || ink === org.inkstead.app.design.InkTokens.paper)
    Surface(
        shape = shape,
        color = if (filled) LumenTones.searchSurface(ink) else SearchFieldTokens.fill(ink),
        modifier = modifier
            .fillMaxWidth()
            .heightIn(min = if (filled) 56.dp else 48.dp)
            .then(if (filled) Modifier else Modifier.border(
                1.dp, if (enabled) SearchFieldTokens.edge(ink) else SearchFieldTokens.disabled(ink), shape,
            )),
    ) {
        SearchBarDefaults.InputField(
            query = query,
            onQueryChange = onQueryChange,
            onSearch = onSearch,
            expanded = false,
            onExpandedChange = {},
            enabled = enabled,
            modifier = fieldModifier,
            placeholder = { Text(placeholder) },
            leadingIcon = { Icon(painterResource(InkIcon.Search.res), contentDescription = null) },
            trailingIcon = if (query.isNotEmpty() && enabled) {
                {
                    IconButton(onClick = { onQueryChange("") }, modifier = Modifier.semantics { contentDescription = clearLabel }) {
                        Icon(painterResource(InkIcon.Close.res), contentDescription = null)
                    }
                }
            } else {
                null
            },
            colors = SearchBarDefaults.inputFieldColors(
                focusedTextColor = SearchFieldTokens.value(ink),
                unfocusedTextColor = SearchFieldTokens.value(ink),
                disabledTextColor = SearchFieldTokens.disabled(ink),
                cursorColor = SearchFieldTokens.caret(ink),
                focusedPlaceholderColor = SearchFieldTokens.placeholder(ink),
                unfocusedPlaceholderColor = SearchFieldTokens.placeholder(ink),
                disabledPlaceholderColor = SearchFieldTokens.disabled(ink),
                focusedLeadingIconColor = SearchFieldTokens.icon(ink),
                unfocusedLeadingIconColor = SearchFieldTokens.icon(ink),
                disabledLeadingIconColor = SearchFieldTokens.disabled(ink),
                focusedTrailingIconColor = SearchFieldTokens.clear(ink),
                unfocusedTrailingIconColor = SearchFieldTokens.clear(ink),
                disabledTrailingIconColor = SearchFieldTokens.disabled(ink),
            ),
        )
    }
}

/**
 * The search field with a [TextFieldValue], for a screen that places the caret itself (a recent search put back
 * into the field, the caret at its end). The same look as the other; [keyboardOptions] and [keyboardActions] let
 * the quick switcher go to its first result instead of searching.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun InkSearchField(
    value: TextFieldValue,
    onValueChange: (TextFieldValue) -> Unit,
    placeholder: String,
    clearLabel: String,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    keyboardOptions: KeyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
    keyboardActions: KeyboardActions = KeyboardActions.Default,
    fieldModifier: Modifier = Modifier,
) {
    val ink = LocalInkColors.current
    val shape = RoundedCornerShape(28.dp)
    val interactions = remember { MutableInteractionSource() }
    val colors = TextFieldDefaults.colors(
        focusedContainerColor = Color.Transparent,
        unfocusedContainerColor = Color.Transparent,
        disabledContainerColor = Color.Transparent,
        focusedIndicatorColor = Color.Transparent,
        unfocusedIndicatorColor = Color.Transparent,
        disabledIndicatorColor = Color.Transparent,
        focusedTextColor = SearchFieldTokens.value(ink),
        unfocusedTextColor = SearchFieldTokens.value(ink),
        disabledTextColor = SearchFieldTokens.disabled(ink),
        cursorColor = SearchFieldTokens.caret(ink),
        focusedPlaceholderColor = SearchFieldTokens.placeholder(ink),
        unfocusedPlaceholderColor = SearchFieldTokens.placeholder(ink),
        disabledPlaceholderColor = SearchFieldTokens.disabled(ink),
        focusedLeadingIconColor = SearchFieldTokens.icon(ink),
        unfocusedLeadingIconColor = SearchFieldTokens.icon(ink),
        disabledLeadingIconColor = SearchFieldTokens.disabled(ink),
        focusedTrailingIconColor = SearchFieldTokens.clear(ink),
        unfocusedTrailingIconColor = SearchFieldTokens.clear(ink),
        disabledTrailingIconColor = SearchFieldTokens.disabled(ink),
    )
    Surface(
        shape = shape,
        color = SearchFieldTokens.fill(ink),
        modifier = modifier
            .fillMaxWidth()
            .heightIn(min = 48.dp)
            .border(1.dp, if (enabled) SearchFieldTokens.edge(ink) else SearchFieldTokens.disabled(ink), shape),
    ) {
        BasicTextField(
            value = value,
            onValueChange = onValueChange,
            enabled = enabled,
            singleLine = true,
            textStyle = MaterialTheme.typography.bodyLarge.copy(color = if (enabled) SearchFieldTokens.value(ink) else SearchFieldTokens.disabled(ink)),
            cursorBrush = SolidColor(SearchFieldTokens.caret(ink)),
            keyboardOptions = keyboardOptions,
            keyboardActions = keyboardActions,
            interactionSource = interactions,
            modifier = fieldModifier.fillMaxWidth().heightIn(min = 48.dp),
            decorationBox = { inner ->
                TextFieldDefaults.DecorationBox(
                    value = value.text,
                    innerTextField = inner,
                    enabled = enabled,
                    singleLine = true,
                    visualTransformation = VisualTransformation.None,
                    interactionSource = interactions,
                    placeholder = { Text(placeholder) },
                    leadingIcon = { Icon(painterResource(InkIcon.Search.res), contentDescription = null) },
                    trailingIcon = if (value.text.isNotEmpty() && enabled) {
                        {
                            IconButton(onClick = { onValueChange(TextFieldValue("")) }, modifier = Modifier.semantics { contentDescription = clearLabel }) {
                                Icon(painterResource(InkIcon.Close.res), contentDescription = null)
                            }
                        }
                    } else {
                        null
                    },
                    colors = colors,
                    contentPadding = TextFieldDefaults.contentPaddingWithoutLabel(top = 12.dp, bottom = 12.dp),
                    container = {},
                )
            },
        )
    }
}

