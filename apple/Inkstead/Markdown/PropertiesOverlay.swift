// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

// The note's properties as a line of chips above its title in live view
// (flow 3, Writing A1; Ali's M1), instead of the YAML. The front matter stays
// in the text: the styler folds it away and leaves room where it was, and this
// host puts the chips there. With the cursor in the front matter its YAML
// shows again (Advanced only). A chip opens Note info and a tag its notes;
// the status changes in Note info or a base, not with a tap here.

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
        let key = properties.map { "\($0.key)=\($0.value)" }.joined(separator: "\n") + "|\(dark)|\(rightToLeft)"
        if key != self.key || hosting == nil {
            self.key = key
            let root = AnyView(
                NotePropertyChips(properties: properties, onOpenInfo: { [weak self] in self?.onOpenInfo() },
                                  onOpenTag: { [weak self] tag in self?.onOpenTag(tag) })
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
