// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit

/// Decodes only the cell-storage escapes that the core's `markdown_cell_patch` emits (`\\`, `\|`, `&#10;`, `&#92;`),
/// leaving all Markdown parsing and patching to the core.
enum LumenTableCellCodec {
    static func decode(_ raw: String) -> String {
        guard raw.contains("\\") || raw.contains("&#") else { return raw }
        var out = ""
        out.reserveCapacity(raw.count)
        var i = raw.startIndex
        while i < raw.endIndex {
            let ch = raw[i]
            if ch == "\\" {
                let next = raw.index(after: i)
                if next < raw.endIndex, raw[next] == "\\" || raw[next] == "|" {
                    out.append(raw[next])
                    i = raw.index(after: next)
                    continue
                }
            } else if ch == "&" {
                let tail = raw[i...]
                if tail.hasPrefix("&#10;") {
                    out.append("\n")
                    i = raw.index(i, offsetBy: 5)
                    continue
                }
                if tail.hasPrefix("&#92;") {
                    out.append("\\")
                    i = raw.index(i, offsetBy: 5)
                    continue
                }
            }
            out.append(ch)
            i = raw.index(after: i)
        }
        return out
    }

    static func looksNumeric(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        var digits = 0
        for scalar in trimmed.unicodeScalars {
            if CharacterSet.decimalDigits.contains(scalar) {
                digits += 1
            } else if ".,+-−%€$£¥: /×·()~≈≤≥<>".unicodeScalars.contains(scalar) {
                continue
            } else {
                return false
            }
        }
        return digits > 0
    }
}

/// One editable cell inside `LiveTableOverlayView`, supporting Tab and Shift-Tab navigation between cells.
@MainActor
final class LumenTableCellEditor: UITextView {
    var row = 0
    var col = 0
    var onTab: ((Bool) -> Void)?
    var onEditSource: (() -> Void)?
    private(set) var insertingNewline = false

    override var keyCommands: [UIKeyCommand]? {
        let next = UIKeyCommand(input: "\t", modifierFlags: [], action: #selector(handleTab))
        next.wantsPriorityOverSystemBehavior = true
        let prev = UIKeyCommand(input: "\t", modifierFlags: .shift, action: #selector(handleShiftTab))
        prev.wantsPriorityOverSystemBehavior = true
        let shiftReturn = UIKeyCommand(input: "\r", modifierFlags: .shift, action: #selector(handleLineBreak))
        shiftReturn.wantsPriorityOverSystemBehavior = true
        let optionReturn = UIKeyCommand(input: "\r", modifierFlags: .alternate, action: #selector(handleLineBreak))
        optionReturn.wantsPriorityOverSystemBehavior = true
        return [next, prev, shiftReturn, optionReturn] + (super.keyCommands ?? [])
    }

    @objc private func handleTab() { onTab?(false) }
    @objc private func handleShiftTab() { onTab?(true) }

    @objc private func handleLineBreak() {
        insertingNewline = true
        insertText("\n")
        insertingNewline = false
    }

    override func editMenu(for textRange: UITextRange, suggestedActions: [UIMenuElement]) -> UIMenu? {
        let source = UIAction(title: KL.tr("Edit source"),
                              image: UIImage(systemName: "chevron.left.forwardslash.chevron.right")) { [weak self] _ in
            self?.onEditSource?()
        }
        return UIMenu(children: suggestedActions + [UIMenu(options: .displayInline, children: [source])])
    }
}

/// Live Markdown table card (board `markdown.js` `.md-tbl`): rounded card with a tinted header row, hairline row
/// dividers, core-decided column alignment and in-place cell editing patched through `KnowledgeCore.markdownCellPatch`.
@MainActor
final class LiveTableOverlayView: BlockOverlayView, UITextViewDelegate {
    private let scroll = UIScrollView()
    private let grid = UIView()
    private var rowBackgrounds: [UIView] = []
    private var rowDividers: [UIView] = []
    private var cells: [[LumenTableCellEditor]] = []
    private var lastApplied: [[String]] = []
    private var table: MarkdownTable?
    private var theme = MarkdownTheme(colors: Tokens.light)
    private var rightToLeft = false
    private var focusedCell: (row: Int, col: Int)?
    private var isUpdatingCells = false
    private var cachedWidth: CGFloat = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        layer.cornerRadius = 14
        clipsToBounds = true
        scroll.showsHorizontalScrollIndicator = true
        scroll.showsVerticalScrollIndicator = false
        scroll.alwaysBounceHorizontal = false
        scroll.alwaysBounceVertical = false
        scroll.backgroundColor = .clear
        addSubview(scroll)
        grid.backgroundColor = .clear
        scroll.addSubview(grid)
        accessibilityContainerType = .semanticGroup
        accessibilityLabel = KL.tr("Table")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func configure(block: MarkdownBlock, source: String, context: BlockOverlayContext) {
        guard let table = block.table, table.safeToDraw, !table.rows.isEmpty else { return }
        self.table = table
        self.theme = context.theme
        accessibilityIdentifier = "markdown.table.\(blockIndex)"

        let increasedContrast = UIAccessibility.isDarkerSystemColorsEnabled || DisplaySettings.shared.eink
        backgroundColor = theme.surface
        layer.borderWidth = increasedContrast ? 2 : 0.5
        layer.borderColor = theme.outlineStrong.cgColor

        let note = host?.textView?.text as NSString?
        let rowCount = table.rows.count
        let colCount = table.alignments.count
        rebuildGridIfNeeded(rows: rowCount, cols: colCount)

        var firstText = ""
        for row in table.rows {
            for cell in row.cells {
                let raw = Self.slice(note, cell.range)
                if !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    firstText = raw
                    break
                }
            }
            if !firstText.isEmpty { break }
        }
        rightToLeft = MarkdownStyler.startsRightToLeft(firstText)
        let headerLabels = (0..<colCount).map { col -> String in
            guard col < table.rows[0].cells.count else { return String(format: KL.tr("Column %lld"), col + 1) }
            let text = LumenTableCellCodec.decode(Self.slice(note, table.rows[0].cells[col].range))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return text.isEmpty ? String(format: KL.tr("Column %lld"), col + 1) : text
        }

        isUpdatingCells = true
        defer { isUpdatingCells = false }

        for r in 0..<rowCount {
            let row = table.rows[r]
            rowBackgrounds[r].backgroundColor = row.header ? theme.sunken : theme.surface
            rowDividers[r].backgroundColor = theme.outline
            rowDividers[r].isHidden = r == 0
            for c in 0..<colCount {
                let editor = cells[r][c]
                editor.row = r
                editor.col = c
                editor.accessibilityIdentifier = "markdown.table.cell.\(r).\(c)"
                editor.accessibilityLabel = row.header
                    ? headerLabels[c]
                    : "\(headerLabels[c]), \(r)"
                editor.accessibilityCustomActions = [
                    UIAccessibilityCustomAction(name: KL.tr("Edit source")) { [weak self] _ in
                        self?.activate()
                        return true
                    }
                ]
                let cellRange = c < row.cells.count ? row.cells[c].range : NSRange(location: row.start, length: 0)
                let decoded = LumenTableCellCodec.decode(Self.slice(note, cellRange))
                let alignment = c < table.alignments.count ? table.alignments[c] : .unspecified
                let numeric = !row.header && (alignment == .right || LumenTableCellCodec.looksNumeric(decoded))
                editor.font = Self.cellFont(header: row.header, numeric: numeric, scale: theme.scale)
                editor.textColor = row.header ? theme.muted : (numeric && alignment == .right ? theme.muted : theme.text)
                editor.tintColor = theme.accent
                editor.textAlignment = Self.textAlignment(for: alignment)
                editor.textContainerInset = UIEdgeInsets(top: row.header ? 9 : 10, left: 14, bottom: row.header ? 9 : 10, right: 14)

                // Keep the caret and composition intact when our own patch echoes back, while immediately reflecting
                // external changes such as Undo, Redo or another device's edit.
                let isFocused = editor.isFirstResponder
                let echoedOwnEdit = isFocused && lastApplied[r][c] == decoded
                if !echoedOwnEdit, editor.text != decoded {
                    editor.text = decoded
                }
                lastApplied[r][c] = decoded
                styleCellFocus(editor, focused: focusedCell?.row == r && focusedCell?.col == c, header: row.header)
            }
        }
        setNeedsLayout()
    }

    private func rebuildGridIfNeeded(rows: Int, cols: Int) {
        if cells.count == rows, cells.first?.count == cols { return }
        rowBackgrounds.forEach { $0.removeFromSuperview() }
        rowDividers.forEach { $0.removeFromSuperview() }
        cells.flatMap { $0 }.forEach { $0.removeFromSuperview() }
        rowBackgrounds = []
        rowDividers = []
        cells = []
        lastApplied = []
        focusedCell = nil

        for r in 0..<rows {
            let bg = UIView()
            grid.addSubview(bg)
            rowBackgrounds.append(bg)

            let divider = UIView()
            grid.addSubview(divider)
            rowDividers.append(divider)

            var rowEditors: [LumenTableCellEditor] = []
            var rowApplied: [String] = []
            for c in 0..<cols {
                let editor = LumenTableCellEditor()
                editor.row = r
                editor.col = c
                editor.isScrollEnabled = false
                editor.backgroundColor = .clear
                editor.delegate = self
                editor.textContainer.lineFragmentPadding = 0
                editor.smartQuotesType = .no
                editor.smartDashesType = .no
                editor.autocorrectionType = .default
                editor.adjustsFontForContentSizeCategory = false
                editor.layer.cornerRadius = 6
                editor.followAIWritingTools()
                editor.onTab = { [weak self] backwards in self?.moveFocus(fromRow: r, col: c, backwards: backwards) }
                editor.onEditSource = { [weak self] in self?.activate() }
                grid.addSubview(editor)
                rowEditors.append(editor)
                rowApplied.append("")
            }
            cells.append(rowEditors)
            lastApplied.append(rowApplied)
        }
    }

    private func styleCellFocus(_ editor: LumenTableCellEditor, focused: Bool, header: Bool) {
        if focused {
            editor.backgroundColor = theme.accentContainer.withAlphaComponent(0.28)
            editor.layer.borderWidth = 1.5
            editor.layer.borderColor = theme.accent.cgColor
        } else {
            editor.backgroundColor = .clear
            editor.layer.borderWidth = 0
            editor.layer.borderColor = nil
        }
    }

    private func columnWidths(for availableWidth: CGFloat) -> (widths: [CGFloat], total: CGFloat) {
        let cols = cells.first?.count ?? 0
        guard cols > 0 else { return ([], availableWidth) }
        let minCol: CGFloat = max(84, 84 * min(theme.scale, 1.4))
        let maxNatural: CGFloat = max(240, availableWidth * 0.65)
        var natural = [CGFloat](repeating: minCol, count: cols)
        for row in cells {
            for (c, editor) in row.enumerated() where c < cols {
                let fit = editor.sizeThatFits(CGSize(width: maxNatural, height: .greatestFiniteMagnitude)).width
                natural[c] = max(natural[c], min(ceil(fit) + 4, maxNatural))
            }
        }
        let sum = natural.reduce(0, +)
        if sum <= availableWidth, sum > 0 {
            let extra = availableWidth - sum
            let scaled = natural.map { $0 + extra * ($0 / sum) }
            return (scaled, availableWidth)
        }
        return (natural, max(availableWidth, sum))
    }

    private func rowHeights(columnWidths: [CGFloat]) -> [CGFloat] {
        guard let table else { return [] }
        let minHeight = Tokens.Size.hitTarget
        return cells.enumerated().map { (r, row) in
            let header = r < table.rows.count && table.rows[r].header
            var height: CGFloat = header ? max(40, minHeight) : minHeight
            for (c, editor) in row.enumerated() where c < columnWidths.count {
                let fit = editor.sizeThatFits(CGSize(width: columnWidths[c], height: .greatestFiniteMagnitude)).height
                height = max(height, ceil(fit))
            }
            return height
        }
    }

    override func desiredHeight(width: CGFloat) -> CGFloat {
        let usable = max(120, width)
        let (widths, _) = columnWidths(for: usable)
        let heights = rowHeights(columnWidths: widths)
        return max(Tokens.Size.hitTarget, heights.reduce(0, +))
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0 else { return }
        let (widths, totalWidth) = columnWidths(for: bounds.width)
        let heights = rowHeights(columnWidths: widths)
        let totalHeight = max(bounds.height, heights.reduce(0, +))
        scroll.frame = bounds
        scroll.contentSize = CGSize(width: totalWidth, height: totalHeight)
        grid.frame = CGRect(x: 0, y: 0, width: totalWidth, height: totalHeight)

        let colOrder = rightToLeft ? Array(widths.indices.reversed()) : Array(widths.indices)
        var y: CGFloat = 0
        for r in cells.indices {
            let h = r < heights.count ? heights[r] : Tokens.Size.hitTarget
            rowBackgrounds[r].frame = CGRect(x: 0, y: y, width: totalWidth, height: h)
            rowDividers[r].frame = CGRect(x: 0, y: y, width: totalWidth, height: 0.5)
            var x: CGFloat = 0
            for c in colOrder {
                let w = widths[c]
                cells[r][c].frame = CGRect(x: x, y: y, width: w, height: h)
                x += w
            }
            y += h
        }
        if abs(cachedWidth - bounds.width) > 0.5 {
            cachedWidth = bounds.width
            heightMayHaveChanged()
        }
    }

    // MARK: - UITextViewDelegate

    func textViewDidBeginEditing(_ textView: UITextView) {
        guard let editor = textView as? LumenTableCellEditor else { return }
        focusedCell = (editor.row, editor.col)
        let header = table.map { editor.row < $0.rows.count && $0.rows[editor.row].header } ?? false
        styleCellFocus(editor, focused: true, header: header)
    }

    func textViewDidEndEditing(_ textView: UITextView) {
        guard let editor = textView as? LumenTableCellEditor else { return }
        if focusedCell?.row == editor.row && focusedCell?.col == editor.col {
            focusedCell = nil
        }
        let header = table.map { editor.row < $0.rows.count && $0.rows[editor.row].header } ?? false
        styleCellFocus(editor, focused: false, header: header)
        // If the final edit could not be patched safely, restore the core's current cell text.
        if let table, editor.row < table.rows.count, editor.col < table.rows[editor.row].cells.count {
            let decoded = LumenTableCellCodec.decode(Self.slice(host?.textView?.text as NSString?, table.rows[editor.row].cells[editor.col].range))
            if editor.text != decoded {
                isUpdatingCells = true
                editor.text = decoded
                lastApplied[editor.row][editor.col] = decoded
                isUpdatingCells = false
                heightMayHaveChanged()
            }
        }
    }

    func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
        guard let editor = textView as? LumenTableCellEditor else { return true }
        if text == "\n", !editor.insertingNewline, textView.markedTextRange == nil {
            moveDown(fromRow: editor.row, col: editor.col)
            return false
        }
        return true
    }

    func textViewDidChange(_ textView: UITextView) {
        guard !isUpdatingCells, textView.markedTextRange == nil,
              let editor = textView as? LumenTableCellEditor,
              let table,
              editor.row < table.rows.count,
              editor.col < table.rows[editor.row].cells.count,
              let snapshot = host?.textView?.text else { return }
        let cell = table.rows[editor.row].cells[editor.col]
        // Outer spaces belong to the pipe padding, so hold trailing spaces locally while typing a word boundary.
        let value = (editor.text ?? "").trimmingCharacters(in: CharacterSet(charactersIn: " \t"))
        if value == lastApplied[editor.row][editor.col] {
            setNeedsLayout()
            heightMayHaveChanged()
            return
        }
        guard let edit = KnowledgeCore.markdownCellPatch(snapshot, start: cell.start, end: cell.end, value: value) else {
            return
        }
        lastApplied[editor.row][editor.col] = value
        host?.delegate?.overlayReplace(range: edit.range, with: edit.text)
        setNeedsLayout()
        heightMayHaveChanged()
    }

    // MARK: - Cell navigation

    private func moveFocus(fromRow row: Int, col: Int, backwards: Bool) {
        guard !cells.isEmpty, let colCount = cells.first?.count, colCount > 0 else { return }
        let total = cells.count * colCount
        let linear = row * colCount + col + (backwards ? -1 : 1)
        guard linear >= 0, linear < total else {
            cells[row][col].resignFirstResponder()
            return
        }
        let target = cells[linear / colCount][linear % colCount]
        target.becomeFirstResponder()
        scroll.scrollRectToVisible(target.frame.insetBy(dx: -16, dy: 0), animated: true)
    }

    private func moveDown(fromRow row: Int, col: Int) {
        if row + 1 < cells.count, col < cells[row + 1].count {
            let target = cells[row + 1][col]
            target.becomeFirstResponder()
            scroll.scrollRectToVisible(target.frame.insetBy(dx: -16, dy: 0), animated: true)
        } else {
            cells[row][col].resignFirstResponder()
        }
    }

    // MARK: - Helpers

    private static func slice(_ note: NSString?, _ range: NSRange) -> String {
        guard let note else { return "" }
        let clamped = NSIntersectionRange(range, NSRange(location: 0, length: note.length))
        guard clamped.location != NSNotFound, clamped.length > 0 else { return "" }
        return note.substring(with: clamped)
    }

    private static func cellFont(header: Bool, numeric: Bool, scale: CGFloat) -> UIFont {
        let size = (header ? 13.0 : 15.0) * scale
        if numeric {
            return UIFont.monospacedDigitSystemFont(ofSize: size, weight: header ? .semibold : .regular)
        }
        return UIFont.systemFont(ofSize: size, weight: header ? .semibold : .regular)
    }

    private static func textAlignment(for alignment: MarkdownTableAlignment) -> NSTextAlignment {
        switch alignment {
        case .left: .left
        case .center: .center
        case .right: .right
        case .unspecified: .natural
        }
    }
}
