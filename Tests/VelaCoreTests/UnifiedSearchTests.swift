import Foundation
import Testing
@testable import VelaCore

@Suite("Unified search")
struct UnifiedSearchTests {
    @Test func applicationScoringUsesNameWeightAndWholeQueryBonuses() {
        #expect(FuzzySearch.score(query: "safari", application: Fixture.app("Safari")) == 12120)
        #expect(FuzzySearch.score(query: "safari", application: Fixture.app("Safari Beta")) == 8460)
        #expect(FuzzySearch.score(query: "safari", application: Fixture.app("My Safari")) == 6000)
        #expect(FuzzySearch.score(query: "safari", application: Fixture.app("XSafari")) == 3600)
        #expect(FuzzySearch.score(query: "sri", application: Fixture.app("Safari")) == 1440)
        #expect(FuzzySearch.score(query: "safari beta", application: Fixture.app("Safari Beta")) == 14520)
        #expect(FuzzySearch.score(query: "safari-beta", application: Fixture.app("Safari Beta")) == 14400)
        #expect(FuzzySearch.score(query: "safari beta", application: Fixture.app("Safari")) == nil)
        #expect(FuzzySearch.score(query: "cafe", application: Fixture.app("Café")) == 12120)
        #expect(FuzzySearch.score(query: "zzz", application: Fixture.app("Safari")) == nil)

        let misleading = ApplicationItem(
            id: "com.apple.Safari",
            name: "Notes",
            path: "/Applications/Safari.app",
            bundleID: "com.apple.Safari"
        )
        #expect(FuzzySearch.score(query: "safari", application: misleading) == nil)
        #expect(FuzzySearch.score(query: "com.apple.safari", application: misleading) == nil)
        #expect(FuzzySearch.score(query: "applications", application: misleading) == nil)
        #expect(FuzzySearch.score(query: "notes", application: misleading) == 12120)
    }

    @Test func fileScoringUsesNameWeightAndIgnoresDirectory() {
        #expect(FuzzySearch.score(query: "report", file: Fixture.fileItem("report")) == 10120)
        #expect(FuzzySearch.score(query: "report", file: Fixture.fileItem("report.pdf")) == 7060)
        #expect(FuzzySearch.score(query: "report", file: Fixture.fileItem("my report.pdf")) == 5000)
        #expect(FuzzySearch.score(query: "report", file: Fixture.fileItem("xreport.txt")) == 3000)
        #expect(FuzzySearch.score(query: "rpt", file: Fixture.fileItem("report.pdf")) == 1000)
        #expect(FuzzySearch.score(query: "my report", file: Fixture.fileItem("my report.pdf")) == 12060)
        #expect(FuzzySearch.score(query: "report zzz", file: Fixture.fileItem("my report.pdf")) == nil)
        #expect(FuzzySearch.score(query: "cafe", file: Fixture.fileItem("Café.txt")) == 7060)
        #expect(FuzzySearch.score(query: "report", file: Fixture.fileItem("notes.txt", in: "~/Documents/report")) == nil)
        #expect(FuzzySearch.score(query: "notes", file: Fixture.fileItem("notes.txt", in: "~/Documents/report")) == 7060)
    }

    @Test func unifiedRowsExposeContractFields() throws {
        let safari = ApplicationItem(
            id: "com.apple.Safari",
            name: "Safari",
            path: "/Applications/Safari.app",
            bundleID: "com.apple.Safari"
        )
        let folder = FileItem(
            path: "/Users/john/Documents/Taxes",
            name: "Taxes",
            directory: "~/Documents",
            isDirectory: true
        )
        let document = Fixture.fileItem("notes.txt", in: "~/Documents")
        let catalog = CommandCatalog()

        let appRows = SearchResults.sections(catalog: catalog, recents: [], query: "safari", applications: [safari]).flatMap(\.rows)
        let appRow = try #require(appRows.first { $0.id == .application(safari.id) })
        #expect(appRow.kind == .application(safari))
        #expect(appRow.title == "Safari")
        #expect(appRow.subtitle == nil)
        #expect(appRow.categoryTitle == "Application")

        let folderRow = try #require(
            SearchResults.sections(catalog: catalog, recents: [], query: "taxes", files: [folder]).flatMap(\.rows).first { $0.id == .file(folder.path) }
        )
        #expect(folderRow.kind == .file(folder))
        #expect(folderRow.title == "Taxes")
        #expect(folderRow.subtitle == "~/Documents")
        #expect(folderRow.categoryTitle == "Folder")

        let fileRow = try #require(
            SearchResults.sections(catalog: catalog, recents: [], query: "notes", files: [document]).flatMap(\.rows).first { $0.id == .file(document.path) }
        )
        #expect(fileRow.kind == .file(document))
        #expect(fileRow.title == "notes.txt")
        #expect(fileRow.subtitle == "~/Documents")
        #expect(fileRow.categoryTitle == "File")

        let calcRows = SearchResults.sections(catalog: catalog, recents: [], query: "  = 2+2  ").flatMap(\.rows)
        let calcRow = try #require(calcRows.first { $0.id == .calculator })
        #expect(calcRow.kind == .calculator(expression: "2+2", result: "4"))
        #expect(calcRow.title == "4")
        #expect(calcRow.subtitle == "2+2")
        #expect(calcRow.categoryTitle == "Calculator")

        let equalsRows = SearchResults.sections(catalog: catalog, recents: [], query: " = 10/4 ").flatMap(\.rows)
        let equalsRow = try #require(equalsRows.first { $0.id == .calculator })
        #expect(equalsRow.kind == .calculator(expression: "10/4", result: "2.5"))
        #expect(equalsRow.title == "2.5")
        #expect(equalsRow.subtitle == "10/4")
    }

    @Test func higherScoreWinsAndEqualScoresUseKindPriority() throws {
        let app = Fixture.app("Orbit", id: "app-orbit")
        let custom = Fixture.custom("orbit-command", title: "Orbit")
        let file = Fixture.fileItem("Orbit")
        let catalog = CommandCatalog(custom: [custom])
        let command = try #require(catalog[custom.id])

        #expect(FuzzySearch.score(query: "orbit", application: app) == 12120)
        #expect(FuzzySearch.score(query: "orbit", command: command) == 10120)
        #expect(FuzzySearch.score(query: "orbit", file: file) == 10120)

        let rows = SearchResults.sections(
            catalog: catalog,
            recents: [],
            query: "orbit",
            applications: [app],
            files: [file]
        ).flatMap(\.rows)
        let ids = rows.map(\.id)
        let appIndex = try #require(ids.firstIndex(of: .application(app.id)))
        let commandIndex = try #require(ids.firstIndex(of: .command(custom.id)))
        let fileIndex = try #require(ids.firstIndex(of: .file(file.path)))
        #expect(appIndex < commandIndex)
        #expect(commandIndex < fileIndex)
    }

    @Test func equalScoresOrderCommandThenApplicationThenFile() throws {
        let custom = Fixture.custom("left-extra", title: "Left x-half")
        let catalog = CommandCatalog(custom: [custom])
        let command = try #require(catalog[custom.id])
        let app = Fixture.app("x-left x-half", id: "app-left-x")
        let file = Fixture.fileItem("left x-half", in: "~/Documents")

        #expect(FuzzySearch.score(query: "left half", command: command) == 12000)
        #expect(FuzzySearch.score(query: "left half", application: app) == 12000)
        #expect(FuzzySearch.score(query: "left half", file: file) == 12000)

        let rows = SearchResults.sections(
            catalog: catalog,
            recents: [],
            query: "left half",
            applications: [app],
            files: [file]
        ).flatMap(\.rows)
        let ids = rows.map(\.id)
        let commandIndex = try #require(ids.firstIndex(of: .command(custom.id)))
        let appIndex = try #require(ids.firstIndex(of: .application(app.id)))
        let fileIndex = try #require(ids.firstIndex(of: .file(file.path)))
        #expect(commandIndex < appIndex)
        #expect(appIndex < fileIndex)
    }

    @Test func tieBreakSortsAppsByNameThenIDAndFilesByNameThenPath() throws {
        let catalog = CommandCatalog()

        let appB = Fixture.app("zeta", id: "b-id")
        let appA = Fixture.app("Zeta", id: "a-id")
        let appRows = SearchResults.sections(
            catalog: catalog,
            recents: [],
            query: "zeta",
            applications: [appB, appA]
        ).flatMap(\.rows).filter {
            if case .application = $0.kind { return true }
            return false
        }
        #expect(appRows.map(\.id) == [.application("a-id"), .application("b-id")])

        let fileZ = FileItem(path: "~/Z/Report.txt", name: "Report.txt", directory: "~/Z", isDirectory: false)
        let fileA = FileItem(path: "~/A/report.txt", name: "report.txt", directory: "~/A", isDirectory: false)
        let fileRows = SearchResults.sections(
            catalog: catalog,
            recents: [],
            query: "report.txt",
            files: [fileZ, fileA]
        ).flatMap(\.rows).filter {
            if case .file = $0.kind { return true }
            return false
        }
        #expect(fileRows.map(\.id) == [.file(fileA.path), .file(fileZ.path)])
    }

    @Test func fileRowsAreCappedAtSixKeepingHighestScores() {
        let catalog = CommandCatalog()
        let files = (0..<8).map { Fixture.fileItem("znotes-\($0).txt") }
        let rows = SearchResults.sections(catalog: catalog, recents: [], query: "znotes", files: files).flatMap(\.rows)
        #expect(rows.count == 6)
        #expect(rows.map(\.title) == (0..<6).map { "znotes-\($0).txt" })

        let exact = Fixture.fileItem("znotes")
        let mixedFiles = files + [exact]
        let mixedRows = SearchResults.sections(catalog: catalog, recents: [], query: "znotes", files: mixedFiles).flatMap(\.rows)
        #expect(mixedRows.map(\.title) == ["znotes"] + (0..<5).map { "znotes-\($0).txt" })
    }

    @Test func localRowsAreCappedAtFortyAndFilesAtSixWhenMixedWithApps() {
        let catalog = CommandCatalog()

        let apps = (0..<45).map { Fixture.app(String(format: "zbulk %02d", $0)) }
        let rows = SearchResults.sections(catalog: catalog, recents: [], query: "zbulk", applications: apps).flatMap(\.rows)
        #expect(rows.count == 40)
        #expect(rows.map(\.title) == (0..<40).map { String(format: "zbulk %02d", $0) })

        let appItems = (0..<10).map { Fixture.app("zapp \($0)") }
        let files = (0..<8).map { Fixture.fileItem("zapp-\($0).txt") }
        let mixed = SearchResults.sections(
            catalog: catalog,
            recents: [],
            query: "zapp",
            applications: appItems,
            files: files
        ).flatMap(\.rows)
        #expect(mixed.count == 16)
        #expect(mixed.prefix(10).map(\.title) == appItems.map(\.name))
        #expect(mixed.suffix(6).map(\.title) == (0..<6).map { "zapp-\($0).txt" })
    }

    @Test func calculatorRowIsPinnedFirstAndNotCountedAgainstLocalCap() {
        let catalog = CommandCatalog()
        let apps = (0..<45).map { Fixture.app(String(format: "2+2 App %02d", $0)) }
        let rows = SearchResults.sections(catalog: catalog, recents: [], query: "2+2", applications: apps).flatMap(\.rows)
        #expect(rows.count == 41)
        #expect(rows.first?.id == .calculator)
        #expect(rows.first?.kind == .calculator(expression: "2+2", result: "4"))
        #expect(rows.dropFirst().map(\.title) == (0..<40).map { String(format: "2+2 App %02d", $0) })
        #expect(!rows.contains { $0.id == .webSearch })

        let custom = Fixture.custom("calc-command", title: "2+2")
        let catalogWithCustom = CommandCatalog(custom: [custom])
        let mixed = SearchResults.sections(catalog: catalogWithCustom, recents: [], query: "2+2").flatMap(\.rows)
        #expect(mixed.first?.id == .calculator)
        #expect(mixed.contains { $0.id == .command(custom.id) })
    }

    @Test func commandOrderingIsUnchangedWhenNoAmbientItemsMatch() {
        let catalog = CommandCatalog()
        let query = "half"
        let rows = SearchResults.sections(catalog: catalog, recents: [], query: query).flatMap(\.rows)
        #expect(rows.map(\.id) == catalog.ranked(matching: query).map { .command($0) })
        #expect(rows.map(\.id) == [
            .command(.leftHalf),
            .command(.rightHalf),
            .command(.topHalf),
            .command(.bottomHalf)
        ])

        let ambient = SearchResults.sections(
            catalog: catalog,
            recents: [],
            query: query,
            applications: [Fixture.app("Zzzz")],
            files: [Fixture.fileItem("qqqq.txt")]
        ).flatMap(\.rows)
        #expect(ambient == rows)
    }

    @Test func emptyAndWhitespaceQueriesShowOnlyCommandsEvenWithAmbientItems() {
        let catalog = CommandCatalog()
        let app = Fixture.app("Safari")
        let setting = Fixture.setting("Wi‑Fi", id: "com.apple.wifi-settings-extension", keywords: ["wifi"])
        let file = Fixture.fileItem("notes.txt")
        for query in ["", "   "] {
            let sections = SearchResults.sections(
                catalog: catalog,
                recents: [],
                query: query,
                applications: [app],
                settings: [setting],
                files: [file]
            )
            let rows = sections.flatMap(\.rows)
            #expect(sections.first?.title == "Window")
            #expect(rows.count == 53)
            #expect(rows.allSatisfy {
                if case .command = $0.kind { return true }
                return false
            })
        }
    }
}
