// SPDX-License-Identifier: GPL-3.0-or-later

import PDFKit
import SwiftUI

/// More › Document info (flow 4, `pdf-info`): the file's facts in words. Title and author from the PDF, the file and
/// its size, the pages (with the inserted ones), the notes file, the folder and when it was imported. A row whose
/// value isn't known is left out.
struct PDFInfoSheet: View {
    let model: PDFReaderModel

    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors

    /// A fact of the file; the Lumen inspector's Info tab shows the same rows.
    struct Row: Identifiable {
        let id: String
        let label: LocalizedStringKey
        let value: String
    }

    var rows: [Row] {
        var rows: [Row] = []
        let attributes = model.pdf.documentAttributes ?? [:]
        let title = (attributes[PDFDocumentAttribute.titleAttribute] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        rows.append(Row(id: "title", label: "Title", value: title.flatMap { $0.isEmpty ? nil : $0 } ?? model.title))
        if let author = (attributes[PDFDocumentAttribute.authorAttribute] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
           !author.isEmpty {
            rows.append(Row(id: "author", label: "Author", value: author))
        }
        let entry = try? model.library.item(model.path)
        let fileName = LibraryPath.lastComponent(model.path)
        if let size = fileSize(entry), size > 0 {
            rows.append(Row(id: "file", label: "File", value: fileName + " · " + ByteCountFormatter.string(fromByteCount: size, countStyle: .file)))
        } else {
            rows.append(Row(id: "file", label: "File", value: fileName))
        }
        let inserted = model.readingOrder.filter(\.isInserted).count
        let pages = inserted > 0
            ? L10n.tr("\(model.pageCount) · \(inserted) inserted")
            : L10n.number(model.pageCount)
        rows.append(Row(id: "pages", label: "Pages", value: pages))
        if (try? model.library.item(model.path + ".md")) != nil {
            rows.append(Row(id: "notes", label: "Notes", value: fileName + ".md · " + L10n.number(model.highlights.count)))
        }
        let parent = LibraryPath.parent(model.path)
        rows.append(Row(id: "folder", label: "Folder", value: parent.isEmpty ? L10n.tr("Library") : LibraryPath.lastComponent(parent)))
        if let created = entry?.createdMs, created > 0 {
            let date = Date(timeIntervalSince1970: TimeInterval(created) / 1000)
            rows.append(Row(id: "imported", label: "Imported", value: date.formatted(date: .abbreviated, time: .omitted)))
        }
        return rows
    }

    private func fileSize(_ entry: LibraryEntry?) -> Int64? {
        if let size = entry?.size, size > 0 { return Int64(size) }
        guard let url = model.library.fileURL(for: model.path),
              let size = (try? FileManager.default.attributesOfItem(atPath: url.path(percentEncoded: false)))?[.size] as? NSNumber
        else { return nil }
        return size.int64Value
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(rows) { row in
                    LabeledContent {
                        Text(verbatim: row.value)
                            .foregroundStyle(colors.onSurface)
                            .multilineTextAlignment(.trailing)
                    } label: {
                        Text(row.label)
                            .foregroundStyle(colors.onSurfaceMuted)
                    }
                    .accessibilityIdentifier("pdf.info.\(row.id)")
                }
            }
            .scrollContentBackground(.hidden)
            .background(colors.surface)
            .navigationTitle(Text("Document info"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    InkBarButton("Done") { dismiss() }
                        .accessibilityIdentifier("pdf.info.done")
                }
            }
        }
        .presentationDetents([.medium, .large])
        .accessibilityIdentifier("pdf.info")
    }
}
