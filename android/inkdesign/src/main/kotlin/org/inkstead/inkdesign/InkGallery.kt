// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.toColorScheme

/** One element in the gallery: its id (`design/elements/<id>.json`), name, group, and its states and variants. */
class GalleryEntry(
    val id: String,
    val name: String,
    val group: Int,
    val content: @Composable () -> Unit,
)

/** Every element InkDesign has, in the build order of the element list. */
val InkGalleryEntries: List<GalleryEntry> = listOf(
    GalleryEntry("switch", "Switch", 1) { SwitchGallery() },
    GalleryEntry("button", "Button", 1) { ButtonGallery() },
    GalleryEntry("checkbox", "Checkbox", 1) { CheckboxGallery() },
    GalleryEntry("segmented-control", "Segmented control", 1) { SegmentedGallery() },
    GalleryEntry("tabs", "Tabs", 1) { TabsGallery() },
)

/** One of the six token themes, as Material 3 and the ink colors, for the gallery and the element tests. */
@Composable
fun InkTheme(theme: InkTokens.Theme, content: @Composable () -> Unit) {
    val dark = theme == InkTokens.Theme.DARK || theme == InkTokens.Theme.HC_DARK
    MaterialTheme(colorScheme = theme.colors.toColorScheme(dark)) {
        CompositionLocalProvider(LocalInkColors provides theme.colors, content = content)
    }
}

/** The gallery: every element in every state, in [theme], on the surface. */
@Composable
fun InkGallery(theme: InkTokens.Theme, modifier: Modifier = Modifier, only: String? = null) {
    InkTheme(theme) {
        Column(
            verticalArrangement = Arrangement.spacedBy(24.dp),
            modifier = modifier
                .fillMaxSize()
                .background(LocalInkColors.current.surface)
                .verticalScroll(rememberScrollState())
                .padding(16.dp),
        ) {
            for (entry in InkGalleryEntries.filter { only == null || it.id == only }) {
                Column(Modifier.fillMaxWidth().testTag("gallery-${entry.id}"), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(
                        entry.name,
                        style = MaterialTheme.typography.titleMedium,
                        color = LocalInkColors.current.onSurface,
                        modifier = Modifier.semantics { heading() },
                    )
                    entry.content()
                }
            }
        }
    }
}

@Composable
private fun SwitchGallery() {
    var streak by remember { mutableStateOf(false) }
    var reminders by remember { mutableStateOf(true) }
    InkSwitchRow(
        title = "Show streak",
        hint = "On the Study screen",
        checked = streak,
        onCheckedChange = { streak = it },
        modifier = Modifier.testTag("switch-row-off"),
    )
    InkSwitchRow(
        title = "Reminders",
        checked = reminders,
        onCheckedChange = { reminders = it },
        modifier = Modifier.testTag("switch-row-on"),
    )
    InkSwitchRow("Sync over mobile data", checked = false, onCheckedChange = {}, enabled = false, modifier = Modifier.testTag("switch-row-disabled-off"))
    InkSwitchRow("Back up every day", checked = true, onCheckedChange = {}, enabled = false, modifier = Modifier.testTag("switch-row-disabled-on"))
}

@Composable
private fun ButtonGallery() {
    var pressed by remember { mutableStateOf(0) }
    InkButtonRow(Modifier.fillMaxWidth().testTag("button-row")) {
        InkButton("Choose folder", { pressed++ }, style = InkButtonStyle.Secondary, modifier = Modifier.testTag("button-secondary"))
        InkButton("Import PDF", { pressed++ }, modifier = Modifier.testTag("button-primary"))
    }
    InkButtonRow(Modifier.fillMaxWidth()) {
        InkButton("Cancel", {}, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("button-quiet"))
        InkButton("Delete forever", {}, style = InkButtonStyle.Danger, modifier = Modifier.testTag("button-danger"))
    }
    InkButtonRow(Modifier.fillMaxWidth()) {
        InkButton("Choose folder", {}, style = InkButtonStyle.Secondary, enabled = false, modifier = Modifier.testTag("button-secondary-disabled"))
        InkButton("Import PDF", {}, enabled = false, modifier = Modifier.testTag("button-primary-disabled"))
    }
    androidx.compose.foundation.layout.Row {
        InkIconButton(InkIcon.More, "More", {}, modifier = Modifier.testTag("button-icon-more"))
        InkIconButton(InkIcon.Close, "Close", {}, modifier = Modifier.testTag("button-icon-close"))
        InkIconButton(InkIcon.More, "More", {}, enabled = false, modifier = Modifier.testTag("button-icon-disabled"))
    }
    Text("Pressed $pressed times", color = LocalInkColors.current.onSurfaceMuted, modifier = Modifier.testTag("button-pressed"))
}

@Composable
private fun CheckboxGallery() {
    var lines by remember { mutableStateOf(true) }
    var dots by remember { mutableStateOf(false) }
    var report by remember { mutableStateOf(false) }
    var opened by remember { mutableStateOf(0) }
    InkCheckboxRow("Lines", checked = lines, onCheckedChange = { lines = it }, modifier = Modifier.testTag("checkbox-row-on"))
    InkCheckboxRow("Dots", checked = dots, onCheckedChange = { dots = it }, modifier = Modifier.testTag("checkbox-row-off"))
    InkCheckboxRow("Grid", checked = true, onCheckedChange = {}, enabled = false, modifier = Modifier.testTag("checkbox-row-disabled-on"))
    InkTaskRow(
        text = "Hand in the lab report",
        meta = "Friday, Chemistry",
        done = report,
        onDoneChange = { report = it },
        onOpen = { opened++ },
        modifier = Modifier.testTag("checkbox-task"),
    )
    Text("Opened $opened times", color = LocalInkColors.current.onSurfaceMuted, modifier = Modifier.testTag("checkbox-opened"))
}

@Composable
private fun SegmentedGallery() {
    var panel by remember { mutableStateOf(0) }
    InkSegmented(listOf("Pages", "Outline", "Bookmarks"), panel, { panel = it }, modifier = Modifier.testTag("segmented-text"))
    // The icon segments (Grid or List) wait for grid and list in design/icons.
    InkSegmented(listOf("Short", "Detailed", "Key points", "Action items"), 1, {}, enabled = false, modifier = Modifier.testTag("segmented-disabled"))
}

@Composable
private fun TabsGallery() {
    var tab by remember { mutableStateOf(0) }
    InkTabs(listOf("Decks", "Statistics"), tab, { tab = it }, modifier = Modifier.testTag("tabs"))
    InkTabs(listOf("Edit", "Read", "Source"), 0, {}, disabled = setOf(2), modifier = Modifier.testTag("tabs-disabled"))
}
