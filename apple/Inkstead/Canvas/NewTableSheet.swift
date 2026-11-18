// SPDX-License-Identifier: GPL-3.0-or-later

import InkDesign
import SwiftUI

/// Insert › Table (PAG-16, Table T1): pick a grid of up to 20 rows and 10 columns; the table goes
/// at `at` (where a finger rested for the long press menu) or in the middle of the view.
/// Provisional InkDesign controls, pending #308.
struct NewTableSheet: View {
    let model: NotebookEditorModel
    let at: CGPoint?

    @State private var rows = 3
    @State private var columns = 3
    @Environment(\.dismiss) private var dismiss

    private func numbers(_ range: ClosedRange<Int>) -> [InkOption<Int>] {
        range.map { InkOption($0, $0.formatted(.number.locale(AppSettings.shared.locale))) }
    }

    var body: some View {
        NavigationStack {
            Form {
                InkPicker(CanvasL10n.tr("Rows"), options: numbers(1...20), selection: $rows)
                    .accessibilityIdentifier("newTable.rows")
                InkPicker(CanvasL10n.tr("Columns"), options: numbers(1...10), selection: $columns)
                    .accessibilityIdentifier("newTable.columns")
            }
            .navigationTitle(CanvasL10n.tr("New table"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkButton(CanvasL10n.tr("Cancel"), variant: .quiet) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    InkButton(CanvasL10n.tr("Insert"), variant: .quiet) {
                        model.addTable(rows: rows, columns: columns, at: at)
                        dismiss()
                    }
                    .accessibilityIdentifier("newTable.insert")
                }
            }
        }
    }
}
