// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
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
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import kotlin.math.roundToInt
import kotlinx.coroutines.launch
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
    GalleryEntry("slider", "Slider", 1) { SliderGallery() },
    GalleryEntry("stepper", "Stepper", 1) { StepperGallery() },
    GalleryEntry("text-field", "Text field", 1) { TextFieldGallery() },
    GalleryEntry("search-field", "Search field", 1) { SearchFieldGallery() },
    GalleryEntry("tag-chip", "Tag and filter chip", 1) { TagChipGallery() },
    GalleryEntry("filter-menu-chip", "Filter menu chip", 1) { FilterMenuChipGallery() },
    GalleryEntry("choice-card", "Choice card", 1) { ChoiceCardGallery() },
    GalleryEntry("date-quick-picks", "Date quick picks", 1) { DatePicksGallery() },
    GalleryEntry("calendar", "Calendar", 1) { CalendarGallery() },
    GalleryEntry("composer", "Composer", 1) { ComposerGallery() },
    GalleryEntry("dialog", "Dialog", 1) { DialogGallery() },
    GalleryEntry("font-picker", "Font picker", 1) { FontPickerGallery() },
    GalleryEntry("selection-pill", "Selection pill (Lumen)", 1) { SelectionPillGallery() },
    GalleryEntry("toolbar", "Toolbar", 2) { ToolbarGallery() },
    GalleryEntry("tab-bar", "Tab bar", 2) { TabBarGallery() },
    GalleryEntry("sheet", "Sheet", 2) { SheetGallery() },
    GalleryEntry("list-menu", "List menu", 2) { ListMenuGallery() },
    GalleryEntry("card", "Card", 2) { CardGallery() },
    GalleryEntry("section-header", "Section header", 2) { SectionHeaderGallery() },
    GalleryEntry("side-panel", "Side panel", 2) { SidePanelGallery() },
    GalleryEntry("popover", "Popover", 2) { PopoverGallery() },
    GalleryEntry("find-bar", "Find bar", 2) { FindBarGallery() },
    GalleryEntry("page-position-pill", "Page position pill", 2) { PagePillGallery() },
    GalleryEntry("sidebar", "Sidebar", 2) { SidebarGallery() },
    GalleryEntry("edit-bar", "Edit bar", 2) { EditBarGallery() },
    GalleryEntry("document-tabs", "Document tabs", 2) { DocumentTabsGallery() },
    GalleryEntry("split-view", "Split view", 2) { SplitViewGallery() },
    GalleryEntry("floating-window", "Floating window", 2) { FloatingWindowGallery() },
    GalleryEntry("quick-switcher", "Quick switcher", 2) { QuickSwitcherGallery() },
    GalleryEntry("lumen-surfaces", "Lumen canvas and card", 2) { LumenSurfacesGallery() },
    GalleryEntry("glow", "Glow (Lumen)", 2) { GlowGallery() },
    GalleryEntry("predictive-back", "Predictive back pane (Lumen)", 2) { PredictiveBackGallery() },
    GalleryEntry("banner", "Banner", 3) { BannerGallery() },
    GalleryEntry("toast", "Toast", 3) { ToastGallery() },
    GalleryEntry("toast-stack", "Toast stack (Lumen)", 3) { ToastStackGallery() },
    GalleryEntry("tip", "Tip", 3) { TipGallery() },
    GalleryEntry("sync-status", "Sync status", 3) { SyncStatusGallery() },
    GalleryEntry("progress", "Progress", 3) { ProgressGallery() },
    GalleryEntry("empty-state", "Empty state", 3) { EmptyStateGallery() },
    GalleryEntry("context-bar", "Context bar", 3) { ContextBarGallery() },
    GalleryEntry("badge", "Badge", 3) { BadgeGallery() },
    GalleryEntry("reminder-card", "Reminder card", 3) { ReminderCardGallery() },
    GalleryEntry("stat-tile", "Stat tile", 3) { StatTileGallery() },
    GalleryEntry("numbered-steps", "Numbered steps", 3) { NumberedStepsGallery() },
    GalleryEntry("consent-sheet", "Consent sheet", 3) { ConsentSheetGallery() },
    GalleryEntry("list-row", "List row", 4) { ListRowGallery() },
    GalleryEntry("settings-rows", "Settings rows", 4) { SettingsRowsGallery() },
    GalleryEntry("notebook-tile", "Notebook tile", 4) { NotebookTileGallery() },
    GalleryEntry("cover-picker", "Cover picker", 4) { CoverPickerGallery() },
    GalleryEntry("search-result", "Search result", 4) { SearchResultGallery() },
    GalleryEntry("trash-row", "Trash row", 4) { TrashRowGallery() },
    GalleryEntry("version-history", "Version history", 4) { VersionHistoryGallery() },
    GalleryEntry("quick-capture", "Quick capture", 4) { QuickCaptureGallery() },
    GalleryEntry("template-tile", "Template tile", 4) { TemplateTileGallery() },
    GalleryEntry("swatch", "Swatch", 5) { SwatchGallery() },
    GalleryEntry("width-picker", "Width picker", 5) { WidthPickerGallery() },
    GalleryEntry("width-slider", "Width slider", 5) { WidthSliderGallery() },
    GalleryEntry("tool-tray", "Tool tray and Tool button", 5) { ToolTrayGallery() },
    GalleryEntry("pen-box", "Pen box", 5) { PenBoxGallery() },
    GalleryEntry("color-picker", "Color picker", 5) { ColorPickerGallery() },
    GalleryEntry("tool-options-panel", "Tool options panel", 5) { ToolOptionsGallery() },
    GalleryEntry("shape-picker", "Shape picker", 5) { ShapePickerGallery() },
    GalleryEntry("layers-panel", "Layers panel", 5) { LayersGallery() },
    GalleryEntry("add-page-options", "Add page options", 5) { AddPageGallery() },
    GalleryEntry("sticker-picker", "Sticker picker", 5) { StickerGallery() },
    GalleryEntry("lock-badge", "Lock badge", 5) { InkLockBadge("Locked", modifier = Modifier.testTag("lock-badge")) },
    GalleryEntry("page-strip", "Page strip and thumbnail", 5) { PageStripGallery() },
    GalleryEntry("outline", "Outline", 5) { OutlineGallery() },
    GalleryEntry("zoom-window", "Zoom window", 5) { InkZoomWindow("Zoom window", modifier = Modifier.testTag("zoom-window")) {} },
    GalleryEntry("canvas", "Things on the canvas", 5) { CanvasGallery() },
    GalleryEntry("editor-blocks", "Editor blocks", 6) { EditorBlocksGallery() },
    GalleryEntry("format-bar", "Format bar", 6) { FormatBarGallery() },
    GalleryEntry("link-suggestions", "Link suggestions, backlinks and note info", 6) { LinksGallery() },
    GalleryEntry("reading", "Reading pieces", 6) { ReadingGallery() },
    GalleryEntry("flashcards", "Flashcard, card type and card mark", 7) { FlashcardGallery() },
    GalleryEntry("review", "Review buttons, quiz and score", 7) { ReviewGallery() },
    GalleryEntry("decks", "Deck tiles, streak and statistics", 7) { DecksGallery() },
    GalleryEntry("study-timer", "Study timer", 7) { TimerGallery() },
    GalleryEntry("study-tasks", "Task row and writing pad", 7) { StudyTasksGallery() },
    GalleryEntry("recording", "Recording bar", 8) { RecordingGallery() },
    GalleryEntry("audio-player", "Audio player", 8) { AudioPlayerGallery() },
    GalleryEntry("transcript", "Transcript", 8) { TranscriptGallery() },
    GalleryEntry("messages", "Assistant messages", 8) { MessagesGallery() },
    GalleryEntry("recognition", "Recognition result", 8) { RecognitionGallery() },
    GalleryEntry("ask-card", "Ask card", 8) { AskCardGallery() },
    GalleryEntry("note-views", "Note views panel", 8) { NoteViewsGallery() },
    GalleryEntry("app-lock", "App lock", 9) { AppLockGallery() },
    GalleryEntry("author-colors", "Author colors (proposal)", 9) { AuthorColorsGallery() },
    GalleryEntry("camera", "Camera controls", 9) { CameraGallery() },
    GalleryEntry("crop", "Crop handles", 9) { CropGallery() },
    GalleryEntry("devices", "Device rows", 9) { DevicesGallery() },
    GalleryEntry("onboarding", "Onboarding step", 9) { OnboardingGallery() },
    GalleryEntry("pairing", "QR pairing", 9) { PairingGallery() },
    GalleryEntry("recovery", "Recovery code", 9) { RecoveryGallery() },
    GalleryEntry("sharing", "Sharing rows", 9) { SharingGallery() },
    GalleryEntry("quick-note-tile", "Control Center control (Quick Settings tile)", 10) { TileGallery() },
    GalleryEntry("live-update", "Live Activity (ongoing notification)", 10) { LiveUpdateGallery() },
    GalleryEntry("widget", "Widget", 10) { WidgetGallery() },
)

/** One of the six token themes, as Material 3 and the ink colors, for the gallery and the element tests. */
@Composable
fun InkTheme(theme: InkTokens.Theme, content: @Composable () -> Unit) {
    val dark = theme == InkTokens.Theme.DARK || theme == InkTokens.Theme.HC_DARK
    MaterialTheme(colorScheme = theme.colors.toColorScheme(dark)) {
        CompositionLocalProvider(
            LocalInkColors provides theme.colors,
            org.inkstead.app.design.LocalEink provides (theme == InkTokens.Theme.EINK),
            content = content,
        )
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
        InkButton("Remove", {}, style = InkButtonStyle.QuietDanger, modifier = Modifier.testTag("button-quiet-danger"))
        InkButton("Remove", {}, style = InkButtonStyle.QuietDanger, enabled = false, modifier = Modifier.testTag("button-quiet-danger-disabled"))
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

@Composable
private fun SliderGallery() {
    var retention by remember { mutableStateOf(0.90f) }
    var ended by remember { mutableStateOf<Float?>(null) }
    var size by remember { mutableStateOf(2f) }
    InkSlider(
        label = "Target retention",
        value = retention,
        onValue = { retention = it },
        onValueEnd = { ended = it },
        valueText = "${(retention * 100).roundToInt()} percent",
        valueRange = 0.70f..0.97f,
        hint = "Reviews come more often as it goes up",
        modifier = Modifier.testTag("slider-continuous"),
    )
    Text("Saved ${ended?.let { (it * 100).roundToInt() } ?: "-"}", color = LocalInkColors.current.onSurfaceMuted, modifier = Modifier.testTag("slider-saved"))
    InkSlider("Text size", size, { size = it }, valueText = "${size.toInt()}", valueRange = 0f..4f, steps = 3, modifier = Modifier.testTag("slider-stops"))
    InkSlider("Eye comfort", 0.5f, {}, valueText = "50 percent", enabled = false, modifier = Modifier.testTag("slider-disabled"))
}

@Composable
private fun StepperGallery() {
    var cards by remember { mutableStateOf(20) }
    var reviews by remember { mutableStateOf(200) }
    InkStepper("New cards a day", cards, { cards = it }, 0..9999, "Fewer", "More", modifier = Modifier.testTag("stepper"))
    InkStepper("Maximum reviews", reviews, { reviews = it }, 0..200, "Fewer", "More", step = 10, hint = "In steps of 10", modifier = Modifier.testTag("stepper-max"))
}

@Composable
private fun TextFieldGallery() {
    var address by remember { mutableStateOf("sync.inkstead.org") }
    var bad by remember { mutableStateOf("sync inkstead") }
    var password by remember { mutableStateOf("") }
    var cue by remember { mutableStateOf("") }
    InkTextField(address, { address = it }, "Server address", hint = "The address of your own sync server", clearLabel = "Clear", modifier = Modifier.testTag("text-field"))
    InkTextField(bad, { bad = it }, "Server address", error = "Enter an address like sync.example.com, without spaces.", modifier = Modifier.testTag("text-field-error"))
    InkPasswordField(
        password, { password = it }, "New password", showLabel = "Show", hideLabel = "Hide",
        strength = strength(password),
        strengthText = strength(password).name,
        modifier = Modifier.testTag("text-field-password"),
    )
    InkTextField(cue, { cue = it }, "Cue", placeholder = "What is the capital of Iraq?", lines = 3, modifier = Modifier.testTag("text-field-multiline"))
    InkTextField("Notes", {}, "Notebook name", enabled = false, modifier = Modifier.testTag("text-field-disabled"))
}

private fun strength(password: String) = when {
    password.length > 11 -> InkPasswordStrength.Strong
    password.length > 7 -> InkPasswordStrength.Fair
    else -> InkPasswordStrength.Weak
}

@Composable
private fun SearchFieldGallery() {
    var query by remember { mutableStateOf("") }
    InkSearchField(query, { query = it }, "Search notes and handwriting", "Clear", modifier = Modifier.testTag("search-field"))
    InkSearchField("oxidation", {}, "Search notes and handwriting", "Clear", modifier = Modifier.testTag("search-field-text"))
    InkSearchField("", {}, "Search templates", "Clear", enabled = false, modifier = Modifier.testTag("search-field-disabled"))
}

@Composable
private fun TagChipGallery() {
    var homework by remember { mutableStateOf(true) }
    var exams by remember { mutableStateOf(false) }
    var removed by remember { mutableStateOf(false) }
    androidx.compose.foundation.layout.FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        InkFilterChip("homework", homework, { homework = it }, modifier = Modifier.testTag("chip-filter-on"))
        InkFilterChip("exams", exams, { exams = it }, modifier = Modifier.testTag("chip-filter-off"))
        InkFilterChip("Speaker 1", false, {}, count = "12", modifier = Modifier.testTag("chip-speaker"))
        InkFilterChip("archive", false, {}, enabled = false, modifier = Modifier.testTag("chip-filter-disabled"))
        InkTagChip("chemistry", {}, color = LocalInkColors.current.accent, modifier = Modifier.testTag("chip-tag"))
        if (!removed) {
            InkTagChip("biology", {}, onRemove = { removed = true }, removeLabel = "Remove biology", modifier = Modifier.testTag("chip-tag-remove"))
        }
    }
}

@Composable
private fun FilterMenuChipGallery() {
    val folders = listOf("Biology", "Chemistry", "A folder with a very long name for the middle")
    var ticked by remember { mutableStateOf(setOf<Int>()) }
    val shown = when (ticked.size) {
        0 -> null
        1 -> "Folder: ${folders[ticked.first()]}"
        else -> "Folder: ${ticked.size}"
    }
    InkFilterMenuChip(
        name = "Folder",
        values = folders.mapIndexed { i, f -> InkFilterValue(f, "${3 + i}", i in ticked) },
        onToggle = { i -> ticked = if (i in ticked) ticked - i else ticked + i },
        onClear = { ticked = emptySet() },
        clearLabel = "Clear filter",
        shown = shown,
        modifier = Modifier.testTag("filter-menu-chip"),
    )
}

@Composable
private fun ChoiceCardGallery() {
    var place by remember { mutableStateOf(0) }
    InkChoiceCards(
        choices = listOf(
            InkChoice("On this device", "Your notes stay here. You can sync later.", badge = "Recommended"),
            InkChoice("In a folder you choose", "For a cloud folder or a USB drive."),
            InkChoice("Inkstead Sync", "End-to-end encrypted sync between your devices.", pill = "Coming later"),
        ),
        selected = place,
        onSelect = { place = it },
        modifier = Modifier.testTag("choice-cards"),
    )
}

@Composable
private fun DialogGallery() {
    var asking by remember { mutableStateOf(0) }
    var answer by remember { mutableStateOf("none") }
    androidx.compose.foundation.layout.Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        InkButton("Delete recording", { asking = 1 }, style = InkButtonStyle.Danger, modifier = Modifier.testTag("dialog-open-destructive"))
        InkButton("Two ways", { asking = 2 }, style = InkButtonStyle.Secondary, modifier = Modifier.testTag("dialog-open-two"))
    }
    Text("Answer: $answer", color = LocalInkColors.current.onSurfaceMuted, modifier = Modifier.testTag("dialog-answer"))
    when (asking) {
        1 -> InkDialog(
            title = "Delete this recording?",
            message = "It goes to the trash for 30 days.",
            cancelLabel = "Cancel",
            onCancel = { asking = 0; answer = "cancel" },
            actions = listOf(InkDialogAction("Delete", { asking = 0; answer = "delete" }, danger = true)),
            modifier = Modifier.testTag("dialog"),
        )
        2 -> InkDialog(
            title = "Delete this recording?",
            message = "The timestamps in the note can stay.",
            cancelLabel = "Cancel",
            onCancel = { asking = 0; answer = "cancel" },
            actions = listOf(
                InkDialogAction("Delete recording and timestamps", { asking = 0; answer = "both" }, danger = true),
                InkDialogAction("Delete recording, keep timestamps", { asking = 0; answer = "recording" }, danger = true),
            ),
            modifier = Modifier.testTag("dialog"),
        )
    }
}

@Composable
private fun DatePicksGallery() {
    var pick by remember { mutableStateOf(1) }
    var opened by remember { mutableStateOf(0) }
    InkDatePicks(listOf("Today", "Tomorrow", "Next week", "Pick a date…", "No date"), pick, { pick = it }, modifier = Modifier.testTag("date-picks"))
    InkPickRow("Remind me", "9:00", { opened++ }, modifier = Modifier.testTag("date-row-remind"))
    InkPickRow("Repeat", "Never", { opened++ }, enabled = false, modifier = Modifier.testTag("date-row-repeat"))
    Text("Opened $opened times", color = LocalInkColors.current.onSurfaceMuted, modifier = Modifier.testTag("date-opened"))
}

@Composable
private fun CalendarGallery() {
    var chosen by remember { mutableStateOf<Int?>(null) }
    // November 2026 starts on a Sunday; weeks start on Monday here, so six blanks first.
    val days = List(6) { null } + (1..30).map { d ->
        InkDay("$d", "November $d, 2026" + if (d == 20) ", has a note" else "", dot = d == 20 || d == 3, today = d == 24)
    } + List(6) { null }
    InkMonthGrid("November 2026", listOf("M", "T", "W", "T", "F", "S", "S"), days, chosen, { chosen = it }, modifier = Modifier.testTag("calendar"))
}

@Composable
private fun ComposerGallery() {
    var ask by remember { mutableStateOf("") }
    var task by remember { mutableStateOf("") }
    var sent by remember { mutableStateOf(0) }
    InkComposer(ask, { ask = it }, "Ask about your notes", "Send", { sent++; ask = "" }, micLabel = "Hold to talk", onMic = {}, modifier = Modifier.testTag("composer-chat"))
    InkComposer(task, { task = it }, "Add a task", "Add", { sent++; task = "" }, modifier = Modifier.testTag("composer-quick-add"))
    Text("Sent $sent", color = LocalInkColors.current.onSurfaceMuted, modifier = Modifier.testTag("composer-sent"))
}

@Composable
private fun FontPickerGallery() {
    var open by remember { mutableStateOf(false) }
    var font by remember { mutableStateOf("Sans") }
    androidx.compose.foundation.layout.Box {
        InkButton("Font: $font", { open = true }, style = InkButtonStyle.Secondary, modifier = Modifier.testTag("font-button"))
        InkFontMenu(
            expanded = open,
            onDismiss = { open = false },
            builtIn = listOf(
                InkFont("Sans", androidx.compose.ui.text.font.FontFamily.SansSerif),
                InkFont("Serif", androidx.compose.ui.text.font.FontFamily.Serif),
                InkFont("Mono", androidx.compose.ui.text.font.FontFamily.Monospace),
            ),
            downloaded = listOf(InkFont("Cursive", androidx.compose.ui.text.font.FontFamily.Cursive)),
            current = font,
            onChoose = { font = it.name; open = false },
            moreLabel = "More fonts…",
            onMore = { open = false },
        )
    }
}

@OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
@Composable
private fun ToolbarGallery() {
    var finger by remember { mutableStateOf(false) }
    var backs by remember { mutableStateOf(0) }
    InkToolbar(
        title = "Physics lab",
        context = "School · Physics",
        onBack = { backs++ },
        backLabel = "Navigate up",
        modifier = Modifier.testTag("toolbar"),
    ) {
        InkToolbarToggle(androidx.compose.ui.res.painterResource(InkIcon.Pencil.res), "Draw with finger", finger, { finger = it }, modifier = Modifier.testTag("toolbar-finger"))
        InkToolbarButton(androidx.compose.ui.res.painterResource(InkIcon.Undo.res), "Undo", {}, modifier = Modifier.testTag("toolbar-undo"))
        InkToolbarButton(androidx.compose.ui.res.painterResource(InkIcon.Redo.res), "Redo", {}, enabled = false, modifier = Modifier.testTag("toolbar-redo"))
        InkToolbarButton(androidx.compose.ui.res.painterResource(InkIcon.More.res), "More", {})
    }
    Text("Back $backs", color = LocalInkColors.current.onSurfaceMuted, modifier = Modifier.testTag("toolbar-backs"))
}

@Composable
private fun TabBarGallery() {
    var section by remember { mutableStateOf(1) }
    val icon = androidx.compose.ui.res.painterResource(InkIcon.Notebook.res)
    val names = listOf("Today", "Notes", "Study", "Tasks", "Voice")
    androidx.compose.foundation.layout.Box(Modifier.fillMaxWidth().height(320.dp).testTag("tab-bar")) {
        InkSectionScaffold(
            sections = names.map { InkSection(it, if (it == "Voice") androidx.compose.ui.res.painterResource(InkIcon.Mic.res) else icon) },
            selected = section,
            onSelect = { section = it },
        ) {
            Text(names[section], color = LocalInkColors.current.onSurface, modifier = Modifier.padding(16.dp).testTag("tab-bar-content"))
        }
    }
}

@Composable
private fun SheetGallery() {
    var open by remember { mutableStateOf(false) }
    var name by remember { mutableStateOf("") }
    var result by remember { mutableStateOf("none") }
    InkButton("New folder", { open = true }, style = InkButtonStyle.Secondary, modifier = Modifier.testTag("sheet-open"))
    Text("Result: $result", color = LocalInkColors.current.onSurfaceMuted, modifier = Modifier.testTag("sheet-result"))
    if (open) {
        InkSheet(
            title = "New folder",
            cancelLabel = "Cancel",
            onCancel = { open = false; result = "cancel" },
            doneLabel = "Done",
            onDone = { open = false; result = "done $name" },
            doneEnabled = name.isNotBlank(),
            changed = name.isNotEmpty(),
        ) {
            InkTextField(name, { name = it }, "Name", modifier = Modifier.testTag("sheet-name"))
        }
    }
}

@Composable
private fun ListMenuGallery() {
    var open by remember { mutableStateOf(false) }
    var sort by remember { mutableStateOf("Date edited") }
    var picked by remember { mutableStateOf("none") }
    androidx.compose.foundation.layout.Box {
        InkIconButton(InkIcon.More, "More", { open = true }, modifier = Modifier.testTag("list-menu-open"))
        InkListMenu(
            expanded = open,
            onDismiss = { open = false },
            items = listOf(
                InkMenuItem.Title("Sort by"),
                InkMenuItem.Tick("Name", sort == "Name") { sort = "Name"; open = false },
                InkMenuItem.Tick("Date edited", sort == "Date edited") { sort = "Date edited"; open = false },
                InkMenuItem.Separator,
                InkMenuItem.Action("Rename", { picked = "rename"; open = false }, icon = androidx.compose.ui.res.painterResource(InkIcon.Pencil.res)),
                InkMenuItem.Action("Share", {}, enabled = false),
                InkMenuItem.Separator,
                InkMenuItem.Action("Move to trash", { picked = "trash"; open = false }, danger = true),
            ),
        )
    }
    Text("Sort: $sort, picked: $picked", color = LocalInkColors.current.onSurfaceMuted, modifier = Modifier.testTag("list-menu-result"))
}

@Composable
private fun CardGallery() {
    var synced by remember { mutableStateOf(0) }
    InkCard(
        title = "Synced",
        text = "4 devices, last change 2 minutes ago",
        icon = androidx.compose.ui.res.painterResource(InkIcon.Synced.res),
        action = { InkButton("Sync now", { synced++ }, style = InkButtonStyle.Secondary, modifier = Modifier.testTag("card-sync")) },
        modifier = Modifier.testTag("card-status"),
    )
    InkCard(title = "Notebook info", modifier = Modifier.testTag("card-info")) {
        InkInfoRow("Pages", "42")
        InkInfoRow("Size", "18 MB")
    }
    InkActionCard("Import PDF", { synced++ }, text = "From Files or another app", icon = androidx.compose.ui.res.painterResource(InkIcon.Pdf.res), modifier = Modifier.testTag("card-action"))
    Text("Pressed $synced", color = LocalInkColors.current.onSurfaceMuted, modifier = Modifier.testTag("card-pressed"))
}

@Composable
private fun SectionHeaderGallery() {
    var open by remember { mutableStateOf(true) }
    var moved by remember { mutableStateOf(false) }
    InkSectionHeader(
        title = "Overdue",
        count = "2 tasks",
        expanded = open,
        onToggle = { open = !open },
        expandedLabel = "Expanded",
        collapsedLabel = "Collapsed",
        overdue = true,
        actionLabel = "Move to today",
        onAction = { moved = true },
        modifier = Modifier.testTag("section-overdue"),
    )
    if (open) Text(if (moved) "Moved" else "Hand in the lab report", color = LocalInkColors.current.onSurface, modifier = Modifier.padding(horizontal = 16.dp).testTag("section-rows"))
    InkSectionHeader("Today", count = "3 tasks", modifier = Modifier.testTag("section-today"))
    InkSectionHeader("Sync", small = true, modifier = Modifier.testTag("section-settings"))
}

@Composable
private fun SidePanelGallery() {
    var open by remember { mutableStateOf(true) }
    androidx.compose.foundation.layout.Row(Modifier.fillMaxWidth().height(260.dp)) {
        Text("Page", color = LocalInkColors.current.onSurface, modifier = Modifier.weight(1f).padding(16.dp))
        if (open) {
            InkSidePanel("Pages", onClose = { open = false }, closeLabel = "Close", width = 200.dp, modifier = Modifier.testTag("side-panel")) {
                Text("Page 42, Pendulum", color = LocalInkColors.current.onSurface, modifier = Modifier.padding(16.dp))
            }
        } else {
            InkButton("Pages", { open = true }, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("side-panel-open"))
        }
    }
}

@Composable
private fun PopoverGallery() {
    var open by remember { mutableStateOf(false) }
    var width by remember { mutableStateOf(1) }
    androidx.compose.foundation.layout.Box {
        InkButton("Ballpoint pen", { open = true }, style = InkButtonStyle.Secondary, modifier = Modifier.testTag("popover-open"))
        if (open) {
            InkPopover("Ballpoint pen", onDismiss = { open = false }, modifier = Modifier.testTag("popover")) {
                InkSegmented(listOf("Fine", "Medium", "Bold"), width, { width = it })
            }
        }
    }
    Text("Width $width", color = LocalInkColors.current.onSurfaceMuted, modifier = Modifier.testTag("popover-width"))
}

@Composable
private fun FindBarGallery() {
    var query by remember { mutableStateOf("pendulum") }
    var match by remember { mutableStateOf(2) }
    InkFindBar(
        query = query,
        onQueryChange = { query = it },
        placeholder = "Find in notebook",
        count = "$match of 6",
        onPrevious = { match = (match - 1).coerceAtLeast(1) },
        onNext = { match = (match + 1).coerceAtMost(6) },
        onClose = {},
        previousLabel = "Previous match",
        nextLabel = "Next match",
        closeLabel = "Close find",
        modifier = Modifier.testTag("find-bar"),
    )
}

@Composable
private fun PagePillGallery() {
    var goTo by remember { mutableStateOf(0) }
    androidx.compose.foundation.layout.Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        InkPagePill("47 / 48", "Page 47 of 48", onClick = { goTo++ }, modifier = Modifier.testTag("page-pill"))
        InkPagePill("150 %", "Zoom 150 percent", modifier = Modifier.testTag("zoom-pill"))
    }
    Text("Go to $goTo", color = LocalInkColors.current.onSurfaceMuted, modifier = Modifier.testTag("page-pill-goto"))
}

@Composable
private fun SidebarGallery() {
    var place by remember { mutableStateOf(1) }
    androidx.compose.foundation.layout.Box(Modifier.fillMaxWidth().height(260.dp).testTag("sidebar")) {
        InkSidebar(width = 260.dp) {
            InkSidebarRow("Recent", place == 0, { place = 0 }, icon = androidx.compose.ui.res.painterResource(InkIcon.Note.res))
            InkSidebarHeading("Folders")
            InkSidebarRow("Physics", place == 1, { place = 1 }, icon = androidx.compose.ui.res.painterResource(InkIcon.Folder.res), badge = "24")
            InkSidebarRow("Chemistry", place == 2, { place = 2 }, icon = androidx.compose.ui.res.painterResource(InkIcon.Folder.res), badge = "9")
        }
    }
}

@Composable
private fun EditBarGallery() {
    var color by remember { mutableStateOf(false) }
    var cut by remember { mutableStateOf(0) }
    InkEditBar("Selection actions", modifier = Modifier.testTag("edit-bar")) {
        InkEditBarItem("Cut", { cut++ })
        InkEditBarItem("Copy", {})
        InkEditBarItem("Color", { color = !color }, open = color, expandedLabel = "Expanded", collapsedLabel = "Collapsed")
        InkEditBarItem("Convert to text", {}, enabled = false)
    }
    Text("Cut $cut", color = LocalInkColors.current.onSurfaceMuted, modifier = Modifier.testTag("edit-bar-cut"))
}

@Composable
private fun DocumentTabsGallery() {
    var tabs by remember { mutableStateOf(listOf("Physics lab", "Lecture 4.pdf", "Reading list")) }
    var open by remember { mutableStateOf(1) }
    InkDocumentTabs(
        tabs = tabs.map { InkDocumentTab(it, "Close $it") },
        selected = open,
        onSelect = { open = it },
        onClose = { i -> tabs = tabs.filterIndexed { k, _ -> k != i }; open = open.coerceAtMost(tabs.size - 1) },
        newLabel = "New tab",
        onNew = { tabs = tabs + "Untitled"; open = tabs.size - 1 },
        actions = listOf(InkTabAction("Open beside") {}),
        modifier = Modifier.testTag("document-tabs"),
    )
}

@Composable
private fun SplitViewGallery() {
    var share by remember { mutableStateOf(0.5f) }
    androidx.compose.foundation.layout.Box(Modifier.fillMaxWidth().height(200.dp).testTag("split-view")) {
        InkSplitView(
            fraction = share,
            onFraction = { share = it },
            dividerLabel = "Divider",
            percent = { "$it percent" },
            leading = { Text("Notebook", color = LocalInkColors.current.onSurface, modifier = Modifier.padding(8.dp)) },
            trailing = { Text("PDF", color = LocalInkColors.current.onSurface, modifier = Modifier.padding(8.dp)) },
        )
    }
}

@Composable
private fun FloatingWindowGallery() {
    var at by remember { mutableStateOf(androidx.compose.ui.geometry.Offset(16f, 16f)) }
    var shown by remember { mutableStateOf(true) }
    androidx.compose.foundation.layout.Box(Modifier.fillMaxWidth().height(260.dp).testTag("floating-area")) {
        if (shown) {
            InkFloatingWindow(
                title = "Lecture 4.pdf",
                position = at,
                onMove = { at = it },
                dockLabel = "Dock beside",
                onDock = {},
                closeLabel = "Close window",
                onClose = { shown = false },
                size = androidx.compose.ui.unit.DpSize(240.dp, 180.dp),
            ) { Text("Page 3", color = LocalInkColors.current.onSurface, modifier = Modifier.padding(8.dp)) }
        }
    }
}

@Composable
private fun QuickSwitcherGallery() {
    var open by remember { mutableStateOf(false) }
    var query by remember { mutableStateOf("phy") }
    var opened by remember { mutableStateOf("none") }
    InkButton("Go to", { open = true }, style = InkButtonStyle.Secondary, modifier = Modifier.testTag("switcher-open"))
    Text("Opened $opened", color = LocalInkColors.current.onSurfaceMuted, modifier = Modifier.testTag("switcher-opened"))
    if (open) {
        val all = listOf(InkSwitcherResult("Physics lab", "Physics"), InkSwitcherResult("Physics exam", "Physics"), InkSwitcherResult("Physiology", "Biology"))
        val results = all.filter { it.name.contains(query, ignoreCase = true) }
        InkQuickSwitcher(
            query = query,
            onQueryChange = { query = it },
            placeholder = "Go to",
            count = "${results.size} results",
            results = results,
            highlighted = 0,
            onOpen = { opened = results[it].name; open = false },
            onDismiss = { open = false },
        )
    }
}

@Composable
private fun BannerGallery() {
    var shown by remember { mutableStateOf(true) }
    if (shown) {
        InkBanner("Couldn't open Lab 4.pdf", InkBannerKind.Danger, message = "The file is damaged.", actionLabel = "Restore", closeLabel = "Close", onClose = { shown = false }, modifier = Modifier.testTag("banner-danger"))
    }
    InkBanner("Sync is paused", InkBannerKind.Warning, message = "No connection.", modifier = Modifier.testTag("banner-warning"))
}

@Composable
private fun ToastGallery() {
    val host = remember { androidx.compose.material3.SnackbarHostState() }
    val scope = androidx.compose.runtime.rememberCoroutineScope()
    var undone by remember { mutableStateOf(false) }
    InkButton("Move to trash", {
        scope.launch {
            if (host.showSnackbar("Moved 3 items to the trash.", actionLabel = "Undo") == androidx.compose.material3.SnackbarResult.ActionPerformed) undone = true
        }
    }, style = InkButtonStyle.Secondary, modifier = Modifier.testTag("toast-open"))
    Text("Undone $undone", color = LocalInkColors.current.onSurfaceMuted, modifier = Modifier.testTag("toast-undone"))
    androidx.compose.material3.SnackbarHost(host) { InkToast(it) }
}

@OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
@Composable
private fun TipGallery() {
    val state = androidx.compose.material3.rememberTooltipState(isPersistent = true)
    val scope = androidx.compose.runtime.rememberCoroutineScope()
    InkTip("Tip", "Tap with two fingers to undo.", state, "Got it", { state.dismiss() }) {
        InkButton("Show tip", { scope.launch { state.show() } }, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("tip-open"))
    }
}

@Composable
private fun SyncStatusGallery() {
    var taps by remember { mutableStateOf(0) }
    InkSyncStatus(InkSyncState.Synced, "Synced", "Up to date", { taps++ }, modifier = Modifier.testTag("sync-synced"))
    InkSyncStatus(InkSyncState.Syncing, "Indexing", "Handwriting", {}, progress = 0.26f, progressText = "26 percent", modifier = Modifier.testTag("sync-indexing"))
    Text("Taps $taps", color = LocalInkColors.current.onSurfaceMuted, modifier = Modifier.testTag("sync-taps"))
}

@Composable
private fun ProgressGallery() {
    var cancelled by remember { mutableStateOf(false) }
    InkProgress("Importing from Goodnotes", 0.3f, percent = "30 percent", detail = "12 of 40 notebooks", cancelLabel = "Cancel", onCancel = { cancelled = true }, modifier = Modifier.testTag("progress"))
    InkProgress("Preparing", null, modifier = Modifier.testTag("progress-indeterminate"))
    Text("Cancelled $cancelled", color = LocalInkColors.current.onSurfaceMuted, modifier = Modifier.testTag("progress-cancelled"))
}

@Composable
private fun EmptyStateGallery() {
    InkEmptyState("No notebooks yet", text = "Make one, or import from another app.", primaryLabel = "New notebook", quietLabel = "Import", modifier = Modifier.testTag("empty-state"))
}

@Composable
private fun ContextBarGallery() {
    var recognized by remember { mutableStateOf(false) }
    InkContextBar("This looks like a scan. Recognize text?", quiet = listOf("Not now" to {}), mainLabel = "Recognize", onMain = { recognized = true }, modifier = Modifier.testTag("context-bar"))
    Text("Recognized $recognized", color = LocalInkColors.current.onSurfaceMuted, modifier = Modifier.testTag("context-recognized"))
}

@Composable
private fun BadgeGallery() {
    androidx.compose.foundation.layout.Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        InkBadge("3", kind = InkBadgeKind.Count, modifier = Modifier.testTag("badge-count"))
        InkBadge("Pinned", modifier = Modifier.testTag("badge-pinned"))
        InkBadge("New", kind = InkBadgeKind.New)
        InkBadge("Leaves this device", kind = InkBadgeKind.Warning)
    }
}

@Composable
private fun ReminderCardGallery() {
    var result by remember { mutableStateOf("none") }
    InkReminderCard("Reminder, today 16:00", "Hand in the lab report", "Week plan, line 12", "Done", { result = "done" }, "Later", { result = "later" }, { result = "open" }, modifier = Modifier.testTag("reminder"))
    Text("Result $result", color = LocalInkColors.current.onSurfaceMuted, modifier = Modifier.testTag("reminder-result"))
}

@Composable
private fun StatTileGallery() {
    androidx.compose.foundation.layout.Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        InkStatTile("12", "Streak", "Streak, 12 days", modifier = Modifier.weight(1f).testTag("stat-streak"))
        InkStatTile("3", "Need a look", "Warning, need a look, 3", warning = true, modifier = Modifier.weight(1f))
    }
}

@Composable
private fun NumberedStepsGallery() {
    InkNumberedSteps(
        steps = listOf("On your other tablet, open Sync.", "Point this camera at the code.", "Wait for the library."),
        states = listOf(InkStepState.Done, InkStepState.Current, InkStepState.Todo),
        spoken = { i -> "Step ${i + 1} of 3, " + listOf("done", "current", "to do")[i] },
        modifier = Modifier.testTag("steps"),
    )
}

@Composable
private fun ConsentSheetGallery() {
    var open by remember { mutableStateOf(false) }
    var answer by remember { mutableStateOf("none") }
    var tick by remember { mutableStateOf(false) }
    InkButton("Record", { open = true }, style = InkButtonStyle.Secondary, modifier = Modifier.testTag("consent-open"))
    Text("Answer $answer", color = LocalInkColors.current.onSurfaceMuted, modifier = Modifier.testTag("consent-answer"))
    if (open) {
        InkConsentSheet(
            title = "Record while you write",
            points = listOf("The recording stays on this device.", "You can delete it at any time."),
            notNowLabel = "Not now",
            onNotNow = { open = false; answer = "not now" },
            actionLabel = "Record",
            onAction = { open = false; answer = "record" },
            tickLabel = "Don't ask again",
            ticked = tick,
            onTick = { tick = it },
        )
    }
}

@Composable
private fun ListRowGallery() {
    var chosen by remember { mutableStateOf(0) }
    InkListRow("Organic chemistry", meta = "Yesterday, 24 pages", icon = androidx.compose.ui.res.painterResource(InkIcon.Notebook.res), selected = chosen == 0, onClick = { chosen = 0 }, modifier = Modifier.testTag("row-chem"))
    InkListRow("Physics lab", meta = "Today, 3 pages", icon = androidx.compose.ui.res.painterResource(InkIcon.Notebook.res), selected = chosen == 1, onClick = { chosen = 1 }, modifier = Modifier.testTag("row-physics"))
}

@Composable
private fun SettingsRowsGallery() {
    var lock by remember { mutableStateOf(0) }
    var opened by remember { mutableStateOf(0) }
    InkSettingsGroup("Privacy", where = "This device only") {
        InkSettingsValueRow("Lock after", listOf("Immediately", "1 minute", "5 minutes")[lock], { opened++ }, modifier = Modifier.testTag("settings-lock"))
        InkSettingsChoices(listOf("Immediately", "1 minute", "5 minutes"), lock, { lock = it }, modifier = Modifier.testTag("settings-choices"))
    }
    Text("Opened $opened", color = LocalInkColors.current.onSurfaceMuted, modifier = Modifier.testTag("settings-opened"))
}

@Composable
private fun NotebookTileGallery() {
    var selecting by remember { mutableStateOf(false) }
    var picked by remember { mutableStateOf(false) }
    var opened by remember { mutableStateOf(0) }
    androidx.compose.foundation.layout.Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        InkNotebookTile("Organic chemistry", "Synced, 24 pages", "Organic chemistry, notebook, synced, 24 pages", { opened++ }, onLongPress = { selecting = true }, selecting = selecting, selected = picked, onSelectedChange = { picked = it }, modifier = Modifier.weight(1f).testTag("tile"))
        androidx.compose.foundation.layout.Spacer(Modifier.weight(1f))
    }
    Text("Opened $opened, selecting $selecting", color = LocalInkColors.current.onSurfaceMuted, modifier = Modifier.testTag("tile-state"))
}

@Composable
private fun CoverPickerGallery() {
    var cover by remember { mutableStateOf(1) }
    val ink = LocalInkColors.current
    val names = listOf("Teal", "Red", "Amber", "Green", "Purple")
    InkSwatchPicker(inkCoverColors(ink).mapIndexed { i, c -> InkPick(names[i], c) }, cover, { cover = it }, modifier = Modifier.testTag("covers"))
}

@Composable
private fun SearchResultGallery() {
    var opened by remember { mutableStateOf("none") }
    InkSearchResult("Physics lab", "Notebook, 2 hits", listOf(InkHit("Page 48, handwriting", "so the period is 2.1 s") { opened = "48" }, InkHit("Page 50, typed", "period of a pendulum") { opened = "50" }), icon = androidx.compose.ui.res.painterResource(InkIcon.Notebook.res), modifier = Modifier.testTag("search-result"))
    Text("Opened $opened", color = LocalInkColors.current.onSurfaceMuted, modifier = Modifier.testTag("search-opened"))
}

@Composable
private fun TrashRowGallery() {
    var result by remember { mutableStateOf("none") }
    InkTrashRow("Lab draft", "From Physics, deleted 12 November on iPhone", "24 days left", "Restore", { result = "restore" }, "Delete permanently", { result = "delete" }, modifier = Modifier.testTag("trash"))
    Text("Result $result", color = LocalInkColors.current.onSurfaceMuted, modifier = Modifier.testTag("trash-result"))
}

@Composable
private fun VersionHistoryGallery() {
    var chosen by remember { mutableStateOf(0) }
    InkVersionTimeline(listOf(InkVersion("09:15", "Autosave, iPhone", name = "Before the exam"), InkVersion("08:40", "3 pages changed, iPad")), chosen, { chosen = it }, modifier = Modifier.testTag("versions"))
}

@Composable
private fun QuickCaptureGallery() {
    var made by remember { mutableStateOf("none") }
    val icon = androidx.compose.ui.res.painterResource(InkIcon.Notebook.res)
    InkQuickCapture(listOf(InkCaptureKind("Notebook", "Pages to write on", icon, { made = "notebook" }), InkCaptureKind("Note", "Typed text", androidx.compose.ui.res.painterResource(InkIcon.Note.res), { made = "note" })), modifier = Modifier.testTag("capture"))
    Text("Made $made", color = LocalInkColors.current.onSurfaceMuted, modifier = Modifier.testTag("capture-made"))
}

@Composable
private fun TemplateTileGallery() {
    var chosen by remember { mutableStateOf(1) }
    InkTemplateTiles(listOf("Blank", "Lined", "Dotted"), chosen, { chosen = it }, modifier = Modifier.testTag("templates"))
}

@Composable
private fun SwatchGallery() {
    val ink = LocalInkColors.current
    var pen by remember { mutableStateOf(1) }
    var hl by remember { mutableStateOf(0) }
    InkSwatches(inkPenSwatches(ink, listOf("Black", "Blue", "Red", "Green", "White")), pen, { pen = it }, modifier = Modifier.testTag("swatches-pen"))
    InkSwatches(inkHighlighterSwatches(ink, listOf("Yellow", "Green", "Pink", "Blue")), hl, { hl = it }, highlighter = true, modifier = Modifier.testTag("swatches-hl"))
}

@Composable
private fun WidthPickerGallery() {
    var w by remember { mutableStateOf(1) }
    InkWidthPicker(listOf("0.3 millimeters", "0.5 millimeters", "1 millimeter"), listOf(4.dp, 7.dp, 12.dp), w, { w = it }, modifier = Modifier.testTag("widths"))
}

@Composable
private fun WidthSliderGallery() {
    var mm by remember { mutableStateOf(0.7f) }
    InkWidthSlider("Width", mm, { mm = it }, "%.1f mm".format(mm), "%.1f millimeters".format(mm), LocalInkColors.current.onSurface, modifier = Modifier.testTag("width-slider"))
}

@Composable
private fun ToolTrayGallery() {
    var tool by remember { mutableStateOf(0) }
    InkToolTray("Tools", modifier = Modifier.testTag("tray")) {
        InkToolButton(androidx.compose.ui.res.painterResource(InkIcon.Pen.res), "Pen, blue", tool == 0, { tool = 0 }, color = org.inkstead.app.design.InkTokens.Ink.inkBlue)
        InkToolButton(androidx.compose.ui.res.painterResource(InkIcon.Eraser.res), "Eraser", tool == 1, { tool = 1 })
        InkToolButton(androidx.compose.ui.res.painterResource(InkIcon.Lasso.res), "Lasso", tool == 2, { tool = 2 })
    }
}

@Composable
private fun PenBoxGallery() {
    var pen by remember { mutableStateOf(0) }
    InkPenBox("Ink", listOf(InkPen("Blue", "fountain pen", "0.7 millimeters", org.inkstead.app.design.InkTokens.Ink.inkBlue), InkPen("Black", "ballpoint pen", "0.5 millimeters", org.inkstead.app.design.InkTokens.Ink.inkBlack)), pen, { pen = it }, actions = listOf(InkTabAction("Edit pen") {}), modifier = Modifier.testTag("pen-box"))
}

@Composable
private fun ColorPickerGallery() {
    val ink = LocalInkColors.current
    var color by remember { mutableStateOf(1) }
    var opacity by remember { mutableStateOf(1f) }
    var dropper by remember { mutableStateOf(0) }
    InkColorPicker(inkPenSwatches(ink, listOf("Black", "Blue", "Red", "Green", "White")), color, { color = it }, opacity, { opacity = it }, "Opacity", "${(opacity * 100).roundToInt()} percent", "Eyedropper", { dropper++ }, modifier = Modifier.testTag("color-picker"))
    Text("Eyedropper $dropper", color = ink.onSurfaceMuted, modifier = Modifier.testTag("color-dropper"))
}

@Composable
private fun ToolOptionsGallery() {
    var whole by remember { mutableStateOf(0) }
    InkToolOptions("Eraser options", modifier = Modifier.testTag("tool-options")) {
        InkSettingsChoices(listOf("Whole stroke", "Part of a stroke"), whole, { whole = it })
        InkButton("Clear page", {}, style = InkButtonStyle.QuietDanger)
    }
}

@Composable
private fun ShapePickerGallery() {
    var shape by remember { mutableStateOf(0) }
    val icon = androidx.compose.ui.res.painterResource(InkIcon.Shapes.res)
    InkShapePicker(listOf("Shapes" to listOf(InkShapeOption("Rectangle", icon), InkShapeOption("Circle", icon)), "Lines and curves" to listOf(InkShapeOption("Line", icon), InkShapeOption("Arrow", icon))), shape, { shape = it }, modifier = Modifier.testTag("shapes"))
}

@Composable
private fun LayersGallery() {
    var current by remember { mutableStateOf(0) }
    var shown by remember { mutableStateOf(listOf(true, true)) }
    listOf("Ink", "Background").forEachIndexed { i, name ->
        InkLayerRow(name, "layer ${i + 1} of 2", current == i, { current = i }, shown[i], { v -> shown = shown.toMutableList().also { it[i] = v } }, "Show $name", actions = listOf(androidx.compose.ui.semantics.CustomAccessibilityAction("Move down") { true }), modifier = Modifier.testTag("layer-$i"))
    }
}

@Composable
private fun AddPageGallery() {
    var color by remember { mutableStateOf(0) }
    var size by remember { mutableStateOf(0) }
    var useForNew by remember { mutableStateOf(true) }
    var added by remember { mutableStateOf(0) }
    val ink = LocalInkColors.current
    InkAddPageOptions("Paper color", listOf(InkSwatchColor("White", AddPageOptionsTokens.paperWhite(ink)), InkSwatchColor("Dark", AddPageOptionsTokens.paperDark(ink))), color, { color = it }, listOf("A4", "Letter", "A5"), size, { size = it }, "Use for new pages", useForNew, { useForNew = it }, "Add page", { added++ }, modifier = Modifier.testTag("add-page"))
    Text("Added $added", color = ink.onSurfaceMuted, modifier = Modifier.testTag("add-page-count"))
}

@Composable
private fun StickerGallery() {
    var group by remember { mutableStateOf(0) }
    var placed by remember { mutableStateOf("none") }
    InkStickerPicker(listOf("Study", "Mine"), group, { group = it }, listOf(InkSticker("Star") { Text("★") }, InkSticker("Check") { Text("✓") }), { placed = listOf("Star", "Check")[it] }, modifier = Modifier.testTag("stickers"))
    Text("Placed $placed", color = LocalInkColors.current.onSurfaceMuted, modifier = Modifier.testTag("sticker-placed"))
}

@Composable
private fun PageStripGallery() {
    var page by remember { mutableStateOf(1) }
    androidx.compose.foundation.layout.Box(Modifier.height(240.dp).testTag("page-strip")) {
        InkPageStrip(3, "Add page", {}, vertical = false) { i ->
            InkPageThumbnail("${i + 1}", "Page ${i + 1}" + if (i == page) ", current page" else "", { page = i }, current = i == page, bookmarked = i == 2)
        }
    }
}

@Composable
private fun OutlineGallery() {
    var current by remember { mutableStateOf(1) }
    var open by remember { mutableStateOf(setOf(0)) }
    InkOutline(
        listOf(InkOutlineItem("Lab 3: springs", "page 41", 0, hasChildren = true), InkOutlineItem("Measurements", "page 42", 1), InkOutlineItem("Answers to exercises", null, 0)),
        current, open, { current = it }, { i -> open = if (i in open) open - i else open + i }, "expanded", "collapsed", modifier = Modifier.testTag("outline"),
    )
}

@Composable
private fun CanvasGallery() {
    val ink = LocalInkColors.current
    val text = androidx.compose.ui.text.rememberTextMeasurer()
    var activated by remember { mutableStateOf(0) }
    androidx.compose.foundation.layout.Box(Modifier.fillMaxWidth().height(420.dp).background(ink.page).testTag("canvas")) {
        androidx.compose.foundation.Canvas(Modifier.matchParentSize()) {
            with(InkCanvasDraw) {
                val d = density
                lasso(ink, text, androidx.compose.ui.geometry.Rect(20 * d, 30 * d, 120 * d, 90 * d), "3 strokes", active = false)
                guideLine(ink, text, androidx.compose.ui.geometry.Offset(150 * d, 40 * d), androidx.compose.ui.geometry.Offset(300 * d, 40 * d), "Horizontal")
                ruler(ink, text, androidx.compose.ui.geometry.Offset(20 * d, 130 * d), 200 * d, 10f, 6 * d, "10°")
                laser(ink, org.inkstead.app.design.InkTokens.Ink.inkRed, listOf(androidx.compose.ui.geometry.Offset(240 * d, 120 * d), androidx.compose.ui.geometry.Offset(280 * d, 140 * d), androidx.compose.ui.geometry.Offset(320 * d, 120 * d)))
                fingerChip(ink, text, "Finger draws", androidx.compose.ui.geometry.Offset(200 * d, 220 * d))
                textBox(ink, androidx.compose.ui.geometry.Rect(20 * d, 250 * d, 140 * d, 290 * d), editing = true, cursor = androidx.compose.ui.geometry.Rect(60 * d, 256 * d, 62 * d, 280 * d))
                table(ink, androidx.compose.ui.geometry.Rect(160 * d, 250 * d, 240 * d, 280 * d), addRowAt = androidx.compose.ui.geometry.Offset(200 * d, 292 * d))
                linkChip(ink, text, "Lab 3", androidx.compose.ui.geometry.Offset(300 * d, 265 * d), pressed = false)
                tape(ink, text, androidx.compose.ui.geometry.Rect(20 * d, 310 * d, 140 * d, 334 * d), "1", peeled = false)
                presenceCursor(ink, text, org.inkstead.app.design.InkTokens.Ink.inkPurple, "Sara", androidx.compose.ui.geometry.Offset(170 * d, 310 * d))
                stickyHandle(ink, androidx.compose.ui.geometry.Offset(280 * d, 320 * d), chosen = true)
                videoBar(ink, text, androidx.compose.ui.geometry.Rect(20 * d, 350 * d, 160 * d, 400 * d), "0:42", 0.3f)
                mathAnswer(ink, text, "42", androidx.compose.ui.geometry.Offset(180 * d, 356 * d), 20 * d, focused = true)
                graphGrid(ink, androidx.compose.ui.geometry.Rect(240 * d, 350 * d, 320 * d, 410 * d), 20 * d, androidx.compose.ui.geometry.Offset(280 * d, 380 * d))
                connector(ink, text, listOf(androidx.compose.ui.geometry.Offset(240 * d, 180 * d), androidx.compose.ui.geometry.Offset(320 * d, 200 * d)), 0, "", androidx.compose.ui.geometry.Offset.Zero)
                minimap(ink, androidx.compose.ui.geometry.Rect(20 * d, 160 * d, 100 * d, 210 * d), listOf(androidx.compose.ui.geometry.Offset(40 * d, 180 * d)), androidx.compose.ui.geometry.Rect(30 * d, 170 * d, 70 * d, 200 * d))
            }
        }
        InkCanvasReaderLayer(
            listOf(
                InkCanvasNode(androidx.compose.ui.unit.DpRect(20.dp, 30.dp, 120.dp, 90.dp), "Lasso selection, 3 strokes", selected = true),
                InkCanvasNode(androidx.compose.ui.unit.DpRect(20.dp, 310.dp, 140.dp, 334.dp), "Tape 1, covered", onActivate = { activated++ }),
            ),
            modifier = Modifier.matchParentSize(),
        )
    }
    Text("Activated $activated", color = ink.onSurfaceMuted, modifier = Modifier.testTag("canvas-activated"))
}

@Composable
private fun EditorBlocksGallery() {
    var done by remember { mutableStateOf(false) }
    var copied by remember { mutableStateOf(0) }
    InkCallout(InkCalloutKind.Tip, "Tip", androidx.compose.ui.res.painterResource(InkIcon.Alert.res)) { Text("Tap with two fingers to undo.", color = LocalInkColors.current.onSurface) }
    InkQuote("The period of a pendulum depends on its length.")
    InkTaskLine("Hand in the lab report", done, { done = it }, modifier = Modifier.testTag("task-line"))
    InkCodeBlock("val g = 9.81", "Kotlin", "Copy", { copied++ })
    Text("Copied $copied", color = LocalInkColors.current.onSurfaceMuted, modifier = Modifier.testTag("code-copied"))
}

@Composable
private fun FormatBarGallery() {
    var bold by remember { mutableStateOf(false) }
    InkFormatBar("Format", modifier = Modifier.testTag("format-bar")) {
        InkFormatTool(androidx.compose.ui.res.painterResource(InkIcon.Text.res), "Bold", { bold = !bold }, on = bold)
        InkFormatSeparator()
        InkFormatTool(androidx.compose.ui.res.painterResource(InkIcon.Check.res), "Checklist", {})
    }
}

@Composable
private fun LinksGallery() {
    var picked by remember { mutableStateOf("none") }
    InkSuggestionRow("Physics lab", "School/Physics", { picked = "lab" }, matches = listOf(InkMatch(0, 3)), ready = true, modifier = Modifier.testTag("suggestion"))
    InkBacklinkCard("Week plan", "…hand in the [[Physics lab]] on Friday…", {}, linkLabel = "Link", onLink = { picked = "link" })
    InkNoteInfoRow("Created", "12 November 2026")
    Text("Picked $picked", color = LocalInkColors.current.onSurfaceMuted, modifier = Modifier.testTag("links-picked"))
}

@Composable
private fun ReadingGallery() {
    var sort by remember { mutableStateOf(0) }
    var opened by remember { mutableStateOf("none") }
    InkTableHeader(listOf("Name", "Due"), sort, { sort = it }, modifier = Modifier.testTag("table-header"))
    InkTableRow(listOf("Lab report", "Friday"), { opened = "row" })
    InkKanbanHeader("To do", "3")
    InkKanbanCard("Lab report", "Friday", { opened = "card" })
    InkSelectionMenu("Selection actions", listOf(InkSelectionAction("Copy", { opened = "copy" }), InkSelectionAction("Look up", {})), colors = inkHighlighterSwatches(LocalInkColors.current, listOf("Yellow", "Green", "Pink", "Blue")), modifier = Modifier.testTag("selection-menu"))
    InkLookUpCard("pendulum", "noun", "A weight hung from a fixed point so that it can swing freely.", listOf(InkLookUpAction("Search the web") { opened = "web" }))
    Text("Opened $opened", color = LocalInkColors.current.onSurfaceMuted, modifier = Modifier.testTag("reading-opened"))
}

@Composable
private fun FlashcardGallery() {
    var side by remember { mutableStateOf("Question") }
    var type by remember { mutableStateOf(0) }
    var marked by remember { mutableStateOf(0) }
    InkSessionSegments(3, 7, "Card 4 of 7", modifier = Modifier.testTag("session-segments"))
    InkFlashcard(side, "Card 4 of 7. $side: What does a pendulum's period depend on?", { side = if (side == "Question") "Answer" else "Question" }, modifier = Modifier.testTag("flashcard")) {
        Text(if (side == "Question") "What does a pendulum's period depend on?" else "Its length and gravity.", color = LocalInkColors.current.onSurface)
    }
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        listOf("Basic" to "Front and back", "Cloze" to "Hide words", "Type in" to "Write the answer").forEachIndexed { i, (t, l) ->
            InkCardTypeTile(t, l, chosen = type == i, onChoose = { type = i }, modifier = Modifier.weight(1f))
        }
    }
    InkCardMark("Flashcard, Physics, due tomorrow", { marked++ }, modifier = Modifier.testTag("card-mark"))
    Text("Marks $marked", color = LocalInkColors.current.onSurfaceMuted, modifier = Modifier.testTag("card-mark-opened"))
}

@Composable
private fun ReviewGallery() {
    var graded by remember { mutableStateOf("none") }
    var picked by remember { mutableStateOf<String?>(null) }
    Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        listOf("Again" to "1 minute", "Hard" to "6 minutes", "Good" to "1 day", "Easy" to "4 days").forEach { (g, iv) ->
            InkReviewButton(g, iv, "$g, again in $iv", { graded = g }, modifier = Modifier.weight(1f), main = g == "Good")
        }
    }
    Text("Graded $graded", color = LocalInkColors.current.onSurfaceMuted, modifier = Modifier.testTag("review-graded"))
    listOf("A" to "The length of the string", "B" to "The mass of the bob").forEach { (k, t) ->
        val state = when {
            picked == null -> InkQuizState.Open
            k == "A" -> InkQuizState.Right
            k == picked -> InkQuizState.Wrong
            else -> InkQuizState.Open
        }
        InkQuizOption(k, t, state, { picked = k }, modifier = Modifier.testTag("quiz-$k"))
    }
    if (picked == "B") {
        Text("Wrong. The right answer is A, the length of the string.", color = LocalInkColors.current.onSurface, modifier = Modifier.testTag("quiz-result").semantics { liveRegion = LiveRegionMode.Polite })
    }
    InkQuizScore("8 / 10", 0.8f, "Score, 8 of 10")
}

@Composable
private fun DecksGallery() {
    var studied by remember { mutableStateOf("none") }
    InkDeckTile("Physics", "48 cards", "12 new", "5 learning", "17 due", "Physics, 48 cards, 12 new, 5 learning, 17 due", { studied = "Physics" }, modifier = Modifier.testTag("deck-tile"))
    Text("Studying $studied", color = LocalInkColors.current.onSurfaceMuted, modifier = Modifier.testTag("deck-studied"))
    InkStreak("12 days in a row", "Goal: 20 cards a day", listOf("M" to true, "T" to true, "W" to true, "T" to false, "F" to false, "S" to false, "S" to false), today = 3, modifier = Modifier.testTag("streak"))
    InkStreakPill("12 days")
    val days = listOf(InkStatsDay(30, 4), InkStatsDay(26, 6), InkStatsDay(34, 3), InkStatsDay(28, 5), InkStatsDay(40, 2), InkStatsDay(12, 1), InkStatsDay(10, 1))
    InkStatsCard("Reviews a day", "212 this week, 86 percent right", days, today = 3, dayWords = { i -> "Day ${i + 1}, ${days[i].right} right, ${days[i].again} again" }, modifier = Modifier.testTag("stats"))
}

@Composable
private fun TimerGallery() {
    var preset by remember { mutableStateOf(0) }
    var opened by remember { mutableStateOf(0) }
    InkStudyTimer("18:00", "Block 2 of 4", 0.28f, "Study timer, 18 minutes left, block 2 of 4", { opened++ }, modifier = Modifier.testTag("study-timer"))
    Text("Opened $opened", color = LocalInkColors.current.onSurfaceMuted, modifier = Modifier.testTag("timer-opened"))
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        listOf("25 / 5", "50 / 10").forEachIndexed { i, t -> InkTimerPreset(t, chosen = preset == i, onChoose = { preset = i }, modifier = Modifier.testTag("preset-$i")) }
    }
    InkStudyTimer("4:00", "Break", 0.6f, "Study timer, break, 4 minutes left", {}, onBreak = true, announce = "Break")
}

@Composable
private fun StudyTasksGallery() {
    var done by remember { mutableStateOf(false) }
    var cleared by remember { mutableStateOf(0) }
    InkTaskRow(
        text = "Hand in the lab report",
        done = done,
        onDoneChange = { done = it },
        onOpen = {},
        meta = "Friday 21 November",
        overdue = "Overdue, yesterday",
        priority = "priority A",
        modifier = Modifier.testTag("study-task"),
    )
    InkWritingPad("Scratch area, not saved", "Clear", { cleared++ }, modifier = Modifier.testTag("writing-pad"))
    Text("Cleared $cleared", color = LocalInkColors.current.onSurfaceMuted, modifier = Modifier.testTag("pad-cleared"))
}

@Composable
private fun GalleryLog(tag: String, text: String) {
    Text(text, color = LocalInkColors.current.onSurfaceMuted, modifier = Modifier.testTag(tag))
}

@Composable
private fun RecordingGallery() {
    var paused by remember { mutableStateOf(false) }
    var open by remember { mutableStateOf(false) }
    var marks by remember { mutableStateOf(2) }
    var log by remember { mutableStateOf("none") }
    InkRecordingCapsule(
        "12:48",
        if (paused) "Paused, 12:48" else "Recording, 12:48",
        { open = !open },
        modifier = Modifier.testTag("capsule"),
        paused = paused,
        open = open,
    )
    if (open) {
        InkRecordingCard(
            "12:48",
            0.7f,
            (1..marks).map { InkMoment("$it", it * 0.25f, "Moment $it") },
            InkAssistAction("Mark moment", enabled = !paused) { marks++ },
            InkAssistAction(if (paused) "Resume" else "Pause") { paused = !paused },
            InkAssistAction("Stop") { log = "stopped" },
            modifier = Modifier.testTag("recording-card"),
            live = "The period depends on",
            tentative = "the length",
        )
    }
    GalleryLog("recording-log", "Log $log, marks $marks")
}

@Composable
private fun AudioPlayerGallery() {
    var playing by remember { mutableStateOf(false) }
    var position by remember { mutableStateOf(0.3f) }
    var speed by remember { mutableStateOf("1×") }
    InkAudioPlayer(
        "Lab 4 lecture",
        "14:02 / 48:00",
        position,
        "Position, 14:02 of 48:00",
        { position = it },
        playing,
        "Play",
        "Pause",
        { playing = !playing },
        InkAssistAction("Back 15 seconds") { position = (position - 0.05f).coerceAtLeast(0f) },
        InkAssistAction("Forward 15 seconds") { position = (position + 0.05f).coerceAtMost(1f) },
        InkAssistAction("Speed, $speed") { speed = if (speed == "1×") "1.5×" else "1×" },
        moments = listOf(InkMoment("1", 0.2f, "Moment 1"), InkMoment("2", 0.55f, "Moment 2")),
        more = InkAssistAction("More") {},
        modifier = Modifier.testTag("audio-player"),
    )
    InkAudioPlayer("Fetching", "0:00 / 48:00", 0f, "Position, 0:00 of 48:00", {}, false, "Play", "Pause", {}, InkAssistAction("Back 15 seconds") {}, InkAssistAction("Forward 15 seconds") {}, InkAssistAction("Speed, 1×") {}, fetching = 0.4f, fetchingSpoken = "Fetching recording, 40 percent")
    InkListenLine("Sam", "The period depends on the length.", current = true)
    GalleryLog("audio-log", "Position ${(position * 100).toInt()}")
}

@Composable
private fun TranscriptGallery() {
    var playing by remember { mutableStateOf(1) }
    var log by remember { mutableStateOf("none") }
    val passages = listOf("Ali" to "Let's time ten swings.", "Sam" to "The period does not depend on the mass.")
    passages.forEachIndexed { i, (who, text) ->
        val on = i == playing
        InkTranscriptPassage(
            who,
            if (i == 0) "3:52" else "4:10",
            text,
            "$who, ${if (i == 0) "3:52" else "4:10"}, $text${if (on) ", playing" else ""}",
            { playing = i },
            playing = on,
            word = if (on) InkTextRange(4, 10) else null,
            matches = if (i == 1) listOf(InkTextRange(34, 38)) else emptyList(),
            currentMatch = 0,
            mark = if (i == 1) "2" else null,
            actions = listOf(InkAssistAction("Copy text") { log = "copy $i" }, InkAssistAction("Edit cue") { log = "edit $i" }),
            modifier = Modifier.testTag("passage-$i"),
        )
    }
    InkTranscribingCard("Making the transcript", "On this device · 60 percent", 0.6f, cancel = InkAssistAction("Cancel") {})
    GalleryLog("transcript-log", "Log $log")
}

@Composable
private fun MessagesGallery() {
    var log by remember { mutableStateOf("none") }
    InkMessageBubble("What does the period depend on?", "You: What does the period depend on?", mine = true)
    InkMessageBubble(
        "Only on the length and on g.",
        "Answer: Only on the length, source 1, and on g, source 2. Answered on this device.",
        sources = listOf(InkSource("1", "Source 1, Lab 4, page 2") { log = "source 1" }, InkSource("2", "Source 2, Lab 4, page 3") { log = "source 2" }),
        meta = "Answered on this device",
        actions = listOf(InkAssistAction("Copy") { log = "copy" }, InkAssistAction("Insert") { log = "insert" }),
        newest = true,
        modifier = Modifier.testTag("answer"),
    )
    InkMessageBubble("It depends on the length.", "Answer: It depends on the length. Leaves this device.", badge = "Leaves this device", meta = "Your engine")
    InkVoiceNote("0:12", "Bring the stopwatch tomorrow.", "Voice note, 12 seconds, 10:42, English. Transcript: Bring the stopwatch tomorrow.", "Play voice note", { log = "play" }, played = 0.3f, meta = "10:42 · English · On this device")
    GalleryLog("messages-log", "Log $log")
}

@Composable
private fun RecognitionGallery() {
    var picked by remember { mutableStateOf(-1) }
    var log by remember { mutableStateOf("none") }
    val alts = listOf("length", "lengths", "lent")
    val word = if (picked >= 0) alts[picked] else "lenght"
    val text = "The period depends on the $word of the string."
    InkRecognitionCard(
        "Recognized text",
        text,
        "Recognized text. $text${if (picked < 0) " lenght, not sure, 3 alternatives" else ""}",
        InkAssistAction("Insert into note") { log = "insert" },
        unsure = if (picked < 0) InkTextRange(26, 32) else null,
        alternatives = alts,
        picked = picked,
        onPick = { picked = it },
        hint = if (picked < 0) "Not sure about 1 word. Pick the right one." else null,
        actions = listOf(InkAssistAction("Copy") { log = "copy" }, InkAssistAction("Share") {}),
        modifier = Modifier.testTag("recognition"),
    )
    InkRecognitionCard("Recognized text", "", "", InkAssistAction("Insert into note", enabled = false) {}, hint = "No text found. Select handwriting and try again.", actions = listOf(InkAssistAction("Copy", enabled = false) {}))
    GalleryLog("recognition-log", "Log $log")
}

@Composable
private fun AskCardGallery() {
    var question by remember { mutableStateOf("") }
    var asked by remember { mutableStateOf<String?>(null) }
    var log by remember { mutableStateOf("none") }
    InkAskCard(
        if (asked != null) asked!! else "Ask about this",
        "Reads the recognized text and maths · On this device",
        question,
        { question = it },
        "Ask about the selection",
        InkAssistAction("Send") { asked = question },
        suggestions = listOf(InkAssistAction("Explain this step") { asked = "Explain this step" }, InkAssistAction("Check my working") {}, InkAssistAction("Make a flashcard") {}),
        answer = if (asked != null) "Divide both sides by 2." else null,
        primary = InkAssistAction("Put on page") { log = "put" },
        secondary = InkAssistAction("Continue in Ask") { log = "continue" },
        modifier = Modifier.testTag("ask-card"),
    )
    GalleryLog("ask-log", "Log $log")
}

@Composable
private fun NoteViewsGallery() {
    var tab by remember { mutableStateOf(0) }
    var done by remember { mutableStateOf(false) }
    var log by remember { mutableStateOf("none") }
    // InkGallery scrolls vertically with infinite maxHeight; give the panel a bounded viewport like the side panel and sheet.
    Box(Modifier.height(420.dp)) {
        InkNoteViewsPanel(
            "Views",
            listOf("Key points", "Action items", "Cornell", "Mind map"),
            tab,
            { tab = it },
            "On this device · local model · 10:42",
            InkAssistAction("Copy to notes") { log = "copy" },
            InkAssistAction("Close") { log = "close" },
            stale = "The notes changed.",
            update = InkAssistAction("Update") { log = "update" },
            add = InkAssistAction("Add a view") {},
            modifier = Modifier.testTag("note-views"),
        ) {
            when (tab) {
                0 -> InkKeyPoint("The period depends only on the length.", source = InkSource("1", "Source 1, Lab 4, page 2") { log = "source" })
                1 -> InkViewActionItem("Bring the stopwatch", done, { done = it }, makeTask = InkAssistAction("Make task") { log = "task" })
                2 -> InkCornellRow("Period", "Depends on the length, not the mass.")
                else -> InkMindNode("Pendulum", chosen = true)
            }
        }
    }
    GalleryLog("views-log", "Log $log")
}

@Composable
private fun AppLockGallery() {
    var failed by remember { mutableStateOf(false) }
    var log by remember { mutableStateOf("none") }
    Box(Modifier.height(420.dp)) {
        InkAppLock(
            "Inkstead is locked.",
            if (failed) "That didn't match. Try again, or use your PIN." else "Your notes stay hidden until you unlock.",
            InkLabelAction("Unlock") { failed = true },
            others = listOf(InkLabelAction("Use PIN") { log = "pin" }, InkLabelAction("Quick note") { log = "quick" }),
            failed = failed,
            modifier = Modifier.testTag("app-lock"),
        )
    }
    InkLockedTab("Locked notebook")
    GalleryLog("lock-log", "Log $log")
}

@Composable
private fun AuthorColorsGallery() {
    val colors = inkAuthorColors()
    val sam = InkAuthor("Sam", "S", colors[0].first, colors[0].second)
    val noor = InkAuthor("Noor", "N", colors[1].first, colors[1].second)
    var who by remember { mutableStateOf<InkAuthor?>(null) }
    var hidden by remember { mutableStateOf(false) }
    InkAuthorLegend("Authors", listOf(sam, noor), "author", InkLabelAction("Hide") { hidden = true }, modifier = Modifier.testTag("legend"))
    InkAuthorRun("The period grows with the length of the string.", sam, "Written by Sam.", { who = sam }, modifier = Modifier.testTag("run-sam"))
    InkAuthorRun("Gravity matters too.", noor, "Written by Noor.", { who = noor })
    InkAuthorRun("Plain text of nobody known.", null, null, {})
    who?.let { InkWhoWrote(it, "Written by ${it.name}, 10:42") }
    GalleryLog("authors-log", "Hidden $hidden")
}

@Composable
private fun CameraGallery() {
    var flash by remember { mutableStateOf(false) }
    var pages by remember { mutableStateOf(3) }
    var found by remember { mutableStateOf(true) }
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        InkCameraTool("Flash", flash, { flash = it }, modifier = Modifier.testTag("flash")) { c -> Box(Modifier.size(16.dp).background(c, CircleShape)) }
        InkButton(if (found) "Lose page" else "Find page", { found = !found }, style = InkButtonStyle.Quiet)
    }
    Box(Modifier.fillMaxWidth().height(160.dp).background(LocalInkColors.current.surfaceSunken)) {
        if (found) InkPageOutline(listOf(Offset(0.2f, 0.1f), Offset(0.8f, 0.15f), Offset(0.78f, 0.9f), Offset(0.22f, 0.85f)))
    }
    InkCameraBottomBar(
        if (found) "Page found. Hold still." else "No page found. Turn on the flash or move closer.",
        InkLabelAction("Take page", enabled = found) { pages++ },
        warning = !found,
        count = "$pages",
        openReview = InkLabelAction("$pages pages, open review") {},
        save = InkLabelAction("Save") {},
        modifier = Modifier.testTag("camera-bar"),
    )
}

@Composable
private fun CropGallery() {
    var corners by remember { mutableStateOf(listOf(Offset(0.1f, 0.1f), Offset(0.9f, 0.1f), Offset(0.9f, 0.9f), Offset(0.1f, 0.9f))) }
    var ratio by remember { mutableStateOf(0) }
    Box(Modifier.fillMaxWidth().height(220.dp).testTag("crop-area")) {
        InkCropCorners(corners, { i, o -> corners = corners.toMutableList().also { it[i] = o } }, listOf("Top left corner", "Top right corner", "Bottom right corner", "Bottom left corner"), listOf("Move up", "Move down", "Move left", "Move right"))
    }
    InkCropRatios(listOf("Free", "Square", "4:3", "16:9"), ratio, { ratio = it })
    InkCropBar("Edges found", InkLabelAction("Done") {}, actions = listOf(InkLabelAction("Find edges") {}, InkLabelAction("Whole photo") {}))
    GalleryLog("crop-log", "Top left ${Math.round(corners[0].y * 100)}")
}

@Composable
private fun DevicesGallery() {
    var opened by remember { mutableStateOf("none") }
    InkDeviceRow(InkDeviceKind.Tablet, "Sam's tablet", "Synced just now", InkSyncState.Synced, "Synced", { opened = "tablet" }, thisDevice = "This device", modifier = Modifier.testTag("device-this"))
    InkDeviceRow(InkDeviceKind.Phone, "iPhone", "Synced 2 minutes ago", InkSyncState.Syncing, "Syncing", { opened = "phone" }, modifier = Modifier.testTag("device-phone"))
    InkDeviceRow(InkDeviceKind.Laptop, "Mac", "Revoking", InkSyncState.Offline, "Offline", {}, enabled = false, modifier = Modifier.testTag("device-off"))
    InkDeviceDetail("Fingerprint", "4F2A 9C1E 77B0 3D58", mono = true)
    GalleryLog("devices-log", "Opened $opened")
}

@Composable
private fun OnboardingGallery() {
    var step by remember { mutableStateOf(1) }
    Box(Modifier.height(480.dp)) {
        InkOnboardingStep(
            "Step ${step + 1} of 3",
            "Which hand do you write with?",
            "The tools move to the other side.",
            3,
            step,
            InkLabelAction("Continue") { step = (step + 1).coerceAtMost(2) },
            back = InkLabelAction("Back") { step = (step - 1).coerceAtLeast(0) },
            skip = InkLabelAction("Skip") {},
            modifier = Modifier.testTag("onboarding"),
        ) { Column { InkPromise("Your notes stay on your devices.") } }
    }
}

@Composable
private fun PairingGallery() {
    var read by remember { mutableStateOf(false) }
    InkPairingCode("Pairing code", 0.84f, "Works for 4 minutes", modifier = Modifier.testTag("pairing-code")) { InkCodeStandIn() }
    InkPairingWords(listOf("harbor", "violet", "candle", "meadow", "copper", "lantern"), { "Word ${it + 1}" })
    InkPairingDigits("482913", modifier = Modifier.testTag("digits"))
    InkButton("Read the code", { read = true }, style = InkButtonStyle.Quiet)
    InkPairingCamera(if (read) "Code read." else "Camera. Point the camera at the code on your other tablet.", read = read, modifier = Modifier.height(200.dp).testTag("pairing-camera"))
}

@Composable
private fun RecoveryGallery() {
    var copied by remember { mutableStateOf(false) }
    var word by remember { mutableStateOf("") }
    val words = listOf("harbor", "violet", "candle", "meadow", "copper", "lantern", "river", "pebble", "orchid", "falcon", "maple", "summit")
    InkRecoveryWords(words, modifier = Modifier.testTag("recovery-words"))
    InkRecoveryWarning("Anyone with these words can open your library. Keep them somewhere safe, away from your devices.")
    InkRecoveryActions(listOf(InkLabelAction("Copy") { copied = true }, InkLabelAction("Save as file") {}), InkLabelAction("I saved it") {}, quiet = InkLabelAction("Skip") {}, copied = if (copied) "Copied" else null)
    InkRecoveryField("Word 9", word, { word = it }, error = if (word.isNotEmpty() && word != "orchid") "Not word 9. Check your copy." else null, modifier = Modifier.testTag("recovery-field"))
}

@Composable
private fun SharingGallery() {
    var role by remember { mutableStateOf(0) }
    var log by remember { mutableStateOf("none") }
    InkSharingRow("SV", "Sam de Vries", "sam@example.com", owner = "Owner")
    InkSharingRow("NA", "Noor Ali", "Joined 2 Nov", roles = listOf("Can edit", "Can view"), role = role, onRole = { role = it }, modifier = Modifier.testTag("sharing-noor"))
    InkJoinRequest("Mira Kaya is asking to join", "482913", "Let them in only when their screen shows the same code.", InkLabelAction("Let in") { log = "let in" }, InkLabelAction("Decline") { log = "decline" })
    GalleryLog("sharing-log", "Log $log, role $role")
}

@Composable
private fun TileGallery() {
    var taps by remember { mutableStateOf(0) }
    InkQuickNoteTilePreview("Quick note", "Inkstead", { taps++ }, modifier = Modifier.testTag("tile"))
    InkQuickNoteTilePreview("Quick note", "Inkstead", {}, active = true)
    GalleryLog("tile-log", "Taps $taps")
}

@Composable
private fun LiveUpdateGallery() {
    var log by remember { mutableStateOf("none") }
    InkLiveUpdatePreview(
        "Inkstead · now", "Focus · Biology", "18:42", "Block 2 of 4",
        "Inkstead, Focus, Biology, 18:42 left, Block 2 of 4, progress 2 of 4",
        blocks = 4, done = 2,
        actions = listOf(InkLiveAction("Pause") { log = "pause" }, InkLiveAction("Leave focus") { log = "leave" }),
        modifier = Modifier.testTag("live-timer"),
    )
    InkLiveUpdatePreview("Inkstead · now", "Lab 4 lecture", "12:48", "Page 3", "Inkstead, Recording, Lab 4 lecture, 12:48, page 3", recording = "Recording", actions = listOf(InkLiveAction("Stop") { log = "stop" }))
    GalleryLog("live-log", "Log $log")
}

@Composable
private fun WidgetGallery() {
    var log by remember { mutableStateOf("none") }
    InkWidgetPreview(
        "Quick note",
        meta = "Goes to the Inbox",
        buttons = listOf(InkWidgetButton("Write", InkIcon.Pen, main = true) { log = "write" }, InkWidgetButton("Type", InkIcon.Text) { log = "type" }, InkWidgetButton("Photo", InkIcon.Image) { log = "photo" }),
        modifier = Modifier.testTag("widget-quick"),
    )
    InkWidgetPreview("Today", tasks = listOf(InkWidgetTask("Hand in the lab report", "Yesterday, overdue", overdue = true), InkWidgetTask("Group meeting", "14:00, calendar")))
    InkWidgetPreview("Flashcards due", empty = "Nothing due today.")
    GalleryLog("widget-log", "Log $log")
}

@Composable
private fun SelectionPillGallery() {
    var view by remember { mutableStateOf(0) }
    LumenSelectionPillRow(listOf("All", "Notebooks", "Notes", "PDFs"), view, { view = it }, tags = listOf("pill-all", "pill-notebooks", "pill-notes", "pill-pdfs"))
    LumenSelectionPillRow(listOf("Day", "Week"), 1, {}, enabled = false, fill = false, modifier = Modifier.testTag("pill-disabled"))
    Text(
        "Selected chip",
        color = SelectionPillTokens.labelSelected(LocalInkColors.current),
        modifier = Modifier.lumenSelected(true).padding(horizontal = 16.dp, vertical = 10.dp).testTag("pill-chip"),
    )
}

@Composable
private fun LumenSurfacesGallery() {
    LumenCanvas(Modifier.fillMaxWidth().testTag("lumen-canvas")) {
        LumenCard(Modifier.fillMaxWidth().padding(16.dp).testTag("lumen-card")) {
            Text("Recent", style = MaterialTheme.typography.titleMedium, color = LocalInkColors.current.onSurface, modifier = Modifier.padding(16.dp))
        }
    }
}

@Composable
private fun GlowGallery() {
    var live by remember { mutableStateOf(true) }
    LumenGlow(live, Modifier.fillMaxWidth().testTag("glow-card")) {
        Text("Today", style = MaterialTheme.typography.titleLarge, color = GlowTokens.title(LocalInkColors.current))
        Text(if (live) "Syncing 3 notebooks" else "Up to date", color = GlowTokens.text(LocalInkColors.current))
    }
    InkButton(if (live) "Stop syncing" else "Sync now", { live = !live }, style = InkButtonStyle.Secondary, modifier = Modifier.testTag("glow-live"))
}

@Composable
private fun PredictiveBackGallery() {
    var open by remember { mutableStateOf(true) }
    LumenCanvas(Modifier.fillMaxWidth().height(160.dp)) {
        if (open) {
            LumenPredictiveBackPane(enabled = false, onBack = { open = false }, modifier = Modifier.fillMaxSize().testTag("back-pane")) {
                LumenCard(Modifier.fillMaxSize().padding(16.dp)) {
                    Text("Lecture 14", color = LocalInkColors.current.onSurface, modifier = Modifier.padding(16.dp))
                }
            }
        }
    }
    InkButton(if (open) "Back" else "Open", { open = !open }, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("back-toggle"))
}

@Composable
private fun ToastStackGallery() {
    val state = remember { LumenToastState() }
    var undone by remember { mutableStateOf(0) }
    var moved by remember { mutableStateOf(0) }
    InkButton("Move to trash", {
        moved++
        state.show("Moved $moved to the trash.", actionLabel = "Undo") { undone++ }
    }, style = InkButtonStyle.Secondary, modifier = Modifier.testTag("toast-stack-open"))
    Text("Undone $undone", color = LocalInkColors.current.onSurfaceMuted, modifier = Modifier.testTag("toast-stack-undone"))
    LumenToastStack(state, Modifier.fillMaxWidth().height(120.dp))
}
