// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.ui.Alignment
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.font.FontWeight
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
 * TalkBack: "Atkinson Hyperlegible, checked, menu item". The catalog (More fonts) lists [InkFontCatalogRow]s.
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
    DropdownMenu(expanded = mayOpenWindow(expanded), onDismissRequest = onDismiss, containerColor = ListMenuTokens.container(ink), modifier = modifier) {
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


/**
 * Font picker, the variant "More fonts: the catalog": one family, its [name] in its own [family], a
 * [preview] line from the person's own note in it, and [details] (group, size, Downloaded or why it
 * can't be downloaded now). [progress] (0..1) shows the ring while it downloads; else [getLabel]
 * downloads it with [onGet], which is null once the font is in the library or can't be got now.
 * The preview wraps rather than cutting the person's words off. TalkBack reads the words as one
 * item, with Download as its own button.
 */
@Composable
fun InkFontCatalogRow(
    name: String,
    family: FontFamily,
    preview: String,
    details: String,
    getLabel: String,
    modifier: Modifier = Modifier,
    progress: Float? = null,
    onGet: (() -> Unit)? = null,
) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.Top,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        modifier = modifier.fillMaxWidth().heightIn(min = 48.dp).padding(horizontal = 16.dp, vertical = 8.dp),
    ) {
        Column(Modifier.weight(1f).semantics(mergeDescendants = true) {}, verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(name, fontFamily = family, fontWeight = FontWeight.SemiBold, color = FontPickerTokens.name(ink), style = MaterialTheme.typography.bodyLarge)
            Text(preview, fontFamily = family, color = FontPickerTokens.preview(ink), style = MaterialTheme.typography.bodyLarge)
            Text(details, color = FontPickerTokens.meta(ink), style = MaterialTheme.typography.bodySmall)
        }
        if (progress != null) {
            Box(Modifier.size(48.dp), contentAlignment = Alignment.Center) {
                CircularProgressIndicator(
                    progress = { progress.coerceIn(0f, 1f) },
                    color = FontPickerTokens.progress(ink),
                    trackColor = FontPickerTokens.track(ink),
                    strokeWidth = 3.dp,
                    modifier = Modifier.size(24.dp).semantics { contentDescription = name },
                )
            }
        } else if (onGet != null) {
            InkButton(getLabel, onGet, style = InkButtonStyle.Quiet)
        }
    }
}
