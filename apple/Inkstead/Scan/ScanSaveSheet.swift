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
    /// Saving failed › Pick another folder (flow 10 `save-error`), and the folder picked, saved in once it closes.
    @State private var pickingFolder = false
    @State private var pickedFolder: String?
    @FocusState private var nameFocused: Bool

    @Environment(\.inkColors) private var colors
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    private var plan: ScanSavePlan { session.plan }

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
                        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                            Label { Text(verbatim: error) } icon: { Image(systemName: "exclamationmark.circle") }
                                .font(.footnote)
                                .foregroundStyle(colors.danger)
                                .accessibilityIdentifier("scan.save.error")
                            if session.saveFailedInFolder {
                                InkButton(variant: .secondary) { pickingFolder = true } label: {
                                    Label { Text(scanRow: "Pick another folder") } icon: { Image(systemName: "folder") }
                                }
                                .disabled(session.isSaving)
                                .accessibilityIdentifier("scan.save.pickFolder")
                            }
                        }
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
        .sheet(isPresented: $pickingFolder, onDismiss: saveInPickedFolder) {
            ScanFolderPicker(folders: folders, current: session.folder) { folder in
                pickedFolder = folder
                pickingFolder = false
            }
        }
    }

    /// Once the folder picker has closed: the scan saved in the folder picked there.
    private func saveInPickedFolder() {
        guard let folder = pickedFolder else { return }
        pickedFolder = nil
        Task {
            if let saved = await session.save(in: folder) { onSaved(saved) }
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
                        Image(systemName: destination.symbol)
                            .font(.callout.weight(.semibold))
                            .foregroundStyle(on ? colors.onAccent : colors.onSurface)
                            .frame(width: 32, height: 32)
                            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(on ? colors.accent : colors.surfaceSunken))
                            .accessibilityHidden(true)
                        Text(verbatim: destination.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(colors.onSurface)
                        Text(verbatim: destination == .notebook && session.targetNotebook != nil
                             ? ScanL10n.format("Into %@", session.targetNotebook?.title ?? "") : destination.detail)
                            .font(.caption)
                            .foregroundStyle(colors.onSurfaceMuted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    // The one selected look (fill and accent edge); not chosen, the outline.
                    .inkSelected(on, in: RoundedRectangle(cornerRadius: 14, style: .continuous), unselectedFill: colors.surfaceRaised)
                    .overlay {
                        if !on { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(colors.outline, lineWidth: 1) }
                    }
                    .contentShape(Rectangle())
                }
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityIdentifier("scan.save.\(destination.rawValue)")
            }
        }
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
        Text(verbatim: plan.pathLine)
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
            if session.recognize {
                HStack {
                    Text(scan: "Languages")
                        .font(.footnote)
                        .foregroundStyle(colors.onSurfaceMuted)
                    // Flow 10 `save-languages`: Automatic or any of the recognizer's languages, several at once.
                    ScanLanguagesButton(selection: $session.languages, fill: colors.surfaceSunken)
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

    private var footer: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            InkTapArea { dismiss() } label: {
                Text(scan: "Cancel")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                    .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget + 4)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(colors.outline))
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
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(colors.accent))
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
