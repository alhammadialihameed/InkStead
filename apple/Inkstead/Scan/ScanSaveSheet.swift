// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Save scan (flow 10, Save A1): New PDF, Notebook pages or Note
/// attachment; the name and folder with the path it gets; Recognize text
/// with its languages and how long it takes; Cancel and the button that
/// names the choice.
struct ScanSaveSheet: View {
    @Bindable var session: ScanSession
    let onSaved: (ScanSaved) -> Void

    @State private var folders: [String] = []
    @State private var pickingNote = false
    @State private var pickingLanguages = false
    @State private var pickingRecoveryFolder = false
    @FocusState private var nameFocused: Bool

    @Environment(\.inkColors) private var colors
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    private var plan: ScanSavePlan { session.plan }
    /// The Lumen look of Scan (`LumenFlags.scan`, off by default): hue tiles on the choices, capsule buttons.
    private var lumen: Bool { LumenFlags.shared.scan }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    destinations
                    switch session.destination {
                    case .pdf: nameAndFolder
                    case .notebook: notebookFields
                    case .attachment: attachmentFields
                    }
                    // Notebook pages too: the scans they carry are read for search.
                    recognizeCard
                    if let error = session.saveError {
                        saveErrorCard(error)
                    }
                }
                .padding(.horizontal, Tokens.Spacing.s6)
                .padding(.vertical, Tokens.Spacing.s4)
            }
            footer
        }
        .background(colors.surfaceRaised)
        .presentationDetents([.large])
        .interactiveDismissDisabled(session.isSaving)
        .onAppear { folders = session.folders() }
        .sheet(isPresented: $pickingNote) {
            NavigationStack {
                NotePicker(library: session.library, title: LocalizedStringKey(ScanL10n.tr("Note attachment"))) { path in
                    session.notePath = path
                    pickingNote = false
                }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        InkBarButton { pickingNote = false } label: { Text(scan: "Cancel") }
                    }
                }
            }
            .inkThemed()
        }
        .sheet(isPresented: $pickingLanguages) {
            ScanRecognitionLanguagesSheet(selected: session.recognitionLanguages) { code in
                session.toggleRecognitionLanguage(code)
            }
            .inkThemed()
        }
        .sheet(isPresented: $pickingRecoveryFolder) {
            ScanFolderPickerSheet(folders: folders, current: session.folder) { chosen in
                pickingRecoveryFolder = false
                Task {
                    if let saved = await session.retrySave(in: chosen) { onSaved(saved) }
                }
            }
            .inkThemed()
        }
    }

    // MARK: Parts

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text(scan: "Save scan")
                    .font(.title3.bold())
                    .foregroundStyle(colors.onSurface)
                    .accessibilityAddTraits(.isHeader)
                Text(verbatim: session.sizeLine ?? ScanL10n.format("%lld pages", session.pages.count))
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .accessibilityIdentifier("scan.save.size")
            }
            Spacer()
            InkTapArea { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                    .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(Text(scan: "Close"))
            .accessibilityIdentifier("scan.save.close")
        }
        .padding(.horizontal, Tokens.Spacing.s6)
        .padding(.top, 20)
        .padding(.bottom, Tokens.Spacing.s2)
    }

    /// The three choices as cards; one row, or one under another at the largest text.
    private var destinations: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            ForEach(ScanDestination.allCases) { destination in
                let on = session.destination == destination
                InkTapArea {
                    withInkAnimation(Tokens.Motion.select) { session.destination = destination; session.saveError = nil }
                } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        if lumen {
                            // Lumen: each choice on its hue tile, as the board draws them.
                            LumenSettingsTile(destination.symbol, hue: LumenScanTile.hue(destination))
                        } else {
                            Image(systemName: destination.symbol)
                                .font(.callout.weight(.semibold))
                                .foregroundStyle(on ? colors.onAccent : colors.onSurface)
                                .frame(width: 32, height: 32)
                                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(on ? colors.accent : colors.surfaceSunken))
                                .accessibilityHidden(true)
                        }
                        Text(verbatim: destination.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(colors.onSurface)
                        Text(verbatim: destination == .notebook && session.targetNotebook != nil
                             ? ScanL10n.format("Into %@", session.targetNotebook?.title ?? "") : destination.detail)
                            .font(.caption)
                            .foregroundStyle(colors.onSurfaceMuted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    // Lumen: the three cards as tall as the tallest (review 3).
                    .frame(maxWidth: .infinity, maxHeight: lumen ? .infinity : nil, alignment: .topLeading)
                    .padding(12)
                    // The one selected look (fill and accent edge); not chosen, the outline.
                    .inkSelected(on, in: RoundedRectangle(cornerRadius: lumen ? 18 : 14, style: .continuous), unselectedFill: colors.surfaceRaised)
                    .overlay {
                        if !on { RoundedRectangle(cornerRadius: lumen ? 18 : 14, style: .continuous).strokeBorder(colors.outline, lineWidth: 1) }
                    }
                    .contentShape(Rectangle())
                }
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityIdentifier("scan.save.\(destination.rawValue)")
            }
        }
        .fixedSize(horizontal: false, vertical: lumen)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(scan: "Save as"))
    }

    private var nameField: some View {
        // The Text field element: its label above, the box and focus edge from its tokens.
        InkTextField(Text(scan: session.destination == .attachment ? "File name" : "Name"), text: $session.name,
                     prompt: Text(scan: "Name"), focus: $nameFocused)
            .textInputAutocapitalization(.sentences)
            .accessibilityIdentifier("scan.save.name")
    }

    private var folderField: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(scan: "Folder")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(colors.onSurface)
            InkMenuButton {
                ForEach(folders, id: \.self) { folder in
                    InkMenuItemButton {
                        session.folder = folder
                    } label: {
                        let title = folder.isEmpty ? ScanRules.folderName(folder) : folder
                        if folder == session.folder {
                            Label(title, systemImage: "checkmark")
                        } else {
                            Text(verbatim: title)
                        }
                    }
                }
            } label: {
                HStack {
                    Image(systemName: "folder").accessibilityHidden(true)
                    Text(verbatim: session.folder.isEmpty ? ScanRules.folderName("") : session.folder)
                        .lineLimit(wrappingAtLargeSizes: 1)
                    Spacer()
                    Image(systemName: "chevron.down").font(.caption.weight(.semibold)).accessibilityHidden(true)
                }
                .foregroundStyle(colors.onSurface)
                .padding(.horizontal, 12)
                .frame(minHeight: Tokens.Size.hitTarget)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(colors.surfaceRaised))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(colors.outline))
            }
            .accessibilityLabel(Text(verbatim: ScanL10n.tr("Folder") + ", " + ScanRules.folderName(session.folder)))
            .accessibilityIdentifier("scan.save.folder")
        }
    }

    private var pathLine: some View {
        // Lumen: "2026-12-11.pdf" in order in Arabic too (the display only, not the name saved).
        Text(verbatim: lumen ? LumenScanText.isolatingRuns(plan.pathLine) : plan.pathLine)
            .font(.footnote)
            .foregroundStyle(colors.onSurfaceMuted)
            .accessibilityIdentifier("scan.save.path")
    }

    private var nameAndFolder: some View {
        VStack(alignment: .leading, spacing: 14) {
            nameField
            folderField
            pathLine
        }
    }

    /// From a notebook the pages go into it; from the library into a new notebook.
    @ViewBuilder
    private var notebookFields: some View {
        if session.targetNotebook != nil {
            VStack(alignment: .leading, spacing: 6) {
                Text(scan: "The scan becomes the paper of each new page. Write on it as on any page.")
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurface)
                    .fixedSize(horizontal: false, vertical: true)
                pathLine
            }
        } else {
            nameAndFolder
        }
    }

    private var attachmentFields: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text(scan: "Note")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                InkTapArea { pickingNote = true } label: {
                    HStack {
                        Image(systemName: "doc.text").accessibilityHidden(true)
                        Text(verbatim: session.notePath.map(LibraryPath.stem) ?? ScanL10n.tr("Pick a note"))
                            .lineLimit(wrappingAtLargeSizes: 1)
                        Spacer()
                        Image(systemName: "chevron.forward").font(.caption.weight(.semibold)).accessibilityHidden(true)
                    }
                    .foregroundStyle(colors.onSurface)
                    .padding(.horizontal, 12)
                    .frame(minHeight: Tokens.Size.hitTarget)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(colors.surfaceRaised))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(colors.outline))
                    .contentShape(Rectangle())
                }
                .accessibilityIdentifier("scan.save.note")
                Text(scan: "The PDF goes next to the note and is linked at its end.")
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
            }
            nameField
            pathLine
        }
    }

    private var languagesChip: some View {
        InkTapArea { pickingLanguages = true } label: {
            HStack(spacing: 6) {
                Image(systemName: "character.bubble").accessibilityHidden(true)
                Text(verbatim: session.recognitionLanguagesSummary)
                    .fixedSize(horizontal: false, vertical: true)
                Image(systemName: "chevron.down").font(.caption2.weight(.semibold)).accessibilityHidden(true)
            }
            .font(.footnote.weight(.medium))
            .foregroundStyle(colors.onSurface)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(minHeight: 32)
            .background(Capsule().fill(colors.surfaceSunken))
            .contentShape(Rectangle())
        }
        .accessibilityLabel(Text(verbatim: ScanL10n.tr("Recognition languages") + ", " + session.recognitionLanguagesSummary))
        .accessibilityIdentifier("scan.save.languages")
    }

    private var recognitionTime: some View {
        Text(verbatim: ScanL10n.format("About %lld s", ScanRules.seconds(pages: session.pages.count)))
            .font(.footnote)
            .foregroundStyle(colors.onSurfaceMuted)
            .accessibilityIdentifier("scan.save.time")
    }

    private var recognizeCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            InkToggle(isOn: $session.recognize) {
                HStack(spacing: 10) {
                    Image(systemName: "text.viewfinder")
                        .foregroundStyle(colors.accent)
                        .frame(width: 32, height: 32)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(colors.accentContainer))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(scan: "Recognize text")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(colors.onSurface)
                        Text(scan: UIDevice.current.userInterfaceIdiom == .phone
                             ? (plan.makesPDF ? "Search and select the words. Runs on this iPhone." : "Search finds the printed words. Runs on this iPhone.")
                             : (plan.makesPDF ? "Search and select the words. Runs on this iPad." : "Search finds the printed words. Runs on this iPad."))
                            .font(.caption)
                            .foregroundStyle(colors.onSurfaceMuted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .accessibilityIdentifier("scan.save.recognize")
            if session.recognize, lumen {
                // Lumen: the languages on a line of their own, so their names have room (review 3).
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(scan: "Recognition languages")
                            .font(.footnote)
                            .foregroundStyle(colors.onSurfaceMuted)
                        Spacer()
                        recognitionTime
                    }
                    languagesChip
                }
            } else if session.recognize {
                HStack {
                    Text(scan: "Recognition languages")
                        .font(.footnote)
                        .foregroundStyle(colors.onSurfaceMuted)
                    InkTapArea { pickingLanguages = true } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "character.bubble").accessibilityHidden(true)
                            Text(verbatim: session.recognitionLanguagesSummary)
                                .lineLimit(wrappingAtLargeSizes: 1)
                            Image(systemName: "chevron.down").font(.caption2.weight(.semibold)).accessibilityHidden(true)
                        }
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(colors.onSurface)
                        .padding(.horizontal, 10)
                        .frame(minHeight: 32)
                        .background(Capsule().fill(colors.surfaceSunken))
                        .contentShape(Rectangle())
                    }
                    .accessibilityLabel(Text(verbatim: ScanL10n.tr("Recognition languages") + ", " + session.recognitionLanguagesSummary))
                    .accessibilityIdentifier("scan.save.languages")
                    Spacer()
                    Text(verbatim: ScanL10n.format("About %lld s", ScanRules.seconds(pages: session.pages.count)))
                        .font(.footnote)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .accessibilityIdentifier("scan.save.time")
                }
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(colors.surface))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(colors.outline))
    }

    private func saveErrorCard(_ error: String) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            Label { Text(verbatim: error) } icon: { Image(systemName: "exclamationmark.circle") }
                .font(.footnote.weight(.medium))
                .foregroundStyle(colors.danger)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("scan.save.error")
            if session.canPickAnotherFolder {
                InkButton(variant: .secondary) {
                    folders = session.folders()
                    pickingRecoveryFolder = true
                } label: {
                    Label { Text(scan: "Pick another folder") } icon: { Image(systemName: "folder") }
                }
                .disabled(session.isSaving)
                .accessibilityIdentifier("scan.save.pickAnotherFolder")
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(colors.surface))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(colors.danger))
    }

    private var footer: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            InkTapArea { dismiss() } label: {
                Text(scan: "Cancel")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                    .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget + 4)
                    .scanWideButton(lumen: lumen, filled: false)
                    .contentShape(Rectangle())
            }
            .accessibilityIdentifier("scan.save.cancel")
            InkTapArea {
                Task {
                    if let saved = await session.save() { onSaved(saved) }
                }
            } label: {
                ZStack {
                    Text(verbatim: plan.buttonTitle).opacity(session.isSaving ? 0 : 1)
                    if session.isSaving { ProgressView().tint(colors.onAccent) }
                }
                .font(.body.weight(.semibold))
                .foregroundStyle(colors.onAccent)
                .lineLimit(wrappingAtLargeSizes: 2)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget + 4)
                .scanWideButton(lumen: lumen, filled: true)
                .contentShape(Rectangle())
            }
            .disabled(session.isSaving)
            .accessibilityIdentifier("scan.save.go")
        }
        .padding(.horizontal, Tokens.Spacing.s6)
        .padding(.vertical, Tokens.Spacing.s4)
        .overlay(alignment: .top) { Rectangle().fill(colors.outline).frame(height: 1) }
    }
}

/// Multi-select recognition languages sheet shared by Save scan and PDF OCR bar (flow 8 & flow 10).
struct ScanRecognitionLanguagesSheet: View {
    let selected: [String]
    let onToggle: (String) -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(DocumentPreferences.availableRecognitionLanguages) { language in
                        let isSelected = selected.contains(language.code)
                        InkTapArea(inList: true) {
                            onToggle(language.code)
                        } label: {
                            HStack {
                                Text(verbatim: language.title())
                                    .foregroundStyle(colors.onSurface)
                                Spacer()
                                if isSelected {
                                    Image(systemName: "checkmark")
                                        .font(.body.weight(.semibold))
                                        .foregroundStyle(colors.accent)
                                        .accessibilityHidden(true)
                                }
                            }
                            .frame(minHeight: Tokens.Size.hitTarget)
                            .contentShape(Rectangle())
                        }
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                        .accessibilityIdentifier("scan.languages.\(language.code)")
                    }
                } footer: {
                    Text(scan: "Pick one or more languages to recognize in this scan.")
                }
            }
            .navigationTitle(Text(scan: "Recognition languages"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    InkBarButton(ScanL10n.tr("Done")) { dismiss() }
                        .accessibilityIdentifier("scan.languages.done")
                }
            }
        }
    }
}

/// Folder picker for recovering from a failed scan save ("Pick another folder").
struct ScanFolderPickerSheet: View {
    let folders: [String]
    let current: String
    let onPick: (String) -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(folders, id: \.self) { folder in
                    let isCurrent = folder == current
                    let title = folder.isEmpty ? ScanRules.folderName(folder) : folder
                    InkTapArea(inList: true) {
                        onPick(folder)
                    } label: {
                        HStack(spacing: Tokens.Spacing.s3) {
                            Image(systemName: "folder")
                                .foregroundStyle(colors.accent)
                                .accessibilityHidden(true)
                            Text(verbatim: title)
                                .foregroundStyle(colors.onSurface)
                            Spacer()
                            if isCurrent {
                                Image(systemName: "checkmark")
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(colors.accent)
                                    .accessibilityHidden(true)
                            }
                        }
                        .frame(minHeight: Tokens.Size.hitTarget)
                        .contentShape(Rectangle())
                    }
                    .accessibilityAddTraits(isCurrent ? .isSelected : [])
                    .accessibilityIdentifier("scan.recovery.folder.\(folder.isEmpty ? "root" : folder)")
                }
            }
            .navigationTitle(Text(scan: "Pick another folder"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton(ScanL10n.tr("Cancel")) { dismiss() }
                        .accessibilityIdentifier("scan.recovery.cancel")
                }
            }
        }
    }
}
