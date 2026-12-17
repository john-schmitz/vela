import CoreGraphics
import Foundation
import Testing
@testable import VelaCore

@Suite("Lazy file search")
struct FileSearchTests {
    @Test func fileSearchHelperDefinesMinimumLengthAndTitle() {
        #expect(FileSearch.minimumQueryLength == 2)
        #expect(!FileSearch.isSearchable(""))
        #expect(!FileSearch.isSearchable("   "))
        #expect(!FileSearch.isSearchable("a"))
        #expect(!FileSearch.isSearchable("  a  "))
        #expect(FileSearch.isSearchable("ab"))
        #expect(FileSearch.isSearchable("  ab  "))
        #expect(FileSearch.isSearchable("a b"))
        #expect(FileSearch.title(for: "  report  ") == "Search for \"report\" on files")
        #expect(FileSearch.title(for: "") == "Search for \"\" on files")
        #expect(FileSearch.title(for: "report").contains("\u{22}report\u{22}"))
    }

    @Test func actionRowExposesContractFieldsWithTrimmedQueryAfterLocalMatches() throws {
        let rows = SearchResults.sections(
            catalog: CommandCatalog(),
            recents: [],
            query: "  left  "
        ).flatMap(\.rows)
        let action = try #require(rows.last)
        #expect(action.id == .fileSearch)
        #expect(action.kind == .fileSearch(query: "left"))
        #expect(action.title == "Search for \"left\" on files")
        #expect(action.subtitle == nil)
        #expect(action.categoryTitle == "Files")
        #expect(rows.dropLast().contains { $0.id == .command(.leftHalf) })
        #expect(rows.dropLast().allSatisfy { $0.id != .fileSearch })
    }

    @Test func actionRowFollowsCalculatorAndLocalMatches() throws {
        let custom = Fixture.custom("calc-command", title: "2+2")
        let app = Fixture.app("2+2 App", id: "app-2plus2")
        let rows = SearchResults.sections(
            catalog: CommandCatalog(custom: [custom]),
            recents: [],
            query: "2+2",
            applications: [app]
        ).flatMap(\.rows)
        #expect(rows.map(\.id) == [
            .calculator,
            .command(custom.id),
            .application(app.id),
            .fileSearch
        ])
        let action = try #require(rows.last)
        #expect(action.kind == .fileSearch(query: "2+2"))
        #expect(action.title == "Search for \"2+2\" on files")
    }

    @Test func actionRowAppearsOnlyForSearchableQueries() {
        let catalog = CommandCatalog()
        for query in ["inhire", "ab", " zz ", "a b"] {
            let rows = SearchResults.sections(catalog: catalog, recents: [], query: query).flatMap(\.rows)
            let actions = rows.filter { $0.id == .fileSearch }
            #expect(actions.count == 1, "query \(query)")
            #expect(
                actions.first?.kind == .fileSearch(query: query.trimmingCharacters(in: .whitespacesAndNewlines)),
                "query \(query)"
            )
        }
        for query in ["", "   ", "a", " z ", "!"] {
            let rows = SearchResults.sections(catalog: catalog, recents: [], query: query).flatMap(\.rows)
            #expect(!rows.contains { $0.id == .fileSearch }, "query \(query)")
        }
    }

    @Test func actionRowIsExtraBeyondFortyLocalMatches() throws {
        let apps = (0..<45).map { Fixture.app(String(format: "zbulk %02d", $0)) }
        let rows = SearchResults.sections(
            catalog: CommandCatalog(),
            recents: [],
            query: "zbulk",
            applications: apps
        ).flatMap(\.rows)
        #expect(rows.count == 41)
        #expect(rows.dropLast().count == 40)
        #expect(rows.dropLast().allSatisfy { row in
            if case .application = row.kind { return true }
            return false
        })
        let action = try #require(rows.last)
        #expect(action.kind == .fileSearch(query: "zbulk"))
    }

    @Test func unmatchedSearchableQueryShowsActionBeforeWebFallbackAndSelectsAction() throws {
        let catalog = CommandCatalog()
        let rows = SearchResults.sections(catalog: catalog, recents: [], query: "inhire").flatMap(\.rows)
        #expect(rows.map(\.id) == [.fileSearch, .webSearch])
        #expect(rows.map(\.kind) == [
            .fileSearch(query: "inhire"),
            .webSearch(query: "inhire")
        ])
        #expect(SearchResults.firstRowID(catalog: catalog, recents: [], query: "inhire") == .fileSearch)

        let trimmed = SearchResults.sections(catalog: catalog, recents: [], query: "  inhire  ").flatMap(\.rows)
        #expect(trimmed.map(\.kind) == [
            .fileSearch(query: "inhire"),
            .webSearch(query: "inhire")
        ])

        var driver = LauncherDriver()
        _ = driver.send(.hotkeyPressed(Fixture.probe()))
        let view = try Fixture.firstPresentedView(driver.send(.queryChanged("inhire")))
        let search = try #require(Fixture.searchView(view))
        #expect(search.sections.first?.rows.map(\.id) == [.fileSearch, .webSearch])
        #expect(search.selected == .fileSearch)
        #expect(search.emptyMessage == nil)
    }

    @Test func webFallbackDependsOnCalculatorAndLocalMatchesNotActionRow() {
        let calcRows = SearchResults.sections(catalog: CommandCatalog(), recents: [], query: "2+2").flatMap(\.rows)
        #expect(calcRows.map(\.id) == [.calculator, .fileSearch])
        #expect(!calcRows.contains { $0.id == .webSearch })

        let localRows = SearchResults.sections(catalog: CommandCatalog(), recents: [], query: "left").flatMap(\.rows)
        #expect(!localRows.contains { $0.id == .webSearch })
        #expect(localRows.last?.id == .fileSearch)
    }

    @Test func rootSearchViewUsesRootPlaceholderHintAndHints() throws {
        var driver = LauncherDriver()
        _ = driver.send(.hotkeyPressed(Fixture.probe()))
        let view = try Fixture.firstPresentedView(driver.send(.queryChanged("!")))
        let search = try #require(Fixture.searchView(view))
        #expect(search.placeholder == "Search apps, files, and commands")
        #expect(search.emptyHint == "Try \"safari\", \"left\", or \"2+2\".")
        #expect(search.emptyMessage == "No results for \"!\".")
        #expect(search.hints == ["↑↓ Navigate", "↵ Run", "esc Close"])
    }

    @Test func rootSearchIgnoresFileResultsUpdatedAndNeverShowsFileRows() throws {
        var driver = LauncherDriver()
        let file = Fixture.fileItem("inhire.txt")
        _ = driver.send(.hotkeyPressed(Fixture.probe()))
        let rootView = try Fixture.firstPresentedView(driver.send(.queryChanged("inhire")))
        let root = try #require(Fixture.searchView(rootView))
        #expect(root.sections.first?.rows.map(\.id) == [.fileSearch, .webSearch])
        #expect(root.selected == .fileSearch)

        #expect(driver.send(.fileResultsUpdated(query: "inhire", items: [file])).isEmpty)
        #expect(driver.state.launcherView == rootView)
        #expect(driver.state.launcher?.mode == .search(SearchState(query: "inhire", selected: .fileSearch)))
        #expect(!root.sections.flatMap(\.rows).contains { row in
            if case .file = row.kind { return true }
            return false
        })
    }

    @Test func submittingActionRowEntersLoadingFileSearchModeAndPreservesState() throws {
        var driver = LauncherDriver(state: Fixture.state(hotkey: .cycle))
        _ = driver.invokeLauncher(query: "left", target: Fixture.target())
        #expect(driver.state.repeatState?.step == 0)
        let historyBefore = driver.state.history
        let recentsBefore = driver.state.recents

        _ = driver.send(.hotkeyPressed(Fixture.probe(previousApp: 777)))
        let rootView = try Fixture.firstPresentedView(driver.send(.queryChanged("  inhire  ")))
        let root = try #require(Fixture.searchView(rootView))
        #expect(root.sections.first?.rows.map(\.id) == [.fileSearch, .webSearch])
        #expect(root.selected == .fileSearch)
        #expect(root.query == "  inhire  ")

        let effects = driver.send(.submit)
        #expect(effects.count == 1)
        let view = try Fixture.firstPresentedView(effects)
        let search = try #require(Fixture.searchView(view))
        #expect(search.query == "inhire")
        #expect(search.sections.isEmpty)
        #expect(search.selected == nil)
        #expect(search.emptyMessage == "Searching files…")
        #expect(search.emptyHint == nil)
        #expect(search.placeholder == "Search files")
        #expect(search.hints == ["↑↓ Navigate", "↵ Open", "esc Back"])
        #expect(driver.state.launcher?.mode == .fileSearch(FileSearchState(
            returnQuery: "  inhire  ",
            query: "inhire",
            selected: nil,
            results: .loading
        )))
        #expect(driver.state.launcher?.previousApp == 777)
        #expect(driver.state.repeatState?.step == 0)
        #expect(driver.state.history == historyBefore)
        #expect(driver.state.recents == recentsBefore)
    }

    @Test func fileResultsAreAcceptedOnlyInMatchingFileSearchModeAndQuery() throws {
        let file = Fixture.fileItem("inhire.txt")
        var driver = LauncherDriver()
        #expect(driver.send(.fileResultsUpdated(query: "inhire", items: [file])).isEmpty)

        _ = driver.send(.hotkeyPressed(Fixture.probe()))
        _ = driver.send(.queryChanged("inhire"))
        #expect(driver.send(.fileResultsUpdated(query: "inhire", items: [file])).isEmpty)

        let loadingView = try Fixture.firstPresentedView(driver.send(.submit))
        let loading = try #require(Fixture.searchView(loadingView))
        #expect(loading.emptyMessage == "Searching files…")

        let beforeStale = try #require(driver.state.launcherView)
        #expect(driver.send(.fileResultsUpdated(query: "inhi", items: [file])).isEmpty)
        #expect(driver.state.launcherView == beforeStale)
        #expect(driver.state.launcher?.mode == .fileSearch(FileSearchState(
            returnQuery: "inhire",
            query: "inhire",
            selected: nil,
            results: .loading
        )))

        let validEffects = driver.send(.fileResultsUpdated(query: "inhire", items: [file]))
        let valid = try #require(Fixture.searchView(try Fixture.firstPresentedView(validEffects)))
        #expect(valid.sections.first?.rows.map(\.id) == [.file(file.path)])
        #expect(valid.selected == .file(file.path))
        #expect(driver.state.launcher?.mode == .fileSearch(FileSearchState(
            returnQuery: "inhire",
            query: "inhire",
            selected: .file(file.path),
            results: .loaded([file])
        )))
        #expect(driver.send(.fileResultsUpdated(query: "inhire", items: [file])).isEmpty)

        let refinedView = try Fixture.firstPresentedView(driver.send(.queryChanged("inhi")))
        let refined = try #require(Fixture.searchView(refinedView))
        #expect(refined.emptyMessage == "Searching files…")
        #expect(refined.sections.isEmpty)
        #expect(refined.selected == nil)
        #expect(driver.send(.fileResultsUpdated(query: "inhire", items: [file])).isEmpty)
        #expect(driver.state.launcher?.mode == .fileSearch(FileSearchState(
            returnQuery: "inhire",
            query: "inhi",
            selected: nil,
            results: .loading
        )))

        let refinedItem = Fixture.fileItem("inhi.txt")
        let refinedEffects = driver.send(.fileResultsUpdated(query: "inhi", items: [refinedItem]))
        let refinedSearch = try #require(Fixture.searchView(try Fixture.firstPresentedView(refinedEffects)))
        #expect(refinedSearch.sections.first?.rows.map(\.id) == [.file(refinedItem.path)])
        #expect(refinedSearch.selected == .file(refinedItem.path))
        #expect(driver.state.launcher?.mode == .fileSearch(FileSearchState(
            returnQuery: "inhire",
            query: "inhi",
            selected: .file(refinedItem.path),
            results: .loaded([refinedItem])
        )))
    }

    @Test func fileResultsUpdatedIsIgnoredInOtherModes() throws {
        let file = Fixture.fileItem("resize.txt")
        var argument = LauncherDriver()
        _ = argument.send(.hotkeyPressed(Fixture.probe()))
        _ = argument.send(.queryChanged("resize"))
        _ = argument.send(.submit)
        let argumentMode = argument.state.launcher?.mode
        #expect(argumentMode == .argument(ArgumentState(command: .resizeWindow, returnQuery: "resize", text: "")))
        #expect(argument.send(.fileResultsUpdated(query: "resize", items: [file])).isEmpty)
        #expect(argument.state.launcher?.mode == argumentMode)

        var onboarding = LauncherDriver()
        let denied = FocusProbe(
            accessibility: .denied,
            frontmost: .noWindow(pid: 42),
            displays: Fixture.layout,
            pointer: CGPoint(x: 700, y: 500),
            previousApp: 42
        )
        _ = onboarding.send(.hotkeyPressed(denied))
        #expect(onboarding.send(.fileResultsUpdated(query: "resize", items: [file])).isEmpty)
        #expect(onboarding.state.launcher?.mode == .onboarding(OnboardingState()))
    }

    @Test func fileSearchRowsRankByScoreThenCaseInsensitiveNamePathAndOriginalOrder() throws {
        let files = [
            Fixture.fileItem("xreport.txt"),
            Fixture.fileItem("my report.pdf"),
            Fixture.fileItem("report.pdf"),
            Fixture.fileItem("report")
        ]
        let ranked = SearchResults.fileSearchRows(query: "report", files: files)
        #expect(ranked.map(\.title) == ["report", "report.pdf", "my report.pdf", "xreport.txt"])
        #expect(ranked.allSatisfy { row in
            if case .file = row.kind { return true }
            return false
        })
        #expect(SearchResults.fileSearchRows(query: "report", files: [Fixture.fileItem("notes.txt")]).isEmpty)
        #expect(SearchResults.fileSearchRows(query: "", files: files).isEmpty)

        let zeta = Fixture.fileItem("zeta report.txt")
        let alpha = Fixture.fileItem("Alpha report.txt")
        let nameTie = SearchResults.fileSearchRows(query: "report", files: [zeta, alpha])
        #expect(nameTie.map(\.title) == ["Alpha report.txt", "zeta report.txt"])

        let pathZ = FileItem(path: "~/Z/report.txt", name: "report.txt", directory: "~/Z", isDirectory: false)
        let pathA = FileItem(path: "~/A/report.txt", name: "report.txt", directory: "~/A", isDirectory: false)
        let pathTie = SearchResults.fileSearchRows(query: "report.txt", files: [pathZ, pathA])
        #expect(pathTie.map(\.id) == [.file(pathA.path), .file(pathZ.path)])

        let first = FileItem(path: "~/A/report.txt", name: "report.txt", directory: "~/A", isDirectory: true)
        let second = FileItem(path: "~/A/report.txt", name: "report.txt", directory: "~/A", isDirectory: false)
        let orderTie = SearchResults.fileSearchRows(query: "report.txt", files: [first, second])
        #expect(orderTie.map(\.kind) == [.file(first), .file(second)])
    }

    @Test func fileSearchRowsCapAtFortyKeepingHighestScores() {
        let matches = (0..<45).map { Fixture.fileItem(String(format: "zreport-%02d.txt", $0)) }
        let exact = Fixture.fileItem("zreport")
        let rows = SearchResults.fileSearchRows(query: "zreport", files: matches + [exact])
        #expect(rows.count == 40)
        #expect(rows.first?.title == "zreport")
        #expect(rows.dropFirst().map(\.title) == (0..<39).map { String(format: "zreport-%02d.txt", $0) })
    }

    @Test func fileSearchSelectionMovesToTopHitKeepsExplicitAndFallsBack() throws {
        var driver = LauncherDriver()
        _ = driver.send(.hotkeyPressed(Fixture.probe()))
        _ = driver.send(.queryChanged("znotes"))
        _ = driver.send(.highlight(.fileSearch))
        _ = driver.send(.submit)
        let a = Fixture.fileItem("znotes-a.txt")
        let m = Fixture.fileItem("znotes-m.txt")
        let z = Fixture.fileItem("znotes-z.txt")

        let first = try Fixture.firstPresentedView(driver.send(.fileResultsUpdated(query: "znotes", items: [z])))
        #expect(try #require(Fixture.searchView(first)).selected == .file(z.path))

        let topHit = try Fixture.firstPresentedView(driver.send(.fileResultsUpdated(query: "znotes", items: [z, a])))
        let topHitSearch = try #require(Fixture.searchView(topHit))
        #expect(topHitSearch.sections.first?.rows.map(\.id) == [.file(a.path), .file(z.path)])
        #expect(topHitSearch.selected == .file(a.path))

        _ = try Fixture.firstPresentedView(driver.send(.highlight(.file(z.path))))
        let kept = try Fixture.firstPresentedView(driver.send(.fileResultsUpdated(query: "znotes", items: [z, a, m])))
        let keptSearch = try #require(Fixture.searchView(kept))
        #expect(keptSearch.sections.first?.rows.map(\.id) == [.file(a.path), .file(m.path), .file(z.path)])
        #expect(keptSearch.selected == .file(z.path))

        let fellBack = try Fixture.firstPresentedView(driver.send(.fileResultsUpdated(query: "znotes", items: [a, m])))
        let fellBackSearch = try #require(Fixture.searchView(fellBack))
        #expect(fellBackSearch.sections.first?.rows.map(\.id) == [.file(a.path), .file(m.path)])
        #expect(fellBackSearch.selected == .file(a.path))
    }

    @Test func repeatedQueryChangeForCurrentFileQueryIsIgnored() throws {
        var driver = LauncherDriver()
        _ = driver.send(.hotkeyPressed(Fixture.probe()))
        _ = driver.send(.queryChanged("report"))
        _ = driver.send(.highlight(.fileSearch))
        _ = driver.send(.submit)
        let file = Fixture.fileItem("report.txt")
        _ = driver.send(.fileResultsUpdated(query: "report", items: [file]))
        let loadedView = try #require(driver.state.launcherView)

        #expect(driver.send(.queryChanged("report")).isEmpty)
        #expect(driver.state.launcherView == loadedView)
        #expect(driver.state.launcher?.mode == .fileSearch(FileSearchState(
            returnQuery: "report",
            query: "report",
            selected: .file(file.path),
            results: .loaded([file])
        )))
    }

    @Test func queryRefinementResetsLoadingAndShowsMinimumEmptyAndNoFilesMessages() throws {
        var driver = LauncherDriver()
        _ = driver.send(.hotkeyPressed(Fixture.probe()))
        _ = driver.send(.queryChanged("report"))
        _ = driver.send(.highlight(.fileSearch))
        _ = driver.send(.submit)
        let file = Fixture.fileItem("report.txt")
        let loadedView = try Fixture.firstPresentedView(driver.send(.fileResultsUpdated(query: "report", items: [file])))
        #expect(try #require(Fixture.searchView(loadedView)).selected == .file(file.path))

        let refinedView = try Fixture.firstPresentedView(driver.send(.queryChanged("re")))
        let refined = try #require(Fixture.searchView(refinedView))
        #expect(refined.query == "re")
        #expect(refined.sections.isEmpty)
        #expect(refined.selected == nil)
        #expect(refined.emptyMessage == "Searching files…")
        #expect(refined.emptyHint == nil)
        #expect(refined.placeholder == "Search files")
        #expect(refined.hints == ["↑↓ Navigate", "↵ Open", "esc Back"])
        #expect(driver.state.launcher?.mode == .fileSearch(FileSearchState(
            returnQuery: "report",
            query: "re",
            selected: nil,
            results: .loading
        )))

        let shortView = try Fixture.firstPresentedView(driver.send(.queryChanged(" r ")))
        let short = try #require(Fixture.searchView(shortView))
        #expect(short.query == " r ")
        #expect(short.sections.isEmpty)
        #expect(short.selected == nil)
        #expect(short.emptyMessage == "Type at least 2 characters to search files.")
        #expect(driver.state.launcher?.mode == .fileSearch(FileSearchState(
            returnQuery: "report",
            query: " r ",
            selected: nil,
            results: .loaded([])
        )))
        #expect(driver.send(.moveSelection(.down)).isEmpty)
        #expect(driver.send(.highlight(.file(file.path))).isEmpty)
        #expect(driver.send(.submit).isEmpty)

        let searchingView = try Fixture.firstPresentedView(driver.send(.queryChanged(" re ")))
        let searching = try #require(Fixture.searchView(searchingView))
        #expect(searching.emptyMessage == "Searching files…")
        #expect(driver.state.launcher?.mode == .fileSearch(FileSearchState(
            returnQuery: "report",
            query: " re ",
            selected: nil,
            results: .loading
        )))

        let emptyEffects = driver.send(.fileResultsUpdated(query: " re ", items: []))
        let emptyView = try Fixture.firstPresentedView(emptyEffects)
        let empty = try #require(Fixture.searchView(emptyView))
        #expect(empty.query == " re ")
        #expect(empty.sections.isEmpty)
        #expect(empty.selected == nil)
        #expect(empty.emptyMessage == "No files for \"re\".")
        #expect(driver.state.launcher?.mode == .fileSearch(FileSearchState(
            returnQuery: "report",
            query: " re ",
            selected: nil,
            results: .loaded([])
        )))

        let loadedEffects = driver.send(.fileResultsUpdated(query: " re ", items: [file]))
        let loaded = try #require(Fixture.searchView(try Fixture.firstPresentedView(loadedEffects)))
        #expect(loaded.query == " re ")
        #expect(loaded.sections.first?.title == nil)
        #expect(loaded.sections.first?.rows.map(\.id) == [.file(file.path)])
        #expect(loaded.selected == .file(file.path))
        #expect(loaded.emptyMessage == nil)
        #expect(driver.state.launcher?.mode == .fileSearch(FileSearchState(
            returnQuery: "report",
            query: " re ",
            selected: .file(file.path),
            results: .loaded([file])
        )))
    }

    @Test func fileSearchNavigationAndHighlightWalkCurrentFileRows() throws {
        var driver = LauncherDriver()
        _ = driver.send(.hotkeyPressed(Fixture.probe()))
        _ = driver.send(.queryChanged("znotes"))
        _ = driver.send(.highlight(.fileSearch))
        _ = driver.send(.submit)
        let fileA = Fixture.fileItem("znotes-a.txt")
        let fileM = Fixture.fileItem("znotes-m.txt")
        let fileZ = Fixture.fileItem("znotes-z.txt")
        let items = [fileZ, fileM, fileA]
        let loadedView = try Fixture.firstPresentedView(driver.send(.fileResultsUpdated(query: "znotes", items: items)))
        let loaded = try #require(Fixture.searchView(loadedView))
        #expect(loaded.sections.first?.rows.map(\.id) == [.file(fileA.path), .file(fileM.path), .file(fileZ.path)])
        #expect(loaded.selected == .file(fileA.path))

        let down1 = try Fixture.firstPresentedView(driver.send(.moveSelection(.down)))
        #expect(try #require(Fixture.searchView(down1)).selected == .file(fileM.path))
        let down2 = try Fixture.firstPresentedView(driver.send(.moveSelection(.down)))
        #expect(try #require(Fixture.searchView(down2)).selected == .file(fileZ.path))
        let downWrap = try Fixture.firstPresentedView(driver.send(.moveSelection(.down)))
        #expect(try #require(Fixture.searchView(downWrap)).selected == .file(fileA.path))
        let upWrap = try Fixture.firstPresentedView(driver.send(.moveSelection(.up)))
        #expect(try #require(Fixture.searchView(upWrap)).selected == .file(fileZ.path))

        let hovered = try Fixture.firstPresentedView(driver.send(.highlight(.file(fileM.path))))
        #expect(try #require(Fixture.searchView(hovered)).selected == .file(fileM.path))
        let expectedState = FileSearchState(
            returnQuery: "znotes",
            query: "znotes",
            selected: .file(fileM.path),
            results: .loaded(items)
        )
        #expect(driver.state.launcher?.mode == .fileSearch(expectedState))
        #expect(driver.send(.highlight(.file("missing"))).isEmpty)
        #expect(driver.send(.highlight(.fileSearch)).isEmpty)
        #expect(driver.send(.highlight(.command(.leftHalf))).isEmpty)
        #expect(driver.state.launcher?.mode == .fileSearch(expectedState))
    }

    @Test func fileSearchSubmitWithNoRowsEmitsNothing() throws {
        var driver = LauncherDriver()
        _ = driver.send(.hotkeyPressed(Fixture.probe()))
        _ = driver.send(.queryChanged("znotes"))
        _ = driver.send(.highlight(.fileSearch))
        _ = driver.send(.submit)
        let loadingMode = driver.state.launcher?.mode
        #expect(driver.send(.submit).isEmpty)
        #expect(driver.state.launcher?.mode == loadingMode)
        #expect(driver.state.launcher != nil)

        let emptyView = try Fixture.firstPresentedView(driver.send(.fileResultsUpdated(query: "znotes", items: [])))
        #expect(try #require(Fixture.searchView(emptyView)).emptyMessage == "No files for \"znotes\".")
        #expect(driver.send(.submit).isEmpty)
        #expect(driver.state.launcher != nil)

        let shortView = try Fixture.firstPresentedView(driver.send(.queryChanged("z")))
        #expect(try #require(Fixture.searchView(shortView)).emptyMessage == "Type at least 2 characters to search files.")
        #expect(driver.send(.submit).isEmpty)
        #expect(driver.state.launcher != nil)
    }

    @Test func escapeRestoresRawReturnQueryWithActionRowSelected() throws {
        var driver = LauncherDriver()
        _ = driver.send(.hotkeyPressed(Fixture.probe(previousApp: 501)))
        let rootView = try Fixture.firstPresentedView(driver.send(.queryChanged("  inhire  ")))
        let root = try #require(Fixture.searchView(rootView))
        #expect(root.selected == .fileSearch)
        #expect(root.query == "  inhire  ")

        _ = try Fixture.firstPresentedView(driver.send(.submit))
        _ = driver.send(.queryChanged("inhi"))
        let escaped = driver.send(.escape)
        #expect(escaped.count == 1)
        let view = try Fixture.firstPresentedView(escaped)
        let search = try #require(Fixture.searchView(view))
        #expect(search.query == "  inhire  ")
        #expect(search.selected == .fileSearch)
        #expect(search.sections.first?.rows.map(\.id) == [.fileSearch, .webSearch])
        #expect(search.placeholder == "Search apps, files, and commands")
        #expect(search.emptyHint == "Try \"safari\", \"left\", or \"2+2\".")
        #expect(driver.state.launcher?.mode == .search(SearchState(query: "  inhire  ", selected: .fileSearch)))
        #expect(driver.state.launcher?.previousApp == 501)
    }

    @Test func lostFocusInFileSearchModeDismissesWithoutRefocus() throws {
        var driver = LauncherDriver()
        _ = driver.send(.hotkeyPressed(Fixture.probe(previousApp: 501)))
        _ = driver.send(.queryChanged("inhire"))
        _ = driver.send(.highlight(.fileSearch))
        _ = driver.send(.submit)
        #expect(driver.state.launcher?.mode == .fileSearch(FileSearchState(
            returnQuery: "inhire",
            query: "inhire",
            selected: nil,
            results: .loading
        )))
        #expect(driver.send(.launcherLostFocus) == [.dismissLauncher(refocus: nil)])
        #expect(driver.state.launcher == nil)
        #expect(driver.state.launcherView == nil)
    }

    @Test func ambientCatalogUpdatesWhileInFileSearchModeDoNotRebuildRows() throws {
        var driver = LauncherDriver()
        _ = driver.send(.hotkeyPressed(Fixture.probe()))
        _ = driver.send(.queryChanged("zapp"))
        _ = driver.send(.highlight(.fileSearch))
        _ = driver.send(.submit)
        let file = Fixture.fileItem("zapp.txt")
        let loadedView = try Fixture.firstPresentedView(driver.send(.fileResultsUpdated(query: "zapp", items: [file])))
        #expect(try #require(Fixture.searchView(loadedView)).sections.first?.rows.map(\.id) == [.file(file.path)])
        let modeBefore = driver.state.launcher?.mode

        let zapp = Fixture.app("Zapp", id: "app-zapp")
        #expect(driver.send(.applicationsUpdated([zapp])).isEmpty)
        #expect(driver.send(.settingsPanesUpdated([Fixture.setting("Zapp Setting", id: "setting-zapp")])).isEmpty)
        #expect(driver.state.launcher?.mode == modeBefore)
        #expect(driver.state.launcherView == loadedView)

        let escaped = driver.send(.escape)
        let search = try #require(Fixture.searchView(try Fixture.firstPresentedView(escaped)))
        #expect(search.query == "zapp")
        #expect(search.sections.first?.rows.map(\.id) == [
            .application(zapp.id),
            .setting("setting-zapp"),
            .fileSearch
        ])
        #expect(search.selected == .fileSearch)
        #expect(driver.state.launcher?.mode == .search(SearchState(query: "zapp", selected: .fileSearch)))
    }
}
