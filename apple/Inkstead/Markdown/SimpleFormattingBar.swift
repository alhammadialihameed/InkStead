// SPDX-License-Identifier: GPL-3.0-or-later

import InkDesign
import PhotosUI
import SwiftUI

// The bar of the Simple editor (#184, flow 3 screens md-simple, md-simple-aa, md-simple-link and
// md-simple-more, and their -phone variants): worded buttons Aa, Bold, List, Checklist, Link,
// Photo and Handwriting. It sits in the editor's bottom safe area, so on the iPhone it floats
// above the keyboard. When all seven don't fit (375 pt, large text), Photo and Handwriting go
// under More; at the largest text sizes the row scrolls.

struct SimpleFormattingBar: View {
    let model: MarkdownEditorModel

    @Environment(\.inkColors) private var colors
    @State private var showsPhotos = false
    @State private var pickedImage: PhotosPickerItem?

    var body: some View {
        ViewThatFits(in: .horizontal) {
            row(insertsInMore: false)
            row(insertsInMore: true)
            ScrollView(.horizontal, showsIndicators: false) { row(insertsInMore: false) }
        }
        .background(colors.surfaceRaised, in: RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous)
                .strokeBorder(colors.outline, lineWidth: 1)
        }
        .photosPicker(isPresented: $showsPhotos, selection: $pickedImage, matching: .images)
        .onChange(of: pickedImage) { _, item in
            guard let item else { return }
            pickedImage = nil
            Task { @MainActor in
                guard let data = try? await item.loadTransferable(type: Data.self),
                      let png = UIImage(data: data)?.pngData(), let embed = model.embedImage(png) else { return }
                model.insertBlock(embed + "\n", caret: (embed as NSString).length + 1)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: KL.tr("Formatting")))
        .accessibilityIdentifier("markdown.simpleBar")
    }

    private func row(insertsInMore: Bool) -> some View {
        HStack(spacing: 0) {
            textStyles
            InkButton(KL.tr("Bold"), variant: .quiet) { model.format(.bold) }
                .accessibilityIdentifier("simple.bold")
            InkButton(KL.tr("List"), variant: .quiet) { model.format(.bullet) }
                .accessibilityIdentifier("simple.list")
            InkButton(KL.tr("Checklist"), variant: .quiet) { model.format(.task) }
                .accessibilityIdentifier("simple.checklist")
            InkButton(KL.tr("Link"), variant: .quiet) { model.format(.wikilink) }
                .accessibilityHint(Text(verbatim: KL.tr("Link to a note")))
                .accessibilityIdentifier("simple.link")
            if insertsInMore {
                InkMenu(KL.tr("More"), systemImage: "ellipsis", iconOnly: true) { inserts }
                    .accessibilityIdentifier("simple.more")
            } else {
                inserts
            }
        }
        .padding(.horizontal, Tokens.Spacing.s1)
        .fixedSize()
    }

    /// Aa: Title, Heading, Subheading, Body and Quote, the line's style marked.
    private var textStyles: some View {
        let current = SimpleTextStyle.current(in: model.text, at: model.selection.location)
        return InkMenu("Aa") {
            ForEach(SimpleTextStyle.allCases) { style in
                InkButton(KL.tr(style.titleKey), systemImage: style == current ? "checkmark" : nil, variant: .quiet) {
                    model.setTextStyle(style)
                }
            }
        }
        .accessibilityLabel(Text(verbatim: KL.tr("Text styles")))
        .accessibilityIdentifier("simple.textStyles")
    }

    @ViewBuilder
    private var inserts: some View {
        InkButton(KL.tr("Photo"), variant: .quiet) { showsPhotos = true }
            .accessibilityIdentifier("simple.photo")
        if InkBlockHost.canCreate {
            InkButton(KL.tr("Handwriting"), variant: .quiet) { model.insertInkBlock() }
                .accessibilityIdentifier("simple.handwriting")
        }
    }
}

/// "How do you want to write?" (#184, md-mode and md-mode-phone): Simple or Advanced, for this
/// note or, with "Use for every note", for every note on this device. A sheet with Done (HIG:
/// Modality).
struct EditorModeSheet: View {
    let current: MarkdownEditorMode
    let onChoose: (MarkdownEditorMode, _ forEveryNote: Bool) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors
    @State private var chosen: MarkdownEditorMode?
    @State private var forEveryNote = false

    var body: some View {
        let selected = chosen ?? current
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
                    InkChoiceCard(KL.tr("Simple"), detail: KL.tr("Like a notes app. Formatting with buttons."),
                                  isSelected: selected == .simple) { chosen = .simple }
                        .accessibilityIdentifier("editorMode.simple")
                    InkChoiceCard(KL.tr("Advanced"), detail: KL.tr("Markdown with every tool: Live, Source and Reading, properties."),
                                  isSelected: selected == .advanced) { chosen = .advanced }
                        .accessibilityIdentifier("editorMode.advanced")
                    InkToggle(KL.tr("Use for every note"),
                              detail: forEveryNote ? KL.tr("Every note opens in this editor.") : KL.tr("Only this note opens in this editor."),
                              isOn: $forEveryNote)
                        .padding(.top, Tokens.Spacing.s2)
                        .accessibilityIdentifier("editorMode.everyNote")
                    Text(verbatim: KL.tr("Both edit the same Markdown file."))
                        .font(.footnote)
                        .foregroundStyle(colors.onSurfaceMuted)
                }
                .padding(Tokens.Spacing.s6)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .background(colors.surface)
            .navigationTitle(Text(verbatim: KL.tr("How do you want to write?")))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkButton(KL.tr("Cancel"), variant: .quiet) { dismiss() }
                        .accessibilityIdentifier("editorMode.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    InkButton(KL.tr("Done"), variant: .quiet) {
                        onChoose(selected, forEveryNote)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .accessibilityIdentifier("editorMode.done")
                }
            }
        }
        .presentationDetents([.medium, .large])
        .inkThemed()
        .accessibilityIdentifier("editorMode.sheet")
    }
}

/// Settings › Markdown: the editor new and opened notes use on this device (#184).
struct MarkdownEditorSettingsSection: View {
    @AppStorage(MarkdownEditorModeStore.defaultKey) private var editorMode = MarkdownEditorMode.simple

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                Text(verbatim: KL.tr("Editor for new and opened notes"))
                InkSegmented(KL.tr("Editor for new and opened notes"), options: [
                    InkOption(MarkdownEditorMode.simple, KL.tr("Simple")),
                    InkOption(MarkdownEditorMode.advanced, KL.tr("Advanced")),
                ], selection: $editorMode)
            }
            .padding(.vertical, Tokens.Spacing.s1)
            .accessibilityIdentifier("settings.markdownEditor")
        } header: {
            SettingsSectionHeader(Text(verbatim: KL.tr("Editor")), scope: .thisDevice)
        } footer: {
            Text(verbatim: KL.tr("Simple is like a notes app; Advanced shows Markdown with every tool. A note switched on its own in More › Editor keeps its choice."))
        }
    }
}
