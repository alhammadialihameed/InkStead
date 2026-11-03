// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// The sample notebook "Welcome to Inkstead" (UI-15 step 5, Q-UI-14): three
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
        let lang = AppLanguage.supported.contains(language) ? language : "en"
        guard let url = Bundle.main.url(forResource: "SampleNotebook-\(lang)", withExtension: "json"),
              let data = try? Data(contentsOf: url),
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

    /// Sixteen characters of Crockford base 32, as in the ids the core makes.
    static func freshID() -> String {
        let digits = Array("0123456789ABCDEFGHJKMNPQRSTVWXYZ")
        return String((0..<16).map { _ in digits.randomElement()! })
    }
}
