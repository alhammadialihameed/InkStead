// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import Foundation
import UIKit

// Paper options (flow 2, Templates A1), the notebook settings and the
// headings found in the handwriting (flow 2, Pages A4).

extension NotebookEditorModel {
    var paperBackend: NotebookPaperBackend? { notebook as? NotebookPaperBackend }
    var hasPaperOptions: Bool { paperBackend != nil }

    /// Reads the pages' paper and the notebook's direction again.
    func refreshPapers() {
        guard let paperBackend else { return }
        let papers = paperBackend.pagePapers()
        if papers != pagePapers { pagePapers = papers }
        let direction = paperBackend.direction
        if direction != notebookDirection { notebookDirection = direction }
    }

    /// Reads the headings in the handwriting again (the pages panel opens,
    /// a page was read).
    func refreshHandwritingHeadings() {
        guard let paperBackend else { return }
        saveNow()
        let found = paperBackend.handwritingHeadings()
        if found != handwritingHeadings { handwritingHeadings = found }
    }

    func paper(of pageID: String) -> PagePaperInfo {
        if let paper = pagePapers[pageID] { return paper }
        let template = pages.first { $0.id == pageID }?.template ?? "blank"
        return PagePaperInfo(template: template)
    }

    // MARK: Where a new page goes

    func insertIndex(for position: PagePosition) -> Int {
        switch position {
        case .afterCurrent: currentIndex + 1
        case .beforeCurrent: currentIndex
        case .atEnd: pages.count
        }
    }

    /// The paper a page added at `position` gets without choosing: the
    /// notebook's paper for new pages, or else the page before it.
    func newPagePaper(at position: PagePosition) -> PagePaperInfo {
        let at = insertIndex(for: position)
        if let paperBackend { return paperBackend.newPagePaper(at: at) }
        let neighbor = at > 0 && pages.indices.contains(at - 1) ? pages[at - 1] : pages.first
        return PagePaperInfo(template: neighbor?.template ?? "lined")
    }

    /// Adds a page of `paper`; with `useForNewPages` it also becomes the
    /// notebook's paper for new pages.
    func addPage(paper: PagePaperInfo, position: PagePosition, useForNewPages: Bool = false) {
        guard let paperBackend else {
            addPage(template: paper.template, position: position)
            return
        }
        let at = insertIndex(for: position)
        do {
            saveNow()
            if useForNewPages { try paperBackend.setPageDefaults(paper) }
            let added = try paperBackend.addPage(at: at, paper: paper)
            try reloadPages()
            go(to: pages.firstIndex { $0.id == added.id } ?? at)
        } catch {
            report(error)
        }
    }

    func allowsPaperPatterns(for ids: [String]) -> Bool {
        let selection = Set(ids)
        return !pages.contains { selection.contains($0.id) && $0.isWhiteboard }
    }

    /// "Change paper": the template and color of a page.
    func setPaper(template: String, color: String, for pageID: String) {
        let template = allowsPaperPatterns(for: [pageID]) ? template : "blank"
        guard let paperBackend else {
            setTemplate(template, for: pageID)
            return
        }
        do {
            try paperBackend.setPagePaper(pageID: pageID, template: template, color: color)
            thumbnails.invalidate(pageID)
            try reloadPages()
            if currentPage?.id == pageID { showCurrentPage() }
        } catch {
            report(error)
        }
    }

    // MARK: Notebook settings

    /// The notebook's paper for new pages; nil when new pages follow the
    /// page before them.
    var pageDefaults: PagePaperInfo? { paperBackend?.pageDefaults() }

    func setPageDefaults(_ paper: PagePaperInfo?) {
        do {
            try paperBackend?.setPageDefaults(paper)
        } catch {
            report(error)
        }
    }

    var isRightToLeft: Bool { notebookDirection == "rtl" }

    func setRightToLeft(_ rtl: Bool) {
        guard let paperBackend, rtl != isRightToLeft else { return }
        do {
            saveNow()
            try paperBackend.setDirection(rtl ? "rtl" : "ltr")
            refreshPapers()
            thumbnails.invalidateAll()
            reloadCurrentPageContent()
        } catch {
            report(error)
        }
    }

    // MARK: Endless pages

    /// Grows the open endless page under its ink (after each edit).
    func fitEndlessPage() {
        guard let info = currentPage, pagePapers[info.id]?.isEndless == true else { return }
        do {
            if let grown = try paperBackend?.fitEndlessPage(id: info.id, trim: false) {
                applyEndlessSize(grown)
            }
        } catch {
            report(error)
        }
    }

    /// Trims an endless page back to its ink when it is left.
    func trimEndlessPage(_ pageID: String) {
        guard pagePapers[pageID]?.isEndless == true else { return }
        if let trimmed = try? paperBackend?.fitEndlessPage(id: pageID, trim: true),
           let at = pages.firstIndex(where: { $0.id == trimmed.id }) {
            pages[at] = trimmed
            thumbnails.invalidate(pageID)
        }
    }

    private func applyEndlessSize(_ info: InkPageInfo) {
        guard let at = pages.firstIndex(where: { $0.id == info.id }) else { return }
        pages[at] = info
        thumbnails.invalidate(info.id)
        // The canvas takes the new height after this edit is drawn.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.currentPage?.id == info.id else { return }
            self.reloadCurrentPageContent()
        }
    }

    // MARK: Drawing the paper

    /// The canvas colors for a page: its paper color on light pages, dark
    /// paper with light lines in every theme. White paper and pages in the
    /// tinted dark theme keep the theme's colors.
    func paperAppearance(_ base: CanvasAppearance, for page: InkPageInfo?) -> CanvasAppearance {
        guard let page, let color = pagePapers[page.id]?.color, !color.isEmpty else { return base }
        var look = base
        if PaperColors.isDark(color) {
            look.page = PaperColors.uiColor(color)
            look.templateLine = PaperColors.uiColor(PaperColors.darkLine)
        } else if !(AppSettings.shared.darkPages && base.page.isDarkColor) {
            look.page = PaperColors.uiColor(color)
        }
        return look
    }

    // MARK: Headings in the handwriting

    /// The pages panel's groups: the outline's headings, or else the
    /// largest headings found in the handwriting.
    var pageGroupHeadings: [InkOutlineItem] {
        let own = outline.filter { $0.parent.isEmpty && !$0.pageDeleted }
        if !own.isEmpty { return outline }
        return handwritingHeadings.filter { $0.level == 0 }.map {
            InkOutlineItem(id: $0.id, title: $0.title, pageID: $0.pageID, y: Float($0.y), parent: "", order: "", pageDeleted: false)
        }
    }

    /// Opens the page of a heading found in the handwriting, at its line.
    func open(_ heading: HandwritingHeadingInfo) {
        open(InkOutlineItem(id: heading.id, title: heading.title, pageID: heading.pageID, y: Float(heading.y),
                            parent: "", order: "", pageDeleted: false))
    }
}

extension UIColor {
    /// Relative luminance under a half: a dark page.
    var isDarkColor: Bool {
        var r: CGFloat = 1, g: CGFloat = 1, b: CGFloat = 1, a: CGFloat = 1
        guard getRed(&r, green: &g, blue: &b, alpha: &a) else { return false }
        return 0.2126 * r + 0.7152 * g + 0.0722 * b < 0.5
    }
}
