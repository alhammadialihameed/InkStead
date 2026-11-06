// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

// The note's properties as a line of chips under its title in live view
// (flow 3, Writing A1), instead of the YAML. The front matter stays in the
// text: the styler folds it away and leaves room under the title (or, in a
// note without a `# ` title, where the front matter was), and this host puts
// the chips there. With the cursor in the front matter its YAML shows again.

@MainActor
final class PropertiesOverlayHost {
    weak var textView: UITextView?
    var onOpenInfo: () -> Void = {}
    var onCycleStatus: () -> Void = {}
    /// The room the chips take, measured for the current width and text size.
    private(set) var height: CGFloat = 32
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
                                  onCycleStatus: { [weak self] in self?.onCycleStatus() })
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
        let width = contentWidth(textView)
        let measured = ceil(hosting?.sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude)).height ?? 32)
        let changed = abs(measured - height) > 0.5
        height = max(24, measured)
        textView.setNeedsLayout()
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
/// status in its tone (a tap moves it on), the tags on the accent.
struct NotePropertyChips: View {
    let properties: [PropertyEntry]
    let onOpenInfo: () -> Void
    let onCycleStatus: () -> Void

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
                        Button(action: onOpenInfo) { TagChip(tag: tag) }
                            .buttonStyle(.plain)
                    }
                } else if property.key.lowercased() == "status" {
                    Button(action: onCycleStatus) { PropertyChip(property: property) }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text(k: "Status \(property.displayValue), tap to change"))
                        .accessibilityIdentifier("note.status")
                } else if !property.displayValue.isEmpty {
                    Button(action: onOpenInfo) { PropertyChip(property: display(property)) }
                        .buttonStyle(.plain)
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
