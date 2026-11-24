// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MenuDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.foundation.layout.size
import androidx.compose.ui.unit.dp
import org.inkstead.app.design.LocalInkColors

/** A font in the menu: its name, shown in its own [family]. */
class InkFont(val name: String, val family: FontFamily)

/**
 * Font picker (group 1, `design/elements/font-picker.json`), the variant "Font menu": the [builtIn] fonts, then the
 * fonts [downloaded] into this library, then More fonts… ([moreLabel]). Each name is shown in its own font; the
 * [current] font has the check. Android ladder step: native, a Material 3 DropdownMenu, anchored by the caller.
 * TalkBack: "Atkinson Hyperlegible, checked, menu item". The catalog (More fonts) is a sheet still to come.
 */
@Composable
fun InkFontMenu(
    expanded: Boolean,
    onDismiss: () -> Unit,
    builtIn: List<InkFont>,
    downloaded: List<InkFont>,
    current: String,
    onChoose: (InkFont) -> Unit,
    moreLabel: String,
    onMore: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val ink = LocalInkColors.current
    DropdownMenu(expanded = expanded, onDismissRequest = onDismiss, containerColor = ListMenuTokens.container(ink), modifier = modifier) {
        val row: @Composable (InkFont) -> Unit = { font ->
            val chosen = font.name == current
            DropdownMenuItem(
                text = { Text(font.name, fontFamily = font.family) },
                onClick = { onChoose(font) },
                leadingIcon = if (chosen) {
                    { Icon(painterResource(InkIcon.Check.res), contentDescription = null) }
                } else {
                    // The names line up whether or not they have the check.
                    { androidx.compose.foundation.layout.Spacer(Modifier.size(24.dp)) }
                },
                colors = MenuDefaults.itemColors(
                    textColor = FontPickerTokens.name(ink),
                    leadingIconColor = FontPickerTokens.check(ink),
                    disabledTextColor = FontPickerTokens.disabled(ink),
                ),
                modifier = Modifier.semantics { selected = chosen },
            )
        }
        builtIn.forEach { row(it) }
        if (downloaded.isNotEmpty()) {
            HorizontalDivider(color = FontPickerTokens.divider(ink))
            downloaded.forEach { row(it) }
        }
        HorizontalDivider(color = FontPickerTokens.divider(ink))
        DropdownMenuItem(
            text = { Text(moreLabel) },
            onClick = onMore,
            colors = MenuDefaults.itemColors(textColor = FontPickerTokens.more(ink)),
        )
    }
}
