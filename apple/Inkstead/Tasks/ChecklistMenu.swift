// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

/// Flow 9, the checklist menu (9:checklist-menu): act on a whole checklist note at once. Uncheck all, Delete checked
/// items, Copy as text. Each is one edit of the note, so one Undo takes it back.
enum ChecklistActions {
    /// The text with every checked item unchecked, through the same toggle a tap uses (its done date goes with it),
    /// without moving items. Nil when nothing is checked.
    static func uncheckAll(_ text: String, syntax: String) -> String? {
        var current = text
        var changed = false
        // One item per round: each toggle can change the line count above the next one.
        for _ in 0..<2000 {
            let lines = current.components(separatedBy: "\n")
            guard let line = lines.firstIndex(where: { TaskLine($0)?.done == true }),
                  let edit = ChecklistEditing.toggle(text: current, line: line, moveChecked: false, today: DayString.today, syntax: syntax)
            else { break }
            current = (current as NSString).replacingCharacters(in: edit.range, with: edit.replacement)
            changed = true
        }
        return changed ? current : nil
    }

    /// The text without its checked items, each with the lines indented under it. Nil when nothing is checked.
    static func deleteChecked(_ text: String) -> String? {
        let lines = text.components(separatedBy: "\n")
        var kept: [String] = []
        var dropIndent: Int?
        for line in lines {
            let indent = line.prefix { $0 == " " || $0 == "\t" }.reduce(0) { $0 + ($1 == "\t" ? 4 : 1) }
            let blank = line.trimmingCharacters(in: .whitespaces).isEmpty
            if let limit = dropIndent, !blank, indent > limit { continue }
            dropIndent = nil
            if let task = TaskLine(line), task.done {
                dropIndent = indent
                continue
            }
            kept.append(line)
        }
        return kept.count == lines.count ? nil : kept.joined(separator: "\n")
    }

    /// The items as plain text, a box before each (☐ open, ☑ checked), indented as in the note.
    static func plainText(_ text: String) -> String {
        text.components(separatedBy: "\n").compactMap { line -> String? in
            guard let task = TaskLine(line) else { return nil }
            return task.indent + (task.done ? "☑ " : "☐ ") + task.text
        }
        .joined(separator: "\n")
    }
}

extension MarkdownEditorModel {
    /// Uncheck all, on the whole note.
    func uncheckAllItems() {
        guard let new = ChecklistActions.uncheckAll(text, syntax: KnowledgeSettings.shared.taskSyntax) else { return }
        replaceWholeText(new)
    }

    /// Delete checked items, on the whole note.
    func deleteCheckedItems() {
        guard let new = ChecklistActions.deleteChecked(text) else { return }
        replaceWholeText(new)
    }

    /// Copy as text: the items to the clipboard, and a "Copied" for VoiceOver.
    func copyChecklistAsText() {
        UIPasteboard.general.string = ChecklistActions.plainText(text)
        AccessibilityNotification.Announcement(KL.tr("Copied")).post()
    }

    private func replaceWholeText(_ new: String) {
        let length = (text as NSString).length
        let caret = NSRange(location: min(selection.location, (new as NSString).length), length: 0)
        apply(MarkdownFormatting.Edit(range: NSRange(location: 0, length: length), replacement: new, selection: caret))
        UISelectionFeedbackGenerator().selectionChanged()
    }
}

/// The checklist's items in the editor's More menu.
struct ChecklistMenuItems: View {
    let model: MarkdownEditorModel

    var body: some View {
        InkMenuItemButton { model.uncheckAllItems() } label: { TLabel("Uncheck all", systemImage: "square") }
            .accessibilityIdentifier("checklist.uncheckAll")
        InkMenuItemButton(role: .destructive) { model.deleteCheckedItems() } label: {
            TLabel("Delete checked items", systemImage: "checkmark.square.fill")
        }
        .accessibilityIdentifier("checklist.deleteChecked")
        InkMenuItemButton { model.copyChecklistAsText() } label: { TLabel("Copy as text", systemImage: "doc.on.doc") }
            .accessibilityIdentifier("checklist.copy")
    }
}
