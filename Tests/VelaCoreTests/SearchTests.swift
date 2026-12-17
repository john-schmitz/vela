import CoreGraphics
import Foundation
import Testing
import VelaCore

@Suite("Search")
struct SearchTests {
    // MARK: - Normalization and tokens

    @Test func searchFoldsCaseAndDiacriticsInQueryAndFields() throws {
        let custom = Fixture.custom("cafe-corner", title: "Café Corner", keywords: ["Résumé"])
        var driver = LauncherDriver(state: Fixture.state(custom: [custom]))
        _ = driver.send(.hotkeyPressed(Fixture.probe()))

        for query in ["cafe", "CAFÉ", "café", "corner", "resume", "RÉSUMÉ"] {
            _ = driver.send(.queryChanged(query))
            let view = try #require(driver.state.launcherView)
            let search = try #require(Fixture.searchView(view))
            let rows = search.sections.flatMap(\.rows)
            #expect(rows.contains { $0.id == .command(custom.id) }, "query \(query) should match")
            if query != "corner" {
                #expect(rows.first?.id == .command(custom.id), "query \(query) should rank the custom first")
            }
        }

        _ = driver.send(.queryChanged("zzz"))
        let view = try #require(driver.state.launcherView)
        let search = try #require(Fixture.searchView(view))
        #expect(search.sections.flatMap(\.rows).map(\.id) == [.fileSearch, .webSearch])
        #expect(search.emptyMessage == nil)
        #expect(search.selected == .fileSearch)

        _ = driver.send(.queryChanged("!!!"))
        let actionView = try #require(driver.state.launcherView)
        let action = try #require(Fixture.searchView(actionView))
        #expect(action.sections.flatMap(\.rows).map(\.id) == [.fileSearch])
        #expect(action.emptyMessage == nil)
        #expect(action.selected == .fileSearch)

        _ = driver.send(.queryChanged("!"))
        let noneView = try #require(driver.state.launcherView)
        let none = try #require(Fixture.searchView(noneView))
        #expect(none.sections.isEmpty)
        #expect(none.emptyMessage == "No results for \"!\".")
        #expect(none.selected == nil)
    }

    @Test func querySplitsOnWhitespaceHyphenAndUnderscore() {
        let catalog = CommandCatalog()
        #expect(catalog.ranked(matching: "left-half").first == .leftHalf)
        #expect(catalog.ranked(matching: "left_half").first == .leftHalf)
        #expect(catalog.ranked(matching: "left half").first == .leftHalf)
        #expect(catalog.ranked(matching: "top_left").first == .topLeftQuarter)
        #expect(catalog.ranked(matching: "top-left").first == .topLeftQuarter)
        #expect(catalog.ranked(matching: "left  half").first == .leftHalf)
        #expect(catalog.ranked(matching: "zzz left").isEmpty)
        #expect(catalog.ranked(matching: "zzz").isEmpty)
        #expect(catalog.ranked(matching: "left quarter").contains(.topLeftQuarter))
        #expect(catalog.ranked(matching: "quarter left").contains(.topLeftQuarter))
    }

    // MARK: - Ranking

    @Test func titleFieldScoresRankExactPrefixBoundarySubstringThenSubsequence() {
        let customs = [
            Fixture.custom("over-big-tree", title: "Over Big Tree"),
            Fixture.custom("doorbit", title: "Doorbit"),
            Fixture.custom("dark-orbit", title: "Dark Orbit"),
            Fixture.custom("orbitron", title: "Orbitron"),
            Fixture.custom("orbit", title: "Orbit")
        ]
        let catalog = CommandCatalog(custom: customs)
        #expect(
            catalog.ranked(matching: "orbit") == [
                Fixture.id("orbit"),
                Fixture.id("orbitron"),
                Fixture.id("dark-orbit"),
                Fixture.id("doorbit"),
                Fixture.id("over-big-tree")
            ]
        )
    }

    @Test func wordBoundaryBeatsPlainSubstring() {
        let zetaOrbit = Fixture.custom("zeta-orbit", title: "Zeta-Orbit")
        let doorbit = Fixture.custom("doorbit", title: "Doorbit")
        let catalog = CommandCatalog(custom: [doorbit, zetaOrbit])
        #expect(catalog.ranked(matching: "orbit") == [zetaOrbit.id, doorbit.id])
    }

    @Test func subsequenceScoresBonusAdjacencyAndPenalizeLeadingSkips() {
        let customs = [
            Fixture.custom("orbit", title: "Orbit"),
            Fixture.custom("xobt", title: "Xobt"),
            Fixture.custom("obtain", title: "Obtain")
        ]
        let catalog = CommandCatalog(custom: customs)
        let ranked = catalog.ranked(matching: "obt")
        #expect(Array(ranked.prefix(3)) == [Fixture.id("obtain"), Fixture.id("xobt"), Fixture.id("orbit")])
        #expect(CommandCatalog().ranked(matching: "lhalf").first == .leftHalf)
    }

    @Test func titleOutranksKeywordWhichOutranksCategory() {
        let gamma = Fixture.custom("gamma", title: "Gamma", keywords: ["alpha zone"])
        let beta = Fixture.custom("beta", title: "Beta", keywords: ["alpha"])
        let alpha = Fixture.custom("alpha", title: "Alpha", keywords: ["zeta"])
        let catalog = CommandCatalog(custom: [gamma, beta, alpha])
        #expect(catalog.ranked(matching: "alpha") == [alpha.id, beta.id, gamma.id])
    }

    @Test func categoryTitleMatchesCommandsInCatalogOrder() {
        let builtins = CommandCatalog()
        #expect(builtins.ranked(matching: "halves") == [.leftHalf, .rightHalf, .topHalf, .bottomHalf])
        #expect(builtins.ranked(matching: "displays") == [.nextDisplay, .previousDisplay])
        #expect(builtins.ranked(matching: "window").first == .resizeWindow)

        let zeta = Fixture.custom("zeta-cmd", title: "Zeta")
        let acme = Fixture.custom("acme-cmd", title: "Acme")
        let customCatalog = CommandCatalog(custom: [zeta, acme])
        #expect(customCatalog.ranked(matching: "custom") == [zeta.id, acme.id])
    }

    @Test func wholeQueryBonusesPutExactTitleAbovePrefixAndReorderedTitle() {
        let reordered = Fixture.custom("orbit-dark", title: "Orbit Dark")
        let exact = Fixture.custom("dark-orbit", title: "Dark Orbit")
        let catalog = CommandCatalog(custom: [reordered, exact])
        #expect(catalog.ranked(matching: "dark orbit") == [exact.id, reordered.id])
        #expect(catalog.ranked(matching: "dark zzz").isEmpty)
    }

    @Test func builtinQueriesRankIntuitiveFirstChoices() {
        let catalog = CommandCatalog()
        #expect(catalog.ranked(matching: "left").first == .leftHalf)
        #expect(catalog.ranked(matching: "right").first == .rightHalf)
        #expect(catalog.ranked(matching: "top").first == .topHalf)
        #expect(catalog.ranked(matching: "bottom").first == .bottomHalf)
        #expect(catalog.ranked(matching: "center").first == .center)
        #expect(catalog.ranked(matching: "maximize").first == .maximize)
        #expect(catalog.ranked(matching: "maximize").prefix(2) == [.maximize, .maximizeHeight])
        #expect(catalog.ranked(matching: "reasonable").first == .reasonableSize)
        #expect(catalog.ranked(matching: "resize").first == .resizeWindow)
        #expect(catalog.ranked(matching: "move window").first == .moveWindow)
        #expect(catalog.ranked(matching: "restore").first == .restore)
        #expect(catalog.ranked(matching: "fullscreen").first == .toggleFullscreen)
        #expect(catalog.ranked(matching: "minimize").first == .minimizeDisplay)
        #expect(catalog.ranked(matching: "next desktop").first == .nextDesktop)
        #expect(catalog.ranked(matching: "previous desktop").first == .previousDesktop)
        #expect(catalog.ranked(matching: "next app window").first == .nextAppWindow)
        #expect(catalog.ranked(matching: "next display").first == .nextDisplay)
    }

    @Test func tiesPreserveCatalogOrder() {
        let catalog = CommandCatalog()
        let halves = catalog.ranked(matching: "half")
        #expect(Array(halves.prefix(4)) == [.leftHalf, .rightHalf, .topHalf, .bottomHalf])
        #expect(halves.count == 4)

        let customs = [
            Fixture.custom("same-b", title: "Same B", keywords: ["shared"]),
            Fixture.custom("same-a", title: "Same A", keywords: ["shared"])
        ]
        let customCatalog = CommandCatalog(custom: customs)
        let expected = customs.map(\.id)
        #expect(customCatalog.ranked(matching: "shared") == expected)
    }

    // MARK: - Empty query, sections, recents

    @Test func emptyQueryGroupsCategoriesInOrderAndAppendsCustomLast() throws {
        let notes = Fixture.custom("notes-corner", title: "Notes Corner")
        var driver = LauncherDriver(state: Fixture.state(custom: [notes]))
        let view = try Fixture.firstPresentedView(driver.send(.hotkeyPressed(Fixture.probe())))
        let search = try #require(Fixture.searchView(view))
        #expect(view.display == DisplayID(1))
        #expect(search.query == "")
        #expect(search.sections.map(\.title) == ["Window", "Halves", "Edges", "Thirds", "Fourths", "Quarters", "Sixths", "Displays", "Windows", "Spaces", "Custom"])
        #expect(search.sections.flatMap(\.rows).count == 54)
        #expect(search.sections.first?.rows.first?.id == .command(.toggleFullscreen))
        #expect(search.selected == .command(.toggleFullscreen))
        #expect(search.emptyMessage == nil)
        #expect(search.emptyHint == "Try \"safari\", \"left\", or \"2+2\".")
        #expect(search.placeholder == "Search apps, files, and commands")
        #expect(search.hints == ["↑↓ Navigate", "↵ Run", "esc Close"])
        #expect(search.sections.last?.rows.map(\.id) == [.command(notes.id)])

        let firstRow = try #require(search.sections.first?.rows.first)
        #expect(firstRow.id == .command(.toggleFullscreen))
        #expect(firstRow.kind == .command(.toggleFullscreen, .window))
        #expect(firstRow.title == "Toggle Fullscreen")
        #expect(firstRow.subtitle == nil)
        #expect(firstRow.categoryTitle == "Window")

        let resizeRow = try #require(search.sections.flatMap(\.rows).first { $0.id == .command(.resizeWindow) })
        #expect(resizeRow.kind == .command(.resizeWindow, .window))
        #expect(resizeRow.title == "Resize Window…")
        #expect(resizeRow.subtitle == nil)
        #expect(resizeRow.categoryTitle == "Window")
    }

    @Test func nonEmptyQueryProducesSingleUntitledSectionAndEmptyMessage() throws {
        var driver = LauncherDriver()
        _ = driver.send(.hotkeyPressed(Fixture.probe()))
        let matchedView = try Fixture.firstPresentedView(driver.send(.queryChanged("left")))
        let matched = try #require(Fixture.searchView(matchedView))
        #expect(matched.query == "left")
        #expect(matched.sections.count == 1)
        #expect(matched.sections.first?.title == nil)
        #expect(matched.sections.first?.rows.first?.id == .command(.leftHalf))
        #expect(matched.selected == .command(.leftHalf))
        #expect(matched.emptyMessage == nil)

        let webView = try Fixture.firstPresentedView(driver.send(.queryChanged("zzzz")))
        let web = try #require(Fixture.searchView(webView))
        #expect(web.sections.count == 1)
        #expect(web.sections.first?.title == nil)
        #expect(web.sections.first?.rows.map(\.id) == [.fileSearch, .webSearch])
        #expect(web.selected == .fileSearch)
        #expect(web.emptyMessage == nil)

        let emptyView = try Fixture.firstPresentedView(driver.send(.queryChanged("!")))
        let empty = try #require(Fixture.searchView(emptyView))
        #expect(empty.sections.isEmpty)
        #expect(empty.selected == nil)
        #expect(empty.emptyMessage == "No results for \"!\".")
    }

    @Test func whitespaceOnlyQueryShowsGroupedDefaults() throws {
        var driver = LauncherDriver()
        _ = driver.send(.hotkeyPressed(Fixture.probe()))
        let view = try Fixture.firstPresentedView(driver.send(.queryChanged("   ")))
        let search = try #require(Fixture.searchView(view))
        #expect(search.query == "   ")
        #expect(search.emptyMessage == nil)
        #expect(search.sections.first?.title == "Window")
        #expect(search.sections.flatMap(\.rows).count == 53)
        #expect(search.selected == .command(.toggleFullscreen))
    }

    @Test func recentsComeFirstDedupedCappedAtFiveAndExcludedFromCategories() throws {
        var driver = LauncherDriver()
        let target = Fixture.target()
        let runs: [(String, CommandID)] = [
            ("left", .leftHalf),
            ("right", .rightHalf),
            ("top", .topHalf),
            ("bottom", .bottomHalf),
            ("center", .center),
            ("maximize", .maximize)
        ]
        for (query, expected) in runs {
            let result = driver.invokeLauncher(query: query, target: target)
            let frame = try #require(WindowRunner.frame(for: result.submit))
            #expect(Fixture.operations(result.submit) == [.setFrame(Fixture.windowKey, frame)])
            #expect(driver.state.recents.first == expected)
        }
        #expect(driver.state.recents == [.maximize, .center, .bottomHalf, .topHalf, .rightHalf])

        let view = try Fixture.firstPresentedView(driver.send(.hotkeyPressed(Fixture.probe(pointer: CGPoint(x: 700, y: 500)))))
        let search = try #require(Fixture.searchView(view))
        let recentSection = try #require(search.sections.first)
        #expect(recentSection.title == "Recent")
        #expect(recentSection.rows.map(\.id) == [.command(.maximize), .command(.center), .command(.bottomHalf), .command(.topHalf), .command(.rightHalf)])
        #expect(search.selected == .command(.maximize))
        let flat = search.sections.flatMap(\.rows)
        #expect(flat.count == 53)
        #expect(Set(flat.map(\.id)).count == 53)
        let windowSection = try #require(search.sections.first { $0.title == "Window" })
        #expect(windowSection.rows.count == 10)
        #expect(!windowSection.rows.contains { $0.id == .command(.center) || $0.id == .command(.maximize) })
        let halvesSection = try #require(search.sections.first { $0.title == "Halves" })
        #expect(halvesSection.rows.map(\.id) == [.command(.leftHalf)])

        _ = driver.send(.hotkeyPressed(Fixture.probe()))
        let rerun = driver.invokeLauncher(query: "left", target: Fixture.target(frame: Fixture.leftHalfFrame))
        #expect(!Fixture.operations(rerun.submit).isEmpty)
        #expect(driver.state.recents == [.leftHalf, .maximize, .center, .bottomHalf, .topHalf])
    }

    @Test func deletedCustomRecentIsSkippedAndRemainingRecentsStillLead() throws {
        let notes = Fixture.custom("notes-corner", title: "Notes Corner")
        var driver = LauncherDriver(state: Fixture.state(custom: [notes]))
        let target = Fixture.target()
        _ = driver.invokeLauncher(query: "center", target: target)
        _ = driver.invokeLauncher(query: "notes", target: target)
        #expect(driver.state.recents == [notes.id, .center])
        _ = driver.send(.configReplaced(Config(), warnings: [], announce: .silent))

        let view = try Fixture.firstPresentedView(driver.send(.hotkeyPressed(Fixture.probe())))
        let search = try #require(Fixture.searchView(view))
        #expect(search.sections.first?.title == "Recent")
        #expect(search.sections.first?.rows.map(\.id) == [.command(.center)])
        #expect(!search.sections.flatMap(\.rows).contains { $0.id == .command(notes.id) })
        #expect(!search.sections.contains { $0.title == "Custom" })
        #expect(search.sections.flatMap(\.rows).count == 53)
    }

    @Test func deeplinkSuccessDoesNotAddRecents() {
        var driver = LauncherDriver()
        let result = driver.invokeDeeplink("vela://run?command=left-half", probe: Fixture.probe())
        #expect(Fixture.operations(result.effects).count == 1)
        #expect(driver.state.recents.isEmpty)
        #expect(Fixture.firstHUD(result.finish)?.text == "Left Half")
        #expect(driver.state.recents.isEmpty)
    }

    @Test func customCommandsAreSearchableByTitleAndKeywords() throws {
        let notes = Fixture.custom("notes-corner", title: "Notes Corner", keywords: ["scratch", "side"])
        var driver = LauncherDriver(state: Fixture.state(custom: [notes]))
        _ = driver.send(.hotkeyPressed(Fixture.probe()))
        for query in ["notes", "scratch"] {
            _ = driver.send(.queryChanged(query))
            let view = try #require(driver.state.launcherView)
            let search = try #require(Fixture.searchView(view))
            #expect(search.sections.first?.rows.first?.id == .command(notes.id), "query \(query)")
            #expect(search.selected == .command(notes.id))
        }
        for query in ["corner", "side"] {
            _ = driver.send(.queryChanged(query))
            let view = try #require(driver.state.launcherView)
            let search = try #require(Fixture.searchView(view))
            #expect(search.sections.flatMap(\.rows).contains { $0.id == .command(notes.id) }, "query \(query)")
        }
    }
}

private enum WindowRunner {
    static func frame(for effects: [Effect]) -> AXFrame? {
        for case .run(let operation, _, _) in effects {
            if case .setFrame(_, let frame) = operation { return frame }
        }
        return nil
    }
}
