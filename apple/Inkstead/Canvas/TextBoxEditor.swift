// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit

/// Edits a text box or a table cell in place (PAG-15, PAG-16). A TextKit 2
/// text view over the object, so Scribble works; every change goes to the core
/// as a range edit, which merges per character with other devices (Q-PAG-5).
final class TextBoxEditorView: UITextView, UITextViewDelegate {
    var onEdit: ((NSRange, String) -> Void)?
    var onEnd: (() -> Void)?
    /// "Search the web" from the menu (UI-28): the editor asks first.
    var onSearchWeb: (@MainActor (String) -> Void)?
    /// Table actions from the accessory bar: insertRow, insertCol, deleteRow, deleteCol;
    /// nextCell and previousCell from Tab and Shift-Tab.
    var onTableAction: ((String) -> Void)?
    /// The font menu from the bar (UI-27): the editor shows it and calls `applyFont` with the pick.
    var onFont: (@MainActor () -> Void)?

    private var lastText: String
    private let isCell: Bool

    init(object: InkObject, cell: String?, text: String, rightToLeft: Bool) {
        lastText = text
        isCell = cell != nil
        super.init(frame: .zero, textContainer: nil)
        delegate = self
        // AUD-22: Writing Tools only while AI is on, in text boxes and table cells too.
        followAIWritingTools()
        let style = object.fields["style"] as? [String: Any] ?? [:]
        let size = CGFloat((style["size"] as? NSNumber)?.doubleValue ?? (isCell ? 13 : 14))
        font = TextBoxLayout.font(name: style["font"] as? String ?? "system", size: size)
        textColor = UIColor(cgColor: CanvasRenderer.cgColor(style["color"] as? String ?? "#1A1A1AFF"))
        self.text = text
        isScrollEnabled = false
        backgroundColor = UIColor.white.withAlphaComponent(0.94) // ink-content: the text box being typed sits on white paper, as on the page
        layer.borderColor = UIColor.systemTeal.cgColor // ink-content: the edge of the box being typed on the page, as the canvas marks it
        layer.borderWidth = 1
        let padding = isCell ? 4 : TextBoxLayout.padding(object)
        textContainerInset = UIEdgeInsets(top: padding, left: padding, bottom: padding, right: padding)
        textContainer.lineFragmentPadding = 0
        let direction = style["dir"] as? String ?? "auto"
        // `auto` follows the text's first strong letter, as the rendered box
        // does; an empty box follows the app's language.
        let autoRightToLeft = text.isEmpty ? rightToLeft : MarkdownStyler.startsRightToLeft(text)
        if direction == "rtl" || (direction == "auto" && autoRightToLeft) {
            textAlignment = .right
            semanticContentAttribute = .forceRightToLeft
        } else if direction == "ltr" || !text.isEmpty {
            textAlignment = .left
            semanticContentAttribute = .forceLeftToRight
        } else {
            textAlignment = .natural
        }
        autocorrectionType = .default
        accessibilityIdentifier = "canvas.textEditor"
        inputAccessoryView = makeAccessory()
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    // MARK: Editing

    func textViewDidChange(_ textView: UITextView) {
        let next = textView.text ?? ""
        let (range, replacement) = TextEditDiff.diff(lastText, next)
        lastText = next
        if range.length > 0 || !replacement.isEmpty {
            onEdit?(range, replacement)
        }
        grow()
    }

    /// Shows the box in the font just picked (UI-27); the page's style was changed by the editor.
    func applyFont(_ name: String) {
        let size = font?.pointSize ?? (isCell ? 13 : 14)
        font = TextBoxLayout.font(name: name, size: size)
    }

    func textViewDidEndEditing(_ textView: UITextView) {
        onEnd?()
    }

    /// The system's menu keeps Look Up and Translate (with Replace, the text is the person's own); its web search is
    /// ours, which asks first (UI-28).
    func textView(_ textView: UITextView, editMenuForTextIn range: NSRange, suggestedActions: [UIMenuElement]) -> UIMenu? {
        guard let onSearchWeb else { return nil }
        let selected = ((textView.text ?? "") as NSString).substring(with: range)
        return SelectionEditMenu.menu(suggestedActions, selected: selected, onSearchWeb: onSearchWeb)
    }

    /// Text boxes grow with their content (PAG-15: `h` below zero).
    private func grow() {
        let fitting = sizeThatFits(CGSize(width: bounds.width, height: .greatestFiniteMagnitude))
        let height = max(fitting.height, 28)
        if abs(height - frame.height) > 0.5 {
            frame.size.height = height
        }
    }

    override func didMoveToSuperview() {
        super.didMoveToSuperview()
        if superview != nil { grow() }
    }

    /// The bar is made again once the box is in a window: only then is the room beside the keyboard known (the
    /// Duo's cover keeps a column at its trailing edge for the system).
    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil else { return }
        inputAccessoryView = makeAccessory()
        if isFirstResponder { reloadInputViews() }
    }

    // MARK: Keyboard

    /// In a table cell, Tab and Shift-Tab move between cells instead of typing a tab.
    override var keyCommands: [UIKeyCommand]? {
        guard isCell else { return super.keyCommands }
        let next = UIKeyCommand(input: "\t", modifierFlags: [], action: #selector(nextCell))
        let previous = UIKeyCommand(input: "\t", modifierFlags: .shift, action: #selector(previousCell))
        next.wantsPriorityOverSystemBehavior = true
        previous.wantsPriorityOverSystemBehavior = true
        return [next, previous] + (super.keyCommands ?? [])
    }

    @objc private func nextCell() { onTableAction?("nextCell") }

    @objc private func previousCell() { onTableAction?("previousCell") }

    // MARK: Formatting bar

    private func makeAccessory() -> UIView {
        let bar = UIToolbar(frame: CGRect(x: 0, y: 0, width: 320, height: 44))
        typealias Action = (symbol: String, label: String, run: () -> Void)
        let actions: [Action]
        if isCell {
            actions = [
                ("text.insert", CanvasL10n.tr("Row below"), { [weak self] in self?.onTableAction?("insertRow") }),
                ("rectangle.split.3x1", CanvasL10n.tr("Column after"), { [weak self] in self?.onTableAction?("insertCol") }),
                ("arrow.up.square", CanvasL10n.tr("Move row up"), { [weak self] in self?.onTableAction?("moveRowUp") }),
                ("arrow.down.square", CanvasL10n.tr("Move row down"), { [weak self] in self?.onTableAction?("moveRowDown") }),
                ("minus.square", CanvasL10n.tr("Delete row"), { [weak self] in self?.onTableAction?("deleteRow") }),
                ("minus.rectangle", CanvasL10n.tr("Delete column"), { [weak self] in self?.onTableAction?("deleteCol") }),
            ]
        } else {
            actions = [
                ("textformat", L10n.tr("Font"), { [weak self] in self?.onFont?() }),
                ("textformat.size", CanvasL10n.tr("Heading"), { [weak self] in self?.format(.heading) }),
                ("bold", CanvasL10n.tr("Bold"), { [weak self] in self?.format(.bold) }),
                ("italic", CanvasL10n.tr("Italic"), { [weak self] in self?.format(.italic) }),
                ("highlighter", CanvasL10n.tr("Highlight"), { [weak self] in self?.format(.highlight) }),
                ("list.bullet", CanvasL10n.tr("Bulleted list"), { [weak self] in self?.format(.bullet) }),
                ("checklist", CanvasL10n.tr("Checklist"), { [weak self] in self?.format(.task) }),
            ]
        }
        func item(_ action: Action) -> UIBarButtonItem {
            let button = UIBarButtonItem(image: UIImage(systemName: action.symbol), primaryAction: UIAction { _ in action.run() })
            button.accessibilityLabel = action.label
            return button
        }
        // A compact bar (an iPhone, the Duo's cover, a narrow split) holds three buttons, More and Done: the other
        // buttons go under More, so Done is always whole on screen at every text size (HIG Toolbars: a compact
        // toolbar keeps a few items and puts the rest in a menu). With Font added (UI-27) the seven buttons and Done
        // ran past a 402 pt iPhone (Done ended at x 420, b15). Also where the bar has under 400 pt (the Duo's cover:
        // 342 pt beside its system column, run 4), or iOS puts the last buttons and Done under its own overflow.
        let usable = window.map { $0.bounds.width - $0.safeAreaInsets.left - $0.safeAreaInsets.right } ?? .infinity
        let crowded = traitCollection.horizontalSizeClass == .compact || usable < 400
            || (traitCollection.preferredContentSizeCategory.isAccessibilityCategory && usable < 600)
        var items: [UIBarButtonItem]
        if crowded {
            items = actions.prefix(3).map(item)
            let rest = actions.dropFirst(3).map { action in
                UIAction(title: action.label, image: UIImage(systemName: action.symbol)) { _ in action.run() }
            }
            let more = UIBarButtonItem(image: UIImage(systemName: "ellipsis.circle"), menu: UIMenu(children: rest))
            more.accessibilityLabel = CanvasL10n.tr("More")
            items.append(more)
        } else {
            items = actions.map(item)
        }
        items.append(UIBarButtonItem(systemItem: .flexibleSpace))
        let done = UIBarButtonItem(title: CanvasL10n.tr("Done"), primaryAction: UIAction { [weak self] _ in
            _ = self?.resignFirstResponder()
        })
        done.style = .done
        items.append(done)
        bar.items = items
        return bar
    }

    /// Applies a Markdown formatting edit, the same as in notes (MD-03).
    private func format(_ action: MarkdownFormatting.Action) {
        let current = text ?? ""
        let edit = MarkdownFormatting.edit(action, text: current, selection: selectedRange)
        let next = (current as NSString).replacingCharacters(in: edit.range, with: edit.replacement)
        text = next
        lastText = next
        selectedRange = edit.selection
        onEdit?(edit.range, edit.replacement)
        grow()
    }
}

/// The smallest UTF-16 range edit that turns one text into another.
enum TextEditDiff {
    static func diff(_ old: String, _ new: String) -> (NSRange, String) {
        let a = Array(old.utf16)
        let b = Array(new.utf16)
        var start = 0
        while start < a.count, start < b.count, a[start] == b[start] { start += 1 }
        var endA = a.count
        var endB = b.count
        while endA > start, endB > start, a[endA - 1] == b[endB - 1] {
            endA -= 1
            endB -= 1
        }
        // Keep surrogate pairs whole.
        if start > 0, start < a.count, UTF16.isTrailSurrogate(a[start]) {
            start -= 1
        }
        if endA < a.count, endA > start, UTF16.isTrailSurrogate(a[endA]) {
            endA += 1
            endB += 1
        }
        let replacement = String(decoding: b[start..<endB], as: UTF16.self)
        return (NSRange(location: start, length: endA - start), replacement)
    }
}
