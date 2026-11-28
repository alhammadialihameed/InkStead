// SPDX-License-Identifier: GPL-3.0-or-later

import PhotosUI
import SwiftUI

// The Simple editor of #184 (flow 3 screens md-simple, md-simple-aa, md-simple-link,
// md-simple-more and md-mode, and their -phone variants): the bar of worded buttons and the
// "How do you want to write?" sheet. Both editors write the same plain Markdown; Simple only
// hides the marks and offers fewer, worded tools.

/// The bar of the Simple editor: Aa, Bold, List, Checklist, Link, Photo and Handwriting. It sits
/// in the editor's bottom safe area, so on the iPhone it floats above the keyboard. When all of
/// them don't fit (a phone, large text), Photo and Handwriting go under More; at the largest
/// text sizes the row scrolls.
struct SimpleFormattingBar: View {
    let model: MarkdownEditorModel

    @Environment(\.inkColors) private var colors
    @State private var showsPhotos = false
    @State private var pickedImage: PhotosPickerItem?

    var body: some View {
        ViewThatFits(in: .horizontal) {
            row(insertsInMore: false)
            row(insertsInMore: true)
            ScrollView(.horizontal, showsIndicators: false) { row(insertsInMore: true) }
        }
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(colors.surfaceRaised)
                .shadow(color: .black.opacity(0.05), radius: 1, y: 1)
                .shadow(color: .black.opacity(0.10), radius: 18, y: 14)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(colors.outline, lineWidth: 1)
        )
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
        .accessibilityLabel(Text(k: "Formatting"))
        .accessibilityIdentifier("markdown.simpleBar")
    }

    private func row(insertsInMore: Bool) -> some View {
        HStack(spacing: 2) {
            textStyles
            word(Text(k: "Bold"), id: "simple.bold") { model.format(.bold) }
            word(Text(k: "List"), id: "simple.list") { model.format(.bullet) }
            word(Text(k: "Checklist"), id: "simple.checklist") { model.format(.task) }
            word(Text(k: "Link"), id: "simple.link") { model.format(.wikilink) }
                .accessibilityHint(Text("Link to a note"))
            if insertsInMore {
                InkMenuButton {
                    InkMenuItemButton(Text(k: "Photo"), systemImage: "photo") { showsPhotos = true }
                        .accessibilityIdentifier("simple.photo")
                    if InkBlockHost.canCreate {
                        InkMenuItemButton(Text(k: "Handwriting"), systemImage: "pencil") { model.insertInkBlock() }
                            .accessibilityIdentifier("simple.handwriting")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .foregroundStyle(colors.onSurface)
                        .frame(minWidth: 40, minHeight: Tokens.Size.hitTarget)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(Text(k: "More"))
                .accessibilityIdentifier("simple.more")
            } else {
                word(Text(k: "Photo"), id: "simple.photo") { showsPhotos = true }
                if InkBlockHost.canCreate {
                    word(Text(k: "Handwriting"), id: "simple.handwriting") { model.insertInkBlock() }
                }
            }
        }
        .padding(.horizontal, Tokens.Spacing.s2)
        .padding(.vertical, 4)
        .fixedSize()
    }

    /// One worded button of the bar.
    private func word(_ label: Text, id: String, action: @escaping () -> Void) -> some View {
        InkButton(label, variant: .quiet, action: action)
            .accessibilityIdentifier(id)
    }

    /// Aa: Title, Heading, Subheading, Body and Quote, the line's style checked.
    private var textStyles: some View {
        let selection = Binding(
            get: { SimpleTextStyle.current(in: model.text, at: model.selection.location) },
            set: { model.setTextStyle($0) }
        )
        return InkMenuButton {
            InkPicker(selection: selection, kind: .inline) {
                ForEach(SimpleTextStyle.allCases) { style in
                    Text(verbatim: KL.tr(style.titleKey)).tag(style)
                }
            } label: {
                Text(k: "Text style")
            }
        } label: {
            Text(verbatim: "Aa")
                .font(.body.weight(.semibold))
                .foregroundStyle(colors.onSurface)
                .padding(.horizontal, Tokens.Spacing.s2)
                .frame(minWidth: 40, minHeight: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(Text(k: "Text style"))
        .accessibilityIdentifier("simple.textStyles")
    }
}

/// "How do you want to write?" (#184, md-mode and md-mode-phone): Simple or Advanced, for this
/// note or, with "Use for every note", for every note on this device. A sheet with Cancel and
/// Done (HIG: Modality); medium height on a phone, a form sheet on an iPad.
struct EditorModeSheet: View {
    let current: MarkdownEditorMode
    let onChoose: (MarkdownEditorMode, _ forEveryNote: Bool) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors
    @State private var chosen: MarkdownEditorMode
    @State private var forEveryNote = false

    init(current: MarkdownEditorMode, onChoose: @escaping (MarkdownEditorMode, _ forEveryNote: Bool) -> Void) {
        self.current = current
        self.onChoose = onChoose
        _chosen = State(initialValue: current)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
                    InkChoiceCards(selection: $chosen, choices: [
                        // Simple is what every note starts in: the Default badge (f3_md_mode).
                        InkChoice(MarkdownEditorMode.simple, Text(k: "Simple"),
                                  line: Text(k: "Like a plain notes app. Buttons for headings, bold, lists and links; nothing to learn."),
                                  badge: Text(k: "Default")),
                        InkChoice(MarkdownEditorMode.advanced, Text(k: "Advanced"),
                                  line: Text(k: "Markdown marks, Live, Source and Reading views, properties, templates and bases.")),
                    ])
                    .accessibilityIdentifier("editorMode.cards")
                    InkToggle(isOn: $forEveryNote) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(k: "Use for every note")
                            Group {
                                if forEveryNote {
                                    Text(k: "Every note opens in this editor.")
                                } else {
                                    Text(k: "Only this note opens in this editor.")
                                }
                            }
                            .font(.footnote)
                            .foregroundStyle(colors.onSurfaceMuted)
                        }
                    }
                    .padding(.top, Tokens.Spacing.s2)
                    .accessibilityIdentifier("editorMode.everyNote")
                    Text(k: "Both modes keep the same plain file.")
                        .font(.footnote)
                        .foregroundStyle(colors.onSurfaceMuted)
                }
                .padding(Tokens.Spacing.s6)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .background(colors.surface)
            .navigationTitle(Text(k: "How do you want to write?"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton(Text(k: "Cancel")) { dismiss() }
                        .accessibilityIdentifier("editorMode.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    InkBarButton(Text(k: "Done")) {
                        onChoose(chosen, forEveryNote)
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
