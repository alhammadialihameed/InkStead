// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

// The styler reserves the overlay's measured height where it folds the front matter.
// The classic chips open Note info. Lumen edits named rows through the same note model.

@MainActor
final class PropertiesOverlayHost {
    weak var textView: UITextView?
    var onOpenInfo: () -> Void = {}
    var onOpenTag: (String) -> Void = { _ in }
    /// Called when the chips' height changed with the text view's width (a side panel opened, a Split View resized):
    /// the styler then gives their line the new room, so they never lie over the title.
    var onHeightChange: () -> Void = {}
    /// The room the chips take, measured for the current width and text size.
    private(set) var height: CGFloat = 32
    /// The width `height` was measured at.
    private var measuredWidth: CGFloat = 0
    /// The text offset of the line the chips sit under (or on).
    private var anchor: Int?
    private var below = true
    private var hosting: UIHostingController<AnyView>?
    private var key = ""

    var isShown: Bool { anchor != nil && hosting?.view.isHidden == false }

    func contains(_ point: CGPoint) -> Bool {
        guard let view = hosting?.view, !view.isHidden, anchor != nil else { return false }
        return view.frame.contains(point)
    }

    func hide() {
        anchor = nil
        hosting?.view.isHidden = true
    }

    /// Shows the chips at `anchor`; returns true when their height changed.
    @discardableResult
    func show(_ properties: [PropertyEntry], anchor: Int, below: Bool, dark: Bool, rightToLeft: Bool) -> Bool {
        guard let textView else { return false }
        self.anchor = anchor
        self.below = below
        let colors = dark ? Tokens.dark : Tokens.light
        let lumen = LumenMarkdown.isOn
        let key = properties.map { "\($0.key)=\($0.value)" }.joined(separator: "\n") + "|\(dark)|\(rightToLeft)|\(lumen)"
        if key != self.key || hosting == nil {
            self.key = key
            let root = AnyView(
                Group {
                    if lumen {
                        LumenPropertyRows(properties: properties, edit: { [weak self] in self?.edit($0) },
                                          openTag: { [weak self] in self?.onOpenTag($0) })
                            .environment(\.locale, AppSettings.shared.locale)
                    } else {
                        NotePropertyChips(properties: properties, onOpenInfo: { [weak self] in self?.onOpenInfo() },
                                          onOpenTag: { [weak self] in self?.onOpenTag($0) })
                    }
                }
                    .environment(\.inkColors, colors)
                    // The chips follow the note's own direction, as its text does.
                    .environment(\.layoutDirection, rightToLeft ? .rightToLeft : .leftToRight)
            )
            if let hosting {
                hosting.rootView = root
            } else {
                let controller = UIHostingController(rootView: root)
                controller.view.backgroundColor = .clear
                controller.sizingOptions = []
                textView.addSubview(controller.view)
                hosting = controller
            }
        }
        hosting?.view.isHidden = false
        let changed = measure(width: contentWidth(textView))
        textView.setNeedsLayout()
        return changed
    }

    /// The overlay is a subview of TextKit, outside the editor's SwiftUI presentation hierarchy.
    private func edit(_ property: PropertyEntry?) {
        guard let textView, let coordinator = textView.delegate as? MarkdownTextView.Coordinator else {
            onOpenInfo()
            return
        }
        var responder: UIResponder? = textView
        while let current = responder, !(current is UIViewController) { responder = current.next }
        guard let presenter = responder as? UIViewController else { onOpenInfo(); return }
        let editor = LumenPropertyEditor(model: coordinator.model, property: property)
        let sheet = UIHostingController(rootView: editor.inkThemed())
        sheet.modalPresentationStyle = .formSheet
        textView.resignFirstResponder()
        presenter.present(sheet, animated: !UIAccessibility.isReduceMotionEnabled && !AppSettings.shared.reduceMotion)
    }

    /// Measures the chips at `width`; returns true when their height changed.
    private func measure(width: CGFloat) -> Bool {
        measuredWidth = width
        let measured = max(24, ceil(hosting?.sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude)).height ?? 32))
        let changed = abs(measured - height) > 0.5
        height = measured
        return changed
    }

    private func contentWidth(_ textView: UITextView) -> CGFloat {
        max(120, textView.bounds.width - textView.textContainerInset.left - textView.textContainerInset.right
            - 2 * textView.textContainer.lineFragmentPadding)
    }

    /// Puts the chips under their line; called from the text view's layout.
    func layout() {
        guard let textView, let anchor, let view = hosting?.view, let layoutManager = textView.textLayoutManager,
              let content = layoutManager.textContentManager,
              let location = content.location(content.documentRange.location, offsetBy: anchor),
              let fragment = layoutManager.textLayoutFragment(for: location), fragment.state == .layoutAvailable else {
            hosting?.view.isHidden = true
            return
        }
        // A new width wraps the chips onto more or fewer lines: measure again and let the styler reserve that room.
        let width = contentWidth(textView)
        if abs(width - measuredWidth) > 0.5, measure(width: width) {
            DispatchQueue.main.async { [weak self] in self?.onHeightChange() }
        }
        let inset = textView.textContainerInset
        let padding = textView.textContainer.lineFragmentPadding
        let frame = fragment.layoutFragmentFrame
        let lineBottom = fragment.textLineFragments.last?.typographicBounds.maxY ?? frame.height
        let top = below ? frame.minY + lineBottom + 6 : frame.minY + (fragment.textLineFragments.first?.typographicBounds.minY ?? 0)
        let target = CGRect(x: inset.left + padding, y: top + inset.top, width: contentWidth(textView), height: height)
        if view.frame != target { view.frame = target }
        view.isHidden = false
    }
}

/// The chips: course and other values outlined, a date as a date, the
/// status in its tone, the tags on the accent.
struct NotePropertyChips: View {
    let properties: [PropertyEntry]
    let onOpenInfo: () -> Void
    let onOpenTag: (String) -> Void

    @Environment(\.inkColors) private var colors

    private func display(_ property: PropertyEntry) -> PropertyEntry {
        guard BaseColumns.day(property.value) != nil, let date = BaseColumns.day(property.value) else { return property }
        var shown = property
        shown.value = date.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted).locale(AppSettings.shared.locale))
        return shown
    }

    var body: some View {
        WordFlow(spacing: Tokens.Spacing.s2, lineSpacing: 6) {
            ForEach(properties) { property in
                if PropertyChip.isTags(property) {
                    ForEach(property.listValues, id: \.self) { tag in
                        InkTapArea { onOpenTag(tag.hasPrefix("#") ? String(tag.dropFirst()) : tag) } label: { TagChip(tag: tag) }
                    }
                } else if property.key.lowercased() == "status" {
                    InkTapArea(action: onOpenInfo) { PropertyChip(property: property) }
                        .accessibilityLabel(Text(k: "Status: \(property.displayValue)"))
                        .accessibilityIdentifier("note.status")
                } else if !property.displayValue.isEmpty {
                    InkTapArea(action: onOpenInfo) { PropertyChip(property: display(property)) }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 4)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Properties"))
        .accessibilityIdentifier("note.properties")
    }
}

private struct LumenPropertyRows: View {
    let properties: [PropertyEntry]
    let edit: (PropertyEntry?) -> Void
    let openTag: (String) -> Void
    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize

    private func symbol(_ property: PropertyEntry) -> String {
        if PropertyChip.isTags(property) { return "tag" }
        if BaseColumns.day(property.value) != nil { return "calendar" }
        return property.key.lowercased() == "status" ? "list.bullet" : "textformat"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(properties) { property in
                let tags = PropertyChip.isTags(property) && !property.listValues.isEmpty
                let layout = typeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
                    : AnyLayout(HStackLayout(spacing: Tokens.Spacing.s3))
                layout {
                    InkTapArea { edit(property) } label: {
                        Label { Text(verbatim: property.key) } icon: { Image(systemName: symbol(property)) }
                            .foregroundStyle(colors.onSurfaceMuted)
                            .frame(width: typeSize.isAccessibilitySize ? nil : 112, alignment: .leading)
                            .frame(minHeight: Tokens.Size.hitTarget, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    if tags {
                        WordFlow(spacing: Tokens.Spacing.s2, lineSpacing: 4) {
                            ForEach(property.listValues, id: \.self) { tag in
                                InkTapArea { openTag(tag.hasPrefix("#") ? String(tag.dropFirst()) : tag) } label: {
                                    TagChip(tag: tag).frame(minHeight: Tokens.Size.hitTarget)
                                }
                            }
                        }
                    } else {
                        InkTapArea { edit(property) } label: {
                            Group {
                                if property.key.lowercased() == "status" {
                                    PropertyChip(property: property)
                                } else {
                                    if let date = BaseColumns.day(property.value) {
                                        Text(date, format: .dateTime.day().month().year())
                                            .foregroundStyle(colors.onSurface)
                                    } else {
                                        Text(verbatim: property.displayValue).foregroundStyle(colors.onSurface)
                                    }
                                }
                            }
                            .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .accessibilityLabel(Text(verbatim: property.key))
                        .accessibilityValue(Text(verbatim: property.displayValue))
                        .accessibilityIdentifier(property.key.lowercased() == "status" ? "note.status" : "note.property.value")
                    }
                }
                Divider()
            }
            InkTapArea { edit(nil) } label: {
                Label("Add property", systemImage: "plus")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(colors.accent)
                    .frame(minHeight: Tokens.Size.hitTarget)
            }
            .accessibilityIdentifier("note.addProperty")
        }
        .font(.subheadline)
        .padding(.horizontal, Tokens.Spacing.s3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(colors.surfaceRaised, in: RoundedRectangle(cornerRadius: Tokens.Radius.l))
        .lumenCardShadow(in: RoundedRectangle(cornerRadius: Tokens.Radius.l))
        .padding(.vertical, Tokens.Spacing.s2)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Properties"))
        .accessibilityIdentifier("note.properties")
    }
}

struct LumenPropertyEditor: View {
    let model: MarkdownEditorModel
    let property: PropertyEntry?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors
    @State private var name = ""
    @State private var value: String

    init(model: MarkdownEditorModel, property: PropertyEntry?) {
        self.model = model
        self.property = property
        _value = State(initialValue: property?.value ?? "")
    }

    static func validName(_ key: String, existing: [PropertyEntry]) -> Bool {
        !key.isEmpty && key.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "-" }
            && !existing.contains { $0.key == key }
    }

    private var key: String { property?.key ?? name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Tokens.Spacing.s4) {
                    if property == nil {
                        InkTextField(Text("Name"), text: $name).textInputAutocapitalization(.never)
                    }
                    InkTextField(Text("Value"), text: $value)
                }
                .padding()
            }
            .background(colors.surface)
            .navigationTitle(property.map { Text(verbatim: $0.key) } ?? Text("Add property"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkButton("Cancel", variant: .quiet) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    InkButton("Save", variant: .quiet) {
                        model.setProperty(key, yamlValue: NoteProperties.yaml(value))
                        dismiss()
                    }
                    .disabled(property == nil ? !Self.validName(key, existing: model.properties) : value == property?.value)
                    .accessibilityIdentifier("note.property.save")
                }
            }
        }
    }
}
