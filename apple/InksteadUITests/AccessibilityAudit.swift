// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

/// The system accessibility audit (`performAccessibilityAudit`) as the UI tests run it
/// (AccessibilityUITests, EditorAccessibilityAuditUITests): every issue is collected instead of
/// stopping at the first, so one run shows the whole list, and what the app doesn't own or
/// design/accessibility.md allows is left out.
enum AccessibilityAudit {
    /// Everything but the text size checks, which belong to the largest size.
    static let defaultSize: XCUIAccessibilityAuditType =
        XCUIAccessibilityAuditType.all.subtracting([.dynamicType, .textClipped])

    /// The text size checks, for the largest size.
    static let textSize: XCUIAccessibilityAuditType = [.dynamicType, .textClipped]

    /// Audits what is on screen now and returns one line per issue, each starting with `[screen]`.
    /// `allowedTruncation`: titles of bars that don't grow, read from the screen before the audit; they
    /// end in "…" and VoiceOver reads them whole.
    @MainActor
    static func run(
        _ app: XCUIApplication, _ screen: String, types: XCUIAccessibilityAuditType = defaultSize,
        allowedTruncation: Set<String> = [], detectingTextOutsideElements: Bool = true,
        describingElementsOffScreen: Bool = true
    ) -> [String] {
        var found: [String] = []
        let areas = visibleAreas(app)
        do {
            try app.performAccessibilityAudit(for: types) { issue in
                // Read the element once: a second read can come back empty.
                let element = issue.element.map { (type: $0.elementType, id: $0.identifier, label: $0.label, frame: $0.frame) }
                if ignored(issue.auditType, element.map { (type: $0.type, id: $0.id, label: $0.label) }, allowedTruncation) { return true }
                if !detectingTextOutsideElements, issue.auditType == .elementDetection, element == nil { return true }
                if !describingElementsOffScreen, issue.auditType == .sufficientElementDescription, element == nil { return true }
                // Contrast is measured on what is on screen: text cut off by
                // the edge of a list, or under a bar's scroll edge effect,
                // reads as low contrast. Scrolled into view it passes.
                if issue.auditType == .contrast, let frame = element?.frame, partlyHidden(frame, in: areas) {
                    print("[\(screen)] contrast skipped, not fully in view: '\(element?.label ?? "")' \(frame)")
                    return true
                }
                // Without an element, the long description is all there is to go on.
                let what = element.map { "\($0.type.rawValue) '\($0.id)' '\($0.label)' \($0.frame)" } ?? issue.detailedDescription
                found.append("[\(screen)] \(issue.auditType): \(issue.compactDescription) — \(what)")
                return true
            }
        } catch {
            found.append("[\(screen)] audit failed: \(error)")
        }
        return found
    }

    /// The part of each list and scroll view that no bar covers.
    @MainActor
    private static func visibleAreas(_ app: XCUIApplication) -> [CGRect] {
        let bars = app.navigationBars.allElementsBoundByIndex.map(\.frame)
        let lists = app.collectionViews.allElementsBoundByIndex + app.scrollViews.allElementsBoundByIndex
        return lists.map(\.frame).map { list in
            guard let bar = bars.filter({ $0.intersects(list) }).map(\.maxY).max(), bar > list.minY else { return list }
            // The scroll edge effect reaches a little below the bar.
            let top = bar + 16
            return CGRect(x: list.minX, y: top, width: list.width, height: max(0, list.maxY - top))
        }
    }

    /// Text in a list or scroll view but not wholly in its visible part.
    private static func partlyHidden(_ frame: CGRect, in areas: [CGRect]) -> Bool {
        let center = CGPoint(x: frame.midX, y: frame.midY)
        // The innermost list the text sits in, if any.
        guard let list = areas.filter({ $0.insetBy(dx: 0, dy: -200).contains(center) && $0.minX <= frame.minX && $0.maxX >= frame.maxX })
            .min(by: { $0.width * $0.height < $1.width * $1.height }) else { return false }
        return !list.contains(frame)
    }

    /// System parts the app doesn't own (the status bar, the keyboard), and what
    /// design/accessibility.md allows: titles in bars that don't grow end in "…" (VoiceOver reads them
    /// whole), and the wordmark in the navigation bar stops growing at the first accessibility size.
    private static func ignored(
        _ type: XCUIAccessibilityAuditType, _ element: (type: XCUIElement.ElementType, id: String, label: String)?,
        _ allowedTruncation: Set<String>
    ) -> Bool {
        guard let element else { return false }
        if type == .textClipped, allowedTruncation.contains(element.label) { return true }
        if type == .dynamicType, element.label == "Inkstead" { return true }
        // The kind on a sample tile's cover grows, but not all the way.
        if type == .dynamicType, element.label == "Sample" { return true }
        return element.id.hasPrefix("UIStatusBar") || element.type == .key || element.type == .keyboard
    }
}
