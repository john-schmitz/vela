import Foundation
import Testing
@testable import VelaCore

@Suite("System action search")
struct SystemActionTests {
    @Test func systemActionMetadataMatchesContract() {
        #expect(SystemAction.allCases == [.shutDown, .restart])
        #expect(SystemAction.shutDown.rawValue == "shut-down")
        #expect(SystemAction.restart.rawValue == "restart")
        #expect(SystemAction.shutDown.title == "Shut Down")
        #expect(SystemAction.restart.title == "Restart")
        #expect(SystemAction.shutDown.keywords == ["shutdown", "shut down", "power off", "turn off", "power down"])
        #expect(SystemAction.restart.keywords == ["restart", "reboot", "restart mac", "reboot mac"])
        #expect(SystemAction.shutDown.categoryTitle == "System")
        #expect(SystemAction.restart.categoryTitle == "System")
    }

    @Test func actionScoringUsesTitleWeightKeywordsAndWholeQueryBonuses() {
        #expect(FuzzySearch.score(query: "shut down", action: .shutDown) == 14560)
        #expect(FuzzySearch.score(query: "shut", action: .shutDown) == 8460)
        #expect(FuzzySearch.score(query: "down", action: .shutDown) == 6000)
        #expect(FuzzySearch.score(query: "off", action: .shutDown) == 3000)
        #expect(FuzzySearch.score(query: "shutdown", action: .shutDown) == 6040)
        #expect(FuzzySearch.score(query: "power off", action: .shutDown) == 7240)
        #expect(FuzzySearch.score(query: "turn off", action: .shutDown) == 7240)
        #expect(FuzzySearch.score(query: "down shut", action: .shutDown) == 14400)
        #expect(FuzzySearch.score(query: "restart", action: .restart) == 12160)
        #expect(FuzzySearch.score(query: "restart mac", action: .restart) == 15040)
        #expect(FuzzySearch.score(query: "reboot", action: .restart) == 6040)
        #expect(FuzzySearch.score(query: "reboot mac", action: .restart) == 9040)
        #expect(FuzzySearch.score(query: "mac", action: .restart) == 3000)

        #expect(FuzzySearch.score(query: "zzz", action: .shutDown) == nil)
        #expect(FuzzySearch.score(query: "zzz", action: .restart) == nil)
        #expect(FuzzySearch.score(query: "", action: .shutDown) == nil)
        #expect(FuzzySearch.score(query: "   ", action: .restart) == nil)
        #expect(FuzzySearch.score(query: "shut zzz", action: .shutDown) == nil)
        #expect(FuzzySearch.score(query: "wifi", action: .shutDown) == nil)
        #expect(FuzzySearch.score(query: "reboot", action: .shutDown) == nil)
        #expect(FuzzySearch.score(query: "shutdown", action: .restart) == nil)
        #expect(FuzzySearch.score(query: "mac", action: .shutDown) == nil)
    }

    @Test func actionScoringFoldsCaseWhitespaceAndHyphens() {
        #expect(FuzzySearch.score(query: "  SHUT   DOWN  ", action: .shutDown) == 14560)
        #expect(FuzzySearch.score(query: "SHUT\tDOWN", action: .shutDown) == 14560)
        #expect(FuzzySearch.score(query: "shut-down", action: .shutDown) == 14400)
        #expect(FuzzySearch.score(query: "  ReBoOt  ", action: .restart) == 6040)
        #expect(FuzzySearch.score(query: "RESTART MAC", action: .restart) == 15040)
    }

    @Test func systemActionRowExposesContractFields() throws {
        let catalog = CommandCatalog()

        let shutDownRows = SearchResults.sections(catalog: catalog, recents: [], query: "shutdown").flatMap(\.rows)
        let shutDownRow = try #require(shutDownRows.first { $0.id == .systemAction(.shutDown) })
        #expect(shutDownRow.id == .systemAction(.shutDown))
        #expect(shutDownRow.kind == .systemAction(.shutDown))
        #expect(shutDownRow.title == "Shut Down")
        #expect(shutDownRow.subtitle == nil)
        #expect(shutDownRow.categoryTitle == "System")

        let restartRows = SearchResults.flatRows(catalog: catalog, recents: [], query: "reboot")
        let restartRow = try #require(restartRows.first { $0.id == .systemAction(.restart) })
        #expect(restartRow.id == .systemAction(.restart))
        #expect(restartRow.kind == .systemAction(.restart))
        #expect(restartRow.title == "Restart")
        #expect(restartRow.subtitle == nil)
        #expect(restartRow.categoryTitle == "System")

        #expect(SearchResults.firstRowID(catalog: catalog, recents: [], query: "shutdown") == .systemAction(.shutDown))
        #expect(SearchResults.firstRowID(catalog: catalog, recents: [], query: "reboot") == .systemAction(.restart))
    }

    @Test func systemActionMatchesSuppressWebFallback() {
        let catalog = CommandCatalog()

        let bare = SearchResults.sections(catalog: catalog, recents: [], query: "zzzz").flatMap(\.rows)
        #expect(bare.map(\.id) == [.webSearch])

        let cases: [(String, SystemAction)] = [
            ("shutdown", .shutDown),
            ("reboot", .restart),
            ("power off", .shutDown),
            ("restart mac", .restart)
        ]
        for (query, action) in cases {
            let rows = SearchResults.sections(catalog: catalog, recents: [], query: query).flatMap(\.rows)
            #expect(rows.map(\.id) == [.systemAction(action)], "query \(query)")
            #expect(!rows.contains { $0.id == .webSearch }, "query \(query)")
        }
    }

    @Test func mergeTieOrderingRespectsPriorityAndFileCap() throws {
        let catalog = CommandCatalog()
        let app = Fixture.app("Shut Down", id: "app-shut-down")
        let setting = Fixture.setting("Shut Down", id: "setting-shut-down")
        let file = Fixture.fileItem("Shut Down")

        #expect(FuzzySearch.score(query: "down shut", action: .shutDown) == 14400)
        #expect(FuzzySearch.score(query: "down shut", application: app) == 14400)
        #expect(FuzzySearch.score(query: "down shut", setting: setting) == 14400)
        #expect(FuzzySearch.score(query: "down shut", file: file) == 12000)

        let rows = SearchResults.sections(
            catalog: catalog,
            recents: [],
            query: "down shut",
            applications: [app],
            settings: [setting],
            files: [file]
        ).flatMap(\.rows)
        #expect(rows.map(\.id) == [
            .application(app.id),
            .setting(setting.id),
            .systemAction(.shutDown),
            .file(file.path)
        ])

        let files = (0..<8).map { Fixture.fileItem("shutdown-\($0).txt") }
        let capped = SearchResults.sections(
            catalog: catalog,
            recents: [],
            query: "shutdown",
            files: files
        ).flatMap(\.rows)
        #expect(capped.count == 7)
        #expect(capped.prefix(6).map(\.id) == (0..<6).map { .file(files[$0].path) })
        #expect(capped.last?.id == .systemAction(.shutDown))
    }

    @Test func systemActionsCountTowardFortyRowCap() {
        let catalog = CommandCatalog()
        let apps = (0..<45).map { Fixture.app(String(format: "Shut Down %02d", $0)) }
        let rows = SearchResults.sections(
            catalog: catalog,
            recents: [],
            query: "shut down",
            applications: apps
        ).flatMap(\.rows)
        #expect(rows.count == 40)
        #expect(rows.first?.id == .systemAction(.shutDown))
        #expect(rows.dropFirst().map(\.title) == (0..<39).map { String(format: "Shut Down %02d", $0) })
    }

    @Test func submittingSystemActionEmitsRunActionAndClearsState() throws {
        let cases: [(SystemAction, String)] = [
            (.shutDown, "shutdown"),
            (.restart, "reboot")
        ]
        for (action, query) in cases {
            var driver = LauncherDriver(state: Fixture.state(hotkey: .cycle))
            _ = driver.invokeLauncher(query: "left", target: Fixture.target())
            #expect(driver.state.repeatState != nil)
            let historyBefore = driver.state.history
            let recentsBefore = driver.state.recents

            _ = driver.send(.hotkeyPressed(Fixture.probe(previousApp: 777)))
            let view = try Fixture.firstPresentedView(driver.send(.queryChanged(query)))
            let search = try #require(Fixture.searchView(view))
            #expect(search.selected == .systemAction(action))

            let submit = driver.send(.submit)
            #expect(submit == [
                .dismissLauncher(refocus: nil),
                .runSystemAction(action)
            ])
            #expect(driver.state.launcher == nil)
            #expect(driver.state.launcherView == nil)
            #expect(driver.state.repeatState == nil)
            #expect(driver.state.history == historyBefore)
            #expect(driver.state.recents == recentsBefore)
            #expect(driver.state.recents == [.leftHalf])
            #expect(driver.send(.operationFinished(OperationResult(id: OperationID(2), outcome: .succeeded(.applied)))).isEmpty)
            #expect(driver.state.history == historyBefore)
            #expect(driver.state.recents == recentsBefore)
        }
    }
}
