import Foundation
import Testing
@testable import VelaCore

@Suite("System action search")
struct SystemActionTests {
    @Test func systemActionMetadataMatchesContract() {
        #expect(SystemAction.allCases == [.shutDown, .restart, .lock])
        #expect(SystemAction.shutDown.rawValue == "shut-down")
        #expect(SystemAction.restart.rawValue == "restart")
        #expect(SystemAction.lock.rawValue == "lock")
        #expect(SystemAction.shutDown.title == "Shut Down")
        #expect(SystemAction.restart.title == "Restart")
        #expect(SystemAction.lock.title == "Lock")
        #expect(SystemAction.shutDown.keywords == ["shutdown", "shut down", "power off", "turn off", "power down"])
        #expect(SystemAction.restart.keywords == ["restart", "reboot", "restart mac", "reboot mac"])
        #expect(SystemAction.lock.keywords == ["lock", "lock mac", "lock computer"])
        #expect(SystemAction.shutDown.categoryTitle == "System")
        #expect(SystemAction.restart.categoryTitle == "System")
        #expect(SystemAction.lock.categoryTitle == "System")
        #expect(SystemAction.shutDown.symbolOverride == nil)
        #expect(SystemAction.restart.symbolOverride == nil)
        #expect(SystemAction.lock.symbolOverride == "lock.fill")
        #expect(SystemAction.shutDown.requiresConfirmation)
        #expect(SystemAction.restart.requiresConfirmation)
        #expect(!SystemAction.lock.requiresConfirmation)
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
        #expect(FuzzySearch.score(query: "lock", action: .lock) == 12160)
        #expect(FuzzySearch.score(query: "lock mac", action: .lock) == 15040)
        #expect(FuzzySearch.score(query: "lock computer", action: .lock) == 15040)
        #expect(FuzzySearch.score(query: "mac", action: .lock) == 3000)

        #expect(FuzzySearch.score(query: "zzz", action: .shutDown) == nil)
        #expect(FuzzySearch.score(query: "zzz", action: .restart) == nil)
        #expect(FuzzySearch.score(query: "zzz", action: .lock) == nil)
        #expect(FuzzySearch.score(query: "", action: .shutDown) == nil)
        #expect(FuzzySearch.score(query: "   ", action: .restart) == nil)
        #expect(FuzzySearch.score(query: "   ", action: .lock) == nil)
        #expect(FuzzySearch.score(query: "shut zzz", action: .shutDown) == nil)
        #expect(FuzzySearch.score(query: "wifi", action: .shutDown) == nil)
        #expect(FuzzySearch.score(query: "reboot", action: .shutDown) == nil)
        #expect(FuzzySearch.score(query: "shutdown", action: .restart) == nil)
        #expect(FuzzySearch.score(query: "mac", action: .shutDown) == nil)
        #expect(FuzzySearch.score(query: "lock", action: .shutDown) == nil)
        #expect(FuzzySearch.score(query: "lock screen", action: .lock) == nil)
        #expect(FuzzySearch.score(query: "screen", action: .lock) == nil)
    }

    @Test func actionScoringFoldsCaseWhitespaceAndHyphens() {
        #expect(FuzzySearch.score(query: "  SHUT   DOWN  ", action: .shutDown) == 14560)
        #expect(FuzzySearch.score(query: "SHUT\tDOWN", action: .shutDown) == 14560)
        #expect(FuzzySearch.score(query: "shut-down", action: .shutDown) == 14400)
        #expect(FuzzySearch.score(query: "  ReBoOt  ", action: .restart) == 6040)
        #expect(FuzzySearch.score(query: "RESTART MAC", action: .restart) == 15040)
        #expect(FuzzySearch.score(query: "  LoCk  ", action: .lock) == 12160)
        #expect(FuzzySearch.score(query: "LOCK\tMAC", action: .lock) == 15040)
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

        let lockRows = SearchResults.sections(catalog: catalog, recents: [], query: "lock").flatMap(\.rows)
        let lockRow = try #require(lockRows.first { $0.id == .systemAction(.lock) })
        #expect(lockRow.id == .systemAction(.lock))
        #expect(lockRow.kind == .systemAction(.lock))
        #expect(lockRow.title == "Lock")
        #expect(lockRow.subtitle == nil)
        #expect(lockRow.categoryTitle == "System")

        #expect(SearchResults.firstRowID(catalog: catalog, recents: [], query: "shutdown") == .systemAction(.shutDown))
        #expect(SearchResults.firstRowID(catalog: catalog, recents: [], query: "reboot") == .systemAction(.restart))
        #expect(SearchResults.firstRowID(catalog: catalog, recents: [], query: "lock") == .systemAction(.lock))
    }

    @Test func lockActionRanksAheadOfLockScreenSettingAndLockScreenMatchesSetting() throws {
        let catalog = CommandCatalog()
        let setting = SystemSettingItem(
            id: "com.apple.Lock-Screen-Settings.extension",
            name: "Lock Screen",
            keywords: ["lock screen", "login"]
        )

        #expect(FuzzySearch.score(query: "lock", action: .lock) == 12160)
        #expect(FuzzySearch.score(query: "lock", setting: setting) == 8460)
        #expect(FuzzySearch.score(query: "lock screen", action: .lock) == nil)
        #expect(FuzzySearch.score(query: "lock screen", setting: setting) == 14560)

        let lockRows = SearchResults.sections(
            catalog: catalog,
            recents: [],
            query: "lock",
            settings: [setting]
        ).flatMap(\.rows)
        #expect(lockRows.map(\.id) == [
            .systemAction(.lock),
            .setting(setting.id),
            .fileSearch
        ])
        let settingRow = try #require(lockRows.first { $0.id == .setting(setting.id) })
        #expect(settingRow.kind == .setting(setting))
        #expect(settingRow.title == "Lock Screen")
        #expect(settingRow.categoryTitle == "Setting")
        #expect(SearchResults.firstRowID(
            catalog: catalog,
            recents: [],
            query: "lock",
            settings: [setting]
        ) == .systemAction(.lock))

        let locRows = SearchResults.sections(
            catalog: catalog,
            recents: [],
            query: "loc",
            settings: [setting]
        ).flatMap(\.rows)
        #expect(locRows.map(\.id) == [
            .systemAction(.lock),
            .setting(setting.id),
            .command(.moveWindow),
            .fileSearch
        ])
        #expect(SearchResults.firstRowID(
            catalog: catalog,
            recents: [],
            query: "loc",
            settings: [setting]
        ) == .systemAction(.lock))

        let settingRows = SearchResults.sections(
            catalog: catalog,
            recents: [],
            query: "lock screen",
            settings: [setting]
        ).flatMap(\.rows)
        #expect(settingRows.map(\.id) == [.setting(setting.id), .fileSearch])
        #expect(!settingRows.contains { $0.id == .systemAction(.lock) })
        #expect(SearchResults.firstRowID(
            catalog: catalog,
            recents: [],
            query: "lock screen",
            settings: [setting]
        ) == .setting(setting.id))
    }

    @Test func systemActionMatchesSuppressWebFallback() {
        let catalog = CommandCatalog()

        let bare = SearchResults.sections(catalog: catalog, recents: [], query: "zzzz").flatMap(\.rows)
        #expect(bare.map(\.id) == [.fileSearch, .webSearch])

        let cases: [(String, SystemAction)] = [
            ("shutdown", .shutDown),
            ("reboot", .restart),
            ("power off", .shutDown),
            ("restart mac", .restart),
            ("lock", .lock)
        ]
        for (query, action) in cases {
            let rows = SearchResults.sections(catalog: catalog, recents: [], query: query).flatMap(\.rows)
            #expect(rows.map(\.id) == [.systemAction(action), .fileSearch], "query \(query)")
            #expect(!rows.contains { $0.id == .webSearch }, "query \(query)")
        }
    }

    @Test func mergeTieOrderingRespectsPriorityAndAppendsFileSearchAction() throws {
        let catalog = CommandCatalog()
        let app = Fixture.app("Shut Down", id: "app-shut-down")
        let setting = Fixture.setting("Shut Down", id: "setting-shut-down")

        #expect(FuzzySearch.score(query: "down shut", action: .shutDown) == 14400)
        #expect(FuzzySearch.score(query: "down shut", application: app) == 14400)
        #expect(FuzzySearch.score(query: "down shut", setting: setting) == 14400)

        let rows = SearchResults.sections(
            catalog: catalog,
            recents: [],
            query: "down shut",
            applications: [app],
            settings: [setting]
        ).flatMap(\.rows)
        #expect(rows.map(\.id) == [
            .systemAction(.shutDown),
            .application(app.id),
            .setting(setting.id),
            .fileSearch
        ])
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
        #expect(rows.count == 41)
        #expect(rows.first?.id == .systemAction(.shutDown))
        #expect(rows.dropFirst().dropLast().map(\.title) == (0..<39).map { String(format: "Shut Down %02d", $0) })
        #expect(rows.last?.id == .fileSearch)
    }

    @Test func submittingSystemActionEmitsRunActionAndClearsState() throws {
        let cases: [(SystemAction, String)] = [
            (.shutDown, "shutdown"),
            (.restart, "reboot"),
            (.lock, "lock")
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
