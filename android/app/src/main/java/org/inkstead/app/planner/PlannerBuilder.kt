// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.planner

import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Checkbox
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import org.inkstead.app.R
import org.inkstead.app.canvas.CvChip
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.ink.PlannerSpec
import java.time.LocalDate
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkCheckbox
import org.inkstead.inkdesign.InkSwitch

/**
 * The planner builder (PAG-22, LRN-15): a year or a 12/18-month period from any month, which page
 * kinds, the first day of the week (from the region), the language of the template, the Hijri
 * dates next to the Gregorian ones, the style and the paper. The core generates the notebook.
 */
@Composable
fun PlannerBuilderDialog(onDismiss: () -> Unit, onCreate: (PlannerSpec) -> Unit) {
    val locale = LocalConfiguration.current.locales[0]
    val today = remember { LocalDate.now() }
    val defaults = remember { PlannerDefaults.spec("", today.year, locale) }
    val defaultTitle = stringResource(R.string.cv_planner_default_title, today.year)
    var title by remember { mutableStateOf(defaultTitle) }
    var period by remember { mutableStateOf("year") }
    var year by remember { mutableStateOf(today.year) }
    var startMonth by remember { mutableStateOf(today.withDayOfMonth(1).let { if (today.monthValue >= 8) it.withMonth(9) else it }.toString().take(7)) }
    var pages by remember { mutableStateOf(defaults.pages.toSet()) }
    var weekStart by remember { mutableStateOf(defaults.weekStart) }
    var language by remember { mutableStateOf(defaults.locale) }
    var hijri by remember { mutableStateOf(locale.language == "ar") }
    var style by remember { mutableStateOf(defaults.style) }
    var paper by remember { mutableStateOf(defaults.paper) }
    var weekLayout by remember { mutableStateOf(defaults.weekLayout) }

    fun spec(): PlannerSpec {
        val (from, to) = when (period) {
            "12" -> PlannerDefaults.period(startMonth, 12)
            "18" -> PlannerDefaults.period(startMonth, 18)
            else -> "$year-01-01" to "$year-12-31"
        }
        return PlannerSpec(title.trim().ifEmpty { defaultTitle }, from, to, PAGE_KINDS.filter { it in pages }, weekStart, language, hijri, style, paper, weekLayout)
    }

    InkAlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.cv_new_planner)) },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState()).testTag("plannerBuilder"), verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                OutlinedTextField(value = title, onValueChange = { title = it }, singleLine = true, label = { Text(stringResource(R.string.cv_planner_title)) }, modifier = Modifier.fillMaxWidth())
                Label(R.string.cv_planner_period)
                Chips {
                    CvChip(stringResource(R.string.cv_planner_year, year), period == "year", { period = "year" })
                    CvChip(stringResource(R.string.cv_planner_months, 12), period == "12", { period = "12" })
                    CvChip(stringResource(R.string.cv_planner_months, 18), period == "18", { period = "18" })
                }
                if (period == "year") {
                    Chips { (today.year - 1..today.year + 2).forEach { y -> CvChip(y.toString(), y == year, { year = y }) } }
                } else {
                    Chips {
                        (0 until 12).map { today.withDayOfMonth(1).plusMonths(it.toLong()).toString().take(7) }.forEach { m ->
                            CvChip(m, m == startMonth, { startMonth = m })
                        }
                    }
                }
                Label(R.string.cv_planner_pages)
                PAGE_KINDS.forEach { kind ->
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        InkCheckbox(checked = kind in pages, onCheckedChange = { on -> pages = if (on) pages + kind else (pages - kind).ifEmpty { pages } })
                        Text(stringResource(pageKindLabel(kind)))
                    }
                }
                Label(R.string.cv_planner_week_start)
                Chips {
                    listOf("monday" to R.string.cv_monday, "sunday" to R.string.cv_sunday, "saturday" to R.string.cv_saturday).forEach { (k, l) ->
                        CvChip(stringResource(l), weekStart == k, { weekStart = k })
                    }
                }
                Label(R.string.cv_planner_language)
                Chips {
                    listOf("en" to "English", "nl" to "Nederlands", "ar" to "العربية").forEach { (k, l) -> CvChip(l, language == k, { language = k }) }
                }
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(stringResource(R.string.cv_planner_hijri), modifier = Modifier.weight(1f))
                    InkSwitch(checked = hijri, onCheckedChange = { hijri = it })
                }
                Label(R.string.cv_planner_style)
                Chips {
                    listOf("calm" to R.string.cv_style_calm, "bold" to R.string.cv_style_bold, "minimal" to R.string.cv_style_minimal).forEach { (k, l) ->
                        CvChip(stringResource(l), style == k, { style = k })
                    }
                }
                Label(R.string.cv_planner_paper)
                Chips {
                    listOf("a4" to "A4", "a5" to "A5", "letter" to "Letter", "tablet" to stringResource(R.string.cv_paper_tablet)).forEach { (k, l) ->
                        CvChip(l, paper == k, { paper = k })
                    }
                }
                if ("week" in pages) {
                    Label(R.string.cv_planner_week_layout)
                    Chips {
                        CvChip(stringResource(R.string.cv_week_horizontal), weekLayout == "horizontal", { weekLayout = "horizontal" })
                        CvChip(stringResource(R.string.cv_week_vertical), weekLayout == "vertical", { weekLayout = "vertical" })
                    }
                }
            }
        },
        confirmButton = { InkButton(stringResource(R.string.cv_planner_create), { onCreate(spec()) }, style = InkButtonStyle.Quiet) },
        dismissButton = { InkButton(stringResource(R.string.cancel), onDismiss, style = InkButtonStyle.Quiet) },
    )
}

private val PAGE_KINDS = listOf("year", "month", "week", "day")

private fun pageKindLabel(kind: String): Int = when (kind) {
    "year" -> R.string.cv_planner_year_pages
    "month" -> R.string.cv_planner_month_pages
    "week" -> R.string.cv_planner_week_pages
    else -> R.string.cv_planner_day_pages
}

@Composable
private fun Label(text: Int) {
    Text(stringResource(text), style = MaterialTheme.typography.labelLarge, modifier = Modifier.padding(top = Spacing.s2))
}

@Composable
private fun Chips(content: @Composable () -> Unit) {
    Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2), modifier = Modifier.horizontalScroll(rememberScrollState())) { content() }
}
