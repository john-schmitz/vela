import CoreGraphics
import Foundation
import Testing
@testable import VelaCore

@Suite("System Settings search")
struct SystemSettingSearchTests {
    private static let appearance = SystemSettingItem(
        id: "com.apple.Appearance-Settings.extension",
        name: "Appearance",
        keywords: ["theme", "dark mode", "light mode", "accent color"]
    )

    private static let wifi = SystemSettingItem(
        id: "com.apple.wifi-settings-extension",
        name: "Wi‑Fi",
        keywords: ["wifi", "wi-fi", "wireless", "internet", "network"]
    )

    @Test func settingScoringUsesNameWeightKeywordsAndWholeQueryBonuses() {
        let appearance = Self.appearance
        #expect(FuzzySearch.score(query: "appearance", setting: appearance) == 12120)
        #expect(FuzzySearch.score(query: "app", setting: appearance) == 8460)
        #expect(FuzzySearch.score(query: "theme", setting: appearance) == 6040)
        #expect(FuzzySearch.score(query: "dark mode", setting: appearance) == 7240)
        #expect(FuzzySearch.score(query: "light mode", setting: appearance) == 7240)
        #expect(FuzzySearch.score(query: "dark", setting: appearance) == 4200)
        #expect(FuzzySearch.score(query: "dark theme", setting: appearance) == 10200)
        #expect(FuzzySearch.score(query: "dark zzz", setting: appearance) == nil)
        #expect(FuzzySearch.score(query: "wifi", setting: appearance) == nil)
        #expect(FuzzySearch.score(query: "bluetooth", setting: appearance) == nil)
        #expect(FuzzySearch.score(query: "", setting: appearance) == nil)
        #expect(FuzzySearch.score(query: "   ", setting: appearance) == nil)

        let misleading = SystemSettingItem(
            id: "com.apple.Appearance-Settings.extension",
            name: "Sound",
            keywords: ["audio"]
        )
        #expect(FuzzySearch.score(query: "appearance", setting: misleading) == nil)
        #expect(FuzzySearch.score(query: "extension", setting: misleading) == nil)
        #expect(FuzzySearch.score(query: "com.apple.appearance", setting: misleading) == nil)
        #expect(FuzzySearch.score(query: "audio", setting: misleading) == 6040)

        let networks = [
            Fixture.setting("Network", id: "com.apple.Network-Settings.extension"),
            Fixture.setting("Internet", id: "com.apple.Internet-Settings.extension", keywords: ["network"])
        ]
        #expect(FuzzySearch.score(query: "network", setting: networks[0]) == 12120)
        #expect(FuzzySearch.score(query: "network", setting: networks[1]) == 6040)
        let ranked = SearchResults.sections(catalog: CommandCatalog(), recents: [], query: "network", settings: networks)
            .flatMap(\.rows)
            .filter {
                if case .setting = $0.kind { return true }
                return false
            }
        #expect(ranked.map(\.id) == [.setting(networks[0].id), .setting(networks[1].id)])
    }

    @Test func settingScoringFoldsCaseDiacriticsAndMatchesKeywords() {
        let fixture = SystemSettingItem(id: "com.apple.wifi-settings-extension", name: "Wi‑Fi", keywords: ["wifi", "wireless", "network"])
        #expect(FuzzySearch.score(query: "wifi", setting: fixture) == 6040)
        #expect(FuzzySearch.score(query: "WI-FI", setting: fixture) != nil)
        #expect(FuzzySearch.score(query: "wireless", setting: fixture) == 6040)
        #expect(FuzzySearch.score(query: "network", setting: fixture) == 6040)
        #expect(FuzzySearch.score(query: "wifi wireless", setting: fixture) == 12000)
        #expect(FuzzySearch.score(query: "wifi zzz", setting: fixture) == nil)
        #expect(FuzzySearch.score(query: "cafe", setting: Fixture.setting("Café", id: "cafe")) == 12120)
        #expect(FuzzySearch.score(query: "dark mode", setting: Fixture.setting("Appearance", id: "appearance", keywords: ["dark mode"])) == 7240)
    }

    @Test func settingRowExposesContractFields() throws {
        let appearance = Self.appearance
        let rows = SearchResults.sections(catalog: CommandCatalog(), recents: [], query: "appearance", settings: [appearance])
            .flatMap(\.rows)
        let row = try #require(rows.first { $0.id == .setting(appearance.id) })
        #expect(row.id == .setting(appearance.id))
        #expect(row.kind == .setting(appearance))
        #expect(row.title == "Appearance")
        #expect(row.subtitle == nil)
        #expect(row.categoryTitle == "Setting")

        let flat = SearchResults.flatRows(catalog: CommandCatalog(), recents: [], query: "appearance", settings: [appearance])
        #expect(flat.contains { $0.id == .setting(appearance.id) })
        #expect(SearchResults.firstRowID(catalog: CommandCatalog(), recents: [], query: "appearance", settings: [appearance]) == .setting(appearance.id))
    }

    @Test func equalScoresOrderCommandThenApplicationThenSettingAndFileSearchLast() throws {
        let custom = Fixture.custom("zalpha-command", title: "Zed", keywords: ["zalpha", "zbeta"])
        let catalog = CommandCatalog(custom: [custom])
        let command = try #require(catalog[custom.id])
        let app = Fixture.app("x zalpha x zbeta", id: "app-zalpha")
        let setting = Fixture.setting("x zalpha x zbeta", id: "setting-zalpha")
        let file = Fixture.fileItem("zbeta zalpha")

        #expect(FuzzySearch.score(query: "zalpha zbeta", command: command) == 12000)
        #expect(FuzzySearch.score(query: "zalpha zbeta", application: app) == 12000)
        #expect(FuzzySearch.score(query: "zalpha zbeta", setting: setting) == 12000)
        #expect(FuzzySearch.score(query: "zalpha zbeta", file: file) == 12000)

        let rows = SearchResults.sections(
            catalog: catalog,
            recents: [],
            query: "zalpha zbeta",
            applications: [app],
            settings: [setting]
        ).flatMap(\.rows)
        #expect(rows.map(\.id) == [
            .command(custom.id),
            .application(app.id),
            .setting(setting.id),
            .fileSearch
        ])
        #expect(!rows.contains { $0.id == .file(file.path) })
    }

    @Test func settingTiesSortByCaseInsensitiveNameThenID() {
        let beta = Fixture.setting("zset beta", id: "setting-b")
        let alpha = Fixture.setting("Zset Alpha", id: "setting-a")
        let rows = SearchResults.sections(
            catalog: CommandCatalog(),
            recents: [],
            query: "zset",
            settings: [beta, alpha]
        ).flatMap(\.rows).filter {
            if case .setting = $0.kind { return true }
            return false
        }
        #expect(rows.map(\.id) == [.setting(alpha.id), .setting(beta.id)])

        let sameNameB = Fixture.setting("Zset Same", id: "setting-b")
        let sameNameA = Fixture.setting("Zset Same", id: "setting-a")
        let sameNameRows = SearchResults.sections(
            catalog: CommandCatalog(),
            recents: [],
            query: "zset same",
            settings: [sameNameB, sameNameA]
        ).flatMap(\.rows).filter {
            if case .setting = $0.kind { return true }
            return false
        }
        #expect(sameNameRows.map(\.id) == [.setting(sameNameA.id), .setting(sameNameB.id)])
    }

    @Test func settingMatchesSuppressWebFallback() throws {
        let catalog = CommandCatalog()
        let wifi = Self.wifi
        let appearance = Self.appearance

        let bare = SearchResults.sections(catalog: catalog, recents: [], query: "wifi").flatMap(\.rows)
        #expect(bare.map(\.id) == [.fileSearch, .webSearch])

        let wifiRows = SearchResults.sections(catalog: catalog, recents: [], query: "wifi", settings: [wifi]).flatMap(\.rows)
        #expect(wifiRows.map(\.id) == [.setting(wifi.id), .fileSearch])
        #expect(!wifiRows.contains { $0.id == .webSearch })

        let appearanceRows = SearchResults.sections(
            catalog: catalog,
            recents: [],
            query: "appearance",
            settings: [appearance]
        ).flatMap(\.rows)
        #expect(appearanceRows.first?.id == .setting(appearance.id))
        #expect(!appearanceRows.contains { $0.id == .webSearch })
    }

    @Test func settingsCountTowardFortyRowCap() {
        let catalog = CommandCatalog()

        let settings = (0..<45).map { index in
            Fixture.setting(String(format: "zbulk %02d", index), id: String(format: "setting-%02d", index))
        }
        let rows = SearchResults.sections(catalog: catalog, recents: [], query: "zbulk", settings: settings).flatMap(\.rows)
        #expect(rows.count == 41)
        #expect(rows.prefix(40).map(\.title) == (0..<40).map { String(format: "zbulk %02d", $0) })
        #expect(rows.last?.id == .fileSearch)

        let apps = (0..<20).map { index in
            Fixture.app(String(format: "zbulk app %02d", index))
        }
        let mixedSettings = (0..<25).map { index in
            Fixture.setting(String(format: "zbulk set %02d", index), id: String(format: "mixed-setting-%02d", index))
        }
        let mixed = SearchResults.sections(
            catalog: catalog,
            recents: [],
            query: "zbulk",
            applications: apps,
            settings: mixedSettings
        ).flatMap(\.rows)
        #expect(mixed.count == 41)
        #expect(mixed.prefix(20).map(\.title) == apps.map(\.name))
        #expect(mixed.dropFirst(20).prefix(20).map(\.title) == (0..<20).map { String(format: "zbulk set %02d", $0) })
        #expect(mixed.last?.id == .fileSearch)
    }

    @Test func settingsPanesUpdatedUpdatesRowsOnlyWhenSearchIsOpen() throws {
        var driver = LauncherDriver()
        let wifi = Self.wifi
        let appearance = Self.appearance
        let bluetooth = Fixture.setting("Bluetooth", id: "com.apple.BluetoothSettings", keywords: ["bluetooth"])

        #expect(driver.send(.settingsPanesUpdated([wifi])).isEmpty)
        #expect(driver.send(.settingsPanesUpdated([wifi])).isEmpty)

        let open = try Fixture.firstPresentedView(driver.send(.hotkeyPressed(Fixture.probe())))
        let before = try #require(Fixture.searchView(open))
        #expect(before.sections.flatMap(\.rows).allSatisfy {
            if case .command = $0.kind { return true }
            return false
        })
        #expect(driver.send(.settingsPanesUpdated([wifi, appearance])).isEmpty)
        #expect(driver.state.launcherView == open)

        let view = try Fixture.firstPresentedView(driver.send(.queryChanged("wifi")))
        let search = try #require(Fixture.searchView(view))
        #expect(search.sections.first?.rows.map(\.id) == [.setting(wifi.id), .fileSearch])
        #expect(search.selected == .setting(wifi.id))

        #expect(driver.send(.settingsPanesUpdated([wifi, appearance, bluetooth])).isEmpty)
        #expect(driver.state.launcherView?.content == .search(search))
    }

    @Test func settingsPanesArrivingReplaceWebFallbackAndSelectTopHit() throws {
        var driver = LauncherDriver()
        _ = driver.send(.hotkeyPressed(Fixture.probe()))
        let webView = try Fixture.firstPresentedView(driver.send(.queryChanged("wifi")))
        let web = try #require(Fixture.searchView(webView))
        #expect(web.sections.first?.rows.map(\.id) == [.fileSearch, .webSearch])
        #expect(web.selected == .fileSearch)

        let wifi = Self.wifi
        let effects = driver.send(.settingsPanesUpdated([wifi]))
        let view = try Fixture.firstPresentedView(effects)
        let search = try #require(Fixture.searchView(view))
        #expect(search.sections.first?.rows.map(\.id) == [.setting(wifi.id), .fileSearch])
        #expect(search.selected == .setting(wifi.id))
        #expect(driver.state.launcher?.mode == .search(SearchState(query: "wifi", selected: .setting(wifi.id))))
        #expect(Fixture.huds(effects).isEmpty)
    }

    @Test func settingsPanesUpdatedRefreshesSearchAndUpdatesSelection() throws {
        var driver = LauncherDriver()
        let beta = Fixture.setting("Zset Beta", id: "setting-beta")
        let alpha = Fixture.setting("Zset Alpha", id: "setting-alpha")
        let gamma = Fixture.setting("Zset Gamma", id: "setting-gamma")

        _ = driver.send(.settingsPanesUpdated([beta]))
        _ = driver.send(.hotkeyPressed(Fixture.probe()))
        let initialView = try Fixture.firstPresentedView(driver.send(.queryChanged("zset")))
        let initial = try #require(Fixture.searchView(initialView))
        #expect(initial.sections.first?.rows.map(\.id) == [.setting(beta.id), .fileSearch])
        #expect(initial.selected == .setting(beta.id))

        let topHitEffects = driver.send(.settingsPanesUpdated([beta, alpha]))
        let topHitView = try Fixture.firstPresentedView(topHitEffects)
        let topHit = try #require(Fixture.searchView(topHitView))
        #expect(topHit.sections.first?.rows.map(\.id) == [.setting(alpha.id), .setting(beta.id), .fileSearch])
        #expect(topHit.selected == .setting(alpha.id))
        #expect(driver.state.launcher?.mode == .search(SearchState(query: "zset", selected: .setting(alpha.id))))
        #expect(Fixture.huds(topHitEffects).isEmpty)

        _ = driver.send(.moveSelection(.down))
        #expect(driver.state.launcher?.mode == .search(SearchState(query: "zset", selected: .setting(beta.id))))

        let preservedEffects = driver.send(.settingsPanesUpdated([beta, alpha, gamma]))
        let preservedView = try Fixture.firstPresentedView(preservedEffects)
        let preserved = try #require(Fixture.searchView(preservedView))
        #expect(preserved.sections.first?.rows.map(\.id) == [
            .setting(alpha.id),
            .setting(beta.id),
            .setting(gamma.id),
            .fileSearch
        ])
        #expect(preserved.selected == .setting(beta.id))
        #expect(driver.state.launcher?.mode == .search(SearchState(query: "zset", selected: .setting(beta.id))))
        #expect(Fixture.huds(preservedEffects).isEmpty)

        let removedEffects = driver.send(.settingsPanesUpdated([alpha, gamma]))
        let removedView = try Fixture.firstPresentedView(removedEffects)
        let removed = try #require(Fixture.searchView(removedView))
        #expect(removed.sections.first?.rows.map(\.id) == [.setting(alpha.id), .setting(gamma.id), .fileSearch])
        #expect(removed.selected == .setting(alpha.id))
        #expect(driver.state.launcher?.mode == .search(SearchState(query: "zset", selected: .setting(alpha.id))))

        #expect(driver.send(.settingsPanesUpdated([alpha, gamma])).isEmpty)
        #expect(driver.send(.settingsPanesUpdated([alpha, gamma, Fixture.setting("Other", id: "setting-other")])).isEmpty)
        #expect(driver.state.launcher?.mode == .search(SearchState(query: "zset", selected: .setting(alpha.id))))
    }

    @Test func settingsPanesUpdatesIgnoreNonSearchModes() {
        var driver = LauncherDriver()
        let wifi = Self.wifi
        _ = driver.send(.settingsPanesUpdated([wifi]))
        _ = driver.send(.hotkeyPressed(Fixture.probe()))
        _ = driver.send(.queryChanged("resize"))
        _ = driver.send(.submit)
        let argumentMode = driver.state.launcher?.mode
        #expect(driver.send(.settingsPanesUpdated([Fixture.setting("Other", id: "setting-other")])).isEmpty)
        #expect(driver.state.launcher?.mode == argumentMode)

        var onboarding = LauncherDriver()
        let denied = FocusProbe(
            accessibility: .denied,
            frontmost: .noWindow(pid: 42),
            displays: Fixture.layout,
            pointer: CGPoint(x: 700, y: 500),
            previousApp: 42
        )
        _ = onboarding.send(.hotkeyPressed(denied))
        #expect(onboarding.send(.settingsPanesUpdated([wifi])).isEmpty)
        #expect(onboarding.state.launcher?.mode == .onboarding(OnboardingState()))
    }

    @Test func queryChangesSelectMatchingSetting() throws {
        var driver = LauncherDriver()
        let appearance = Self.appearance
        _ = driver.send(.settingsPanesUpdated([appearance]))
        _ = driver.send(.hotkeyPressed(Fixture.probe()))

        let view = try Fixture.firstPresentedView(driver.send(.queryChanged("dark mode")))
        let search = try #require(Fixture.searchView(view))
        #expect(search.sections.first?.rows.map(\.id) == [.setting(appearance.id), .fileSearch])
        #expect(search.selected == .setting(appearance.id))
    }

    @Test func submittingSettingRowEmitsOpenSettingAndClearsState() throws {
        let wifi = Self.wifi
        var driver = LauncherDriver(state: Fixture.state(hotkey: .cycle))
        _ = driver.invokeLauncher(query: "left", target: Fixture.target())
        #expect(driver.state.repeatState != nil)
        let historyBefore = driver.state.history
        let recentsBefore = driver.state.recents

        _ = driver.send(.settingsPanesUpdated([wifi]))
        _ = driver.send(.hotkeyPressed(Fixture.probe(previousApp: 777)))
        let view = try Fixture.firstPresentedView(driver.send(.queryChanged("wifi")))
        let search = try #require(Fixture.searchView(view))
        #expect(search.selected == .setting(wifi.id))

        let submit = driver.send(.submit)
        #expect(submit == [
            .dismissLauncher(refocus: nil),
            .openSetting(wifi)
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

    @Test func settingSubmitDoesNotRecordPendingOperation() throws {
        let appearance = Self.appearance
        var driver = LauncherDriver()
        _ = driver.send(.settingsPanesUpdated([appearance]))
        _ = driver.send(.hotkeyPressed(Fixture.probe()))
        _ = driver.send(.queryChanged("dark mode"))
        let submit = driver.send(.submit)
        #expect(submit == [
            .dismissLauncher(refocus: nil),
            .openSetting(appearance)
        ])
        #expect(driver.send(.operationFinished(OperationResult(id: OperationID(1), outcome: .succeeded(.applied)))).isEmpty)
        #expect(driver.state.history.frames(for: Fixture.windowKey).isEmpty)
        #expect(driver.state.recents.isEmpty)
        #expect(driver.state.repeatState == nil)
        #expect(driver.state.launcher == nil)
    }
}
