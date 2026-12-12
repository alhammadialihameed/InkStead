// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.shell

import androidx.compose.material3.Badge
import androidx.compose.material3.BadgedBox
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.sp
import org.inkstead.app.R
import org.inkstead.app.design.LocalEink
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.lumen.today.LocalStudySummary
import org.inkstead.inkdesign.dueContainer
import org.inkstead.inkdesign.onDueContainer

@Composable
internal fun DestinationIcon(tab: LumenTab, selected: Boolean) {
    val due = if (tab == LumenTab.Study) LocalStudySummary.current?.due else null
    BadgedBox(badge = { if (due != null) StudyBadge(due) }) {
        Icon(painterResource(navigationIcon(tab.icon, selected)), contentDescription = null)
    }
}

@Composable
internal fun StudyBadge(count: Int, drawer: Boolean = false) {
    val ink = LocalInkColors.current
    val mono = LocalEink.current
    val description = pluralStringResource(R.plurals.study_cards_waiting, count, count)
    Badge(
        modifier = Modifier.testTag("studyDueBadge").clearAndSetSemantics { contentDescription = description },
        containerColor = if (mono) ink.onSurface else if (drawer) ink.accent else ink.dueContainer,
        contentColor = if (mono) ink.surface else if (drawer) ink.onAccent else ink.onDueContainer,
    ) {
        Text(if (count > 99) "99+" else count.toString(),
            fontSize = 11.sp, lineHeight = 16.sp, fontWeight = FontWeight.SemiBold)
    }
}
