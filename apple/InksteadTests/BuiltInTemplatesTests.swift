// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// The template gallery's built-ins (flow 3, the owner's kept rows): the design's seven, in their categories, shown
/// until the templates folder has one of the same name, and found by the gallery's search.
@MainActor
final class BuiltInTemplatesTests: XCTestCase {
    private func entry(_ path: String) -> LibraryEntry {
        LibraryEntry(path: path, name: LibraryPath.lastComponent(path).replacingOccurrences(of: ".md", with: ""), kind: .note,
                     parent: LibraryPath.parent(path), modifiedMs: 0, createdMs: 0, size: 0, childCount: 0)
    }

    func testTheDesignsSevenInTheirCategories() {
        XCTAssertEqual(BuiltInTemplate.all.map(\.name),
                       ["Daily note", "Lab report", "Lecture notes", "Meeting", "Book notes", "Weekly review", "Project"])
        XCTAssertEqual(Set(BuiltInTemplate.all.map(\.category)), ["Study", "Work", "Personal"])
        for template in BuiltInTemplate.all {
            XCTAssertTrue(template.text.contains("{{"), "\(template.name) has no template field")
            XCTAssertTrue(template.text.hasPrefix("---\n"), "\(template.name) has no properties")
        }
    }

    func testABuiltInIsWrittenInItsCategoryFolder() {
        let project = BuiltInTemplate.all.first { $0.name == "Project" }
        XCTAssertEqual(project?.path(in: "School/Templates"), "School/Templates/Work/Project.md")
        XCTAssertEqual(TemplateGallery.category(of: "School/Templates/Work/Project.md", folder: "School/Templates"), "Work")
    }

    func testATemplateOfTheSameNameHidesTheBuiltIn() {
        let missing = BuiltInTemplate.missing(from: [entry("Templates/Study/Lab report.md"), entry("Templates/meeting.md")])
        let names = missing.map(\.name)
        XCTAssertFalse(names.contains("Lab report"))
        XCTAssertFalse(names.contains("Meeting"), "names match without case")
        XCTAssertTrue(names.contains("Daily note"))
    }

    func testTheSearchFindsANameOrALine() {
        XCTAssertTrue(TemplateGallery.matches(name: "Project", line: "Goal, milestones and tasks", query: "milestone"))
        XCTAssertTrue(TemplateGallery.matches(name: "Book notes", line: "", query: "BOOK"))
        XCTAssertFalse(TemplateGallery.matches(name: "Project", line: "Goal, milestones and tasks", query: "field trip"))
        XCTAssertTrue(TemplateGallery.matches(name: "Project", line: "", query: "  "), "an empty search matches all")
    }
}
