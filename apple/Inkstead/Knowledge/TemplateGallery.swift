// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

// The new note gallery (flow 3, Templates A1): Blank and the notes of the
// templates folder as cards with a small preview, the categories the
// folder really has (its subfolders, and My templates for the ones at its
// top), and beside the grid the chosen template's Markdown with the fields
// that are filled in when the note is made.

/// One field of a template line: plain text or a `{{…}}` field.
struct TemplateSegment: Equatable {
    var text: String
    var isField: Bool
}

/// A line of a card's small preview.
enum TemplatePreviewLine: Equatable {
    case title(Double)
    case properties(Double)
    case heading(Double)
    case task(Double)
    case block
    case text(Double)
}

enum TemplateGallery {
    /// The chip for templates at the top of the templates folder.
    static let mine = "\u{1}mine"

    /// The variables the core fills in (MD-11); anything else stays as written.
    private static let known: Set<String> = ["title", "date", "time", "folder", "cursor", "clipboard", "uuid"]

    private static let variable = try? NSRegularExpression(pattern: #"(?<!\\)\{\{([^{}\n]+)\}\}"#)

    /// The name a field shows: `{{date:YYYY}}` gives "date", `{{prompt:Course}}` gives "Course".
    static func fieldName(_ inner: String) -> String? {
        let body = inner.trimmingCharacters(in: .whitespaces)
        for prefix in ["prompt:", "select:"] where body.lowercased().hasPrefix(prefix) {
            let question = body.dropFirst(prefix.count).split(separator: "|").first.map(String.init) ?? ""
            let name = question.trimmingCharacters(in: .whitespaces)
            return name.isEmpty ? nil : name
        }
        let head = body.prefix { $0.isLetter }.lowercased()
        return known.contains(head) ? head : nil
    }

    /// A line split into text and fields.
    static func segments(_ line: String) -> [TemplateSegment] {
        guard let regex = variable else { return [TemplateSegment(text: line, isField: false)] }
        let ns = line as NSString
        var out: [TemplateSegment] = []
        var location = 0
        for match in regex.matches(in: line, range: NSRange(location: 0, length: ns.length)) {
            guard let name = fieldName(ns.substring(with: match.range(at: 1))) else { continue }
            if match.range.location > location {
                out.append(TemplateSegment(text: ns.substring(with: NSRange(location: location, length: match.range.location - location)), isField: false))
            }
            out.append(TemplateSegment(text: name, isField: true))
            location = NSMaxRange(match.range)
        }
        if location < ns.length || out.isEmpty {
            out.append(TemplateSegment(text: ns.substring(from: location), isField: false))
        }
        return out
    }

    /// The fields of a template, once each, in the order they come.
    static func fields(in source: String) -> [String] {
        var seen = Set<String>()
        return source.components(separatedBy: "\n").flatMap(segments).filter(\.isField).map(\.text)
            .filter { seen.insert($0.lowercased()).inserted }
    }

    /// A template matches a search by its name or the line its card shows; an empty search matches all.
    static func matches(_ entry: LibraryEntry, query: String, source: String) -> Bool {
        matches(name: entry.name, line: summary(source), query: query)
    }

    static func matches(name: String, line: String, query: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return true }
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        return name.range(of: q, options: options) != nil || line.range(of: q, options: options) != nil
    }

    /// Save this note as a template (flow 3, the owner's kept rows): a copy of the note in the templates folder,
    /// made when missing; a name already there gets the next free one from the core.
    static func saveAsTemplate(_ source: NoteBackend, library: LibraryBackend, folder: String) throws -> LibraryEntry {
        if (try? library.item(folder)) == nil {
            _ = try library.createFolder(in: LibraryPath.parent(folder), name: LibraryPath.lastComponent(folder))
        }
        let entry = try library.createNote(in: folder, title: source.title)
        let copy = try library.openNote(entry.path)
        try copy.setText(source.text())
        try copy.save()
        return entry
    }

    /// The category of a template: its first folder under the templates folder.
    static func category(of path: String, folder: String) -> String? {
        let prefix = folder.isEmpty ? "" : folder + "/"
        guard path.hasPrefix(prefix) else { return nil }
        let parts = path.dropFirst(prefix.count).split(separator: "/")
        return parts.count > 1 ? String(parts[0]) : nil
    }

    /// All, the subfolders that hold templates, then My templates when
    /// there are templates at the top as well. Only "All" when there are
    /// no subfolders: then every template is the person's own.
    static func chips(for paths: [String], folder: String) -> [String] {
        var categories: [String] = []
        var top = false
        for path in paths {
            if let category = category(of: path, folder: folder) {
                if !categories.contains(category) { categories.append(category) }
            } else {
                top = true
            }
        }
        guard !categories.isEmpty else { return [] }
        return categories.sorted { $0.localizedStandardCompare($1) == .orderedAscending } + (top ? [mine] : [])
    }

    static func matches(_ path: String, chip: String?, folder: String) -> Bool {
        guard let chip else { return true }
        let category = category(of: path, folder: folder)
        return chip == mine ? category == nil : category == chip
    }

    /// The card's line: the template's sections ("Goal, Method, Data"), else its first text.
    static func summary(_ source: String) -> String {
        var parts: [String] = []
        var firstText: String?
        var inFront = false
        for (index, raw) in source.components(separatedBy: "\n").enumerated() {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if index == 0, line == "---" { inFront = true; continue }
            if inFront { if line == "---" { inFront = false }; continue }
            if line.hasPrefix("##") {
                parts.append(line.drop { $0 == "#" }.trimmingCharacters(in: .whitespaces))
            } else if let range = line.range(of: #"^>\s*\[![^\]]+\][+-]?\s*"#, options: .regularExpression) {
                let title = line[range.upperBound...].trimmingCharacters(in: .whitespaces)
                if !title.isEmpty { parts.append(title) }
            } else if firstText == nil, !line.isEmpty, !line.hasPrefix("#"), !line.hasPrefix(">"), !line.hasPrefix("|") {
                let plain = segments(line).filter { !$0.isField }.map(\.text).joined()
                    .trimmingCharacters(in: CharacterSet(charactersIn: "-*[] ").union(.whitespaces))
                if !plain.isEmpty { firstText = plain }
            }
        }
        let cleaned = parts.map { segments($0).filter { !$0.isField }.map(\.text).joined().trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        if !cleaned.isEmpty { return cleaned.prefix(4).joined(separator: ", ") }
        return firstText ?? ""
    }

    /// The small schematic drawn on a card, from the template's own lines.
    static func preview(_ source: String) -> [TemplatePreviewLine] {
        var out: [TemplatePreviewLine] = []
        var inFront = false
        var inBlock = false
        func width(_ line: String, _ base: Double) -> Double {
            min(0.95, base + Double(line.count % 7) * 0.05)
        }
        for (index, raw) in source.components(separatedBy: "\n").enumerated() {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if index == 0, line == "---" { inFront = true; continue }
            if inFront {
                if line == "---" { inFront = false; out.append(.properties(0.45)) }
                continue
            }
            if line.isEmpty { inBlock = false; continue }
            let isBlockLine = line.hasPrefix(">") || line.hasPrefix("|") || line.hasPrefix("```") || line.hasPrefix("$$")
            if isBlockLine {
                if !inBlock { out.append(.block) }
                inBlock = true
                continue
            }
            inBlock = false
            if line.hasPrefix("# ") {
                out.append(.title(width(line, 0.55)))
            } else if line.hasPrefix("#") {
                out.append(.heading(width(line, 0.35)))
            } else if line.range(of: #"^[-*+]\s\[[ xX]\]"#, options: .regularExpression) != nil {
                out.append(.task(width(line, 0.5)))
            } else {
                out.append(.text(width(line, 0.6)))
            }
            if out.count >= 8 { break }
        }
        return out
    }
}

// MARK: - The sheet

/// The new note gallery. Replaces the template list wherever a note is
/// made from a template; inserting a template into a note keeps the list.
struct TemplateGallerySheet: View {
    let library: LibraryBackend
    let folder: String
    /// The template chosen when the gallery opens (the folder's default).
    var preselected: String? = nil
    /// The Markdown note that is open now, which the no-match state offers to save as a template; nil when there is
    /// none. Asked again right before it is saved.
    var saveableNote: @MainActor () -> NoteBackend? = { nil }
    let onBlank: () -> Void
    let onPick: (TemplateChoice) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var templates: [LibraryEntry] = []
    @State private var sources: [String: String] = [:]
    @State private var chip: String?
    /// "" for Blank.
    @State private var selected = ""
    @State private var folderDefault: String?
    @State private var asking: [NoteTemplatePrompt] = []
    @State private var answers: [String: String] = [:]
    @State private var failure: String?
    /// The search over the templates' names and lines (flow 3 `md-gallery`).
    @State private var query = ""
    /// The built-in templates not in the templates folder yet, by the path each would be written to.
    @State private var builtIns: [String: BuiltInTemplate] = [:]

    private static let clipboardMarker = "\u{1}clipboard\u{1}"
    private var templatesFolder: String { KnowledgeSettings.shared.templatesFolder }

    var body: some View {
        VStack(spacing: 0) {
            header
            InkSearchField(Text(keptMD: "Search templates"), text: $query, cancelLabel: Text(k: "Cancel"),
                           fieldIdentifier: "template.search")
                .padding(.horizontal, Tokens.Spacing.s6)
                .padding(.bottom, Tokens.Spacing.s3)
            Divider()
            GeometryReader { proxy in
                if proxy.size.width >= 720 && !typeSize.isAccessibilitySize {
                    HStack(spacing: 0) {
                        grid
                        Divider()
                        sidePanel.frame(width: 360)
                    }
                } else {
                    ScrollView {
                        VStack(spacing: 0) {
                            gridContent
                            Divider()
                            sidePanelContent.padding(Tokens.Spacing.s4)
                        }
                    }
                }
            }
            Divider()
            footer
        }
        .background(colors.surfaceRaised)
        .presentationSizing(TemplateGallerySizing())
        .inkAlert(
            Text(k: "This template can't be used"),
            isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } }),
            message: Text(verbatim: failure ?? ""),
            actions: [InkAlertAction(Text(k: "OK"), role: .cancel)]
        )
        .task {
            templates = (try? library.knowledge?.templates()) ?? []
            var read: [String: String] = [:]
            for entry in templates {
                read[entry.path] = (try? library.openNote(entry.path).text()) ?? ""
            }
            loadBuiltIns()
            for (path, template) in builtIns { read[path] = template.text }
            sources = read
            folderDefault = KnowledgeSettings.shared.folderTemplate(folder)
            if let preselected, templates.contains(where: { $0.path == preselected }) {
                selected = preselected
            } else if let folderDefault, templates.contains(where: { $0.path == folderDefault }) {
                selected = folderDefault
            }
        }
    }

    // MARK: Header and footer

    private var folderLine: String {
        folder.isEmpty ? KL.tr("in Library") : KL.tr("in \(folder.replacingOccurrences(of: "/", with: " / "))")
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.s3) {
            Text(k: "New note")
                .font(.reading(.title3, weight: .semibold))
                .foregroundStyle(colors.onSurface)
                .accessibilityAddTraits(.isHeader)
            Text(verbatim: folderLine)
                .font(.footnote)
                .foregroundStyle(colors.onSurfaceMuted)
                .lineLimit(wrappingAtLargeSizes: 1)
            Spacer(minLength: 0)
            InkTapArea { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.body.weight(.medium))
                    .foregroundStyle(colors.onSurface)
                    .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(Text(k: "Close"))
            .accessibilityIdentifier("template.close")
        }
        .padding(.leading, Tokens.Spacing.s6)
        .padding(.trailing, Tokens.Spacing.s4)
        .frame(minHeight: 64)
    }

    /// On for the folder's default; Blank is the default when there is none.
    private var isDefault: Binding<Bool> {
        Binding(
            get: { selected.isEmpty ? folderDefault == nil : folderDefault == selected },
            set: { on in
                let template: String? = on && !selected.isEmpty ? selected : nil
                if !on, !selected.isEmpty, folderDefault != selected { return }
                // A built-in is a file only once used: it can be the default after that.
                if builtIns[selected] != nil { return }
                KnowledgeSettings.shared.setFolderTemplate(folder, template: template)
                folderDefault = KnowledgeSettings.shared.folderTemplate(folder)
            }
        )
    }

    private var footer: some View {
        let buttons = HStack(spacing: Tokens.Spacing.s3) {
            InkButton(variant: .secondary) { dismiss() } label: { Text(k: "Cancel") }
                .accessibilityIdentifier("template.cancel")
            InkButton(variant: .primary, action: use) {
                if asking.isEmpty { Text(k: "Use template") } else { Text(k: "Create note") }
            }
            .accessibilityIdentifier(asking.isEmpty ? "template.use" : "template.continue")
        }
        let toggle = InkToggle(isOn: isDefault, kind: .switch) { Text(k: "Use as the default for this folder").font(.subheadline) }
            .fixedSize()
            .accessibilityIdentifier("template.default")
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: Tokens.Spacing.s3) {
                toggle
                Spacer(minLength: Tokens.Spacing.s3)
                buttons
            }
            VStack(alignment: .trailing, spacing: Tokens.Spacing.s3) {
                toggle.frame(maxWidth: .infinity, alignment: .leading)
                buttons
            }
        }
        .padding(.horizontal, Tokens.Spacing.s6)
        .padding(.vertical, 14)
    }

    // MARK: Grid

    private var grid: some View {
        ScrollView { gridContent }
    }

    private var gridContent: some View {
        let chips = TemplateGallery.chips(for: templates.map(\.path) + builtIns.keys, folder: templatesFolder)
        let shown = templates.filter {
            TemplateGallery.matches($0.path, chip: chip, folder: templatesFolder)
                && TemplateGallery.matches($0, query: query, source: sources[$0.path] ?? "")
        }
        let shownBuiltIns: [(key: String, value: BuiltInTemplate)] = builtIns.filter { item in
            TemplateGallery.matches(item.key, chip: chip, folder: templatesFolder)
                && TemplateGallery.matches(name: item.value.localizedName, line: item.value.localizedLine, query: query)
        }.sorted { lhs, rhs in
            (BuiltInTemplate.all.firstIndex(of: lhs.value) ?? 0) < (BuiltInTemplate.all.firstIndex(of: rhs.value) ?? 0)
        }
        let searching = !query.trimmingCharacters(in: .whitespaces).isEmpty
        return VStack(alignment: .leading, spacing: 18) {
            if !chips.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Tokens.Spacing.s2) {
                        chipButton(nil, title: KL.tr("All"))
                        ForEach(chips, id: \.self) { item in
                            chipButton(item, title: item == TemplateGallery.mine ? KL.tr("My templates") : item)
                        }
                    }
                }
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 240 : 132,
                                                maximum: typeSize.isAccessibilitySize ? 320 : 170), spacing: 16, alignment: .top)], alignment: .leading, spacing: 22) {
                if chip == nil, !searching {
                    card(path: "", name: KL.tr("Blank"), line: KL.tr("Start from nothing"))
                }
                // Flow 3 `md-gallery`: the built-ins first, in the design's order, then the person's own.
                ForEach(shownBuiltIns, id: \.key) { item in
                    card(path: item.key, name: item.value.localizedName, line: item.value.localizedLine)
                }
                ForEach(shown) { entry in
                    card(path: entry.path, name: entry.name, line: TemplateGallery.summary(sources[entry.path] ?? ""))
                }
            }
            if searching, shown.isEmpty, shownBuiltIns.isEmpty {
                noMatch
            } else if templates.isEmpty, builtIns.isEmpty {
                Text(k: "Put notes in the “\(templatesFolder)” folder to use them as templates.")
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
            }
        }
        .padding(.horizontal, Tokens.Spacing.s6)
        .padding(.vertical, 20)
    }

    /// Flow 3 `md-gallery`, no match: what was looked for, where templates live, and the two ways on.
    private var noMatch: some View {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        return VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            Text(verbatim: KeptMarkdownL10n.format("No template called “%@”", trimmed))
                .font(.headline)
                .foregroundStyle(colors.onSurface)
            Text(verbatim: KeptMarkdownL10n.format("Templates are Markdown files in %@. Any note can become one.",
                                                   templatesFolder.replacingOccurrences(of: "/", with: " / ")))
                .font(.subheadline)
                .foregroundStyle(colors.onSurfaceMuted)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: Tokens.Spacing.s3) {
                InkButton(variant: .secondary) {
                    dismiss()
                    onBlank()
                } label: { Text(keptMD: "Start blank") }
                .accessibilityIdentifier("template.startBlank")
                if saveableNote() != nil {
                    InkButton(variant: .secondary, action: saveOpenNote) {
                        Text(keptMD: "Save this note as a template")
                    }
                    .accessibilityIdentifier("template.saveNote")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("template.noMatch")
    }

    private func loadBuiltIns() {
        var map: [String: BuiltInTemplate] = [:]
        for template in BuiltInTemplate.missing(from: templates) { map[template.path(in: templatesFolder)] = template }
        builtIns = map
    }

    /// Copies the open note into the templates folder, then shows it chosen in the gallery.
    private func saveOpenNote() {
        guard let note = saveableNote() else {
            // It went after the button showed.
            failure = L10n.tr("This item is no longer in the library")
            return
        }
        do {
            let entry = try TemplateGallery.saveAsTemplate(note, library: library, folder: templatesFolder)
            templates = (try? library.knowledge?.templates()) ?? templates
            sources[entry.path] = (try? library.openNote(entry.path).text()) ?? ""
            query = ""
            chip = nil
            selected = entry.path
            ToastCenter.post(KeptMarkdownL10n.format("Saved “%@” as a template", entry.name))
        } catch {
            failure = error.userMessage
        }
    }

    private func chipButton(_ item: String?, title: String) -> some View {
        let on = chip == item
        return InkTapArea {
            chip = item
            if let item, !selected.isEmpty, !TemplateGallery.matches(selected, chip: item, folder: templatesFolder) {
                selected = templates.first { TemplateGallery.matches($0.path, chip: item, folder: templatesFolder) }?.path ?? ""
            }
        } label: {
            Text(verbatim: title)
                .font(.footnote.weight(.medium))
                .foregroundStyle(on ? colors.onAccentContainer : colors.onSurface)
                .padding(.horizontal, 9)
                .frame(minHeight: 28)
                .inkSelected(on, in: RoundedRectangle(cornerRadius: 7, style: .continuous), unselectedFill: colors.surfaceRaised)
                .overlay {
                    if !on { RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(colors.outlineStrong, lineWidth: 1) }
                }
        }
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("template.category")
    }

    private func card(path: String, name: String, line: String) -> some View {
        let on = selected == path
        return InkTapArea {
            selected = path
            asking = []
            answers = [:]
        } label: {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous).fill(colors.surfaceRaised)
                    if path.isEmpty {
                        Image(systemName: "plus").font(.title2.weight(.light)).foregroundStyle(colors.onSurfaceMuted)
                    } else {
                        TemplateSketch(lines: TemplateGallery.preview(sources[path] ?? ""))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 16)
                    }
                }
                .frame(height: 144)
                .overlay {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(on ? colors.accent : colors.outlineStrong, lineWidth: on ? 2.5 : 1)
                }
                .shadow(color: .black.opacity(on ? 0.08 : 0), radius: 8, y: 6)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(on ? colors.accent : colors.onSurface)
                        .lineLimit(wrappingAtLargeSizes: 2)
                    if !line.isEmpty {
                        Text(verbatim: line)
                            .font(.caption)
                            .foregroundStyle(colors.onSurfaceMuted)
                            .lineLimit(wrappingAtLargeSizes: 2)
                    }
                }
                .multilineTextAlignment(.leading)
            }
            .contentShape(Rectangle())
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("template.card.\(path.isEmpty ? "Blank" : name)")
    }

    // MARK: Side panel

    private var sidePanel: some View {
        ScrollView { sidePanelContent.padding(.horizontal, 22).padding(.vertical, 20) }
            .background(colors.surface)
    }

    @ViewBuilder
    private var sidePanelContent: some View {
        let source = sources[selected] ?? ""
        let fields = TemplateGallery.fields(in: source)
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            HStack(spacing: Tokens.Spacing.s2) {
                Text(verbatim: selected.isEmpty ? KL.tr("Blank") : (templates.first { $0.path == selected }?.name ?? ""))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                Spacer(minLength: 0)
                if !selected.isEmpty {
                    Text(k: "\(fields.count) fields")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(colors.onSurface)
                        .padding(.horizontal, 9)
                        .frame(minHeight: 24)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(colors.surfaceSunken))
                }
            }
            if !asking.isEmpty {
                questions
            } else if selected.isEmpty {
                Text(k: "An empty note with only its title.")
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
            } else {
                sourceCard(source)
                Text(k: "Highlighted fields are filled in when you create the note. Templates are plain markdown files in your \(LibraryPath.lastComponent(templatesFolder)) folder.")
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func sourceCard(_ source: String) -> some View {
        let lines = Array(source.components(separatedBy: "\n").prefix(40))
        var flags: [Bool] = []
        var inFront = false
        for (index, line) in lines.enumerated() {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if index == 0, trimmed == "---" { inFront = true; flags.append(true); continue }
            flags.append(inFront)
            if inFront, trimmed == "---" { inFront = false }
        }
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                let front = flags[index]
                let color: Color = front ? colors.onSurfaceMuted
                    : trimmed.hasPrefix("#") ? colors.accent
                    : trimmed.hasPrefix(">") ? colors.onSurfaceMuted : colors.onSurface
                HStack(spacing: 0) {
                    ForEach(Array(TemplateGallery.segments(line.isEmpty ? " " : line).enumerated()), id: \.offset) { _, segment in
                        if segment.isField {
                            Text(verbatim: segment.text)
                                .foregroundStyle(colors.onAccentContainer)
                                .padding(.horizontal, 7)
                                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(colors.accentContainer))
                                .accessibilityLabel(Text(k: "Field \(segment.text)"))
                        } else {
                            Text(verbatim: segment.text).foregroundStyle(color)
                        }
                    }
                }
                .font(.system(.footnote, design: .monospaced).weight(trimmed.hasPrefix("#") && !front ? .medium : .regular))
                .lineLimit(1)
                .frame(minHeight: 24, alignment: .leading)
                .environment(\.layoutDirection, .leftToRight)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(colors.surfaceRaised))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(colors.outline, lineWidth: 1))
        // Markdown reads left to right, also in Arabic.
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("template.source")
    }

    /// The template's questions ({{prompt:…}}, {{select:…}}).
    private var questions: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            ForEach(asking) { prompt in
                if prompt.options.isEmpty {
                    // The Text field draws the question as its label above the field.
                    InkTextField(Text(verbatim: prompt.question), text: binding(prompt.key))
                        .onSubmit(use)
                } else {
                    VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
                        Text(verbatim: prompt.question).font(.footnote.weight(.semibold)).foregroundStyle(colors.onSurface)
                        InkPicker(selection: binding(prompt.key), kind: .menu) {
                            ForEach(prompt.options, id: \.self) { Text(verbatim: $0).tag($0) }
                        } label: {
                            Text(verbatim: prompt.question)
                        }
                    }
                }
            }
        }
    }

    private func binding(_ key: String) -> Binding<String> {
        Binding(get: { answers[key] ?? "" }, set: { answers[key] = $0 })
    }

    // MARK: Using it

    private func context(clipboard: String) -> NoteTemplateContext {
        NoteTemplateContext(title: answers["title"] ?? KL.tr("Untitled"), folder: folder, nowMs: Date().epochMs, lang: KL.lang,
                            clipboard: clipboard, answers: answers)
    }

    private func use() {
        guard !selected.isEmpty else {
            dismiss()
            onBlank()
            return
        }
        guard let knowledge = library.knowledge else { return }
        do {
            // A built-in becomes a file in the templates folder the first time it is used.
            if let builtIn = builtIns[selected] {
                let entry = try builtIn.write(to: templatesFolder, library: library)
                templates.append(entry)
                sources[entry.path] = builtIn.text
                builtIns[selected] = nil
                selected = entry.path
            }
            // The clipboard is read only when the template uses it, so the
            // paste notice doesn't show for every template.
            var ctx = context(clipboard: Self.clipboardMarker)
            var result = try knowledge.expandTemplate(selected, context: ctx)
            if result.text.contains(Self.clipboardMarker) {
                ctx = context(clipboard: UIPasteboard.general.string ?? "")
                result = try knowledge.expandTemplate(selected, context: ctx)
            }
            let open = result.prompts.filter { answers[$0.key] == nil }
            if !open.isEmpty {
                for prompt in open { answers[prompt.key] = prompt.options.first ?? "" }
                asking += open
                return
            }
            if let warning = result.warning { ToastCenter.post(warning) }
            onPick(TemplateChoice(path: selected, context: ctx, result: result))
            dismiss()
        } catch {
            failure = error.userMessage
        }
    }
}

/// The card's small schematic: the title, the properties, sections, tasks and blocks.
private struct TemplateSketch: View {
    let lines: [TemplatePreviewLine]

    @Environment(\.inkColors) private var colors

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                    switch line {
                    case .title(let f):
                        RoundedRectangle(cornerRadius: 2).fill(colors.onSurface).frame(width: w * f, height: 7).padding(.bottom, 1)
                    case .properties(let f):
                        RoundedRectangle(cornerRadius: 2).fill(colors.accentContainer).frame(width: w * f, height: 5)
                    case .heading(let f):
                        RoundedRectangle(cornerRadius: 2).fill(colors.onSurfaceMuted).frame(width: w * f, height: 5)
                    case .task(let f):
                        HStack(spacing: 4) {
                            RoundedRectangle(cornerRadius: 2).strokeBorder(colors.outlineStrong, lineWidth: 1.2).frame(width: 6, height: 6)
                            RoundedRectangle(cornerRadius: 2).fill(colors.outline).frame(width: w * f, height: 4)
                        }
                    case .block:
                        RoundedRectangle(cornerRadius: 4).fill(colors.accentContainer).frame(height: 16)
                    case .text(let f):
                        RoundedRectangle(cornerRadius: 2).fill(colors.outline).frame(width: w * f, height: 4)
                    }
                }
            }
            .frame(width: w, height: proxy.size.height, alignment: .topLeading)
            .clipped()
        }
        .accessibilityHidden(true)
    }
}

/// The prototype's dialog: 1040 by 724 in a landscape iPad, smaller where the window is.
struct TemplateGallerySizing: PresentationSizing {
    func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize {
        ProposedViewSize(width: 1040, height: 724)
    }
}
