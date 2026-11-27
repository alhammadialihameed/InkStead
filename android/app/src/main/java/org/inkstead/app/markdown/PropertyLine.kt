// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.markdown

import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.knowledge.BaseLook
import org.inkstead.app.knowledge.PlainChip
import org.inkstead.app.knowledge.StatusChip
import org.inkstead.app.knowledge.TagChip
import org.inkstead.app.library.NoteProperty
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.Locale

/** A property's values: a list's items, or the value itself. */
internal fun propertyValues(value: String): List<String> {
    val v = value.trim()
    if (v.startsWith("[") && v.endsWith("]")) return propertyText(v).split(", ").filter { it.isNotEmpty() }
    return listOf(v).filter { it.isNotEmpty() }
}

/** "Oct 25, 2026" for a date property, the value itself for others. */
internal fun propertyLabel(value: String, locale: Locale = Locale.getDefault()): String =
    BaseLook.parseDate(value)?.let { d: LocalDate ->
        d.format(DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).withLocale(locale))
    } ?: value

/**
 * The note's properties as a line of chips under its title (flow 3, Write A1): the values in
 * order, the status on its tone, tags on the accent. A tap on the status runs [onStatus] (draft,
 * doing, done); a tap on any other chip runs [onEdit], which shows the YAML.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun PropertyChipLine(
    properties: List<NoteProperty>,
    onStatus: ((String) -> Unit)?,
    onEdit: () -> Unit,
    modifier: Modifier = Modifier,
    /** A tag chip opens that tag (Ali 2026-11-26, M1); without it the chip opens [onEdit] as the others do. */
    onTag: ((String) -> Unit)? = null,
) {
    val editLabel = stringResource(R.string.f3_props_edit)
    val statusLabel = stringResource(R.string.f3_status_cycle)
    FlowRow(
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        verticalArrangement = Arrangement.spacedBy(6.dp),
        modifier = modifier,
    ) {
        properties.forEach { p ->
            val shape = RoundedCornerShape(7.dp)
            when {
                BaseLook.isStatusKey(p.key) && p.value.isNotBlank() -> StatusChip(
                    p.value.trim(),
                    Modifier
                        .clip(shape)
                        .clickable(role = Role.Button, onClickLabel = statusLabel) { onStatus?.invoke(p.value.trim()) ?: onEdit() }
                        .semantics { contentDescription = "${p.key}: ${p.value.trim()}" }
                        .testTag("statusChip"),
                )
                p.key.equals("tags", ignoreCase = true) -> propertyValues(p.value).forEach { tag ->
                    TagChip(tag, Modifier.clip(shape).clickable(role = Role.Button, onClickLabel = editLabel) { onTag?.invoke(tag) ?: onEdit() })
                }
                else -> propertyValues(p.value).forEach { v ->
                    PlainChip(
                        propertyLabel(v),
                        Modifier
                            .clip(shape)
                            .clickable(role = Role.Button, onClickLabel = editLabel, onClick = onEdit)
                            .semantics { contentDescription = "${p.key}: ${propertyLabel(v)}" },
                    )
                }
            }
        }
    }
}
