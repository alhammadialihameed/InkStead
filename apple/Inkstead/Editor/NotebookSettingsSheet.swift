// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Notebook settings (flow 2, More → Notebook settings): the paper new pages
/// get, the reading direction, the page flow (#199) and live math for every
/// page. The boards have
/// no drawing of this sheet ("not part of this prototype yet"); it is built
/// from the Add page sheet's parts: the same header, group titles, radios,
/// chips and switch.
struct NotebookSettingsSheet: View {
    let model: NotebookEditorModel

    @State private var defaults: PagePaperInfo?
    @State private var choosingPaper = false

    @Environment(\.inkColors) private var colors
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle().fill(colors.surfaceSunken).frame(height: 1)
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s6) {
                    newPages
                    direction
                    pageFlow
                    if model.hasInkTools { liveMath }
                }
                .padding(.horizontal, Tokens.Spacing.s6)
                .padding(.vertical, 20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .background(colors.surfaceRaised)
        .presentationDetents([.medium, .large])
        .onAppear { defaults = model.pageDefaults }
        .sheet(isPresented: $choosingPaper, onDismiss: { defaults = model.pageDefaults }) {
            TemplatePickerSheet(model: model, sheet: .defaults)
                .inkThemed()
        }
    }

    private var header: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                    .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(colors.surface))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")
            .accessibilityIdentifier("notebookSettings.close")
            Text("Notebook settings")
                .font(.headline)
                .foregroundStyle(colors.onSurface)
                .frame(maxWidth: .infinity)
                .accessibilityAddTraits(.isHeader)
            Color.clear.frame(width: Tokens.Size.hitTarget, height: 1)
        }
        .padding(.horizontal, Tokens.Spacing.s4)
        .frame(minHeight: 64)
    }

    private func groupTitle(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(colors.onSurfaceMuted)
            .accessibilityAddTraits(.isHeader)
    }

    // MARK: New pages

    private var newPages: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            groupTitle("New pages get")
            radio("The paper of the page before", selected: defaults == nil, id: "notebookSettings.paper.before") {
                model.setPageDefaults(nil)
                defaults = nil
            }
            radio("This notebook's paper", selected: defaults != nil, id: "notebookSettings.paper.notebook") {
                if defaults == nil { choosingPaper = true }
            }
            if let defaults {
                HStack(spacing: Tokens.Spacing.s3) {
                    TemplatePreview(name: defaults.template, pageSize: defaults.pointSize, paperColor: defaults.color)
                        .frame(width: 34, height: 46)
                    Text(verbatim: defaults.summary)
                        .font(.subheadline)
                        .foregroundStyle(colors.onSurface)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("notebookSettings.paper.summary")
                    Button("Change") { choosingPaper = true }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(colors.accent)
                        .frame(minHeight: Tokens.Size.hitTarget)
                        .accessibilityIdentifier("notebookSettings.paper.change")
                }
                .padding(.leading, 28)
            }
            Text("“Use for new pages” in Add page sets this paper too.")
                .font(.footnote)
                .foregroundStyle(colors.onSurfaceMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func radio(_ title: LocalizedStringKey, selected: Bool, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: Tokens.Spacing.s2) {
                ZStack {
                    Circle().strokeBorder(selected ? colors.accent : colors.outlineStrong, lineWidth: 1.5)
                    if selected { Circle().fill(colors.accent).padding(5) }
                }
                .frame(width: 20, height: 20)
                Text(title)
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurface)
                Spacer(minLength: 0)
            }
            .frame(minHeight: Tokens.Size.hitTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(id)
    }

    // MARK: Direction

    private var direction: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            groupTitle("Reading direction")
            FlowChips(
                items: ["ltr", "rtl"], selected: model.notebookDirection,
                title: { $0 == "rtl" ? L10n.tr("Right to left") : L10n.tr("Left to right") },
                id: { "notebookSettings.direction.\($0)" }
            ) { model.setRightToLeft($0 == "rtl") }
            Text("Lined paper has its margin on the side you start from.")
                .font(.footnote)
                .foregroundStyle(colors.onSurfaceMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Page flow (PAG-09, #199)

    private var pageFlow: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            groupTitle("Page flow")
            FlowChips(
                items: ["vertical", "horizontal"], selected: model.flowDirection == .horizontal ? "horizontal" : "vertical",
                title: { $0 == "horizontal" ? L10n.tr("Horizontal") : L10n.tr("Vertical") },
                id: { "notebookSettings.pageFlow.\($0)" }
            ) { model.setFlowDirection($0 == "horizontal" ? .horizontal : .vertical) }
            Text("Vertical: pages below each other. Horizontal: one page at a time, like a book; swipe sideways to turn the page.")
                .font(.footnote)
                .foregroundStyle(colors.onSurfaceMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Live math

    private var liveMath: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            groupTitle("Live math")
            Toggle(isOn: Binding(
                get: { model.liveMathMode == .notebook },
                set: { model.setLiveMathMode($0 ? .notebook : .off) }
            )) {
                Text("Live math on every page")
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurface)
            }
            .tint(colors.accent)
            .accessibilityIdentifier("notebookSettings.liveMath")
        }
    }
}
