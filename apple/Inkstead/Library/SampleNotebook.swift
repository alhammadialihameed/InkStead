// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// The sample notebook "Welcome to Inkstead" (UI-15 step 5, Q-UI-14): four
/// short pages with handwriting and text in the app language, made by
/// `tools/sample/generate.py` as the plain files of a notebook. It goes into
/// a new library before the core opens the folder for the first time, so the
/// core finds it like any notebook on disk. An existing folder never gets it.
enum SampleNotebook {
    /// Stands for every id in the bundled files; each copy gets its own.
    static let placeholder = "SAMPLEID"

    private struct Files: Decodable {
        let format: String
        let folder: String
        let files: [String: String]
    }

    /// True when `root` has never held a library: no `.inkstead` folder and
    /// nothing else but hidden files.
    static func isNewLibrary(_ root: URL) -> Bool {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: root.path(percentEncoded: false))) ?? []
        return names.allSatisfy { $0.hasPrefix(".") && $0 != ".inkstead" }
    }

    /// Writes the sample into `root` when it is a new library and returns the
    /// notebook's folder name, or nil when nothing was written.
    @discardableResult
    static func install(in root: URL, language: String) -> String? {
        guard isNewLibrary(root) else { return nil }
        guard let data = json(language: language).map({ Data($0.utf8) }),
              let sample = try? JSONDecoder().decode(Files.self, from: data),
              sample.format == "inkstead-sample" else { return nil }
        let id = freshID()
        let folder = root.appendingPathComponent(sample.folder, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            for (name, text) in sample.files {
                let file = folder.appendingPathComponent(name.replacingOccurrences(of: placeholder, with: id))
                try Data(text.replacingOccurrences(of: placeholder, with: id).utf8).write(to: file, options: .atomic)
            }
        } catch {
            try? FileManager.default.removeItem(at: folder)
            return nil
        }
        return sample.folder
    }

    /// The bundled sample in `language` (English for a language without
    /// one), as the `inkstead-sample` JSON the core's `add_sample_notebook`
    /// takes too.
    static func json(language: String) -> String? {
        let lang = AppLanguage.supported.contains(language) ? language : "en"
        guard let url = Bundle.main.url(forResource: "SampleNotebook-\(lang)", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Sixteen characters of Crockford base 32, as in the ids the core makes.
    static func freshID() -> String {
        let digits = Array("0123456789ABCDEFGHJKMNPQRSTVWXYZ")
        return String((0..<16).map { _ in digits.randomElement()! })
    }
}

/// Settings › General › "Add the Welcome notebook again" (flow 8): the core
/// writes the bundled sample into the open library with fresh ids and a
/// free name ("Welcome to Inkstead (2)") and adopts it.
protocol SampleNotebookBackend: AnyObject {
    func addSampleNotebook(parent: String, sampleJSON: String) throws -> LibraryEntry
}

extension LibraryStore {
    /// Can this library take the sample again (the core is linked).
    var canAddWelcomeNotebook: Bool { backend is SampleNotebookBackend }

    /// Adds the Welcome notebook to the top of the library; the library
    /// lists it at once. Returns the new notebook.
    @discardableResult
    func addWelcomeNotebook(language: String = AppSettings.shared.languageCode) -> LibraryEntry? {
        guard let sample = SampleNotebook.json(language: language) else { return nil }
        return perform { backend in
            guard let samples = backend as? SampleNotebookBackend else { throw CocoaError(.featureUnsupported) }
            return try samples.addSampleNotebook(parent: "", sampleJSON: sample)
        }
    }
}
