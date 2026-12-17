import CoreGraphics
import Foundation
import Testing
import VelaCore

@Suite("Ambient search updates")
struct AmbientSearchTests {
    @Test func applicationsUpdatedStoresItemsAndAvoidsViewChurn() throws {
        var driver = LauncherDriver()
        let zapp = Fixture.app("Zapp", id: "app-zapp")
        let notes = Fixture.app("Notes", id: "app-notes")

        #expect(driver.send(.applicationsUpdated([zapp])).isEmpty)
        #expect(driver.send(.applicationsUpdated([zapp])).isEmpty)

        _ = driver.send(.hotkeyPressed(Fixture.probe()))
        let before = try #require(driver.state.launcherView)
        #expect(driver.send(.applicationsUpdated([zapp, notes])).isEmpty)
        #expect(driver.state.launcherView == before)
        let search = try #require(Fixture.searchView(before))
        #expect(search.sections.flatMap(\.rows).allSatisfy {
            if case .command = $0.kind { return true }
            return false
        })

        let view = try Fixture.firstPresentedView(driver.send(.queryChanged("zapp")))
        let result = try #require(Fixture.searchView(view))
        #expect(result.sections.first?.rows.map(\.id) == [.application(zapp.id), .fileSearch])
        #expect(result.selected == .application(zapp.id))
    }

    @Test func applicationsArrivingReplaceWebFallbackAndSelectTopHit() throws {
        var driver = LauncherDriver()
        _ = driver.send(.hotkeyPressed(Fixture.probe()))
        let webView = try Fixture.firstPresentedView(driver.send(.queryChanged("zapp")))
        let web = try #require(Fixture.searchView(webView))
        #expect(web.sections.first?.rows.map(\.id) == [.fileSearch, .webSearch])
        #expect(web.selected == .fileSearch)

        let zapp = Fixture.app("Zapp", id: "app-zapp")
        let effects = driver.send(.applicationsUpdated([zapp]))
        let view = try Fixture.firstPresentedView(effects)
        let search = try #require(Fixture.searchView(view))
        #expect(search.sections.first?.rows.map(\.id) == [.application(zapp.id), .fileSearch])
        #expect(search.selected == .application(zapp.id))
        #expect(driver.state.launcher?.mode == .search(SearchState(query: "zapp", selected: .application(zapp.id))))
        #expect(Fixture.huds(effects).isEmpty)
    }

    @Test func applicationsUpdatedRefreshesSearchAndUpdatesSelection() throws {
        var driver = LauncherDriver()
        let beta = Fixture.app("Zapp Beta", id: "app-beta")
        let alpha = Fixture.app("Zapp Alpha", id: "app-alpha")
        let gamma = Fixture.app("Zapp Gamma", id: "app-gamma")

        _ = driver.send(.applicationsUpdated([beta]))
        _ = driver.send(.hotkeyPressed(Fixture.probe()))
        let initialView = try Fixture.firstPresentedView(driver.send(.queryChanged("zapp")))
        let initial = try #require(Fixture.searchView(initialView))
        #expect(initial.sections.first?.rows.map(\.id) == [.application(beta.id), .fileSearch])
        #expect(initial.selected == .application(beta.id))

        let topHitEffects = driver.send(.applicationsUpdated([beta, alpha]))
        let topHitView = try Fixture.firstPresentedView(topHitEffects)
        let topHit = try #require(Fixture.searchView(topHitView))
        #expect(topHit.sections.first?.rows.map(\.id) == [.application(alpha.id), .application(beta.id), .fileSearch])
        #expect(topHit.selected == .application(alpha.id))
        #expect(driver.state.launcher?.mode == .search(SearchState(query: "zapp", selected: .application(alpha.id))))
        #expect(Fixture.huds(topHitEffects).isEmpty)

        _ = driver.send(.moveSelection(.down))
        #expect(driver.state.launcher?.mode == .search(SearchState(query: "zapp", selected: .application(beta.id))))

        let preservedEffects = driver.send(.applicationsUpdated([beta, alpha, gamma]))
        let preservedView = try Fixture.firstPresentedView(preservedEffects)
        let preserved = try #require(Fixture.searchView(preservedView))
        #expect(preserved.sections.first?.rows.map(\.id) == [
            .application(alpha.id),
            .application(beta.id),
            .application(gamma.id),
            .fileSearch
        ])
        #expect(preserved.selected == .application(beta.id))
        #expect(driver.state.launcher?.mode == .search(SearchState(query: "zapp", selected: .application(beta.id))))
        #expect(Fixture.huds(preservedEffects).isEmpty)

        let removedEffects = driver.send(.applicationsUpdated([alpha, gamma]))
        let removedView = try Fixture.firstPresentedView(removedEffects)
        let removed = try #require(Fixture.searchView(removedView))
        #expect(removed.sections.first?.rows.map(\.id) == [.application(alpha.id), .application(gamma.id), .fileSearch])
        #expect(removed.selected == .application(alpha.id))
        #expect(driver.state.launcher?.mode == .search(SearchState(query: "zapp", selected: .application(alpha.id))))

        #expect(driver.send(.applicationsUpdated([alpha, gamma])).isEmpty)
        #expect(driver.send(.applicationsUpdated([alpha, gamma, Fixture.app("Other", id: "app-other")])).isEmpty)
        #expect(driver.state.launcher?.mode == .search(SearchState(query: "zapp", selected: .application(alpha.id))))
    }

    @Test func ambientUpdatesIgnoreNonSearchModes() {
        var driver = LauncherDriver()
        let zapp = Fixture.app("Zapp", id: "app-zapp")
        _ = driver.send(.applicationsUpdated([zapp]))
        _ = driver.send(.hotkeyPressed(Fixture.probe()))
        _ = driver.send(.queryChanged("resize"))
        _ = driver.send(.submit)
        let argumentMode = driver.state.launcher?.mode
        #expect(driver.send(.applicationsUpdated([Fixture.app("Other", id: "app-other")])).isEmpty)
        #expect(driver.send(.fileResultsUpdated(query: "resize", items: [Fixture.fileItem("resize.txt")])).isEmpty)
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
        #expect(onboarding.send(.applicationsUpdated([zapp])).isEmpty)
        #expect(onboarding.send(.fileResultsUpdated(query: "zapp", items: [])).isEmpty)
        #expect(onboarding.state.launcher?.mode == .onboarding(OnboardingState()))
    }

    @Test func rootSearchIgnoresFileResultsUpdatedAndNeverShowsFileRows() throws {
        var driver = LauncherDriver()
        let file = Fixture.fileItem("zfile.txt")
        _ = driver.send(.hotkeyPressed(Fixture.probe()))
        let rootView = try Fixture.firstPresentedView(driver.send(.queryChanged("zfile")))
        let root = try #require(Fixture.searchView(rootView))
        #expect(root.sections.first?.rows.map(\.id) == [.fileSearch, .webSearch])
        #expect(root.selected == .fileSearch)

        #expect(driver.send(.fileResultsUpdated(query: "zfile", items: [file])).isEmpty)
        #expect(driver.state.launcherView == rootView)
        #expect(!root.sections.flatMap(\.rows).contains { $0.id == .file(file.path) })
        #expect(driver.state.launcher?.mode == .search(SearchState(query: "zfile", selected: .fileSearch)))
    }

    @Test func fileResultsUpdatedDropsStaleAndIdenticalResults() throws {
        var driver = LauncherDriver()
        let file = Fixture.fileItem("zfile.txt")

        #expect(driver.send(.fileResultsUpdated(query: "zfile", items: [file])).isEmpty)

        _ = driver.send(.hotkeyPressed(Fixture.probe()))
        _ = driver.send(.queryChanged("zfile"))
        let entered = try Fixture.firstPresentedView(driver.send(.submit))
        let loading = try #require(Fixture.searchView(entered))
        #expect(loading.sections.isEmpty)
        #expect(loading.emptyMessage == "Searching files…")
        #expect(driver.state.launcher?.mode == .fileSearch(FileSearchState(
            returnQuery: "zfile",
            query: "zfile",
            selected: nil,
            results: .loading
        )))

        let beforeStale = try #require(driver.state.launcherView)
        #expect(driver.send(.fileResultsUpdated(query: "zother", items: [file])).isEmpty)
        #expect(driver.state.launcherView == beforeStale)

        let validEffects = driver.send(.fileResultsUpdated(query: "zfile", items: [file]))
        let validView = try Fixture.firstPresentedView(validEffects)
        let valid = try #require(Fixture.searchView(validView))
        #expect(valid.sections.first?.rows.map(\.id) == [.file(file.path)])
        #expect(valid.selected == .file(file.path))
        #expect(Fixture.huds(validEffects).isEmpty)
        #expect(driver.state.launcher?.mode == .fileSearch(FileSearchState(
            returnQuery: "zfile",
            query: "zfile",
            selected: .file(file.path),
            results: .loaded([file])
        )))

        #expect(driver.send(.fileResultsUpdated(query: "zfile", items: [file])).isEmpty)

        let otherView = try Fixture.firstPresentedView(driver.send(.queryChanged("zother")))
        let other = try #require(Fixture.searchView(otherView))
        #expect(other.sections.isEmpty)
        #expect(other.emptyMessage == "Searching files…")
        #expect(other.selected == nil)
        #expect(driver.send(.fileResultsUpdated(query: "zfile", items: [file])).isEmpty)

        let backView = try Fixture.firstPresentedView(driver.send(.queryChanged("zfile")))
        let back = try #require(Fixture.searchView(backView))
        #expect(back.sections.isEmpty)
        #expect(back.emptyMessage == "Searching files…")
        #expect(back.selected == nil)

        let acceptedBackView = try Fixture.firstPresentedView(driver.send(.fileResultsUpdated(query: "zfile", items: [file])))
        let acceptedBack = try #require(Fixture.searchView(acceptedBackView))
        #expect(acceptedBack.sections.first?.rows.map(\.id) == [.file(file.path)])
        #expect(acceptedBack.selected == .file(file.path))
        #expect(driver.send(.fileResultsUpdated(query: "zfile", items: [file])).isEmpty)
    }

    @Test func fileResultsAdvanceDefaultSelectionAndPreserveExplicitSelection() throws {
        var driver = LauncherDriver()
        _ = driver.send(.hotkeyPressed(Fixture.probe()))
        _ = driver.send(.queryChanged("znotes"))
        let initialView = try Fixture.firstPresentedView(driver.send(.submit))
        let initial = try #require(Fixture.searchView(initialView))
        #expect(initial.sections.isEmpty)
        #expect(initial.emptyMessage == "Searching files…")
        #expect(initial.selected == nil)

        let fileZ = Fixture.fileItem("znotes-z.txt")
        let fileA = Fixture.fileItem("znotes-a.txt")
        let fileM = Fixture.fileItem("znotes-m.txt")

        let firstEffects = driver.send(.fileResultsUpdated(query: "znotes", items: [fileZ]))
        let firstView = try Fixture.firstPresentedView(firstEffects)
        let first = try #require(Fixture.searchView(firstView))
        #expect(first.sections.first?.rows.map(\.id) == [.file(fileZ.path)])
        #expect(first.selected == .file(fileZ.path))
        #expect(driver.state.launcher?.mode == .fileSearch(FileSearchState(
            returnQuery: "znotes",
            query: "znotes",
            selected: .file(fileZ.path),
            results: .loaded([fileZ])
        )))
        #expect(Fixture.huds(firstEffects).isEmpty)

        let secondEffects = driver.send(.fileResultsUpdated(query: "znotes", items: [fileZ, fileA]))
        let secondView = try Fixture.firstPresentedView(secondEffects)
        let second = try #require(Fixture.searchView(secondView))
        #expect(second.sections.first?.rows.map(\.id) == [.file(fileA.path), .file(fileZ.path)])
        #expect(second.selected == .file(fileA.path))
        #expect(Fixture.huds(secondEffects).isEmpty)

        let highlightedView = try Fixture.firstPresentedView(driver.send(.highlight(.file(fileZ.path))))
        #expect(try #require(Fixture.searchView(highlightedView)).selected == .file(fileZ.path))

        let thirdEffects = driver.send(.fileResultsUpdated(query: "znotes", items: [fileZ, fileA, fileM]))
        let thirdView = try Fixture.firstPresentedView(thirdEffects)
        let third = try #require(Fixture.searchView(thirdView))
        #expect(third.sections.first?.rows.map(\.id) == [
            .file(fileA.path),
            .file(fileM.path),
            .file(fileZ.path)
        ])
        #expect(third.selected == .file(fileZ.path))
        #expect(driver.state.launcher?.mode == .fileSearch(FileSearchState(
            returnQuery: "znotes",
            query: "znotes",
            selected: .file(fileZ.path),
            results: .loaded([fileZ, fileA, fileM])
        )))
        #expect(Fixture.huds(thirdEffects).isEmpty)

        let fourthEffects = driver.send(.fileResultsUpdated(query: "znotes", items: [fileA, fileM]))
        let fourthView = try Fixture.firstPresentedView(fourthEffects)
        let fourth = try #require(Fixture.searchView(fourthView))
        #expect(fourth.sections.first?.rows.map(\.id) == [.file(fileA.path), .file(fileM.path)])
        #expect(fourth.selected == .file(fileA.path))
        #expect(driver.state.launcher?.mode == .fileSearch(FileSearchState(
            returnQuery: "znotes",
            query: "znotes",
            selected: .file(fileA.path),
            results: .loaded([fileA, fileM])
        )))
    }

    @Test func queryChangesResetSelectionUsingMatchingAppsAndFileSearchAction() throws {
        var driver = LauncherDriver()
        let zapp = Fixture.app("Zapp", id: "app-zapp")
        _ = driver.send(.applicationsUpdated([zapp]))
        _ = driver.send(.hotkeyPressed(Fixture.probe()))

        let initialView = try #require(driver.state.launcherView)
        let initial = try #require(Fixture.searchView(initialView))
        #expect(initial.selected == .command(.toggleFullscreen))

        let zappView = try Fixture.firstPresentedView(driver.send(.queryChanged("zapp")))
        let zappSearch = try #require(Fixture.searchView(zappView))
        #expect(zappSearch.sections.first?.rows.map(\.id) == [.application(zapp.id), .fileSearch])
        #expect(zappSearch.selected == .application(zapp.id))

        let resizeView = try Fixture.firstPresentedView(driver.send(.queryChanged("resize")))
        #expect(try #require(Fixture.searchView(resizeView)).selected == .command(.resizeWindow))

        let zfileView = try Fixture.firstPresentedView(driver.send(.queryChanged("zfile")))
        let zfile = try #require(Fixture.searchView(zfileView))
        #expect(zfile.sections.first?.rows.map(\.id) == [.fileSearch, .webSearch])
        #expect(zfile.selected == .fileSearch)
    }

    @Test func highlightAndMovementWalkUnifiedRows() throws {
        let custom = Fixture.custom("calc-command", title: "2+2")
        let app = Fixture.app("2+2 App", id: "app-2plus2")
        let file = Fixture.fileItem("2+2.txt")
        var driver = LauncherDriver(state: Fixture.state(custom: [custom]))
        _ = driver.send(.applicationsUpdated([app]))
        _ = driver.send(.hotkeyPressed(Fixture.probe()))
        let queryView = try Fixture.firstPresentedView(driver.send(.queryChanged("2+2")))
        #expect(driver.send(.fileResultsUpdated(query: "2+2", items: [file])).isEmpty)
        #expect(driver.state.launcherView == queryView)
        let search = try #require(Fixture.searchView(queryView))
        let expectedIDs: [ResultID] = [
            .calculator,
            .command(custom.id),
            .application(app.id),
            .fileSearch
        ]
        #expect(search.sections.first?.rows.map(\.id) == expectedIDs)
        #expect(search.selected == .calculator)
        #expect(!search.sections.flatMap(\.rows).contains { $0.id == .file(file.path) })

        let down1 = try Fixture.firstPresentedView(driver.send(.moveSelection(.down)))
        #expect(try #require(Fixture.searchView(down1)).selected == .command(custom.id))
        let down2 = try Fixture.firstPresentedView(driver.send(.moveSelection(.down)))
        #expect(try #require(Fixture.searchView(down2)).selected == .application(app.id))
        let down3 = try Fixture.firstPresentedView(driver.send(.moveSelection(.down)))
        #expect(try #require(Fixture.searchView(down3)).selected == .fileSearch)
        let wrapped = try Fixture.firstPresentedView(driver.send(.moveSelection(.down)))
        #expect(try #require(Fixture.searchView(wrapped)).selected == .calculator)

        let hoveredApp = try Fixture.firstPresentedView(driver.send(.highlight(.application(app.id))))
        #expect(try #require(Fixture.searchView(hoveredApp)).selected == .application(app.id))
        #expect(driver.state.launcher?.mode == .search(SearchState(query: "2+2", selected: .application(app.id))))

        let hoveredCalc = try Fixture.firstPresentedView(driver.send(.highlight(.calculator)))
        #expect(try #require(Fixture.searchView(hoveredCalc)).selected == .calculator)

        let hoveredAction = try Fixture.firstPresentedView(driver.send(.highlight(.fileSearch)))
        #expect(try #require(Fixture.searchView(hoveredAction)).selected == .fileSearch)

        #expect(driver.send(.highlight(.application("missing"))).isEmpty)
        #expect(driver.send(.highlight(.file("missing"))).isEmpty)
        #expect(driver.send(.highlight(.command(.leftHalf))).isEmpty)
    }
}
