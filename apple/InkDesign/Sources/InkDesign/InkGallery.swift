// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Every element of the library in every state of its element page, in a chosen theme and direction: what the snapshot
/// and UI tests look at on iPhone, iPad and iPhone Duo, and what a designer compares with the design system. The app
/// opens it with the `-design.gallery` launch argument (Debug builds only).
public struct InkGallery: View {
    @State private var theme: Tokens.Theme
    @State private var rightToLeft: Bool
    @State private var liveSwitch = true
    @State private var liveSwitchOff = false
    @State private var taskDone = false
    @State private var pageNumbers = true
    @State private var panel = "pages"
    @State private var layout = "grid"
    @State private var retention = 90.0
    @State private var retentionEnds = 0
    @State private var studyTab = "decks"
    @State private var newCards = 20
    @State private var server = "sync.inkstead.org"
    @State private var badServer = "sync example"
    @State private var password = ""
    @State private var cue = ""
    @State private var query = ""
    @State private var homework = true
    @State private var exams = false
    @State private var tags = ["chemistry", "biology"]
    @State private var folder: String?
    @State private var place = "device"
    @State private var due: String? = "tomorrow"
    @State private var asksDelete = false
    @State private var deleted = 0
    @State private var font = "System"
    @State private var moreOpened = 0
    @State private var day: DateComponents?
    @State private var opened = "none"
    @State private var question = ""
    @State private var sent = 0
    @State private var line = ""
    @State private var added = 0
    @State private var imported = 0
    @State private var overdueOpen = true
    @State private var popoverOpen = false
    @State private var paper = "white"
    @State private var sheetOpen = false
    @State private var menuOpen = false
    @State private var sortBy = "edited"
    @State private var colorOpen = false
    @State private var findQuery = "pendulum"
    @State private var match = 2
    @State private var goTo = 0
    @State private var switcherQuery = "phy"
    @State private var switched = "none"
    @State private var fingerDraws = false
    @State private var split = 0.5
    @State private var openTab: String? = "lecture"
    @State private var tabsOpen = ["notes", "lecture", "lab"]
    @State private var windowOffset = CGSize.zero
    @State private var windowSize = CGSize(width: 280, height: 200)
    @State private var docked = 0

    /// The sections shown, by title, or every section when nil (`-design.gallery "Slider|Stepper"`): a test opens only
    /// its own, short page instead of scrolling a long one.
    private let only: Set<String>?

    public init(theme: Tokens.Theme = .light, rightToLeft: Bool = false, only: Set<String>? = nil) {
        _theme = State(initialValue: theme)
        _rightToLeft = State(initialValue: rightToLeft)
        self.only = only
    }

    public var body: some View {
        let colors = theme.colors
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
                controls
                section("Switch") { switches }
                section("Button") { buttons }
                section("Checkbox") { checkboxes }
                section("Segmented control") { segmented }
                section("Slider") { sliders }
                section("Tabs") { tabsSection }
                section("Stepper") { steppers }
                section("Text field") { textFields }
                section("Search field") { searchFields }
                section("Narrow search field") { InkGalleryNarrowSearch() }
                section("Tag chip") { chips }
                section("Filter menu chip") { filterChips }
                section("Choice card") { choiceCards }
                section("Date quick picks") { quickPicks }
                section("Dialog") { dialogs }
                section("Font picker") { fonts }
                section("Calendar") { calendars }
                section("Composer") { composers }
                section("Card") { cards }
                section("Section header") { sectionHeaders }
                section("Popover, Sheet") { presented }
                section("List menu, Edit bar") { menusAndBars }
                section("Find bar, Page pill, Quick switcher") { finding }
                section("Toolbar") { toolbarAndSidebar }
                section("Split view, Document tabs, Floating window") { workspace }
                section("Badge") { InkGalleryBadges() }
                section("Banner") { InkGalleryBanners() }
                section("Toast") { InkGalleryToasts() }
                section("Progress") { InkGalleryProgress() }
                section("Stat tile") { InkGalleryStats() }
                section("Numbered steps") { InkGallerySteps() }
                section("Context bar") { InkGalleryContextBars() }
                section("Empty state") { InkGalleryEmptyStates() }
                section("Reminder card") { InkGalleryReminders() }
                section("Sync status") { InkGallerySyncStatus() }
                section("Tip") { InkGalleryTips() }
                section("Consent sheet") { InkGalleryConsent() }
                section("List row") { InkGalleryListRows() }
                section("Settings rows") { InkGallerySettingsRows() }
                section("Notebook tile") { InkGalleryTiles() }
                section("Cover picker") { InkGalleryCoverPicker() }
                section("Folder look picker") { InkGalleryFolderLook() }
                section("Search result") { InkGallerySearchResults() }
                section("Trash row") { InkGalleryTrashRows() }
                section("Version history") { InkGalleryVersions() }
                section("Quick capture") { InkGalleryQuickCapture() }
                section("Template tile") { InkGalleryTemplates() }
                section("Swatch") { InkGallerySwatches() }
                section("Width picker, Width slider") { InkGalleryWidths() }
                section("Tool button") { InkGalleryToolButtons() }
                section("Quick palette") { InkGalleryQuickPalette() }
                section("Flashcard") { InkGalleryFlashcards() }
                section("Review buttons") { InkGalleryReviewButtons() }
                section("Study statistics") { InkGalleryStatistics() }
                section("Streak") { InkGalleryStreak() }
                section("Study timer") { InkGalleryTimer() }
                section("Deck tile") { InkGalleryDecks() }
                section("Quiz") { InkGalleryQuiz() }
                section("Card mark") { InkGalleryCardMark() }
                section("Writing pad") { InkGalleryWritingPad() }
                section("Task row") { InkGalleryTaskRows() }
                section("Recording bar") { InkGalleryRecordingBar() }
                section("Audio player") { InkGalleryAudioPlayer() }
                section("Transcript") { InkGalleryTranscript() }
                section("Assistant messages") { InkGalleryMessages() }
                section("Recognition result") { InkGalleryRecognition() }
                section("Ask card") { InkGalleryAskCard() }
                section("Note views panel") { InkGalleryNoteViews() }
                section("Camera controls") { InkGalleryCamera() }
                section("Crop handles") { InkGalleryCrop() }
                section("QR pairing") { InkGalleryPairing() }
                section("Recovery code") { InkGalleryRecovery() }
                section("Device row") { InkGalleryDevices() }
                section("Sharing row") { InkGallerySharing() }
                section("Author colors") { InkGalleryAuthors() }
                section("App lock") { InkGalleryAppLock() }
                section("Onboarding step") { InkGalleryOnboarding() }
                section("Widget") { InkGalleryWidgets() }
                section("Live Activity") { InkGalleryActivity() }
                section("Control Center control") { InkGalleryControl() }
                section("Tool tray") { InkGalleryTray() }
                section("Pen box") { InkGalleryPenBox() }
                section("Color picker") { InkGalleryColorPicker() }
                section("Tool options panel") { InkGalleryToolOptions() }
                section("Lasso selection") { InkGalleryLasso() }
                section("Canvas helpers") { InkGalleryCanvasHelpers() }
                section("Controls for screens") { InkGalleryControls() }
                section("Editor blocks") { InkGalleryEditorBlocks() }
                section("Format bar") { InkGalleryFormatBar() }
                section("Link suggestions") { InkGalleryLinkSuggestions() }
                section("Backlinks") { InkGalleryBacklinks() }
                section("Note info") { InkGalleryNoteInfo() }
                section("Local graph") { InkGalleryLocalGraph() }
                section("Table view") { InkGalleryTableView() }
                section("Kanban board") { InkGalleryKanban() }
                section("Presenter bar") { InkGalleryPresenter() }
                section("PDF selection menu") { InkGallerySelectionMenu() }
                section("Highlight colors") { InkGalleryHighlightColors() }
                section("Extra margin") { InkGalleryExtraMargin() }
                section("Excerpt") { InkGalleryExcerpt() }
                section("PDF form field") { InkGalleryFormFields() }
                section("ePub reader settings") { InkGalleryReaderSettings() }
                section("Look up card") { InkGalleryLookUp() }
            }
            .padding(Tokens.Spacing.s4)
        }
        .background(colors.surface)
        .foregroundStyle(colors.onSurface)
        .environment(\.inkColors, colors)
        // The system's own parts (List and Form cells) follow the theme's light or dark, as the app's
        // preferredColorScheme does: in the light scheme a dark theme's rows were white behind light text (iPad audit).
        .environment(\.colorScheme, theme == .dark || theme == .hcDark ? .dark : .light)
        .environment(\.inkEInk, theme == .eink)
        .environment(\.layoutDirection, rightToLeft ? .rightToLeft : .leftToRight)
        .tint(colors.accent)
        .accessibilityIdentifier("gallery")
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            Picker("Theme", selection: $theme) {
                ForEach(Tokens.Theme.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("gallery.theme")
            Toggle("Right to left", isOn: $rightToLeft)
                .toggleStyle(.inkSwitch)
                .accessibilityIdentifier("gallery.rtl")
        }
    }

    @ViewBuilder
    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        if only?.contains(title) ?? true {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
                Text(title).font(.headline).accessibilityAddTraits(.isHeader)
                content()
            }
        }
    }

    private var switches: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            Toggle(isOn: $liveSwitch) {
                VStack(alignment: .leading) {
                    Text("Show streak")
                    Text("On the Study screen").font(.footnote).foregroundStyle(theme.colors.onSurfaceMuted)
                }
            }
            .toggleStyle(.inkSwitch)
            .accessibilityIdentifier("gallery.switch.live")
            Toggle("Reminders", isOn: $liveSwitchOff)
                .toggleStyle(.inkSwitch)
                .accessibilityIdentifier("gallery.switch.liveOff")
            Toggle("Dimmed, off", isOn: .constant(false)).toggleStyle(.inkSwitch).disabled(true)
                .accessibilityIdentifier("gallery.switch.disabledOff")
            Toggle("Dimmed, on", isOn: .constant(true)).toggleStyle(.inkSwitch).disabled(true)
                .accessibilityIdentifier("gallery.switch.disabledOn")
            stateRow {
                state("off") { InkSwitchTrack(on: false) }
                state("on") { InkSwitchTrack(on: true) }
                state("pressed-on") { InkSwitchTrack(on: true, pressed: true) }
                state("focused-off") { InkSwitchTrack(on: false, focused: true) }
                state("disabled-off") { InkSwitchTrack(on: false, enabled: false) }
                state("disabled-on") { InkSwitchTrack(on: true, enabled: false) }
            }
        }
    }

    private var buttons: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            InkButtonRow {
                Button("Import PDF") {}.buttonStyle(.inkPrimary).accessibilityIdentifier("gallery.button.primary")
            } others: {
                Button("Choose folder") {}.buttonStyle(.inkSecondary).accessibilityIdentifier("gallery.button.secondary")
                Button("Cancel") {}.buttonStyle(.inkQuiet).accessibilityIdentifier("gallery.button.quiet")
            }
            HStack(spacing: Tokens.Spacing.s2) {
                Button("Delete forever") {}.buttonStyle(.inkDanger).accessibilityIdentifier("gallery.button.danger")
                Button("Remove", role: .destructive) {}.buttonStyle(.inkQuietDanger).accessibilityIdentifier("gallery.button.quietDanger")
                Button("More", systemImage: "ellipsis") {}.buttonStyle(.inkIcon).accessibilityIdentifier("gallery.button.icon")
                Button("Import PDF") {}.buttonStyle(.inkPrimary).disabled(true).accessibilityIdentifier("gallery.button.disabled")
            }
            ForEach(InkButtonStyle.Variant.allCases, id: \.self) { variant in
                stateRow {
                    state("\(variant.rawValue)") { sample(variant) }
                    state("\(variant.rawValue)-pressed") { sample(variant, pressed: true) }
                    state("\(variant.rawValue)-focused") { sample(variant, focused: true) }
                    state("\(variant.rawValue)-disabled") { sample(variant, enabled: false) }
                }
            }
        }
    }

    private var checkboxes: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            Toggle(isOn: $taskDone) { Text("Hand in the lab report") }
                .toggleStyle(.inkCheckbox)
                .accessibilityIdentifier("gallery.checkbox.task")
            InkCheckbox(isOn: $taskDone, label: Text("Mark as done"))
                .accessibilityIdentifier("gallery.checkbox.box")
            InkChoiceRow(isSelected: pageNumbers, action: { pageNumbers.toggle() }) { Text("Show page numbers") }
                .accessibilityIdentifier("gallery.checkbox.choice")
            Toggle(isOn: .constant(true)) { Text("Dimmed, done") }
                .toggleStyle(.inkCheckbox).disabled(true)
                .accessibilityIdentifier("gallery.checkbox.disabled")
            stateRow {
                state("off") { InkCheckboxBox(on: false) }
                state("on") { InkCheckboxBox(on: true) }
                state("pressed-on") { InkCheckboxBox(on: true, pressed: true) }
                state("focused-off") { InkCheckboxBox(on: false, focused: true) }
                state("disabled-off") { InkCheckboxBox(on: false, enabled: false) }
                state("disabled-on") { InkCheckboxBox(on: true, enabled: false) }
            }
        }
    }

    private var segmented: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            InkSegmentedControl(Text("Panel"), selection: $panel, segments: [
                InkSegment("pages", Text("Pages")), InkSegment("outline", Text("Outline")), InkSegment("bookmarks", Text("Bookmarks")),
            ])
            .accessibilityIdentifier("gallery.segmented.text")
            InkSegmentedControl(Text("View"), selection: $layout, segments: [
                InkSegment("grid", Text("Grid"), systemImage: "square.grid.2x2"), InkSegment("list", Text("List"), systemImage: "list.bullet"),
            ])
            .frame(maxWidth: 160)
            .accessibilityIdentifier("gallery.segmented.icons")
            InkSegmentedControl(Text("Dimmed"), selection: .constant("a"), segments: [InkSegment("a", Text("Short")), InkSegment("b", Text("Detailed"))])
                .disabled(true)
                .accessibilityIdentifier("gallery.segmented.disabled")
            stateRow {
                state("chosen") { InkSegmentBody(content: Text("Pages"), chosen: true).frame(width: 110) }
                state("other") { InkSegmentBody(content: Text("Outline"), chosen: false).frame(width: 110) }
                state("pressed") { InkSegmentBody(content: Text("Outline"), chosen: false, pressed: true).frame(width: 110) }
                state("focused") { InkSegmentBody(content: Text("Pages"), chosen: true, focused: true).frame(width: 110) }
                state("disabled") { InkSegmentBody(content: Text("Pages"), chosen: true, enabled: false).frame(width: 110) }
            }
        }
    }

    private var sliders: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            InkSlider(
                Text("Target retention"), value: $retention, in: 70...97, step: 1,
                valueText: Text("\(Int(retention)) %"), hint: Text("More reviews, fewer cards forgotten"),
                onValueEnd: { _ in retentionEnds += 1 }
            )
            .accessibilityIdentifier("gallery.slider")
            Text("Ended \(retentionEnds) at \(Int(retention))")
                .font(.caption)
                .accessibilityIdentifier("gallery.slider.ends")
            InkSlider(Text("Dimmed"), value: .constant(0.4), in: 0...1)
                .disabled(true)
                .accessibilityIdentifier("gallery.slider.disabled")
        }
    }

    private var tabsSection: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            InkTabs(Text("Study"), selection: $studyTab, tabs: [InkSegment("decks", Text("Decks")), InkSegment("stats", Text("Statistics"))])
                .accessibilityIdentifier("gallery.tabs")
            Group {
                if studyTab == "decks" { Text("12 decks") } else { Text("Retention 91 %") }
            }
            .transition(InkTabs<String>.viewTransition)
            .accessibilityIdentifier("gallery.tabs.view")
            stateRow {
                state("chosen") { InkSegmentBody(content: Text("Decks"), chosen: true).frame(width: 110).environment(\.inkSegmentPalette, .tabs) }
                state("other") { InkSegmentBody(content: Text("Statistics"), chosen: false).frame(width: 110).environment(\.inkSegmentPalette, .tabs) }
                state("disabled") { InkSegmentBody(content: Text("Statistics"), chosen: true, enabled: false).frame(width: 110).environment(\.inkSegmentPalette, .tabs) }
            }
        }
    }

    private var steppers: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            InkStepper(Text("Cards"), value: $newCards, in: 0...50)
                .accessibilityIdentifier("gallery.stepper")
            InkStepper(Text("New cards a day"), value: .constant(20), in: 0...50, hint: Text("How many new cards each deck brings"))
            InkStepper(Text("Maximum reviews"), value: .constant(200), in: 0...500, step: 10)
                .disabled(true)
                .accessibilityIdentifier("gallery.stepper.disabled")
        }
    }

    private var textFields: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            InkTextField(Text("Server address"), text: $server, prompt: Text(verbatim: "sync.example.com"),
                         hint: Text("The address of your own sync server"), leftToRight: true)
                .accessibilityIdentifier("gallery.textField")
            InkTextField(Text("Backup server"), text: $badServer, error: Text("Enter an address like sync.example.com, without spaces."))
                .accessibilityIdentifier("gallery.textField.error")
            InkTextField(Text("New password"), text: $password, kind: .password, strength: (.fair, Text("Fair")))
                .accessibilityIdentifier("gallery.textField.password")
            InkTextField(Text("Cue"), text: $cue, prompt: Text("What the card asks"), kind: .multiline, optional: Text("Optional"))
                .accessibilityIdentifier("gallery.textField.multiline")
            InkTextField(Text("Dimmed"), text: .constant("read only"))
                .disabled(true)
                .accessibilityIdentifier("gallery.textField.disabled")
        }
    }

    private var searchFields: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            InkSearchField(Text("Search templates"), text: $query, cancelLabel: Text("Cancel"), shortcut: true)
                .accessibilityIdentifier("gallery.search")
            InkSearchField(Text("Dimmed"), text: .constant(""), cancelLabel: Text("Cancel"))
                .disabled(true)
                .accessibilityIdentifier("gallery.search.disabled")
        }
    }

    private var chips: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            InkFlowLayout(spacing: Tokens.Spacing.s2) {
                InkChip(Text("Homework"), isOn: $homework).accessibilityIdentifier("gallery.chip.homework")
                InkChip(Text("Exams"), isOn: $exams).accessibilityIdentifier("gallery.chip.exams")
                Button("chemistry") {}.buttonStyle(.inkTag).accessibilityIdentifier("gallery.chip.tag")
                InkNewLabel(Text("New"))
            }
            HStack(spacing: Tokens.Spacing.s2) {
                ForEach(tags, id: \.self) { tag in
                    InkRemovableChip(Text(verbatim: tag), removeLabel: Text("Remove \(tag)")) { tags.removeAll { $0 == tag } }
                }
            }
            .accessibilityIdentifier("gallery.chip.removable")
            InkChip(Text("Dimmed"), isOn: .constant(true)).disabled(true)
                .accessibilityIdentifier("gallery.chip.disabled")
            stateRow {
                state("rest") { InkChipBody(label: Text("homework"), selected: false) }
                state("pressed") { InkChipBody(label: Text("homework"), selected: false, pressed: true) }
                state("selected") { InkChipBody(label: Text("homework"), selected: true) }
                state("focused") { InkChipBody(label: Text("homework"), selected: false, focusedOverride: true) }
                state("disabled") { InkChipBody(label: Text("homework"), selected: false, enabledOverride: false) }
                state("selected-disabled") { InkChipBody(label: Text("homework"), selected: true, enabledOverride: false) }
            }
        }
    }

    private var filterChips: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            HStack(spacing: Tokens.Spacing.s2) {
                InkFilterMenuChip(Text("Folder"), value: folder.map { Text(verbatim: $0) }, clearLabel: Text("Clear filter"), onClear: { folder = nil }) {
                    ForEach(["Biology", "Chemistry", "A folder with a very long name indeed"], id: \.self) { name in
                        Button(name) { folder = name }
                    }
                }
                .accessibilityIdentifier("gallery.filter.folder")
                InkFilterMenuChip(Text("Kind"), value: nil, clearLabel: Text("Clear filter"), onClear: {}) {
                    Button("Notebooks") {}
                }
                if folder != nil { InkFilterCount(Text(verbatim: "3 of 12")) }
            }
            InkFilterMenuChip(Text("Tag"), value: nil, clearLabel: Text("Clear filter"), onClear: {}) { Button("homework") {} }
                .disabled(true)
                .accessibilityIdentifier("gallery.filter.disabled")
        }
    }

    private var choiceCards: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            InkChoiceCards(selection: $place, choices: [
                InkChoice("device", Text("On this device"), line: Text("Your notes stay here. You can sync later."), badge: Text("Recommended")),
                InkChoice("folder", Text("In a folder"), line: Text("Pick a folder in Files, such as iCloud Drive.")),
                InkChoice("sync", Text("Inkstead Sync"), line: Text("Across your devices, end to end encrypted."), notYet: Text("Not available yet")),
            ])
            .accessibilityIdentifier("gallery.choice")
            stateRow {
                state("rest") { InkChoiceCardBody(choice: InkChoice(0, Text("Left hand")), chosen: false).frame(width: 180) }
                state("selected") { InkChoiceCardBody(choice: InkChoice(0, Text("Left hand")), chosen: true).frame(width: 180) }
                state("focused") { InkChoiceCardBody(choice: InkChoice(0, Text("Left hand")), chosen: false, focused: true).frame(width: 180) }
                state("disabled") { InkChoiceCardBody(choice: InkChoice(0, Text("Left hand")), chosen: false, enabledOverride: false).frame(width: 180) }
            }
        }
    }

    private var quickPicks: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            InkDateQuickPicks(selection: $due, picks: [
                InkSegment("today", Text("Today")), InkSegment("tomorrow", Text("Tomorrow")), InkSegment("week", Text("Next week")),
                InkSegment("pick", Text("Pick a date…")), InkSegment("none", Text("No date")),
            ])
            .accessibilityIdentifier("gallery.picks")
            InkQuickPickRow(systemImage: "bell", label: Text("Remind me"), value: Text(verbatim: "9:00")) {}
            InkQuickPickRow(systemImage: "repeat", label: Text("Repeat"), value: Text("Never"), disabledReason: Text("Notifications are off for Inkstead")) {}
        }
    }

    private var dialogs: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            Button("Delete recording") { asksDelete = true }
                .buttonStyle(.inkQuietDanger)
                .accessibilityIdentifier("gallery.dialog.open")
            Text("Deleted \(deleted)").font(.caption).accessibilityIdentifier("gallery.dialog.count")
            InkAlertCard(
                title: Text("Delete this recording?"), message: Text("It goes to the trash for 30 days."),
                actions: [InkAlertAction(Text("Cancel"), role: .cancel), InkAlertAction(Text("Delete"), role: .destructive)],
                field: nil, dismiss: {}
            )
            .frame(height: 220)
            .accessibilityHidden(true)
        }
        .inkAlert(Text("Delete this recording?"), isPresented: $asksDelete, message: Text("It goes to the trash for 30 days."), actions: [
            InkAlertAction(Text("Cancel"), role: .cancel),
            InkAlertAction(Text("Delete"), role: .destructive) { deleted += 1 },
        ])
    }

    private var fonts: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            InkFontMenu(
                selection: $font,
                builtIn: [InkFontChoice("System"), InkFontChoice("Georgia", fontName: "Georgia"), InkFontChoice("Menlo", fontName: "Menlo")],
                downloaded: [InkFontChoice("Avenir Next", fontName: "AvenirNext-Regular")],
                moreLabel: Text("More fonts…"),
                onMore: { moreOpened += 1 }
            )
            .accessibilityIdentifier("gallery.fonts")
            Text("More opened \(moreOpened)").font(.caption).accessibilityIdentifier("gallery.fonts.more")
            InkFontCatalogRow(InkFontChoice("Georgia", fontName: "Georgia"), preview: Text("The simple pendulum swings back and forth."),
                              details: Text(verbatim: "SIL OFL · 210 kB"), getLabel: Text("Get"), onGet: {})
            InkFontCatalogRow(InkFontChoice("Menlo", fontName: "Menlo"), preview: Text("The simple pendulum swings back and forth."),
                              details: Text(verbatim: "Apache 2.0 · 180 kB"), getLabel: Text("Get"), progress: 0.62)
        }
    }

    private var calendars: some View {
        let calendar = Calendar(identifier: .gregorian)
        let today = calendar.date(from: DateComponents(year: 2026, month: 11, day: 18)) ?? Date()
        let week = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0 - 2, to: today) }
        let marked: Set<DateComponents> = [DateComponents(year: 2026, month: 11, day: 20), DateComponents(year: 2026, month: 11, day: 16)]
        return VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            InkMonthCalendar(selection: $day, marked: marked)
                .frame(maxWidth: 420)
                .accessibilityIdentifier("gallery.calendar.month")
            InkWeekStrip(days: week, today: today, marked: marked) { opened = $0.formatted(.dateTime.day()) }
                .accessibilityIdentifier("gallery.calendar.week")
            Text("Opened \(opened)").font(.caption).accessibilityIdentifier("gallery.calendar.opened")
            InkStudyYear(year: 2026, studied: Set((1...200).map { DateComponents(year: 2026, month: ($0 % 12) + 1, day: ($0 % 28) + 1) }),
                         summary: Text("Study days, 2026: 200 days with reviews"))
            stateRow {
                state("day") { InkCalendarDay(weekday: nil, number: Text(verbatim: "19")) }
                state("today") { InkCalendarDay(weekday: nil, number: Text(verbatim: "18"), isToday: true) }
                state("chosen") { InkCalendarDay(weekday: nil, number: Text(verbatim: "20"), isFilled: true, hasDot: true) }
                state("dot") { InkCalendarDay(weekday: nil, number: Text(verbatim: "16"), hasDot: true) }
            }
        }
    }

    private var composers: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            InkComposer(Text("Ask about your notes"), text: $question, sendLabel: Text("Send"), dictateLabel: Text("Dictate"),
                        onSend: { sent += 1; question = "" }, onDictate: {})
                .accessibilityIdentifier("gallery.composer")
            Text("Sent \(sent)").font(.caption).accessibilityIdentifier("gallery.composer.sent")
            InkQuickAddBar(Text("New task"), text: $line, addLabel: Text("Add")) { added += 1; line = "" }
                .accessibilityIdentifier("gallery.quickAdd")
            Text("Added \(added)").font(.caption).accessibilityIdentifier("gallery.quickAdd.added")
        }
    }

    private var cards: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            GroupBox {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                    Text("4 devices, last change 2 minutes ago")
                    InkInfoRow(Text("Pages"), value: Text(verbatim: "42"))
                }
            } label: {
                Label("Synced", systemImage: "checkmark.icloud")
            }
            .groupBoxStyle(.inkCard)
            .accessibilityIdentifier("gallery.card.status")
            Button { imported += 1 } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Import PDF").font(.headline)
                    Text("From Files or another app").font(.subheadline)
                }
            }
            .buttonStyle(.inkCardButton)
            .accessibilityIdentifier("gallery.card.action")
            Text("Imported \(imported)").font(.caption).accessibilityIdentifier("gallery.card.imported")
        }
    }

    private var sectionHeaders: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            InkSectionHeader(Text("Overdue"), count: Text(verbatim: "2"), isOverdue: true, isExpanded: $overdueOpen,
                             actionLabel: Text("Move to today"), action: {})
                .accessibilityIdentifier("gallery.header.overdue")
            if overdueOpen {
                Text("Hand in the lab report").accessibilityIdentifier("gallery.header.row")
            }
            InkSectionHeader(Text("Today"))
            InkSettingsGroupHeader(Text("Sync"))
        }
    }

    private var presented: some View {
        HStack(spacing: Tokens.Spacing.s2) {
            Button("Paper") { popoverOpen = true }
                .buttonStyle(.inkSecondary)
                .accessibilityIdentifier("gallery.popover.open")
                .inkPopover(isPresented: $popoverOpen) {
                    HStack(spacing: Tokens.Spacing.s2) {
                        ForEach(["white", "cream", "gray"], id: \.self) { name in
                            InkPopoverOption(isSelected: paper == name, action: { paper = name }) {
                                Text(verbatim: name.capitalized).font(.caption)
                            }
                        }
                    }
                }
            Button("New folder") { sheetOpen = true }
                .buttonStyle(.inkSecondary)
                .accessibilityIdentifier("gallery.sheet.open")
                .inkSheet(isPresented: $sheetOpen, detents: [.medium, .large]) {
                    NavigationStack {
                        Text("Name and color")
                            .navigationTitle(Text("New folder"))
                            .toolbar {
                                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { sheetOpen = false } }
                            }
                    }
                }
        }
    }

    private var menusAndBars: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            Button("Sort") { menuOpen = true }
                .buttonStyle(.inkSecondary)
                .accessibilityIdentifier("gallery.menu.open")
                .inkMenu(isPresented: $menuOpen) {
                    InkMenuSection(Text("Sort by")) {
                        InkMenuItem(Text("Name"), mark: .tick(sortBy == "name")) { sortBy = "name" }
                        InkMenuItem(Text("Date edited"), mark: .tick(sortBy == "edited")) { sortBy = "edited" }
                    }
                    InkMenuSection(separated: true) {
                        InkMenuItem(Text("Delete"), systemImage: "trash", destructive: true) {}
                    }
                }
            Text("Sorted by \(sortBy)").font(.caption).accessibilityIdentifier("gallery.menu.sorted")
            InkEditBar(Text("Selection actions")) {
                InkEditBarItem(Text("Cut"), systemImage: "scissors") {}
                InkEditBarItem(Text("Copy"), systemImage: "doc.on.doc") {}
                InkEditBarItem(Text("Color"), systemImage: "paintpalette", isOpen: colorOpen) { colorOpen.toggle() }
            }
            .accessibilityIdentifier("gallery.editBar")
        }
    }

    private var finding: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            InkFindBar(Text("Find in notebook"), query: $findQuery, count: Text("\(match) of 6"), canStep: true,
                       previousLabel: Text("Previous match"), nextLabel: Text("Next match"), doneLabel: Text("Done"),
                       onPrevious: { match = max(1, match - 1) }, onNext: { match = min(6, match + 1) }, onDone: {},
                       focusOnAppear: false)
                .accessibilityIdentifier("gallery.find")
            InkPagePill(page: 47, of: 48, zoom: Text(verbatim: "150 %"), label: Text("Page 47 of 48")) { goTo += 1 }
                .accessibilityIdentifier("gallery.pill")
            Text("Go to opened \(goTo)").font(.caption).accessibilityIdentifier("gallery.pill.opened")
            InkQuickSwitcher(Text("Go to"), query: $switcherQuery, results: [
                InkSwitcherResult(id: "1", name: "Physics lab", place: "Physics", systemImage: "book.closed", shortcut: "⌘1"),
                InkSwitcherResult(id: "2", name: "Physics notes", place: "Physics", systemImage: "doc.text", shortcut: "⌘2"),
            ], noMatch: Text("No notebook or note by that name"), focusOnAppear: false) { switched = $0.name }
            Text("Switched to \(switched)").font(.caption).accessibilityIdentifier("gallery.switcher.opened")
        }
    }

    private var toolbarAndSidebar: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            HStack {
                InkToolbarTitle(Text(verbatim: "Physics lab"), context: Text("Physics, Notebook"))
                Spacer()
                InkToolbarToggle(Text("Draw with finger"), systemImage: "hand.draw", isOn: $fingerDraws)
                    .accessibilityIdentifier("gallery.toolbar.finger")
            }
        }
    }

    private var workspace: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            InkSplitView(fraction: $split, label: Text("Divider")) {
                Text("Lecture 4.pdf").frame(maxWidth: .infinity, maxHeight: .infinity)
            } trailing: {
                Text("Physics lab").frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(height: 160)
            .accessibilityIdentifier("gallery.split")
            InkDocumentTabs(
                tabs: tabsOpen.map { InkDocumentTab(id: $0, title: $0 == "lecture" ? "Lecture 4.pdf" : $0.capitalized, systemImage: "doc") },
                selection: $openTab,
                closeLabel: { Text("Close \($0.title)") },
                onClose: { tab in tabsOpen.removeAll { $0 == tab.id } }
            )
            .accessibilityIdentifier("gallery.docTabs")
            ZStack(alignment: .topLeading) {
                Color.clear.frame(height: 260)
                InkFloatingWindow(Text(verbatim: "Lecture 4.pdf"), offset: $windowOffset, size: $windowSize,
                                  moveLabel: Text("Move window"), dockLabel: Text("Dock beside"), closeLabel: Text("Close window"),
                                  onDock: { docked += 1 }, onClose: {}) {
                    Text("Page 3")
                }
            }
            Text("Docked \(docked)").font(.caption).accessibilityIdentifier("gallery.window.docked")
        }
    }

    private func sample(_ variant: InkButtonStyle.Variant, pressed: Bool = false, focused: Bool = false, enabled: Bool = true) -> some View {
        let label = variant == .icon ? AnyView(Label("More", systemImage: "ellipsis")) : AnyView(Text(variant.rawValue.capitalized))
        return InkButtonBody(label: label, variant: variant, pressed: pressed, enabledOverride: enabled, focusedOverride: focused)
    }

    private func stateRow<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: Tokens.Spacing.s4) { content() }
                .padding(Tokens.Spacing.s2)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityHidden(true)
    }

    private func state<Content: View>(_ name: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: Tokens.Spacing.s2) {
            content()
            Text(name).font(.caption2).foregroundStyle(theme.colors.onSurfaceMuted)
        }
    }
}

#Preview("Light") { InkGallery() }
#Preview("Dark, Arabic") { InkGallery(theme: .dark, rightToLeft: true) }

/// The panels of a screen, on a page of their own (`-design.gallery panels`): a Side panel and a Sidebar belong at a
/// screen's root, and on the main gallery page they changed how the whole page laid out.
public struct InkPanelsGallery: View {
    @State private var panelOpen = false
    @State private var sidebarPick = "physics"

    @Environment(\.inkColors) private var colors

    public init() {}

    public var body: some View {
        NavigationStack {
            List(selection: Binding<String?>(get: { sidebarPick }, set: { if let new = $0 { sidebarPick = new } })) {
                Section {
                    ForEach([("physics", "Physics", "24"), ("chemistry", "Chemistry", "12")], id: \.0) { item in
                        InkSidebarRow(Text(verbatim: item.1), systemImage: "folder", count: Text(verbatim: item.2), isSelected: sidebarPick == item.0)
                            .tag(Optional(item.0))
                            .listRowBackground(InkSidebarRowBackground(isSelected: sidebarPick == item.0))
                    }
                } header: {
                    InkSettingsGroupHeader(Text("Folders"))
                }
                Section {
                    Text(verbatim: "Sidebar: \(sidebarPick)").accessibilityIdentifier("gallery.sidebar.pick")
                    Button("Pages") { panelOpen.toggle() }
                        .buttonStyle(.inkSecondary)
                        .accessibilityIdentifier("gallery.panel.open")
                }
            }
            .accessibilityIdentifier("gallery.sidebar")
            .navigationTitle(Text("Panels"))
        }
        .inkSidePanel(isPresented: $panelOpen) {
            VStack(alignment: .leading) {
                Text("Pages").font(.headline).accessibilityAddTraits(.isHeader)
                Text("Page 42, Pendulum")
            }
            .padding(Tokens.Spacing.s4)
        }
        .background(colors.surface)
        .accessibilityIdentifier("gallery.panels")
    }
}

/// A search field as narrow as the PDF reader's search panel, where Clear and Cancel take room as soon as one letter
/// is typed: the whole word goes in and the field keeps the focus.
struct InkGalleryNarrowSearch: View {
    @State private var query = ""

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            InkSearchField(Text("Search in this document"), text: $query, cancelLabel: Text("Cancel"),
                           fieldIdentifier: "gallery.search.narrow.field")
                .frame(width: 280)
            Text("Narrow search: \(query)").font(.caption).accessibilityIdentifier("gallery.search.narrow.log")
        }
    }
}
