// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import SwiftUI

/// Fills the reading view's formulas and diagrams (MD-13, MD-14). The core
/// writes each one as a placeholder with its cache key (`data-key`) and the
/// cached output when it has it. Missing ones are rendered here by the
/// render service, stored under the core's key, and the page is built again.
/// The reading page itself never runs JavaScript.
@MainActor
enum ReadingRender {
    struct Pending: Hashable {
        var key: String
        /// "math" or "mermaid".
        var kind: String
        var source: String
        var display: Bool
        var dark: Bool
    }

    private static let mathRegex = try! NSRegularExpression(
        pattern: #"<span class="math (math-display|math-inline)" data-key="([A-Za-z0-9_-]+)" data-tex="([^"]*)""#
    )
    private static let mermaidRegex = try! NSRegularExpression(
        pattern: #"<div class="mermaid" data-key="([A-Za-z0-9_-]+)" data-theme="([^"]*)"[^>]*><pre class="mermaid-source">([\s\S]*?)</pre>"#
    )

    /// Keys that failed this session; they keep their source on the page.
    private static var failed = Set<String>()

    /// Placeholders the cache doesn't fill yet, at most `limit`.
    static func pending(in html: String, limit: Int = 40) -> [Pending] {
        guard html.contains("data-key=") else { return [] }
        let ns = html as NSString
        let whole = NSRange(location: 0, length: ns.length)
        var found: [Pending] = []
        var seen = Set<String>()
        for m in mathRegex.matches(in: html, range: whole) {
            let key = ns.substring(with: m.range(at: 2))
            guard !failed.contains(key), seen.insert(key).inserted else { continue }
            found.append(Pending(key: key, kind: "math", source: unescape(ns.substring(with: m.range(at: 3))),
                                 display: ns.substring(with: m.range(at: 1)) == "math-display", dark: false))
            if found.count >= limit { return found }
        }
        for m in mermaidRegex.matches(in: html, range: whole) {
            let key = ns.substring(with: m.range(at: 1))
            guard !failed.contains(key), seen.insert(key).inserted else { continue }
            let theme = ns.substring(with: m.range(at: 2))
            found.append(Pending(key: key, kind: "mermaid", source: unescape(ns.substring(with: m.range(at: 3))),
                                 display: true, dark: theme == "dark"))
            if found.count >= limit { return found }
        }
        return found
    }

    /// Renders what is pending into the cache. Returns true when anything
    /// new was stored, so the page should be built again.
    static func fill(_ pending: [Pending], library: LibraryBackend) async -> Bool {
        guard !pending.isEmpty, RenderService.hasAssets, library.knowledge != nil else { return false }
        let settings = KnowledgeSettings.shared
        var stored = false
        for item in pending {
            if item.kind == "math", !settings.renderMath { continue }
            if item.kind == "mermaid", !settings.renderDiagrams { continue }
            if Task.isCancelled { break }
            let output = await RenderCache.output(kind: item.kind, source: item.source, display: item.display,
                                                  dark: item.dark, library: library, key: item.key)
            if output.isValid {
                stored = true
            } else {
                failed.insert(item.key)
            }
        }
        return stored
    }

    static func unescape(_ s: String) -> String {
        guard s.contains("&") else { return s }
        return s.replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&amp;", with: "&")
    }

    // MARK: Page assets

    /// Copies KaTeX's style sheet and fonts next to the reading page, once.
    static func copyKatex(to folder: URL) -> Bool {
        let files = FileManager.default
        let target = folder.appendingPathComponent("katex", isDirectory: true)
        if files.fileExists(atPath: target.appendingPathComponent("katex.min.css").path) { return true }
        guard let source = Bundle.main.url(forResource: "katex", withExtension: nil, subdirectory: RenderService.bundleFolder + "/vendor")
        else { return false }
        try? files.removeItem(at: target)
        return (try? files.copyItem(at: source, to: target)) != nil
    }

    /// Styles for callouts, columns, fenced divs, formulas, diagrams and
    /// database views in the reading view (MD-13 to MD-19).
    nonisolated static func css(_ colors: Tokens.Color) -> String {
        let muted = ReadingPage.hex(colors.onSurfaceMuted), outline = ReadingPage.hex(colors.outline)
        let raised = ReadingPage.hex(colors.surfaceRaised), sunken = ReadingPage.hex(colors.surfaceSunken)
        return """
        .callout { --callout-color: #086ddd; margin: 16px 0; padding: 10px 14px; border-radius: 10px;
                   border-inline-start: 3px solid var(--callout-color);
                   background: color-mix(in srgb, var(--callout-color) 10%, transparent); }
        .callout-title { display: flex; gap: 8px; align-items: center; font-weight: 600; color: var(--callout-color);
                         font-family: -apple-system, system-ui, sans-serif; font-size: 16px; line-height: 24px; list-style: none; }
        .callout-title::-webkit-details-marker { display: none; }
        details.callout > summary.callout-title::after { content: "›"; margin-inline-start: auto; transition: transform 0.2s; }
        details.callout[open] > summary.callout-title::after { transform: rotate(90deg); }
        .callout-icon { width: 8px; height: 8px; border-radius: 50%; background: var(--callout-color); flex: none; }
        .callout-content > :first-child { margin-top: 6px; }
        .callout-content > :last-child { margin-bottom: 0; }
        .columns { display: flex; gap: 20px; margin: 16px 0; }
        .columns > .column { flex: 1 1 0; min-width: 0; }
        .columns > .column[style*="width"] { flex: 0 1 auto; }
        @media (max-width: 600px) { .columns { display: block; } .columns > .column { width: auto !important; } }
        div[class]:not(.columns):not(.column):not(.callout):not(.mermaid):not(.base-view):not(.embed):not(.dataview):not(.callout-title):not(.callout-content) {
            margin: 12px 0; }
        div.warning, div.note, div.tip, div.info, div.danger { padding: 10px 14px; border-radius: 10px; border: 1px solid \(outline); background: \(raised); }
        .math { font-style: normal; }
        .math:not(.rendered) { font-family: ui-monospace, Menlo, monospace; font-size: 15px; color: \(muted); }
        .math-block { text-align: center; overflow-x: auto; margin: 16px 0; }
        .math-display.rendered { display: block; }
        .mermaid { margin: 16px 0; text-align: center; overflow-x: auto; }
        .mermaid svg { max-width: 100%; height: auto; }
        .mermaid-source, .base-source { text-align: left; }
        .base-view { border: 1px solid \(outline); border-radius: 10px; padding: 8px; background: \(sunken); }
        .block-id { display: none; }
        pre.code { display: flex; gap: 14px; }
        pre.code > code { flex: 1 1 auto; min-width: 0; white-space: pre; }
        pre.code > .ln { display: none; flex-direction: column; flex: none; text-align: end; color: \(muted); user-select: none; -webkit-user-select: none; }
        pre.code > .ln > span { display: block; }
        body.code-ln pre.code > .ln { display: flex; }
        body.code-wrap pre.code > code { white-space: pre-wrap; overflow-wrap: anywhere; }
        """
    }
}
